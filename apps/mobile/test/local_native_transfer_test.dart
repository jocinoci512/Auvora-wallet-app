import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/wallet_engine/evm_live_fee_quote.dart';
import 'package:auvora_wallet/wallet_engine/local_native_transfer.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const rpcUrl = 'http://127.0.0.1:8545';

  test('a local native transfer is confirmed, journaled, and not sent twice', () async {
    final chain = await _rpc('eth_chainId', const []);
    if (chain != '0x7a69') {
      if (Platform.environment['AUVORA_REQUIRE_ANVIL'] == 'true') {
        fail('Isolated Anvil chain 31337 was required and was not available.');
      }
      markTestSkipped('Local Anvil chain 31337 is not available.');
      return;
    }
    final from = HdDerivation.deriveAddress(
      mnemonic: mnemonic,
      network: AssetNetwork.ethereum,
      accountIndex: 1,
    );
    final recipient = HdDerivation.deriveAddress(
      mnemonic: mnemonic,
      network: AssetNetwork.ethereum,
      accountIndex: 11,
    );
    await _rpc('anvil_setBalance', [from, '0xde0b6b3a7640000']);
    final rpc = EvmJsonRpcClient();
    final beforeSender = await rpc.ethGetBalance(rpcUrl, from);
    final beforeRecipient = await rpc.ethGetBalance(rpcUrl, recipient);
    final value = BigInt.from(1000000000000000);
    final directory = Directory.systemTemp.createTempSync('auvora-native-journal');
    addTearDown(() => directory.deleteSync(recursive: true));
    final journal = TransferIntentStore(FileIntentKeyValue(directory));
    final gas = await rpc.ethGasPrice(rpcUrl);
    final approved = _plan(
      from: from,
      to: recipient,
      amount: '0.001',
      feeKey: '$gas:${EvmLiveFeeQuote.nativeTransferGasLimit}',
    );
    final result = await LocalNativeTransfer(rpc: rpc).send(
      journal: journal,
      intentId: 'local-native-eth-1',
      rpcUrl: rpcUrl,
      chainId: 31337,
      mnemonic: mnemonic,
      fromAddress: from,
      to: recipient,
      valueWei: value,
      authorization: approved,
      accountIndex: 1,
    );
    final afterSender = await rpc.ethGetBalance(rpcUrl, from);
    final afterRecipient = await rpc.ethGetBalance(rpcUrl, recipient);
    expect(afterRecipient - beforeRecipient, value);
    expect(beforeSender - afterSender, value + result.feeWei);
    expect(result.intent.state, TransferIntentState.confirmed);
    expect(result.intent.chainReference, result.hash);
    expect(result.intent.feeMinor, result.feeWei.toString());
    expect(result.intent.amountMinor, value.toString());
    expect(result.intent.destination, recipient);

    final restarted = TransferIntentStore(FileIntentKeyValue(directory));
    final stored = await restarted.read('local-native-eth-1');
    expect(stored?.state, TransferIntentState.confirmed);
    expect(stored?.chainReference, result.hash);

    expect(
      () => LocalNativeTransfer(rpc: rpc).send(
        journal: restarted,
        intentId: 'local-native-eth-1',
        rpcUrl: rpcUrl,
        chainId: 31337,
        mnemonic: mnemonic,
        fromAddress: from,
        to: recipient,
        valueWei: value,
        authorization: approved,
        accountIndex: 1,
      ),
      throwsStateError,
    );
    expect(await rpc.ethGetBalance(rpcUrl, recipient), afterRecipient);
  });
}

AuthorizedTransferPlan _plan({
  required String from,
  required String to,
  required String amount,
  required String feeKey,
  String asset = 'ETH',
  String contract = '',
  String chain = 'chain:31337',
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
  if (decoded is! Map || decoded['error'] != null) {
    throw StateError('Anvil $method failed.');
  }
  return decoded['result'];
}
