import 'dart:convert';

import 'package:http/http.dart' as http;

import '../connections/tron_local_signer.dart';
import '../portfolio/models.dart';
import 'transfer_intent_store.dart';
import 'tron_node_transaction.dart';

/// Broadcasts a disposable TRC20 transfer only to a loopback Tron chain.
///
/// Official catalog contracts are refused. The node transaction is checked
/// against the approved sender, recipient, contract, and amount before signing.
class LocalTrc20Broadcast {
  LocalTrc20Broadcast({http.Client? httpClient, TronLocalSigner? signer})
      : _http = httpClient ?? http.Client(),
        _signer = signer ?? const TronLocalSigner();

  final http.Client _http;
  final TronLocalSigner _signer;

  static const int maxFeeLimitSun = 100000000;

  static void assertIsolated({required String rpcUrl, required String contract}) {
    final host = Uri.tryParse(rpcUrl)?.host.toLowerCase() ?? '';
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError('Refusing to broadcast a token outside the local test chain.');
    }
    if (isOfficialTronContract(contract)) {
      throw StateError('Refusing an official token contract. Nothing was signed.');
    }
  }

  Future<({String hash, int feeSun, TransferIntent intent, PortfolioTx sent, PortfolioTx received})>
      send({
    required TransferIntentStore journal,
    required String intentId,
    required String rpcUrl,
    required String contract,
    required int decimals,
    required String mnemonic,
    required String fromAddress,
    required String to,
    required BigInt amountMinor,
    int accountIndex = 0,
  }) async {
    assertIsolated(rpcUrl: rpcUrl, contract: contract);
    if (amountMinor <= BigInt.zero || amountMinor.bitLength > 256) {
      throw StateError('Enter an amount this token can represent. Nothing was signed.');
    }
    final reportedDecimals = await _decimals(rpcUrl, fromAddress, contract);
    if (reportedDecimals != decimals) {
      throw StateError('The token decimals did not match this asset. Nothing was signed.');
    }
    final tokenBalance = await _balanceOf(rpcUrl, fromAddress, contract, fromAddress);
    if (tokenBalance < amountMinor.toInt()) {
      throw StateError('The token balance is not enough. Nothing was signed.');
    }
    final genesis = await _genesis(rpcUrl);
    final energyFee = await _energyFeeSun(rpcUrl);
    final energy = await _energyUsed(rpcUrl, fromAddress, contract, to, amountMinor);
    final quotedFee = energy < 0 ? 0 : energy * energyFee;
    final feeLimit = energy < 0 ? 30000000 : (quotedFee <= 0 ? 20000000 : quotedFee * 2);
    if (feeLimit > maxFeeLimitSun) {
      throw StateError('The Tron fee limit exceeded the approved maximum. Nothing was signed.');
    }
    final trx = await _trxSun(rpcUrl, fromAddress);
    if (trx < (quotedFee > 0 ? quotedFee : feeLimit)) {
      throw StateError('The native fee balance is not enough. Nothing was signed.');
    }

    late String hash;
    late TransferIntent intent;
    await journal.exclusive(() async {
      final existing = await journal.read(intentId);
      if (existing != null && existing.blocksAnotherBroadcast) {
        throw StateError('This transfer is already recorded. It was not submitted again.');
      }
      final built = await _post(rpcUrl, '/wallet/triggersmartcontract', {
        'owner_address': fromAddress,
        'contract_address': contract,
        'function_selector': 'transfer(address,uint256)',
        'parameter': _transferParameter(to, amountMinor),
        'fee_limit': feeLimit,
        'call_value': 0,
        'visible': true,
      });
      final transaction = built['transaction'];
      if (transaction is! Map) {
        throw StateError('The Tron network did not build this transfer. Nothing was signed.');
      }
      final unsigned = Map<String, dynamic>.from(transaction);
      requireApprovedTronNodeTransaction(
        transaction: unsigned,
        ownerBase58: fromAddress,
        recipientBase58: to,
        amountSun: amountMinor.toInt(),
        tokenContractBase58: contract,
        connectedGenesisBlockId: genesis,
        approvedGenesisBlockId: genesis,
        maxFeeLimitSun: feeLimit,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      final rawDataHex = unsigned['raw_data_hex'];
      if (rawDataHex is! String) {
        throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
      }
      intent = await journal.save(
        TransferIntent(
          intentId: intentId,
          walletAddress: fromAddress,
          network: 'tron',
          asset: 'tUSDT',
          destination: to,
          amountMinor: amountMinor.toString(),
          feeMinor: '$quotedFee',
          feeLive: true,
          state: TransferIntentState.signed,
          networkIdentity: contract,
          blockchainIdentity: genesis,
          updatedAt: DateTime.now(),
        ),
      );
      final signature = _signer.signatureForRawData(
        mnemonic: mnemonic,
        rawDataHex: rawDataHex,
        expectedAddress: fromAddress,
        accountIndex: accountIndex,
      );
      unsigned['signature'] = [signature];
      final txId = unsigned['txID'];
      if (txId is! String || txId.length != 64) {
        throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
      }
      intent = await journal.save(
        intent.copyWith(
          state: TransferIntentState.submitting,
          chainReference: txId,
          updatedAt: DateTime.now(),
        ),
      );
      Map<String, dynamic> broadcast;
      try {
        broadcast = await _post(rpcUrl, '/wallet/broadcasttransaction', unsigned);
      } catch (_) {
        await journal.save(
          intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
        );
        throw StateError('The transfer outcome is uncertain. It was not submitted again.');
      }
      if (broadcast['result'] != true) {
        await journal.save(
          intent.copyWith(state: TransferIntentState.failed, updatedAt: DateTime.now()),
        );
        throw StateError('This transfer was not accepted. It was not submitted again.');
      }
      hash = txId;
      intent = await journal.save(
        intent.copyWith(state: TransferIntentState.submitted, updatedAt: DateTime.now()),
      );
    });

    final receipt = await _confirmedReceipt(
      rpcUrl: rpcUrl,
      hash: hash,
      contract: contract,
      fromAddress: fromAddress,
      to: to,
      amount: amountMinor.toInt(),
    );
    if (receipt == null) {
      await journal.save(
        intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
      );
      throw StateError('The transfer outcome is uncertain. It was not submitted again.');
    }
    intent = await journal.save(
      intent.copyWith(
        state: TransferIntentState.confirmed,
        chainReference: hash,
        feeMinor: '${receipt.feeSun}',
        updatedAt: DateTime.now(),
      ),
    );
    final sent = _activity(
      hash: hash,
      contract: contract,
      from: fromAddress,
      to: to,
      amount: amountMinor.toInt(),
      decimals: decimals,
      feeSun: receipt.feeSun,
      blockNumber: receipt.blockNumber,
      type: TxType.send,
    );
    final received = _activity(
      hash: hash,
      contract: contract,
      from: fromAddress,
      to: to,
      amount: amountMinor.toInt(),
      decimals: decimals,
      feeSun: receipt.feeSun,
      blockNumber: receipt.blockNumber,
      type: TxType.receive,
    );
    return (hash: hash, feeSun: receipt.feeSun, intent: intent, sent: sent, received: received);
  }
}

class _TokenReceipt {
  const _TokenReceipt({required this.feeSun, required this.blockNumber});
  final int feeSun;
  final int blockNumber;
}

extension on LocalTrc20Broadcast {
  Future<_TokenReceipt?> _confirmedReceipt({
    required String rpcUrl,
    required String hash,
    required String contract,
    required String fromAddress,
    required String to,
    required int amount,
  }) async {
    final deadline = DateTime.now().add(const Duration(seconds: 40));
    while (DateTime.now().isBefore(deadline)) {
      final info = await _post(rpcUrl, '/wallet/gettransactioninfobyid', {'value': hash});
      final block = info['blockNumber'];
      if (block is num && block > 0) {
        final receipt = info['receipt'];
        final result = receipt is Map ? receipt['result'] : null;
        final success = result == null || result == 'SUCCESS';
        if (!success) {
          throw StateError('This transfer was not accepted. It was not submitted again.');
        }
        if (!_logMatches(info['log'], contract: contract, from: fromAddress, to: to, amount: amount)) {
          throw StateError('The token transfer event did not match. Nothing further was submitted.');
        }
        final fee = info['fee'];
        return _TokenReceipt(feeSun: fee is num ? fee.toInt() : 0, blockNumber: block.toInt());
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return null;
  }

  bool _logMatches(
    Object? logs, {
    required String contract,
    required String from,
    required String to,
    required int amount,
  }) {
    if (logs is! List) return false;
    final contractHex = TronLocalSigner.addressToHex(contract).substring(2).toLowerCase();
    final fromWord = TronLocalSigner.addressToHex(from).substring(2).padLeft(64, '0').toLowerCase();
    final toWord = TronLocalSigner.addressToHex(to).substring(2).padLeft(64, '0').toLowerCase();
    final amountWord = amount.toRadixString(16).padLeft(64, '0');
    for (final log in logs) {
      if (log is! Map) continue;
      final address = log['address']?.toString().toLowerCase().replaceFirst(RegExp(r'^0x'), '') ?? '';
      final topics = log['topics'];
      final data = log['data']?.toString().toLowerCase().replaceFirst(RegExp(r'^0x'), '') ?? '';
      if (topics is! List || topics.length < 3) continue;
      final topic0 = topics[0].toString().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
      final topic1 = topics[1].toString().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
      final topic2 = topics[2].toString().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
      final addressBody = address.startsWith('41') && address.length == 42 ? address.substring(2) : address;
      if (topic0 == 'ddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef' &&
          addressBody == contractHex &&
          topic1 == fromWord &&
          topic2 == toWord &&
          data == amountWord) {
        return true;
      }
    }
    return false;
  }

  PortfolioTx _activity({
    required String hash,
    required String contract,
    required String from,
    required String to,
    required int amount,
    required int decimals,
    required int feeSun,
    required int blockNumber,
    required TxType type,
  }) {
    return PortfolioTx(
      id: '$hash:${type.name}',
      type: type,
      status: TxStatus.completed,
      network: AssetNetwork.tron,
      assetTicker: 'tUSDT',
      amount: amount / _scale(decimals),
      amountUsd: 0,
      timestamp: DateTime.now().toUtc(),
      from: from,
      to: to,
      hash: hash,
      fee: type == TxType.send ? feeSun / TronLocalSigner.sunPerTrx : null,
      feeAsset: type == TxType.send ? 'TRX' : null,
      blockNumber: blockNumber,
      confirmedAt: DateTime.now().toUtc(),
      note: 'Disposable TRC20 $contract. Not official USDT.',
    );
  }

  double _scale(int decimals) {
    var value = 1.0;
    for (var i = 0; i < decimals; i++) {
      value *= 10;
    }
    return value;
  }

  Future<int> _decimals(String rpcUrl, String owner, String contract) async {
    final response = await _post(rpcUrl, '/wallet/triggerconstantcontract', {
      'owner_address': owner,
      'contract_address': contract,
      'function_selector': 'decimals()',
      'parameter': '',
      'visible': true,
    });
    return _uintResult(response);
  }

  Future<int> _balanceOf(String rpcUrl, String owner, String contract, String holder) async {
    final response = await _post(rpcUrl, '/wallet/triggerconstantcontract', {
      'owner_address': owner,
      'contract_address': contract,
      'function_selector': 'balanceOf(address)',
      'parameter': TronLocalSigner.addressToHex(holder).substring(2).padLeft(64, '0'),
      'visible': true,
    });
    return _uintResult(response);
  }

  Future<int> _energyUsed(
    String rpcUrl,
    String owner,
    String contract,
    String to,
    BigInt amount,
  ) async {
    final response = await _post(rpcUrl, '/wallet/triggerconstantcontract', {
      'owner_address': owner,
      'contract_address': contract,
      'function_selector': 'transfer(address,uint256)',
      'parameter': _transferParameter(to, amount),
      'visible': true,
    });
    final simulated = _uintResult(response);
    if (simulated != 1) {
      throw StateError('The token transfer simulation failed. Nothing was signed.');
    }
    final energy = response['energy_used'];
    if (energy is num && energy >= 0) return energy.toInt();
    // This private chain confirms the call but does not return energy_used.
    // The caller uses a fee-limit cap, and the receipt records the energy actually burned.
    return -1;
  }

  Future<int> _energyFeeSun(String rpcUrl) async {
    final parameters = await _post(rpcUrl, '/wallet/getchainparameters', {});
    final rows = parameters['chainParameter'];
    if (rows is! List) return 0;
    for (final row in rows) {
      if (row is Map && row['key'] == 'getEnergyFee' && row['value'] is num) {
        return (row['value'] as num).toInt();
      }
    }
    return 0;
  }

  Future<int> _trxSun(String rpcUrl, String address) async {
    final account = await _post(rpcUrl, '/wallet/getaccount', {
      'address': address,
      'visible': true,
    });
    final balance = account['balance'];
    return balance is num ? balance.toInt() : 0;
  }

  Future<String> _genesis(String rpcUrl) async {
    final block = await _post(rpcUrl, '/wallet/getblockbynum', {'num': 0});
    final id = block['blockID'];
    if (id is! String || id.length != 64) {
      throw StateError('The Tron chain identity was incomplete. Nothing was signed.');
    }
    return id.toLowerCase();
  }

  int _uintResult(Map<String, dynamic> response) {
    final result = response['result'];
    if (result is Map && result['result'] == false) {
      throw StateError('The token balance is not enough. Nothing was signed.');
    }
    final constant = response['constant_result'];
    if (constant is! List || constant.isEmpty || constant.first is! String) {
      throw StateError('The token contract did not answer. Nothing was signed.');
    }
    return int.parse(constant.first as String, radix: 16);
  }

  String _transferParameter(String recipient, BigInt amount) {
    return TronLocalSigner.addressToHex(recipient).substring(2).padLeft(64, '0') +
        amount.toRadixString(16).padLeft(64, '0');
  }

  Future<Map<String, dynamic>> _post(String rpcUrl, String path, Object body) async {
    final response = await _http
        .post(
          Uri.parse('$rpcUrl$path'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError('The Tron network did not accept this request. Nothing was signed.');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw StateError('The Tron network response was incomplete. Nothing was signed.');
    }
    return Map<String, dynamic>.from(decoded);
  }
}
