import 'dart:convert';

import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/wallet_engine/asset_amount.dart';
import 'package:auvora_wallet/wallet_engine/bitcoin_rpc_adapter.dart';
import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('decimal amounts reject negative, zero, extra places, junk, and overflow', () {
    expect(
      AssetAmount.parseDecimal('1.23000000', decimals: 8),
      BigInt.from(123000000),
    );
    expect(
      () => AssetAmount.parseDecimal('-1', decimals: 8),
      throwsA(isA<AssetAmountException>()),
    );
    expect(
      () => AssetAmount.parseDecimal('0', decimals: 8),
      throwsA(isA<AssetAmountException>()),
    );
    expect(
      () => AssetAmount.parseDecimal('0.000000001', decimals: 8),
      throwsA(isA<AssetAmountException>()),
    );
    expect(
      () => AssetAmount.parseDecimal('1e-8', decimals: 8),
      throwsA(isA<AssetAmountException>()),
    );
    expect(
      () => AssetAmount.parseDecimal('not-a-number', decimals: 8),
      throwsA(isA<AssetAmountException>()),
    );
    expect(
      () => AssetAmount.parseDecimal('21000001', decimals: 8, maxMinor: AssetAmount.maxBitcoinSats),
      throwsA(isA<AssetAmountException>()),
    );
    expect(EvmAmountCodec.ethToWei(0.0001), BigInt.from(100000000000000));
    expect(
      AssetAmount.parseDecimal('0.000000001', decimals: 9),
      BigInt.one,
    );
    expect(
      AssetAmount.parseDecimal('1.000001', decimals: 6),
      BigInt.from(1000001),
    );
  });

  test('empty, failed, and invalid Bitcoin inputs never reach signing', () async {
    Future<void> expectLookup({
      required http.Client client,
      required Future<void> Function(BitcoinRpcBlockchainAdapter adapter) check,
    }) async {
      final adapter = BitcoinRpcBlockchainAdapter(
        providerCode: 'test',
        explorerBaseUrl: 'https://example.test/tx/',
        httpClient: client,
      );
      await check(adapter);
    }

    await expectLookup(
      client: MockClient((request) async => http.Response('[]', 200)),
      check: (adapter) => expectLater(
        adapter.buildTransaction(
          from: _from,
          toAddress: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
          assetSymbol: 'BTC',
          amount: 0.001,
          amountText: '0.001',
        ),
        throwsA(predicate((error) => '$error'.contains('No spendable Bitcoin inputs'))),
      ),
    );

    await expectLookup(
      client: MockClient((request) async => http.Response('missing', 404)),
      check: (adapter) => expectLater(
        adapter.buildTransaction(
          from: _from,
          toAddress: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
          assetSymbol: 'BTC',
          amount: 0.001,
          amountText: '0.001',
        ),
        throwsA(isA<RpcBalanceException>()),
      ),
    );

    await expectLookup(
      client: MockClient((request) async => http.Response('{"not":"a list"}', 200)),
      check: (adapter) => expectLater(
        adapter.buildTransaction(
          from: _from,
          toAddress: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
          assetSymbol: 'BTC',
          amount: 0.001,
          amountText: '0.001',
        ),
        throwsA(predicate((error) => '$error'.contains('unusable input list'))),
      ),
    );

    final adapter = BitcoinRpcBlockchainAdapter(
      providerCode: 'test',
      explorerBaseUrl: 'https://example.test/tx/',
      httpClient: MockClient((request) async => http.Response('[]', 200)),
    );
    final placeholder = jsonEncode({
      'inputs': [
        {
          'txid': kPlaceholderBitcoinTxid,
          'vout': 0,
          'valueSatoshis': 100000,
        },
      ],
    });
    await expectLater(
      adapter.signTransaction(
        draft: TransactionDraft(
          chain: ChainId.bitcoin,
          fromAddress: _from.address,
          toAddress: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
          assetSymbol: 'BTC',
          amount: 0.001,
          memo: null,
          estimatedFee: const TransactionFeeEstimate(
            networkFee: 0.00001,
            networkFeeAsset: 'BTC',
            networkFeeUsd: 0,
            arrivalLabel: 'test',
          ),
          unsignedPayload: placeholder,
        ),
        mnemonic: 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about',
      ),
      throwsA(predicate((error) => '$error'.contains('unusable input'))),
    );
    expect(placeholder.contains(kPlaceholderBitcoinTxid), isTrue);
  });

  test('a funded Bitcoin input set can be built without a placeholder', () async {
    final txid = '11' * 32;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/utxo')) {
        return http.Response(
          jsonEncode([
            {'txid': txid, 'vout': 1, 'value': 200000},
          ]),
          200,
        );
      }
      return http.Response('{"halfHourFee": 5}', 200);
    });
    final adapter = BitcoinRpcBlockchainAdapter(
      providerCode: 'test',
      explorerBaseUrl: 'https://example.test/tx/',
      httpClient: client,
    );
    final draft = await adapter.buildTransaction(
      from: _from,
      toAddress: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
      assetSymbol: 'BTC',
      amount: 0.001,
      amountText: '0.001',
    );
    expect(draft.amountMinor, BigInt.from(100000));
    expect(draft.unsignedPayload.contains(kPlaceholderBitcoinTxid), isFalse);
    expect(draft.unsignedPayload.contains(txid), isTrue);
    final signed = await adapter.signTransaction(
      draft: draft,
      mnemonic: 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about',
    );
    expect(signed.contains('signed:'), isTrue);
    final submission = await adapter.broadcast(draft: draft, signedPayload: signed);
    expect(submission.preview, isTrue);
    expect(submission.status, TxStatus.preview);
    expect(submission.hash.startsWith('preview:'), isTrue);
    expect(RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(submission.hash), isFalse);
  });

  test('insufficient Bitcoin inputs fail closed', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/utxo')) {
        return http.Response(
          jsonEncode([
            {'txid': '22' * 32, 'vout': 0, 'value': 1000},
          ]),
          200,
        );
      }
      return http.Response('{}', 200);
    });
    final adapter = BitcoinRpcBlockchainAdapter(
      providerCode: 'test',
      explorerBaseUrl: 'https://example.test/tx/',
      httpClient: client,
    );
    await expectLater(
      adapter.buildTransaction(
        from: _from,
        toAddress: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
        assetSymbol: 'BTC',
        amount: 0.001,
        amountText: '0.001',
      ),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('a second transfer preparation does not start while one is running', () async {
    final gate = SubmissionGate();
    final first = gate.run(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return 'done';
    });
    expect(gate.run(() async => 'second'), throwsA(isA<AssetAmountException>()));
    expect(await first, 'done');
    expect(await gate.run(() async => 'after'), 'after');
  });

  test('release broadcast and funding locks stay off', () {
    expect(ReleaseConfig.allowFundingAddresses, isFalse);
    expect(ReleaseConfig.liveBroadcastEnabled, isFalse);
    expect(ReleaseConfig.testnetBroadcastEnabled, isFalse);
    expect(ReleaseConfig.mainnetBitcoinEnabled, isFalse);
    expect(ReleaseConfig.mainnetEthereumEnabled, isFalse);
    expect(ReleaseConfig.mainnetBnbEnabled, isFalse);
    expect(ReleaseConfig.mainnetPolygonEnabled, isFalse);
    expect(ReleaseConfig.mainnetSolanaEnabled, isFalse);
    expect(ReleaseConfig.mainnetTronEnabled, isFalse);
  });
}

const _from = WalletAddressRecord(
  chain: ChainId.bitcoin,
  address: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
  derivationPath: "m/84'/0'/0'/0/0",
);
