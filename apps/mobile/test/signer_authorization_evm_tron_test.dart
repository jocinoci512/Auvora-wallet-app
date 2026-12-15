import 'dart:io';
import 'dart:typed_data';

import 'package:auvora_wallet/connections/evm_local_signer.dart';
import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/transfer/signing_authorization.dart';
import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/evm_signed_transaction.dart';
import 'package:auvora_wallet/wallet_engine/local_native_transfer.dart';
import 'package:auvora_wallet/wallet_engine/local_trc20_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  const from = '0x9858effd232b4033e47d90003d41ec34ecaeda94';
  const to = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  test('an expired EVM plan is rejected before the node is called', () async {
    final rpc = _Rpc();
    final directory = Directory.systemTemp.createTempSync('auvora-evm-expired');
    addTearDown(() => directory.deleteSync(recursive: true));
    await expectLater(
      LocalNativeTransfer(rpc: EvmJsonRpcClient(caller: rpc.call)).send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'expired',
        rpcUrl: 'http://127.0.0.1:8545',
        chainId: 31337,
        mnemonic: mnemonic,
        fromAddress: from,
        to: to,
        valueWei: BigInt.one,
        authorization: _plan(expiresAt: DateTime.now().subtract(const Duration(seconds: 1))),
      ),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('expired'))),
    );
    expect(rpc.methods, isEmpty);
  });

  test('a changed EVM recipient is not signed or broadcast', () async {
    final rpc = _Rpc();
    final signer = _RecordingSigner();
    final directory = Directory.systemTemp.createTempSync('auvora-evm-recipient');
    addTearDown(() => directory.deleteSync(recursive: true));
    await expectLater(
      LocalNativeTransfer(rpc: EvmJsonRpcClient(caller: rpc.call), signer: signer).send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'changed-recipient',
        rpcUrl: 'http://127.0.0.1:8545',
        chainId: 31337,
        mnemonic: mnemonic,
        fromAddress: from,
        to: to,
        valueWei: BigInt.one,
        authorization: _plan(recipient: '0x0000000000000000000000000000000000000001'),
      ),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('recipient'))),
    );
    expect(signer.signed, isFalse);
    expect(rpc.methods, isNot(contains('eth_sendRawTransaction')));
  });

  test('a changed EVM fee is not signed or broadcast', () async {
    final rpc = _Rpc();
    final signer = _RecordingSigner();
    final directory = Directory.systemTemp.createTempSync('auvora-evm-fee');
    addTearDown(() => directory.deleteSync(recursive: true));
    await expectLater(
      LocalNativeTransfer(rpc: EvmJsonRpcClient(caller: rpc.call), signer: signer).send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'changed-fee',
        rpcUrl: 'http://127.0.0.1:8545',
        chainId: 31337,
        mnemonic: mnemonic,
        fromAddress: from,
        to: to,
        valueWei: BigInt.one,
        authorization: _plan(feeKey: '2:21000'),
      ),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('fee'))),
    );
    expect(signer.signed, isFalse);
    expect(rpc.methods, isNot(contains('eth_sendRawTransaction')));
  });

  test('signed EVM bytes are checked against the approved fields before broadcast', () {
    final signed = const EvmLocalSigner().signLegacyNativeTransfer(
      mnemonic: mnemonic,
      fromAddress: from,
      to: to,
      valueWei: BigInt.one,
      nonce: 0,
      gasPriceWei: BigInt.one,
      chainId: 31337,
      gasLimit: 21000,
    );
    requireSignedLegacyTransfer(
      signed: signed,
      chainId: 31337,
      to: to,
      valueWei: BigInt.one,
      gasPriceWei: BigInt.one,
      gasLimit: 21000,
      data: Uint8List(0),
    );
    expect(
      () => requireSignedLegacyTransfer(
        signed: signed,
        chainId: 31337,
        to: to,
        valueWei: BigInt.two,
        gasPriceWei: BigInt.one,
        gasLimit: 21000,
        data: Uint8List(0),
      ),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('amount'))),
    );
  });

  test('a Tron fee limit above the approved maximum is refused', () {
    final approved = AuthorizedTransferPlan(
      walletId: 'acceptance-wallet',
      accountId: 'acceptance-account',
      accountAddress: 'TSender',
      chainIdentity: 'genesis',
      recipient: 'TRecipient',
      amountMinor: '1',
      asset: 'USDT',
      contract: 'TContract',
      feeKey: '1000',
      inputsFingerprint: '',
      expiresAt: DateTime.now().add(const Duration(minutes: 2)),
    );
    expect(
      () => requireSigningAuthorization(
        authorization: approved,
        now: DateTime.now(),
        accountAddress: 'TSender',
        recipient: 'TRecipient',
        amountMinor: BigInt.one,
        amountDecimals: 0,
        chainIdentity: 'genesis',
        asset: 'USDT',
        contract: 'TContract',
        feeKey: '1000',
        maximumLiveFee: 2000,
      ),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('fee'))),
    );
  });

  test('an expired Tron token plan is rejected before the node is called', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-tron-expired');
    addTearDown(() => directory.deleteSync(recursive: true));
    await expectLater(
      LocalTrc20Broadcast(httpClient: _Boom()).send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'expired-tron',
        rpcUrl: 'http://127.0.0.1:9090',
        contract: 'TVWTf3veQwz5o7TKdvb2NvsmDSp8EJybdN',
        decimals: 6,
        mnemonic: mnemonic,
        fromAddress: 'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH',
        to: 'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH',
        amountMinor: BigInt.from(1250000),
        authorization: _plan(
          chain: 'tron',
          asset: 'USDT',
          contract: 'TVWTf3veQwz5o7TKdvb2NvsmDSp8EJybdN',
          expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
        ),
      ),
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('expired'))),
    );
  });
}

AuthorizedTransferPlan _plan({
  String recipient = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8',
  String feeKey = '1:21000',
  String chain = 'chain:31337',
  String asset = 'ETH',
  String contract = '',
  DateTime? expiresAt,
}) {
  return AuthorizedTransferPlan(
    walletId: 'acceptance-wallet',
    accountId: 'acceptance-account',
    accountAddress: '0x9858effd232b4033e47d90003d41ec34ecaeda94',
    chainIdentity: chain,
    recipient: recipient,
    amountMinor: '0.000000000000000001',
    asset: asset,
    contract: contract,
    feeKey: feeKey,
    inputsFingerprint: '',
    expiresAt: expiresAt ?? DateTime.now().add(const Duration(minutes: 2)),
  );
}

class _Rpc {
  final methods = <String>[];

  Future<Object?> call(String rpcUrl, String method, List<Object?> params) async {
    methods.add(method);
    return switch (method) {
      'eth_chainId' => '0x7a69',
      'eth_getTransactionCount' => '0x0',
      'eth_gasPrice' => '0x1',
      'eth_estimateGas' => '0x5208',
      'eth_getBalance' => '0xde0b6b3a7640000',
      'eth_sendRawTransaction' => '0x${'ab' * 32}',
      _ => '0x0',
    };
  }
}

class _RecordingSigner extends EvmLocalSigner {
  var signed = false;

  @override
  Uint8List signLegacyNativeTransfer({
    required String mnemonic,
    required String to,
    required BigInt valueWei,
    required int nonce,
    required BigInt gasPriceWei,
    required int chainId,
    int gasLimit = 21000,
    int accountIndex = 0,
    String? fromAddress,
    SecpDerivation derivation = SecpDerivation.bip32,
  }) {
    signed = true;
    return super.signLegacyNativeTransfer(
      mnemonic: mnemonic,
      to: to,
      valueWei: valueWei,
      nonce: nonce,
      gasPriceWei: gasPriceWei,
      chainId: chainId,
      gasLimit: gasLimit,
      accountIndex: accountIndex,
      fromAddress: fromAddress,
      derivation: derivation,
    );
  }
}

class _Boom extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw StateError('The Tron node was called after an expired approval.');
  }
}
