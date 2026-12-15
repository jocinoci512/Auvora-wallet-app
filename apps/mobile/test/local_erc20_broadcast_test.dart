import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/evm_live_fee_quote.dart';
import 'package:auvora_wallet/wallet_engine/local_erc20_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const rpcUrl = 'http://127.0.0.1:8545';
  const recipient = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
  const anvilDeployer = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266';

  test('an official token contract is refused before broadcast', () {
    expect(
      () => LocalErc20Broadcast.assertIsolated(
        rpcUrl: rpcUrl,
        chainId: 31337,
        contract: '0xdAC17F958D2ee523a2206206994597C13D831ec7',
      ),
      throwsStateError,
    );
    expect(
      () => LocalErc20Broadcast.assertIsolated(
        rpcUrl: 'https://eth.llamarpc.com',
        chainId: 31337,
        contract: '0x0000000000000000000000000000000000000001',
      ),
      throwsStateError,
    );
    expect(
      () => LocalErc20Broadcast.assertIsolated(
        rpcUrl: rpcUrl,
        chainId: 1,
        contract: '0x0000000000000000000000000000000000000001',
      ),
      throwsStateError,
    );
  });

  test('a local test token transfer is broadcast and confirmed on Anvil', () async {
    final chain = await _rpc('eth_chainId', const []);
    if (chain != '0x7a69') {
      if (Platform.environment['AUVORA_REQUIRE_ANVIL'] == 'true') {
        fail('Isolated Anvil chain 31337 was required and was not available.');
      }
      markTestSkipped('Local Anvil chain 31337 is not available.');
      return;
    }
    final holder = HdDerivation.deriveAddress(
      mnemonic: mnemonic,
      network: AssetNetwork.ethereum,
    );
    expect(holder.toLowerCase(), '0x9858effd232b4033e47d90003d41ec34ecaeda94');
    final creation = await File(
      'test/fixtures/local_test_token/creation-bytecode.txt',
    ).readAsString();
    final arg = holder.toLowerCase().replaceFirst('0x', '').padLeft(64, '0');
    final deployHash = await _rpc('eth_sendTransaction', [
      {
        'from': anvilDeployer,
        'data': '${creation.trim()}$arg',
        'gas': '0x300000',
      },
    ]);
    final deployReceipt = await _receipt(deployHash as String);
    final contract = deployReceipt['contractAddress'] as String?;
    expect(contract, isNotNull);
    await _rpc('anvil_setBalance', [holder, '0xde0b6b3a7640000']);

    final directory = Directory.systemTemp.createTempSync('auvora-erc20-journal');
    addTearDown(() => directory.deleteSync(recursive: true));
    final gas = await EvmJsonRpcClient().ethGasPrice(rpcUrl);
    final approved = AuthorizedTransferPlan(
      walletId: 'acceptance-wallet',
      accountId: 'acceptance-account',
      accountAddress: holder,
      chainIdentity: 'chain:31337',
      recipient: recipient,
      amountMinor: '1.25',
      asset: 'TEST',
      contract: contract!,
      feeKey: '$gas:${EvmLiveFeeQuote.tokenTransferGasLimit}',
      inputsFingerprint: '',
      expiresAt: DateTime.now().add(const Duration(minutes: 2)),
    );
    final result = await LocalErc20Broadcast().send(
      journal: TransferIntentStore(FileIntentKeyValue(directory)),
      intentId: 'local-erc20-1',
      rpcUrl: rpcUrl,
      chainId: 31337,
      contract: contract,
      mnemonic: mnemonic,
      fromAddress: holder,
      to: recipient,
      amountMinor: BigInt.from(1250000),
      decimals: 6,
      authorization: approved,
    );
    expect(result.hash, startsWith('0x'));
    expect(result.intent.state, TransferIntentState.confirmed);
    final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('local-erc20-1');
    expect(stored?.chainReference, result.hash);
    expect(
      LocalErc20Broadcast().send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'local-erc20-1',
        rpcUrl: rpcUrl,
        chainId: 31337,
        contract: contract,
        mnemonic: mnemonic,
        fromAddress: holder,
        to: recipient,
        amountMinor: BigInt.from(1250000),
        decimals: 6,
        authorization: approved,
      ),
      throwsStateError,
    );
    final receipt = await _receipt(result.hash);
    expect(receipt['status'], '0x1');
    final balance = await _rpc('eth_call', [
      {
        'to': contract,
        'data':
            '0x70a08231${recipient.toLowerCase().replaceFirst('0x', '').padLeft(64, '0')}',
      },
      'latest',
    ]);
    expect(BigInt.parse((balance as String).replaceFirst('0x', ''), radix: 16), BigInt.from(1250000));
  });
}

Future<Object?> _rpc(String method, List<Object?> params) async {
  final http.Response response;
  try {
    response = await http
        .post(
          Uri.parse('http://127.0.0.1:8545'),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params}),
        )
        .timeout(const Duration(seconds: 8));
  } on Exception {
    if (Platform.environment['AUVORA_REQUIRE_ANVIL'] == 'true') {
      fail('Isolated Anvil chain 31337 was required and was not available.');
    }
    markTestSkipped('Local Anvil chain 31337 is not available.');
    return null;
  }
  final decoded = jsonDecode(response.body);
  if (decoded is! Map) {
    throw StateError('Anvil returned an unexpected response.');
  }
  if (decoded['error'] != null) {
    throw StateError('Anvil $method failed.');
  }
  return decoded['result'];
}

Future<Map<String, Object?>> _receipt(String hash) async {
  for (var attempt = 0; attempt < 8; attempt++) {
    final result = await _rpc('eth_getTransactionReceipt', [hash]);
    if (result is Map) return Map<String, Object?>.from(result);
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }
  throw StateError('The local transfer was not confirmed.');
}
