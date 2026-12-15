import 'dart:convert';

import 'package:http/http.dart' as http;

import '../connections/bitcoin_local_signer.dart';
import 'transfer_intent_store.dart';

/// A native Bitcoin transfer on a loopback regtest node.
///
/// Public chains are refused. The fee recorded after confirmation is the
/// difference between the selected inputs and the outputs. A fixed sat/vB
/// estimate is never described as a live network quote.
class LocalBitcoinTransfer {
  LocalBitcoinTransfer({http.Client? httpClient, BitcoinLocalSigner? signer})
      : _http = httpClient ?? http.Client(),
        _signer = signer ?? const BitcoinLocalSigner();

  final http.Client _http;
  final BitcoinLocalSigner _signer;

  /// Reserved while a selection is being signed for an address.
  static final Set<String> _lockedOutpoints = <String>{};

  static const String mainnetGenesis =
      '000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f';
  static const String testnetGenesis =
      '000000000933ea01ad0ee984209779baaec3ced90fa3f408719526f8d77f4943';
  static const String regtestGenesis =
      '0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206';

  /// Local estimate only. It is not a live mempool quote.
  static const int estimatedSatPerVb = 2;

  static String inputsFingerprint(List<BitcoinUtxo> inputs) {
    final ordered = List<BitcoinUtxo>.from(inputs)
      ..sort((a, b) {
        final tx = a.txid.compareTo(b.txid);
        return tx != 0 ? tx : a.vout.compareTo(b.vout);
      });
    return ordered.map((input) => '${input.txid}:${input.vout}').join(',');
  }

  static void assertIsolated(String rpcUrl) {
    final host = Uri.tryParse(rpcUrl)?.host.toLowerCase() ?? '';
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError('Refusing to broadcast outside the local Bitcoin regtest.');
    }
  }

  Future<({String txid, int amountSat, int feeSat, int changeSat, TransferIntent intent})> send({
    required TransferIntentStore journal,
    required String intentId,
    required String rpcUrl,
    required String rpcUser,
    required String rpcPassword,
    required String mnemonic,
    required String fromAddress,
    required String to,
    required int amountSat,
    int? approvedFeeSat,
    String? approvedInputsFingerprint,
    String? approvedRecipient,
    String? approvedAccountAddress,
    DateTime? authorizationExpiresAt,
    int accountIndex = 0,
  }) async {
    if (approvedFeeSat == null) {
      throw StateError('An approved Bitcoin fee is required. Nothing was signed.');
    }
    if (approvedInputsFingerprint == null || approvedInputsFingerprint.isEmpty) {
      throw StateError('The approved Bitcoin inputs are required. Nothing was signed.');
    }
    if (approvedRecipient == null || approvedRecipient != to) {
      throw StateError('The approved recipient does not match this transfer. Nothing was signed.');
    }
    if (approvedAccountAddress == null || approvedAccountAddress != fromAddress) {
      throw StateError('The approved account does not match this transfer. Nothing was signed.');
    }
    if (authorizationExpiresAt == null || !DateTime.now().isBefore(authorizationExpiresAt)) {
      throw StateError('The approved Bitcoin transfer expired. Nothing was signed.');
    }
    assertIsolated(rpcUrl);
    if (amountSat < BitcoinLocalSigner.dustThresholdSatoshis) {
      throw StateError('The amount is below the Bitcoin dust threshold. Nothing was signed.');
    }
    await _requireRegtest(rpcUrl, rpcUser, rpcPassword);
    final utxos = await _unspent(rpcUrl, rpcUser, rpcPassword, fromAddress);
    if (utxos.isEmpty) {
      throw StateError('No mature Bitcoin inputs were found. Nothing was signed.');
    }
    final selection = BitcoinLocalSigner.selectCoins(
      utxos: utxos,
      targetSatoshis: amountSat,
      satPerVb: estimatedSatPerVb,
    );
    if (approvedFeeSat != selection.feeSatoshis) {
      throw StateError(
        'The Bitcoin fee changed before signing. Review the updated fee. Nothing was signed.',
      );
    }
    if (inputsFingerprint(selection.inputs) != approvedInputsFingerprint) {
      throw StateError(
        'The Bitcoin inputs changed after approval. Nothing was signed.',
      );
    }
    final inputSum = selection.inputs.fold<int>(0, (sum, input) => sum + input.valueSatoshis);
    final outputSum = selection.amountSatoshis + selection.changeSatoshis;
    if (inputSum - outputSum != selection.feeSatoshis || selection.feeSatoshis <= 0) {
      throw StateError('The Bitcoin fee did not match the selected coins. Nothing was signed.');
    }

    late String txid;
    late TransferIntent intent;
    final lockKeys = [
      for (final input in selection.inputs) '${input.txid}:${input.vout}',
    ];
    await journal.exclusive(() async {
      for (final key in lockKeys) {
        if (_lockedOutpoints.contains(key)) {
          throw StateError('A selected Bitcoin input is already reserved. Nothing was signed.');
        }
      }
      for (final key in lockKeys) {
        _lockedOutpoints.add(key);
      }
      try {
        final existing = await journal.read(intentId);
        if (existing != null && existing.blocksAnotherBroadcast) {
          throw StateError('This transfer is already recorded. It was not submitted again.');
        }
        // Re-read after the lock so a concurrent spend is refused.
        final fresh = await _unspent(rpcUrl, rpcUser, rpcPassword, fromAddress);
        final available = {
          for (final item in fresh) '${item.txid}:${item.vout}',
        };
        for (final key in lockKeys) {
          if (!available.contains(key)) {
            throw StateError('A selected Bitcoin input is no longer spendable. Nothing was signed.');
          }
        }
        final signed = _signer.signP2wpkhTransaction(
          mnemonic: mnemonic,
          selection: selection,
          recipientAddress: to,
          changeAddress: fromAddress,
          accountIndex: accountIndex,
          expectedAddress: fromAddress,
        );
        txid = signed.txid;
        intent = await journal.save(
          TransferIntent(
            intentId: intentId,
            walletAddress: fromAddress,
            network: 'bitcoin',
            asset: 'BTC',
            destination: to,
            amountMinor: '$amountSat',
            feeMinor: '${selection.feeSatoshis}',
            feeLive: false,
            state: TransferIntentState.signed,
            chainReference: txid,
            networkIdentity: regtestGenesis,
            blockchainIdentity: regtestGenesis,
            updatedAt: DateTime.now(),
          ),
        );
        Object? accepted;
        try {
          accepted = await _rpc(rpcUrl, rpcUser, rpcPassword, 'sendrawtransaction', [signed.rawTxHex]);
        } on StateError catch (error) {
          await journal.save(
            intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
          );
          throw StateError('The transfer outcome is uncertain. It was not submitted again. ${error.message}');
        } catch (_) {
          await journal.save(
            intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
          );
          throw StateError('The transfer outcome is uncertain. It was not submitted again.');
        }
        if (accepted is! String || accepted.toLowerCase() != txid.toLowerCase()) {
          await journal.save(
            intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
          );
          throw StateError(
            'The Bitcoin network identifier did not match this transfer. It was not submitted again.',
          );
        }
        intent = await journal.save(
          intent.copyWith(state: TransferIntentState.submitted, updatedAt: DateTime.now()),
        );
      } finally {
        for (final key in lockKeys) {
          _lockedOutpoints.remove(key);
        }
      }
    });
    return (
      txid: txid,
      amountSat: selection.amountSatoshis,
      feeSat: selection.feeSatoshis,
      changeSat: selection.changeSatoshis,
      intent: intent,
    );
  }

  /// Same coin selection the signer will use. This is the fee that will be
  /// signed, not a public mempool quote.
  Future<({int feeSat, int changeSat, int vsize, int inputCount, String inputsFingerprint})> quote({
    required String rpcUrl,
    required String rpcUser,
    required String rpcPassword,
    required String fromAddress,
    required int amountSat,
  }) async {
    assertIsolated(rpcUrl);
    if (amountSat < BitcoinLocalSigner.dustThresholdSatoshis) {
      throw StateError('The amount is below the Bitcoin dust threshold.');
    }
    await _requireRegtest(rpcUrl, rpcUser, rpcPassword);
    final utxos = await _unspent(rpcUrl, rpcUser, rpcPassword, fromAddress);
    if (utxos.isEmpty) {
      throw StateError('No mature Bitcoin inputs were found.');
    }
    final selection = BitcoinLocalSigner.selectCoins(
      utxos: utxos,
      targetSatoshis: amountSat,
      satPerVb: estimatedSatPerVb,
    );
    return (
      feeSat: selection.feeSatoshis,
      changeSat: selection.changeSatoshis,
      vsize: selection.estimatedVsize,
      inputCount: selection.inputs.length,
      inputsFingerprint: inputsFingerprint(selection.inputs),
    );
  }

  Future<({int confirmations, int feeSat})> confirm({
    required TransferIntentStore journal,
    required String intentId,
    required String rpcUrl,
    required String rpcUser,
    required String rpcPassword,
    required String txid,
    required String recipient,
    required String changeAddress,
    required int amountSat,
    required int feeSat,
    required int changeSat,
  }) async {
    assertIsolated(rpcUrl);
    await _requireRegtest(rpcUrl, rpcUser, rpcPassword);
    final decoded = await _rpc(rpcUrl, rpcUser, rpcPassword, 'getrawtransaction', [txid, true]);
    if (decoded is! Map) {
      throw StateError('The Bitcoin receipt was not available.');
    }
    final seen = decoded['txid']?.toString().toLowerCase();
    final confirmations = decoded['confirmations'];
    if (seen != txid.toLowerCase() || confirmations is! num || confirmations < 1) {
      throw StateError('The Bitcoin transfer is not confirmed.');
    }
    final outputs = decoded['vout'];
    if (outputs is! List) {
      throw StateError('The Bitcoin receipt was not available.');
    }
    var recipientMatched = false;
    var changeMatched = changeSat == 0;
    var paidRecipient = 0;
    var paidChange = 0;
    for (final output in outputs) {
      if (output is! Map) continue;
      final value = output['value'];
      final address = _outputAddress(output);
      if (value is! num || address == null) continue;
      final sats = btcToSats(value);
      if (address == recipient && sats == amountSat) {
        recipientMatched = true;
        paidRecipient += 1;
      }
      if (changeSat > 0 && address == changeAddress && sats == changeSat) {
        changeMatched = true;
        paidChange += 1;
      }
    }
    if (!recipientMatched || paidRecipient != 1) {
      throw StateError('The Bitcoin recipient output did not match.');
    }
    if (!changeMatched || (changeSat > 0 && paidChange != 1)) {
      throw StateError('The Bitcoin change output did not match.');
    }
    final vin = decoded['vin'];
    if (vin is! List || vin.isEmpty) {
      throw StateError('The Bitcoin receipt was not available.');
    }
    var inputSum = 0;
    for (final input in vin) {
      if (input is! Map) {
        throw StateError('The Bitcoin receipt was not available.');
      }
      final prev = input['txid'];
      final n = input['vout'];
      if (prev is! String || n is! num) {
        throw StateError('The Bitcoin receipt was not available.');
      }
      final previous = await _rpc(rpcUrl, rpcUser, rpcPassword, 'getrawtransaction', [prev, true]);
      if (previous is! Map) {
        throw StateError('The Bitcoin receipt was not available.');
      }
      final previousOutputs = previous['vout'];
      if (previousOutputs is! List || n.toInt() >= previousOutputs.length) {
        throw StateError('The Bitcoin receipt was not available.');
      }
      final spent = previousOutputs[n.toInt()];
      if (spent is! Map || spent['value'] is! num) {
        throw StateError('The Bitcoin receipt was not available.');
      }
      inputSum += btcToSats(spent['value'] as num);
    }
    final outputSum = amountSat + changeSat;
    final actualFee = inputSum - outputSum;
    if (actualFee != feeSat || actualFee <= 0) {
      throw StateError('The confirmed Bitcoin fee did not match the signed fee.');
    }
    final reportedFee = decoded['fee'];
    if (reportedFee is num && btcToSats(reportedFee) != feeSat) {
      throw StateError('The confirmed Bitcoin fee did not match the signed fee.');
    }
    final current = await journal.read(intentId);
    if (current == null || current.chainReference?.toLowerCase() != txid.toLowerCase()) {
      throw StateError('The stored transfer does not match this confirmation.');
    }
    if (current.destination != recipient || current.amountMinor != '$amountSat') {
      throw StateError('The stored transfer does not match this confirmation.');
    }
    await journal.save(
      current.copyWith(
        state: TransferIntentState.confirmed,
        feeMinor: '$feeSat',
        updatedAt: DateTime.now(),
      ),
    );
    return (confirmations: confirmations.toInt(), feeSat: feeSat);
  }
}

int btcToSats(num value) => (value * 100000000).round();

extension on LocalBitcoinTransfer {
  Future<void> _requireRegtest(String rpcUrl, String user, String password) async {
    final info = await _rpc(rpcUrl, user, password, 'getblockchaininfo', const []);
    if (info is! Map) {
      throw StateError('The Bitcoin chain identity was incomplete. Nothing was signed.');
    }
    final chain = info['chain']?.toString();
    final blockHash = await _rpc(rpcUrl, user, password, 'getblockhash', const [0]);
    if (chain != 'regtest' || blockHash is! String) {
      throw StateError('Refusing a public Bitcoin chain. Nothing was signed.');
    }
    final normalized = blockHash.toLowerCase();
    if (normalized == LocalBitcoinTransfer.mainnetGenesis ||
        normalized == LocalBitcoinTransfer.testnetGenesis ||
        normalized != LocalBitcoinTransfer.regtestGenesis) {
      throw StateError('Refusing a public Bitcoin chain. Nothing was signed.');
    }
  }

  Future<List<BitcoinUtxo>> _unspent(
    String rpcUrl,
    String user,
    String password,
    String address,
  ) async {
    final tip = await _rpc(rpcUrl, user, password, 'getblockcount', const []);
    final tipHeight = tip is num ? tip.toInt() : 0;
    final scan = await _rpc(rpcUrl, user, password, 'scantxoutset', [
      'start',
      ['addr($address)'],
    ]);
    if (scan is! Map || scan['success'] != true) {
      throw StateError('Bitcoin inputs are unavailable. Nothing was signed.');
    }
    final rows = scan['unspents'];
    if (rows is! List) return const [];
    final utxos = <BitcoinUtxo>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final txid = row['txid'];
      final vout = row['vout'];
      final amount = row['amount'];
      final height = row['height'];
      if (txid is! String || vout is! num || amount is! num || height is! num) {
        throw StateError('Bitcoin input information was incomplete. Nothing was signed.');
      }
      final coinbase = await _isCoinbase(rpcUrl, user, password, txid);
      final confirmations = tipHeight - height.toInt() + 1;
      final utxo = BitcoinUtxo(
        txid: txid,
        vout: vout.toInt(),
        valueSatoshis: btcToSats(amount),
        height: height.toInt(),
        coinbase: coinbase,
        confirmations: confirmations,
      );
      if (!utxo.isMature) continue;
      utxos.add(utxo);
    }
    return utxos;
  }

  Future<bool> _isCoinbase(String rpcUrl, String user, String password, String txid) async {
    final decoded = await _rpc(rpcUrl, user, password, 'getrawtransaction', [txid, true]);
    if (decoded is! Map) {
      throw StateError('Bitcoin input information was incomplete. Nothing was signed.');
    }
    final vin = decoded['vin'];
    if (vin is! List || vin.isEmpty) {
      throw StateError('Bitcoin input information was incomplete. Nothing was signed.');
    }
    final first = vin.first;
    return first is Map && first.containsKey('coinbase');
  }

  String? _outputAddress(Map output) {
    final script = output['scriptPubKey'];
    if (script is! Map) return null;
    final address = script['address'];
    if (address is String && address.isNotEmpty) return address;
    final addresses = script['addresses'];
    if (addresses is List && addresses.isNotEmpty && addresses.first is String) {
      return addresses.first as String;
    }
    return null;
  }

  Future<Object?> _rpc(
    String rpcUrl,
    String user,
    String password,
    String method,
    List<Object?> params,
  ) async {
    final response = await _http
        .post(
          Uri.parse(rpcUrl),
          headers: {
            'content-type': 'application/json',
            'authorization': 'Basic ${base64Encode(utf8.encode('$user:$password'))}',
          },
          body: jsonEncode({
            'jsonrpc': '1.0',
            'id': 'auvora',
            'method': method,
            'params': params,
          }),
        )
        .timeout(const Duration(seconds: 30));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['error'] != null) {
      final error = decoded is Map ? decoded['error'] : null;
      final message = error is Map ? error['message']?.toString() ?? '' : '';
      final safe = message.replaceAll(RegExp(r'[0-9a-fA-F]{16,}'), '[hex]');
      throw StateError('The local Bitcoin node rejected the request. $safe');
    }
    return decoded['result'];
  }
}
