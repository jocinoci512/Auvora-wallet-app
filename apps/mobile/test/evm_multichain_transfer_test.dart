@Tags(['isolated-evm-networks'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/auvora_qa_local_evm.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/evm_live_fee_quote.dart';
import 'package:auvora_wallet/wallet_engine/local_erc20_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/local_native_transfer.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// BSC (97) and Polygon (80002) on distinct Anvil identities. Ethereum 31337 is separate.
void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const anvilDeployer = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266';

  for (final lane in _lanes) {
    test(
      '${lane.label} native transfer is confirmed on chain ${lane.chainId}',
      () async {
        final require = Platform.environment['AUVORA_REQUIRE_EVM_NETWORKS'] == 'true';
        final chain = await _rpc(lane.rpcUrl, 'eth_chainId', const []);
        if (chain != lane.chainHex) {
          if (require) fail('${lane.label} chain ${lane.chainId} was required and was not available.');
          markTestSkipped('${lane.label} Anvil chain ${lane.chainId} is not available.');
          return;
        }
        LocalNativeTransfer.assertIsolated(rpcUrl: lane.rpcUrl, chainId: lane.chainId);
        expect(
          () => LocalNativeTransfer.assertIsolated(rpcUrl: lane.rpcUrl, chainId: 56),
          throwsStateError,
        );
        expect(
          () => LocalNativeTransfer.assertIsolated(rpcUrl: lane.rpcUrl, chainId: 137),
          throwsStateError,
        );

        final from = HdDerivation.deriveAddress(
          mnemonic: mnemonic,
          network: lane.network,
          accountIndex: 1,
        );
        final recipient = HdDerivation.deriveAddress(
          mnemonic: mnemonic,
          network: lane.network,
          accountIndex: 12,
        );
        await _rpc(lane.rpcUrl, 'anvil_setBalance', [from, '0xde0b6b3a7640000']);
        final rpc = EvmJsonRpcClient();
        final beforeSender = await rpc.ethGetBalance(lane.rpcUrl, from);
        final beforeRecipient = await rpc.ethGetBalance(lane.rpcUrl, recipient);
        final value = BigInt.from(1000000000000000);
        final directory = Directory.systemTemp.createTempSync('auvora-${lane.id}-native');
        addTearDown(() => directory.deleteSync(recursive: true));
        final gas = await rpc.ethGasPrice(lane.rpcUrl);
        final nativeAsset = AuvoraQaLocalEvm.nativeAssetFor(lane.network);
        final result = await LocalNativeTransfer(rpc: rpc).send(
          journal: TransferIntentStore(FileIntentKeyValue(directory)),
          intentId: '${lane.id}-native-1',
          rpcUrl: lane.rpcUrl,
          chainId: lane.chainId,
          mnemonic: mnemonic,
          fromAddress: from,
          to: recipient,
          valueWei: value,
          authorization: _plan(
            from: from,
            to: recipient,
            amount: '0.001',
            asset: nativeAsset,
            chain: 'chain:${lane.chainId}',
            feeKey: '$gas:${EvmLiveFeeQuote.nativeTransferGasLimit}',
          ),
          accountIndex: 1,
          network: AuvoraQaLocalEvm.networkKeyFor(lane.network),
          asset: nativeAsset,
        );
        final afterSender = await rpc.ethGetBalance(lane.rpcUrl, from);
        final afterRecipient = await rpc.ethGetBalance(lane.rpcUrl, recipient);
        expect(afterRecipient - beforeRecipient, value);
        expect(beforeSender - afterSender, value + result.feeWei);
        expect(result.intent.state, TransferIntentState.confirmed);
        expect(result.intent.network, AuvoraQaLocalEvm.networkKeyFor(lane.network));
        expect(result.intent.asset, AuvoraQaLocalEvm.nativeAssetFor(lane.network));
        expect(result.intent.blockchainIdentity, 'chain:${lane.chainId}');
        // ignore: avoid_print
        print(
          '${lane.label}_NATIVE hash=${result.hash} amountWei=$value feeWei=${result.feeWei} '
          'chainId=${lane.chainId}',
        );
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test(
      '${lane.label} disposable token and USDC-shaped transfer are confirmed',
      () async {
        final require = Platform.environment['AUVORA_REQUIRE_EVM_NETWORKS'] == 'true';
        final chain = await _rpc(lane.rpcUrl, 'eth_chainId', const []);
        if (chain != lane.chainHex) {
          if (require) fail('${lane.label} chain ${lane.chainId} was required and was not available.');
          markTestSkipped('${lane.label} Anvil chain ${lane.chainId} is not available.');
          return;
        }
        final holder = HdDerivation.deriveAddress(mnemonic: mnemonic, network: lane.network);
        final creation = await File(
          'test/fixtures/local_test_token/creation-bytecode.txt',
        ).readAsString();
        final arg = holder.toLowerCase().replaceFirst('0x', '').padLeft(64, '0');
        final deployHash = await _rpc(lane.rpcUrl, 'eth_sendTransaction', [
          {
            'from': anvilDeployer,
            'data': '${creation.trim()}$arg',
            'gas': '0x300000',
          },
        ]);
        final deployReceipt = await _receipt(lane.rpcUrl, deployHash as String);
        final contract = deployReceipt['contractAddress'] as String?;
        expect(contract, isNotNull);
        expect(contract!.toLowerCase(), isNot(lane.officialUsdc.toLowerCase()));
        LocalErc20Broadcast.assertIsolated(
          rpcUrl: lane.rpcUrl,
          chainId: lane.chainId,
          contract: contract,
        );
        expect(
          () => LocalErc20Broadcast.assertIsolated(
            rpcUrl: lane.rpcUrl,
            chainId: lane.chainId,
            contract: lane.officialUsdc,
          ),
          throwsStateError,
        );
        await _rpc(lane.rpcUrl, 'anvil_setBalance', [holder, '0xde0b6b3a7640000']);
        final directory = Directory.systemTemp.createTempSync('auvora-${lane.id}-token');
        addTearDown(() => directory.deleteSync(recursive: true));
        final amount = BigInt.from(2500000);
        final gas = await EvmJsonRpcClient().ethGasPrice(lane.rpcUrl);
        final result = await LocalErc20Broadcast().send(
          journal: TransferIntentStore(FileIntentKeyValue(directory)),
          intentId: '${lane.id}-usdc-1',
          rpcUrl: lane.rpcUrl,
          chainId: lane.chainId,
          contract: contract,
          mnemonic: mnemonic,
          fromAddress: holder,
          to: AuvoraQaLocalEvm.controlledRecipient,
          amountMinor: amount,
          decimals: 6,
          authorization: _plan(
            from: holder,
            to: AuvoraQaLocalEvm.controlledRecipient,
            amount: '2.5',
            asset: 'USDC',
            contract: contract,
            chain: 'chain:${lane.chainId}',
            feeKey: '$gas:${EvmLiveFeeQuote.tokenTransferGasLimit}',
          ),
          network: AuvoraQaLocalEvm.networkKeyFor(lane.network),
          asset: 'USDC',
        );
        expect(result.intent.state, TransferIntentState.confirmed);
        expect(result.intent.asset, 'USDC');
        expect(result.intent.network, AuvoraQaLocalEvm.networkKeyFor(lane.network));
        expect(result.intent.blockchainIdentity, 'chain:${lane.chainId}');
        // ignore: avoid_print
        print(
          '${lane.label}_TOKEN hash=${result.hash} contract=$contract amountMinor=$amount '
          'feeWei=${result.feeWei} asset=USDC chainId=${lane.chainId}',
        );
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}

class _Lane {
  const _Lane({
    required this.id,
    required this.label,
    required this.network,
    required this.chainId,
    required this.chainHex,
    required this.rpcUrl,
    required this.officialUsdc,
  });

  final String id;
  final String label;
  final AssetNetwork network;
  final int chainId;
  final String chainHex;
  final String rpcUrl;
  final String officialUsdc;
}

const _lanes = [
  _Lane(
    id: 'bsc',
    label: 'BSC',
    network: AssetNetwork.bnbSmartChain,
    chainId: 97,
    chainHex: '0x61',
    rpcUrl: 'http://127.0.0.1:8546',
    // Catalog Binance-Peg USDT — official contracts stay refused on disposable lanes.
    officialUsdc: '0x55d398326f99059fF775485246999027B3197955',
  ),
  _Lane(
    id: 'polygon',
    label: 'Polygon',
    network: AssetNetwork.polygon,
    chainId: 80002,
    chainHex: '0x13882',
    rpcUrl: 'http://127.0.0.1:8547',
    officialUsdc: '0x3c499c542cEF5E3811e1192ce70d8cC03d5c3359',
  ),
];

AuthorizedTransferPlan _plan({
  required String from,
  required String to,
  required String amount,
  required String asset,
  required String chain,
  required String feeKey,
  String contract = '',
}) {
  return AuthorizedTransferPlan(
    walletId: 'acceptance-wallet',
    accountId: 'acceptance-account',
    accountAddress: from,
    chainIdentity: chain,
    recipient: to,
    amountMinor: amount,
    asset: asset,
    contract: contract,
    feeKey: feeKey,
    inputsFingerprint: '',
    expiresAt: DateTime.now().add(const Duration(minutes: 2)),
  );
}

Future<Object?> _rpc(String rpcUrl, String method, List<Object?> params) async {
  final http.Response response;
  try {
    response = await http
        .post(
          Uri.parse(rpcUrl),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params}),
        )
        .timeout(const Duration(seconds: 8));
  } on Exception {
    return null;
  }
  final decoded = jsonDecode(response.body);
  if (decoded is! Map || decoded['error'] != null) return null;
  return decoded['result'];
}

Future<Map<String, dynamic>> _receipt(String rpcUrl, String hash) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    final raw = await _rpc(rpcUrl, 'eth_getTransactionReceipt', [hash]);
    if (raw is Map && raw['blockNumber'] != null) {
      return Map<String, dynamic>.from(raw);
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  throw StateError('The disposable token receipt was not available on $rpcUrl.');
}
