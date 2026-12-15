@Tags(['isolated-tron-engine'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:auvora_wallet/connections/tron_local_signer.dart';
import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/auvora_qa_tron_local.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/key_store.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/wallet_engine/local_trc20_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/transaction_engine.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:auvora_wallet/wallet_engine/tron_testnet_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/wallet_engine.dart';
import 'package:convert/convert.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Disposable TRC20 on the loopback private chain. It is not official USDT.
void main() {
  const rpc = 'http://127.0.0.1:9090';
  const phrase =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  test(
    'a disposable TRC20 transfer is confirmed once',
    () async {
      final require = Platform.environment['AUVORA_REQUIRE_TRON'] == 'true';
      if (!TronTestnetBroadcast.enabledNow) {
        if (require) fail('Local TRC20 broadcast was required and the lane was not enabled.');
        markTestSkipped('Local TRC20 broadcast lane is not enabled.');
        return;
      }
      if (!await _ready(rpc)) {
        if (require) fail('The local Tron node on port 9090 was required and was not available.');
        markTestSkipped('Local Tron node on port 9090 is not available.');
        return;
      }
      AuvoraQaTronLocal.clearTrustedGenesisForTests();
      addTearDown(AuvoraQaTronLocal.clearTrustedGenesisForTests);
      // Establish trust outside the transfer signer (independent of broadcast).
      final trusted = await _genesis(rpc);
      AuvoraQaTronLocal.establishTrustedGenesis(trusted);

      final from = HdDerivation.deriveAddress(mnemonic: phrase, network: AssetNetwork.tron);
      final to = HdDerivation.deriveAddress(
        mnemonic: phrase,
        network: AssetNetwork.tron,
        accountIndex: 1,
      );
      final key = await _fundingKey(rpc);
      await _fund(rpc, key, from);
      final funded = await _waitSun(rpc, from, minimum: 20000000);
      if (funded < 20000000) fail('The local Tron node did not fund the disposable account.');
      final contract = await _deploy(rpc, key, from);
      expect(contract, isNot('TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t'));
      final beforeFrom = await _tokenBalance(rpc, from, contract, from);
      final beforeTo = await _tokenBalance(rpc, from, contract, to);
      final owner = HdDerivation.tronAddressForPrivateKey(Uint8List.fromList(hex.decode(key)));
      final ownerTokens = await _tokenBalance(rpc, owner, contract, owner);
      expect(
        beforeFrom,
        greaterThan(1250000),
        reason: 'holder=$beforeFrom deployer=$ownerTokens contract=$contract',
      );

      final directory = Directory.systemTemp.createTempSync('auvora-local-trc20');
      addTearDown(() => directory.deleteSync(recursive: true));
      TransactionEngine engine() {
        return TransactionEngine(
          walletEngine: _PhraseWallet(phrase, from),
          blockchainLayer: BlockchainLayer(adapters: const []),
          openIntents: () async => TransferIntentStore(FileIntentKeyValue(directory)),
          localTronRpcUrl: rpc,
          localTronToken: (asset) => asset.network == AssetNetwork.tron && asset.ticker == 'tUSDT'
              ? (contract: contract, decimals: 6)
              : null,
        );
      }

      final maximumFee = await LocalTrc20Broadcast().quoteFeeSun(
        rpcUrl: rpc,
        contract: contract,
        fromAddress: from,
        to: to,
        amountMinor: BigInt.from(1250000),
      );
      final approved = AuthorizedTransferPlan(
        walletId: 'acceptance-wallet',
        accountId: 'acceptance-account',
        accountAddress: from,
        chainIdentity: trusted,
        recipient: to,
        amountMinor: '1.25',
        asset: 'tUSDT',
        contract: contract,
        feeKey: '$maximumFee',
        inputsFingerprint: '',
        expiresAt: DateTime.now().add(const Duration(minutes: 2)),
      );
      final result = await engine().submitSend(
        asset: _token(beforeFrom / 1000000),
        to: to,
        amount: 1.25,
        amountText: '1.25',
        intentId: 'local-trc20-1',
        authorization: approved,
      );
      expect(result.submission.preview, isFalse);
      expect(result.submission.status, TxStatus.completed);
      expect(result.submission.hash, matches(RegExp(r'^[a-fA-F0-9]{64}$')));
      expect(result.tx.feeAsset, 'TRX');
      expect(result.tx.note, contains('Not official USDT'));
      expect(result.tx.amount, 1.25);

      final afterFrom = await _tokenBalance(rpc, from, contract, from);
      final afterTo = await _tokenBalance(rpc, from, contract, to);
      expect(beforeFrom - afterFrom, 1250000);
      expect(afterTo - beforeTo, 1250000);
      final info = await _post(rpc, '/wallet/gettransactioninfobyid', {'value': result.submission.hash});
      final receipt = info['receipt'];
      final energy = receipt is Map ? receipt['energy_usage_total'] : null;
      final bandwidth = receipt is Map ? receipt['net_usage'] : null;
      expect(info['blockNumber'], greaterThan(0));
      expect(info['log'], isA<List>());
      expect((info['log'] as List), isNotEmpty);
      expect(energy, isA<num>());

      final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('local-trc20-1');
      expect(stored?.state, TransferIntentState.confirmed);
      expect(stored?.networkIdentity, contract);
      expect(stored?.blocksAnotherBroadcast, isTrue);
      expect(
        () => engine().submitSend(
          asset: _token(afterFrom / 1000000),
          to: to,
          amount: 1.25,
          amountText: '1.25',
          intentId: 'local-trc20-1',
          authorization: approved,
        ),
        throwsA(isA<QuoteException>()),
      );

      // ignore: avoid_print
      print(
        'LOCAL_TRC20 hash=${result.submission.hash} contract=$contract amountRaw=1250000 '
        'feeTrx=${result.tx.fee} energy=$energy bandwidth=$bandwidth block=${info['blockNumber']} '
        'senderTokens=$beforeFrom->$afterFrom recipientTokens=$beforeTo->$afterTo',
      );
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

AssetHolding _token(double balance) {
  return AssetHolding(
    id: 'local-trc20',
    name: 'Auvora Local Test Token',
    ticker: 'tUSDT',
    network: AssetNetwork.tron,
    balance: balance,
    priceUsd: 0,
    change24hPct: 0,
    color: 0xFF26A17B,
    marketValueExcluded: true,
  );
}

Future<bool> _ready(String rpc) async {
  try {
    final decoded = await _post(rpc, '/wallet/getnowblock', {});
    return decoded['blockID'] is String;
  } on Object {
    return false;
  }
}

Future<String> _genesis(String rpc) async {
  final block = await _post(rpc, '/wallet/getblockbynum', {'num': 0});
  final id = block['blockID'];
  if (id is! String || id.length != 64) {
    throw StateError('The local Tron genesis was incomplete.');
  }
  return id.toLowerCase();
}

Future<String> _fundingKey(String rpc) async {
  final deadline = DateTime.now().add(const Duration(seconds: 90));
  while (DateTime.now().isBefore(deadline)) {
    final response = await http.get(Uri.parse('$rpc/admin/accounts-json')).timeout(const Duration(seconds: 10));
    if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
      try {
        final key = _firstKey(jsonDecode(response.body));
        if (key != null) return key;
      } on FormatException {
        // Quickstart sometimes returns an empty 200 before accounts exist.
      }
    }
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  throw StateError('The local Tron node did not provide a funding account.');
}

Future<void> _fund(String rpc, String key, String address) async {
  final decoded = await _post(rpc, '/wallet/easytransferbyprivate', {
    'privateKey': key,
    'toAddress': TronLocalSigner.addressToHex(address),
    'amount': 50000000,
  });
  final result = decoded['result'];
  final accepted = result == true || (result is Map && result['result'] == true);
  if (!accepted) throw StateError('The local Tron node did not fund the disposable account.');
}

Future<String> _deploy(String rpc, String key, String mintTo) async {
  final owner = HdDerivation.tronAddressForPrivateKey(Uint8List.fromList(hex.decode(key)));
  final creation = await File('test/fixtures/local_test_token/tron-creation-bytecode.txt').readAsString();
  final argument = TronLocalSigner.addressToHex(mintTo).substring(2).padLeft(64, '0');
  final built = await _post(rpc, '/wallet/deploycontract', {
    'owner_address': TronLocalSigner.addressToHex(owner),
    'bytecode': '${creation.trim().replaceFirst(RegExp(r'^0x'), '')}$argument',
    'parameter': argument,
    'fee_limit': 1000000000,
    'name': 'Auvora Local Test Token',
    'call_value': 0,
    'consume_user_resource_percent': 100,
    'origin_energy_limit': 10000000,
    'abi': jsonEncode(const [
      {
        'inputs': [
          {'name': 'initialHolder', 'type': 'address'},
        ],
        'stateMutability': 'nonpayable',
        'type': 'constructor',
      },
    ]),
  });
  final nested = built['transaction'];
  final unsigned = Map<String, dynamic>.from(nested is Map ? nested : built);
  if (unsigned['raw_data_hex'] is! String || unsigned['txID'] is! String) {
    throw StateError('The local chain did not build the disposable token (${built.keys.join(',')}).');
  }
  final signed = {
    'txID': unsigned['txID'],
    'raw_data': unsigned['raw_data'],
    'raw_data_hex': unsigned['raw_data_hex'],
    'signature': [
      const TronLocalSigner().signatureForPrivateKeyHex(
        privateKeyHex: key,
        rawDataHex: unsigned['raw_data_hex'] as String,
      ),
    ],
  };
  final broadcast = await _post(rpc, '/wallet/broadcasttransaction', signed);
  if (broadcast['result'] != true) {
    throw StateError('The disposable token was not accepted by the local chain.');
  }
  final hash = signed['txID'] as String;
  final deadline = DateTime.now().add(const Duration(seconds: 40));
  while (DateTime.now().isBefore(deadline)) {
    final info = await _post(rpc, '/wallet/gettransactioninfobyid', {'value': hash});
    final address = info['contract_address'];
    final receipt = info['receipt'];
    final outcome = receipt is Map ? receipt['result']?.toString() : null;
    if (outcome != null && outcome != 'SUCCESS') {
      final rawMessage = info['resMessage'];
      final safe = rawMessage is String ? _readable(rawMessage) : outcome;
      throw StateError('The disposable token deployment did not succeed ($safe).');
    }
    if (address is String && address.isNotEmpty && info['blockNumber'] is num && outcome == 'SUCCESS') {
      final body = address.toLowerCase().replaceFirst(RegExp(r'^0x'), '');
      final hex21 = body.length == 40 ? '41$body' : body;
      return TronLocalSigner.hexToAddress(hex21);
    }
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  throw StateError('The disposable token receipt was not available.');
}

Future<int> _tokenBalance(String rpc, String owner, String contract, String holder) async {
  final response = await _post(rpc, '/wallet/triggerconstantcontract', {
    'owner_address': owner,
    'contract_address': contract,
    'function_selector': 'balanceOf(address)',
    'parameter': TronLocalSigner.addressToHex(holder).substring(2).padLeft(64, '0'),
    'visible': true,
  });
  final constant = response['constant_result'];
  if (constant is! List || constant.isEmpty || constant.first is! String) {
    final result = response['result'];
    final code = result is Map ? '${result['code']}' : response.keys.join(',');
    throw StateError('The token call did not return a balance ($code).');
  }
  return int.parse(constant.first as String, radix: 16);
}

Future<int> _waitSun(String rpc, String address, {required int minimum}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 30));
  var latest = 0;
  while (DateTime.now().isBefore(deadline)) {
    final account = await _post(rpc, '/wallet/getaccount', {'address': address, 'visible': true});
    final balance = account['balance'];
    latest = balance is num ? balance.toInt() : 0;
    if (latest >= minimum) return latest;
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  return latest;
}

String _readable(String value) {
  var text = value.trim();
  if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(text) && text.length.isEven && text.length >= 8) {
    try {
      text = utf8.decode(hex.decode(text));
    } on Object {
      return outcomeSafe(value);
    }
  }
  return outcomeSafe(text);
}

String outcomeSafe(String value) {
  final text = value.replaceAll(RegExp(r'[0-9a-fA-F]{32,}'), '[hex]');
  return text.length > 180 ? text.substring(0, 180) : text;
}

String? _firstKey(Object? node) {
  if (node is Map) {
    for (final entry in node.entries) {
      if (entry.key.toString().toLowerCase().contains('private')) {
        final found = _hexKey(entry.value);
        if (found != null) return found;
      }
      final nested = _firstKey(entry.value);
      if (nested != null) return nested;
    }
  } else if (node is List) {
    for (final item in node) {
      final nested = _firstKey(item);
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

Future<Map<String, dynamic>> _post(String rpc, String path, Object body) async {
  final response = await http
      .post(
        Uri.parse('$rpc$path'),
        headers: const {'content-type': 'application/json'},
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 30));
  final decoded = jsonDecode(response.body);
  if (response.statusCode != 200 || decoded is! Map) {
    throw StateError('The local Tron node rejected a test request.');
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
