import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/wallet_engine/local_bitcoin_transfer.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _txid = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

void main() {
  test('a changed Bitcoin input is not signed when the fee would stay the same', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-btc-signer');
    addTearDown(() => directory.deleteSync(recursive: true));
    final rpc = _RegtestRpc();
    final transfer = LocalBitcoinTransfer(httpClient: rpc);
    await expectLater(
      transfer.send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'changed-input',
        rpcUrl: 'http://127.0.0.1:18443',
        rpcUser: 'auvora',
        rpcPassword: 'auvora-regtest',
        mnemonic:
            'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about',
        fromAddress: 'bcrt1qsender',
        to: 'bcrt1qrecipient',
        amountSat: 100000,
        approvedFeeSat: 280,
        approvedInputsFingerprint: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb:0',
        approvedRecipient: 'bcrt1qrecipient',
        approvedAccountAddress: 'bcrt1qsender',
        authorizationExpiresAt: DateTime.now().add(const Duration(minutes: 2)),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('inputs changed'),
        ),
      ),
    );
    expect(rpc.methods, isNot(contains('sendrawtransaction')));
  });

  test('an expired Bitcoin authorization is rejected before the node is called', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-btc-expired');
    addTearDown(() => directory.deleteSync(recursive: true));
    final rpc = _RegtestRpc();
    await expectLater(
      LocalBitcoinTransfer(httpClient: rpc).send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'expired',
        rpcUrl: 'http://127.0.0.1:18443',
        rpcUser: 'auvora',
        rpcPassword: 'auvora-regtest',
        mnemonic:
            'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about',
        fromAddress: 'bcrt1qsender',
        to: 'bcrt1qrecipient',
        amountSat: 100000,
        approvedFeeSat: 280,
        approvedInputsFingerprint: '$_txid:0',
        approvedRecipient: 'bcrt1qrecipient',
        approvedAccountAddress: 'bcrt1qsender',
        authorizationExpiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
      ),
      throwsA(
        isA<StateError>().having((error) => error.message, 'message', contains('expired')),
      ),
    );
    expect(rpc.methods, isEmpty);
  });
}

class _RegtestRpc extends http.BaseClient {
  final methods = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = jsonDecode((request as http.Request).body) as Map<String, dynamic>;
    final method = body['method'] as String;
    methods.add(method);
    final result = switch (method) {
      'getblockchaininfo' => {'chain': 'regtest'},
      'getblockhash' => LocalBitcoinTransfer.regtestGenesis,
      'getblockcount' => 200,
      'scantxoutset' => {
          'success': true,
          'unspents': [
            {'txid': _txid, 'vout': 0, 'amount': 50, 'height': 50},
          ],
        },
      'getrawtransaction' => {
          'vin': [
            {'coinbase': '01'},
          ],
        },
      _ => null,
    };
    final bytes = utf8.encode(jsonEncode({'result': result, 'error': null}));
    return http.StreamedResponse(Stream<List<int>>.value(bytes), 200);
  }
}
