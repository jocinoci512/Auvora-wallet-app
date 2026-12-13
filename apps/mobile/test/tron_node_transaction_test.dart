import 'dart:typed_data';

import 'package:auvora_wallet/connections/tron_local_signer.dart';
import 'package:auvora_wallet/wallet_engine/local_trc20_broadcast.dart';
import 'package:auvora_wallet/wallet_engine/tron_node_transaction.dart';
import 'package:auvora_wallet/wallet_engine/tron_testnet_broadcast.dart';
import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const genesis = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  final now = DateTime.utc(2026, 6, 1).millisecondsSinceEpoch;
  final owner = const TronLocalSigner().addressFromMnemonic(mnemonic);
  final recipient = const TronLocalSigner().addressFromMnemonic(mnemonic, accountIndex: 1);
  final disposable = const TronLocalSigner().addressFromMnemonic(mnemonic, accountIndex: 2);

  Map<String, dynamic> approvedNative() {
    final raw = TronLocalSigner.serializeRawData(
      TronTransactionData(
        refBlockBytes: '00ab',
        refBlockHash: '0011223344556677',
        expirationMs: now + 30000,
        timestampMs: now,
        ownerAddressHex: TronLocalSigner.addressToHex(owner),
        toAddressHex: TronLocalSigner.addressToHex(recipient),
        amountSun: 1000000,
      ),
    );
    return _wrap(
      raw: raw,
      type: 'TransferContract',
      value: {
        'owner_address': owner,
        'to_address': recipient,
        'amount': 1000000,
      },
    );
  }

  void check(Map<String, dynamic> transaction, {String? token, int maxFee = 0, String? connected}) {
    requireApprovedTronNodeTransaction(
      transaction: transaction,
      ownerBase58: owner,
      recipientBase58: recipient,
      amount: BigInt.from(1250000),
      tokenContractBase58: token,
      connectedGenesisBlockId: connected ?? genesis,
      approvedGenesisBlockId: genesis,
      maxFeeLimitSun: maxFee,
      nowMs: now,
    );
  }

  test('an unexpected protobuf field is rejected', () {
    final original = approvedNative();
    final raw = Uint8List.fromList(hex.decode(original['raw_data_hex'] as String));
    final tampered = Uint8List.fromList([...raw, 0x48, 0x01]);
    final transaction = _wrap(
      raw: tampered,
      type: 'TransferContract',
      value: {
        'owner_address': owner,
        'to_address': recipient,
        'amount': 1000000,
      },
    );
    expect(
      () => requireApprovedTronNodeTransaction(
        transaction: transaction,
        ownerBase58: owner,
        recipientBase58: recipient,
        amount: BigInt.from(1000000),
        connectedGenesisBlockId: genesis,
        approvedGenesisBlockId: genesis,
        maxFeeLimitSun: 0,
        nowMs: now,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('unexpected field'),
        ),
      ),
    );
  });

  test('a matching native transaction is accepted', () {
    requireApprovedTronNodeTransaction(
      transaction: approvedNative(),
      ownerBase58: owner,
      recipientBase58: recipient,
      amount: BigInt.from(1000000),
      connectedGenesisBlockId: genesis,
      approvedGenesisBlockId: genesis,
      maxFeeLimitSun: 0,
      nowMs: now,
    );
  });

  test('a changed amount in the node JSON is rejected', () {
    final transaction = approvedNative();
    final value = _value(transaction);
    value['amount'] = 1000001;
    expect(() => check(transaction), throwsA(isA<StateError>()));
  });

  test('a changed recipient in the node JSON is rejected', () {
    final transaction = approvedNative();
    _value(transaction)['to_address'] = disposable;
    expect(() => check(transaction), throwsA(isA<StateError>()));
  });

  test('a transaction hash that does not match the bytes is rejected', () {
    final transaction = approvedNative();
    transaction['txID'] = 'a' * 64;
    expect(
      () => check(transaction),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('hash did not match'),
        ),
      ),
    );
  });

  test('a public chain identity is rejected even on an allowed host', () {
    expect(
      () => check(
        approvedNative(),
        connected: TronTestnetBroadcast.refusedGenesisBlockIds.first,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('public Tron chain'),
        ),
      ),
    );
  });

  test('a token broadcast refuses a public host and the official contract', () {
    expect(
      () => LocalTrc20Broadcast.assertIsolated(
        rpcUrl: 'https://nile.trongrid.io',
        contract: disposable,
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => LocalTrc20Broadcast.assertIsolated(
        rpcUrl: 'http://127.0.0.1:9090',
        contract: 'TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t',
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('an official TRC20 contract is rejected', () {
    const official = 'TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t';
    final transaction = _token(owner: owner, recipient: recipient, contract: official, now: now);
    expect(
      () => requireApprovedTronNodeTransaction(
        transaction: transaction,
        ownerBase58: owner,
        recipientBase58: recipient,
        amount: BigInt.from(1250000),
        tokenContractBase58: official,
        connectedGenesisBlockId: genesis,
        approvedGenesisBlockId: genesis,
        maxFeeLimitSun: 30000000,
        nowMs: now,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('official token'),
        ),
      ),
    );
  });

  test('an excessive token fee limit is rejected', () {
    final transaction = _token(
      owner: owner,
      recipient: recipient,
      contract: disposable,
      now: now,
      feeLimitSun: 200000000,
    );
    expect(
      () => requireApprovedTronNodeTransaction(
        transaction: transaction,
        ownerBase58: owner,
        recipientBase58: recipient,
        amount: BigInt.from(1250000),
        tokenContractBase58: disposable,
        connectedGenesisBlockId: genesis,
        approvedGenesisBlockId: genesis,
        maxFeeLimitSun: 100000000,
        nowMs: now,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('fee limit'),
        ),
      ),
    );
  });

  test('a disposable TRC20 transaction that matches is accepted', () {
    final transaction = _token(owner: owner, recipient: recipient, contract: disposable, now: now);
    requireApprovedTronNodeTransaction(
      transaction: transaction,
      ownerBase58: owner,
      recipientBase58: recipient,
      amount: BigInt.from(1250000),
      tokenContractBase58: disposable,
      connectedGenesisBlockId: genesis,
      approvedGenesisBlockId: genesis,
      maxFeeLimitSun: 30000000,
      nowMs: now,
    );
  });

  test('production TRC20 history keeps the provider symbol and flags official USDT', () {
    final rows = parseTronTrc20History({
      'success': true,
      'data': [
        {
          'transaction_id': 'ab' * 32,
          'from': owner,
          'to': recipient,
          'type': 'Transfer',
          'value': '1250000',
          'token_info': {
            'symbol': 'USDT',
            'address': 'TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t',
            'decimals': 6,
          },
        },
        {
          'transaction_id': 'cd' * 32,
          'from': owner,
          'to': recipient,
          'type': 'Transfer',
          'value': '1',
          'token_info': {
            'symbol': 'tUSDT',
            'address': disposable,
            'decimals': 6,
          },
        },
      ],
    });
    expect(rows, hasLength(2));
    expect(rows.first['officialUsdt'], isTrue);
    expect(rows.last['officialUsdt'], isFalse);
    expect(rows.last['symbol'], 'tUSDT');
  });
}

Map<String, dynamic> _value(Map<String, dynamic> transaction) {
  final raw = transaction['raw_data'] as Map;
  final contract = (raw['contract'] as List).single as Map;
  return (contract['parameter'] as Map)['value'] as Map<String, dynamic>;
}

Map<String, dynamic> _wrap({
  required Uint8List raw,
  required String type,
  required Map<String, Object> value,
}) {
  return {
    'txID': sha256.convert(raw).toString(),
    'raw_data_hex': hex.encode(raw),
    'raw_data': {
      'contract': [
        {
          'type': type,
          'parameter': {'value': value},
        },
      ],
    },
  };
}

Map<String, dynamic> _token({
  required String owner,
  required String recipient,
  required String contract,
  required int now,
  int feeLimitSun = 15000000,
}) {
  final raw = TronLocalSigner.serializeRawData(
    TronTransactionData(
      refBlockBytes: '00ab',
      refBlockHash: '0011223344556677',
      expirationMs: now + 30000,
      timestampMs: now,
      ownerAddressHex: TronLocalSigner.addressToHex(owner),
      toAddressHex: TronLocalSigner.addressToHex(recipient),
      amountSun: 1250000,
      contractAddressHex: TronLocalSigner.addressToHex(contract),
      feeLimitSun: feeLimitSun,
    ),
  );
  final data = 'a9059cbb${TronLocalSigner.addressToHex(recipient).substring(2).padLeft(64, '0')}${1250000.toRadixString(16).padLeft(64, '0')}';
  return _wrap(
    raw: raw,
    type: 'TriggerSmartContract',
    value: {
      'owner_address': owner,
      'contract_address': contract,
      'data': data,
    },
  );
}
