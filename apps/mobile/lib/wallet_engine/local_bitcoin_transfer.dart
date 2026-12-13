import 'dart:convert';

import 'package:http/http.dart' as http;

import '../connections/bitcoin_local_signer.dart';
import 'transfer_intent_store.dart';

/// A native Bitcoin transfer on a loopback regtest node.
///
/// Public chains are refused. The fee recorded after confirmation is the
/// difference between the selected inputs and the outputs, not a fee cap.
class LocalBitcoinTransfer {
  LocalBitcoinTransfer({http.Client? httpClient, BitcoinLocalSigner? signer})
      : _http = httpClient ?? http.Client(),
        _signer = signer ?? const BitcoinLocalSigner();

  final http.Client _http;
  final BitcoinLocalSigner _signer;

  static const String mainnetGenesis =
      '000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f';
  static const String testnetGenesis =
      '000000000933ea01ad0ee984209779baaec3ced90fa3f408719526f8d77f4943';
  static const String regtestGenesis =
      '0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206';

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
    int accountIndex = 0,
  }) async {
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
      satPerVb: 2,
    );
    final inputSum = selection.inputs.fold<int>(0, (sum, input) => sum + input.valueSatoshis);
    final outputSum = selection.amountSatoshis + selection.changeSatoshis;
    if (inputSum - outputSum != selection.feeSatoshis || selection.feeSatoshis <= 0) {
      throw StateError('The Bitcoin fee did not match the selected coins. Nothing was signed.');
    }

    late String txid;
    late TransferIntent intent;
    await journal.exclusive(() async {
      final existing = await journal.read(intentId);
      if (existing != null && existing.blocksAnotherBroadcast) {
        throw StateError('This transfer is already recorded. It was not submitted again.');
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
          feeLive: true,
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
        throw StateError('The Bitcoin network identifier did not match this transfer. It was not submitted again.');
      }
      intent = await journal.save(
        intent.copyWith(state: TransferIntentState.submitted, updatedAt: DateTime.now()),
      );
    });
    return (
      txid: txid,
      amountSat: selection.amountSatoshis,
      feeSat: selection.feeSatoshis,
      changeSat: selection.changeSatoshis,
      intent: intent,
    );
  }

  Future<({int confirmations, int feeSat})> confirm({
    required TransferIntentStore journal,
    required String intentId,
    required String rpcUrl,
    required String rpcUser,
    required String rpcPassword,
    required String txid,
    required int amountSat,
    required int feeSat,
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
    var paid = 0;
    for (final output in outputs) {
      if (output is! Map) continue;
      final value = output['value'];
      if (value is num && btcToSats(value) == amountSat) paid += 1;
    }
    if (paid != 1) {
      throw StateError('The Bitcoin amount in the receipt did not match.');
    }
    final reportedFee = decoded['fee'];
    if (reportedFee is num && btcToSats(reportedFee) != feeSat) {
      throw StateError('The confirmed Bitcoin fee did not match the signed fee.');
    }
    final current = await journal.read(intentId);
    if (current == null || current.chainReference?.toLowerCase() != txid.toLowerCase()) {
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
      if (txid is! String || vout is! num || amount is! num) continue;
      if (height is num && tipHeight - height.toInt() < 100) continue;
      utxos.add(BitcoinUtxo(txid: txid, vout: vout.toInt(), valueSatoshis: btcToSats(amount)));
    }
    return utxos;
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
