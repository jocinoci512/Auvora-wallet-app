@Tags(['isolated-tron-engine'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:convert/convert.dart';

import 'package:auvora_wallet/connections/tron_local_signer.dart';
import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/key_store.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/wallet_engine/transaction_engine.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:auvora_wallet/wallet_engine/tron_receipt_confirmer.dart';
import 'package:auvora_wallet/wallet_engine/tron_rpc_adapter.dart';
import 'package:auvora_wallet/wallet_engine/tron_testnet_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/wallet_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Confirms one native TRX transfer on a loopback private chain.
///
/// The public BIP-39 vector signs the transfer. A node-provided funding
/// account pays the disposable balance and is never printed or stored.
void main() {
  const rpc = 'http://127.0.0.1:9090';
  const phrase =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  test(
    'a local private-chain TRX transfer is confirmed once',
    () async {
      final require = Platform.environment['AUVORA_REQUIRE_TRON'] == 'true';
      if (!TronTestnetBroadcast.enabledNow) {
        if (require) fail('Local TRX broadcast was required and the lane was not enabled.');
        markTestSkipped('Local TRX broadcast lane is not enabled.');
        return;
      }
      if (!await _nodeReady(rpc)) {
        if (require) fail('The local Tron node on port 9090 was required and was not available.');
        markTestSkipped('Local Tron node on port 9090 is not available.');
        return;
      }

      final from = HdDerivation.deriveAddress(mnemonic: phrase, network: AssetNetwork.tron);
      final to = HdDerivation.deriveAddress(
        mnemonic: phrase,
        network: AssetNetwork.tron,
        accountIndex: 1,
      );
      await _fund(rpc, from);
      final funded = await _waitForSun(rpc, from, minimum: 5000000);
      if (funded < 5000000) {
        fail('The local Tron node did not fund the disposable account.');
      }
      final recipientBefore = await _sun(rpc, to);

      final directory = Directory.systemTemp.createTempSync('auvora-local-trx');
      addTearDown(() => directory.deleteSync(recursive: true));
      final adapter = TronRpcBlockchainAdapter(
        providerCode: 'tron-rpc',
        explorerBaseUrl: 'auvora-local-tron://tx/',
        baseUrl: rpc,
      );
      final engine = TransactionEngine(
        walletEngine: _PhraseWallet(phrase, from),
        blockchainLayer: BlockchainLayer(adapters: [adapter]),
        openIntents: () async => TransferIntentStore(FileIntentKeyValue(directory)),
      );
      const amountSun = 1000000;
      final approved = AuthorizedTransferPlan(
        walletId: 'acceptance-wallet',
        accountId: 'acceptance-account',
        accountAddress: from,
        chainIdentity: 'tron',
        recipient: to,
        amountMinor: '1',
        asset: 'TRX',
        contract: '',
        feeKey: '0',
        inputsFingerprint: '',
        expiresAt: DateTime.now().add(const Duration(minutes: 2)),
      );
      final result = await engine.submitSend(
        asset: _trx(funded / 1000000),
        to: to,
        amount: 1,
        amountText: '1',
        intentId: 'local-trx-1',
        authorization: approved,
      );

      expect(result.submission.preview, isFalse);
      expect(result.submission.status, TxStatus.pending);
      expect(result.submission.hash, matches(RegExp(r'^[a-fA-F0-9]{64}$')));
      expect(result.tx.from, from);
      expect(result.tx.to, to);
      expect(result.tx.amount, 1);

      final receipt = await TronReceiptConfirmer(baseUrl: rpc).pollUntilFinal(
        txid: result.submission.hash,
      );
      expect(receipt, isNotNull);
      expect(receipt!.success, isTrue);
      expect(receipt.blockNumber, greaterThan(0));

      final senderAfter = await _sun(rpc, from);
      final recipientAfter = await _sun(rpc, to);
      expect(recipientAfter - recipientBefore, amountSun);
      expect(funded - senderAfter, amountSun + receipt.feeSun);

      final chainTx = await _transaction(rpc, result.submission.hash);
      final contract = (((chainTx['raw_data'] as Map)['contract'] as List).first as Map);
      expect(contract['type'], 'TransferContract');
      final value = ((contract['parameter'] as Map)['value'] as Map);
      expect(value['amount'], amountSun);

      final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('local-trx-1');
      expect(stored?.chainReference, result.submission.hash);
      expect(stored?.blocksAnotherBroadcast, isTrue);
      expect(
        () => engine.submitSend(
          asset: _trx(senderAfter / 1000000),
          to: to,
          amount: 1,
          amountText: '1',
          intentId: 'local-trx-1',
          authorization: approved,
        ),
        throwsA(isA<QuoteException>()),
      );

      // ignore: avoid_print
      print(
        'LOCAL_TRX hash=${result.submission.hash} amountSun=$amountSun '
        'feeSun=${receipt.feeSun} block=${receipt.blockNumber} '
        'senderSun=$funded->$senderAfter recipientSun=$recipientBefore->$recipientAfter',
      );
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

AssetHolding _trx(double balance) {
  return AssetHolding(
    id: 'trx',
    name: 'Tron',
    ticker: 'TRX',
    network: AssetNetwork.tron,
    balance: balance,
    priceUsd: 0,
    change24hPct: 0,
    color: 0xFFFF060A,
    marketValueExcluded: true,
  );
}

Future<bool> _nodeReady(String rpc) async {
  try {
    final response = await http
        .post(Uri.parse('$rpc/wallet/getnowblock'), headers: const {'content-type': 'application/json'}, body: '{}')
        .timeout(const Duration(seconds: 5));
    final decoded = jsonDecode(response.body);
    return response.statusCode == 200 && decoded is Map && decoded['blockID'] is String;
  } on Object {
    return false;
  }
}

Future<void> _fund(String rpc, String address) async {
  String? key;
  final deadline = DateTime.now().add(const Duration(seconds: 90));
  while (DateTime.now().isBefore(deadline)) {
    final response = await http
        .get(Uri.parse('$rpc/admin/accounts-json'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
      try {
        key = _firstPrivateKey(jsonDecode(response.body));
      } on FormatException {
        key = null;
      }
    }
    if (key != null) break;
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  if (key == null) {
    throw StateError('The local Tron node did not provide a funding account.');
  }
  final funded = await http
      .post(
        Uri.parse('$rpc/wallet/easytransferbyprivate'),
        headers: const {'content-type': 'application/json'},
        body: jsonEncode({
          'privateKey': key,
          'toAddress': TronLocalSigner.addressToHex(address),
          'amount': 50000000,
        }),
      )
      .timeout(const Duration(seconds: 20));
  final decoded = jsonDecode(funded.body);
  if (!_transferAccepted(decoded)) {
    throw StateError('The local Tron node did not fund the disposable account (${_safeResult(decoded)}).');
  }
}

String _readable(String value) {
  var text = value.trim();
  if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(text) && text.length.isEven && text.length >= 8) {
    try {
      text = utf8.decode(hex.decode(text));
    } on Object {
      return '[hex]';
    }
  }
  text = text.replaceAll(RegExp(r'[0-9a-fA-F]{64}'), '[key]');
  return text.length > 180 ? text.substring(0, 180) : text;
}

String _safeResult(Object? decoded) {
  if (decoded is! Map) return decoded.runtimeType.toString();
  final result = decoded['result'];
  if (result is bool || result is num) return 'result=$result';
  if (result is Map) {
    final code = result['code'];
    final message = result['message'];
    final safeCode = code is String ? code.replaceAll(RegExp(r'[0-9a-fA-F]{16,}'), '[hex]') : '';
    final safeMessage = message is String ? _readable(message) : '';
    final text = '$safeCode $safeMessage'.trim();
    return text.isEmpty ? 'result-map:${result.keys.join(',')}' : text.substring(0, text.length.clamp(0, 180));
  }
  return result.runtimeType.toString();
}

bool _transferAccepted(Object? decoded) {
  if (decoded is! Map) return false;
  if (decoded['result'] == true || decoded['transaction'] is Map || decoded['txID'] is String) {
    return true;
  }
  final result = decoded['result'];
  return result is Map && (result['result'] == true || result['txid'] is String);
}

String? _firstPrivateKey(Object? node) {
  if (node is Map) {
    for (final entry in node.entries) {
      final name = entry.key.toString().toLowerCase();
      if (name.contains('private')) {
        final found = _hexKey(entry.value);
        if (found != null) return found;
      }
      final nested = _firstPrivateKey(entry.value);
      if (nested != null) return nested;
    }
  } else if (node is List) {
    for (final item in node) {
      final nested = _firstPrivateKey(item);
      if (nested != null) return nested;
    }
  }
  return null;
}

String? _hexKey(Object? value) {
  if (value is String && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value)) return value;
  if (value is List) {
    for (final item in value) {
      final found = _hexKey(item);
      if (found != null) return found;
    }
  }
  return null;
}

Future<int> _waitForSun(String rpc, String address, {required int minimum}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 40));
  var latest = 0;
  while (DateTime.now().isBefore(deadline)) {
    latest = await _sun(rpc, address);
    if (latest >= minimum) return latest;
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  return latest;
}

Future<int> _sun(String rpc, String address) async {
  try {
    final response = await http
        .post(
          Uri.parse('$rpc/wallet/getaccount'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({'address': address, 'visible': true}),
        )
        .timeout(const Duration(seconds: 8));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return 0;
    final balance = decoded['balance'];
    return balance is num ? balance.toInt() : 0;
  } on Object {
    return 0;
  }
}

Future<Map<String, dynamic>> _transaction(String rpc, String hash) async {
  final response = await http
      .post(
        Uri.parse('$rpc/wallet/gettransactionbyid'),
        headers: const {'content-type': 'application/json'},
        body: jsonEncode({'value': hash}),
      )
      .timeout(const Duration(seconds: 8));
  final decoded = jsonDecode(response.body);
  if (decoded is! Map) {
    throw StateError('The local Tron transaction was not available.');
  }
  return Map<String, dynamic>.from(decoded);
}

class _PhraseWallet extends WalletEngine {
  _PhraseWallet(this.phrase, this.from)
      : super(
          keyStore: SecureKeyStore(),
          blockchainLayer: BlockchainLayer(adapters: const []),
        );

  final String phrase;
  final String from;

  @override
  Future<String?> mnemonic() async => phrase;

  @override
  String? addressForNetwork(AssetNetwork network) => from;
}
