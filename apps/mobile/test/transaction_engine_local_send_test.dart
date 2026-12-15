import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/key_store.dart';
import 'package:auvora_wallet/wallet_engine/local_native_transfer.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/wallet_engine/evm_live_fee_quote.dart';
import 'package:auvora_wallet/wallet_engine/transaction_engine.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:auvora_wallet/wallet_engine/wallet_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const rpcUrl = 'http://127.0.0.1:8545';
  const recipient = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';

  Future<bool> anvilReady() async {
    var ready = false;
    try {
      ready = await _rpc('eth_chainId', const []) == '0x7a69';
    } on Object {
      ready = false;
    }
    if (!ready && Platform.environment['AUVORA_REQUIRE_ANVIL'] == 'true') {
      fail('Isolated Anvil chain 31337 was required and was not available.');
    }
    return ready;
  }

  TransactionEngine engine({
    required String from,
    required int accountIndex,
    required Directory directory,
    LocalNativeTransfer? native,
    ({String contract, int decimals})? Function(AssetHolding asset)? localToken,
  }) {
    return TransactionEngine(
      walletEngine: _IndexedWallet(from),
      blockchainLayer: BlockchainLayer(adapters: const []),
      openIntents: () async => TransferIntentStore(FileIntentKeyValue(directory)),
      localEvmActive: () => true,
      localNative: native,
      localToken: localToken,
      localEvmRpcUrl: rpcUrl,
      localEvmChainId: 31337,
      localAccountIndex: accountIndex,
    );
  }

  test('an official token contract is refused by the mobile send path', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-engine-official');
    addTearDown(() => directory.deleteSync(recursive: true));
    final send = engine(
      from: '0x9858effd232b4033e47d90003d41ec34ecaeda94',
      accountIndex: 0,
      directory: directory,
      localToken: (_) => (
        contract: '0xdAC17F958D2ee523a2206206994597C13D831ec7',
        decimals: 6,
      ),
    );
    expect(
      send.submitSend(
        asset: _holding(ticker: 'USDT', balance: 10),
        to: recipient,
        amount: 1,
        amountText: '1',
      ),
      throwsA(
        isA<QuoteException>().having(
          (error) => error.message,
          'message',
          contains('official token contract'),
        ),
      ),
    );
  });

  test('the mobile send path confirms a local native transfer', () async {
    if (!await anvilReady()) {
      markTestSkipped('Local Anvil chain 31337 is not available.');
      return;
    }
    const accountIndex = 2;
    final from = HdDerivation.deriveAddress(
      mnemonic: mnemonic,
      network: AssetNetwork.ethereum,
      accountIndex: accountIndex,
    );
    await _rpc('anvil_setBalance', [from, '0xde0b6b3a7640000']);
    final rpc = EvmJsonRpcClient();
    final before = await rpc.ethGetBalance(rpcUrl, from);
    final directory = Directory.systemTemp.createTempSync('auvora-engine-native');
    addTearDown(() => directory.deleteSync(recursive: true));
    final send = engine(from: from, accountIndex: accountIndex, directory: directory);
    const value = 1000000000000000;
    final approved = await _approved(from: from, to: recipient, amount: '0.001', asset: 'ETH');
    final result = await send.submitSend(
      asset: _holding(ticker: 'ETH', balance: 1),
      to: recipient,
      amount: 0.001,
      amountText: '0.001',
      intentId: 'engine-native-1',
      authorization: approved,
    );
    expect(result.submission.preview, isFalse);
    expect(result.submission.status, TxStatus.completed);
    expect(result.submission.hash, matches(RegExp(r'^0x[0-9a-fA-F]{64}$')));
    expect(result.tx.hash, result.submission.hash);
    final after = await rpc.ethGetBalance(rpcUrl, from);
    final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('engine-native-1');
    expect(stored?.state, TransferIntentState.confirmed);
    expect(stored?.chainReference, result.submission.hash);
    expect(stored?.blockchainIdentity, 'chain:31337');
    expect(before - after, BigInt.from(value) + BigInt.parse(stored!.feeMinor!));
    expect(
      send.submitSend(
        asset: _holding(ticker: 'ETH', balance: 1),
        to: recipient,
        amount: 0.001,
        amountText: '0.001',
        intentId: 'engine-native-1',
        authorization: approved,
      ),
      throwsA(isA<QuoteException>()),
    );
    expect(
      (await TransferIntentStore(FileIntentKeyValue(directory)).read('engine-native-1'))?.chainReference,
      result.submission.hash,
    );
  });

  test('a dropped broadcast keeps the local hash and an uncertain outcome', () async {
    if (!await anvilReady()) {
      markTestSkipped('Local Anvil chain 31337 is not available.');
      return;
    }
    const accountIndex = 3;
    final from = HdDerivation.deriveAddress(
      mnemonic: mnemonic,
      network: AssetNetwork.ethereum,
      accountIndex: accountIndex,
    );
    await _rpc('anvil_setBalance', [from, '0xde0b6b3a7640000']);
    final directory = Directory.systemTemp.createTempSync('auvora-engine-drop');
    addTearDown(() => directory.deleteSync(recursive: true));
    final send = engine(
      from: from,
      accountIndex: accountIndex,
      directory: directory,
      native: LocalNativeTransfer(rpc: _DropBroadcast()),
    );
    final approved = await _approved(from: from, to: recipient, amount: '0.001', asset: 'ETH');
    await expectLater(
      send.submitSend(
        asset: _holding(ticker: 'ETH', balance: 1),
        to: recipient,
        amount: 0.001,
        amountText: '0.001',
        intentId: 'engine-drop-1',
        authorization: approved,
      ),
      throwsA(
        isA<QuoteException>().having(
          (error) => error.message,
          'message',
          contains('uncertain'),
        ),
      ),
    );
    final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('engine-drop-1');
    expect(stored?.state, TransferIntentState.unknown);
    expect(stored?.chainReference, matches(RegExp(r'^0x[0-9a-fA-F]{64}$')));
    expect(stored?.blocksAnotherBroadcast, isTrue);
    final hash = stored!.chainReference;
    expect(
      send.submitSend(
        asset: _holding(ticker: 'ETH', balance: 1),
        to: recipient,
        amount: 0.001,
        amountText: '0.001',
        intentId: 'engine-drop-1',
        authorization: approved,
      ),
      throwsA(isA<QuoteException>()),
    );
    expect(
      (await TransferIntentStore(FileIntentKeyValue(directory)).read('engine-drop-1'))?.chainReference,
      hash,
    );
  });

  test('the mobile send path confirms a local test token', () async {
    if (!await anvilReady()) {
      markTestSkipped('Local Anvil chain 31337 is not available.');
      return;
    }
    const accountIndex = 4;
    final from = HdDerivation.deriveAddress(
      mnemonic: mnemonic,
      network: AssetNetwork.ethereum,
      accountIndex: accountIndex,
    );
    final creation = await File('test/fixtures/local_test_token/creation-bytecode.txt').readAsString();
    final arg = from.toLowerCase().replaceFirst('0x', '').padLeft(64, '0');
    final deployHash = await _rpc('eth_sendTransaction', [
      {
        'from': '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266',
        'data': '${creation.trim()}$arg',
        'gas': '0x300000',
      },
    ]);
    final deployReceipt = await _receipt(deployHash as String);
    final contract = deployReceipt['contractAddress'] as String;
    await _rpc('anvil_setBalance', [from, '0xde0b6b3a7640000']);
    final directory = Directory.systemTemp.createTempSync('auvora-engine-token');
    addTearDown(() => directory.deleteSync(recursive: true));
    final send = engine(
      from: from,
      accountIndex: accountIndex,
      directory: directory,
      localToken: (_) => (contract: contract, decimals: 6),
    );
    final approved = await _approved(
      from: from,
      to: recipient,
      amount: '1.25',
      asset: 'LQA',
      contract: contract,
      gasLimit: EvmLiveFeeQuote.tokenTransferGasLimit,
    );
    final result = await send.submitSend(
      asset: _holding(ticker: 'LQA', balance: 10),
      to: recipient,
      amount: 1.25,
      amountText: '1.25',
      intentId: 'engine-token-1',
      authorization: approved,
    );
    expect(result.submission.preview, isFalse);
    expect(result.submission.hash, matches(RegExp(r'^0x[0-9a-fA-F]{64}$')));
    final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('engine-token-1');
    expect(stored?.state, TransferIntentState.confirmed);
    expect(stored?.chainReference, result.submission.hash);
    expect(stored?.blockchainIdentity, 'chain:31337');
    final receipt = await _receipt(result.submission.hash);
    expect(receipt['status'], '0x1');
    final balance = await _rpc('eth_call', [
      {
        'to': contract,
        'data': '0x70a08231${recipient.toLowerCase().replaceFirst('0x', '').padLeft(64, '0')}',
      },
      'latest',
    ]);
    expect(BigInt.parse((balance as String).replaceFirst('0x', ''), radix: 16), BigInt.from(1250000));
  });
}

class _IndexedWallet extends WalletEngine {
  _IndexedWallet(this.from)
      : super(
          keyStore: SecureKeyStore(),
          blockchainLayer: BlockchainLayer(adapters: const []),
        );

  final String from;

  @override
  Future<String?> mnemonic() async =>
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  @override
  String? addressForNetwork(AssetNetwork network) => from;
}

class _DropBroadcast extends EvmJsonRpcClient {
  @override
  Future<String> ethSendRawTransaction(String rpcUrl, String signedHex) {
    throw Exception('connection dropped');
  }
}

Future<AuthorizedTransferPlan> _approved({
  required String from,
  required String to,
  required String amount,
  required String asset,
  String contract = '',
  int? gasLimit,
}) async {
  final priceHex = await _rpc('eth_gasPrice', const []);
  final gas = BigInt.parse((priceHex as String).replaceFirst(RegExp(r'^0x'), ''), radix: 16);
  return AuthorizedTransferPlan(
    walletId: 'acceptance-wallet',
    accountId: 'acceptance-account',
    accountAddress: from,
    chainIdentity: 'chain:31337',
    recipient: to,
    amountMinor: amount,
    asset: asset,
    contract: contract,
    feeKey: '$gas:${gasLimit ?? EvmLiveFeeQuote.nativeTransferGasLimit}',
    inputsFingerprint: '',
    expiresAt: DateTime.now().add(const Duration(minutes: 2)),
  );
}

AssetHolding _holding({required String ticker, required double balance}) {
  return AssetHolding(
    id: ticker.toLowerCase(),
    name: ticker,
    ticker: ticker,
    network: AssetNetwork.ethereum,
    balance: balance,
    priceUsd: 0,
    change24hPct: 0,
    color: 0xFF627EEA,
    marketValueExcluded: true,
  );
}

Future<Object?> _rpc(String method, List<Object?> params) async {
  final response = await http
      .post(
        Uri.parse('http://127.0.0.1:8545'),
        headers: const {'content-type': 'application/json'},
        body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params}),
      )
      .timeout(const Duration(seconds: 8));
  final decoded = jsonDecode(response.body);
  if (decoded is! Map || decoded['error'] != null) {
    throw StateError('Anvil $method failed.');
  }
  return decoded['result'];
}

Future<Map<String, dynamic>> _receipt(String hash) async {
  for (var attempt = 0; attempt < 20; attempt++) {
    final result = await _rpc('eth_getTransactionReceipt', [hash]);
    if (result is Map) return Map<String, dynamic>.from(result);
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('The local receipt was not available.');
}
