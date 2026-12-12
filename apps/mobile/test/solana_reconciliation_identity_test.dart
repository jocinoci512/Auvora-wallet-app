import 'package:auvora_wallet/wallet_engine/solana_intent_reconciliation.dart';
import 'package:auvora_wallet/wallet_engine/solana_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const preserved = 'Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn';
  const isolated = '4NPxJw9C2zBaFZVA9z1UzLmHtAjexSiVgafSE47VGThu';

  TransferIntent intent({
    required String id,
    required String? identity,
    TransferIntentState state = TransferIntentState.unknown,
  }) {
    return TransferIntent(
      intentId: id,
      walletAddress: 'wallet',
      network: 'solana',
      asset: 'SOL',
      destination: 'dest',
      amountMinor: '1000',
      state: state,
      chainReference: 'sig-$id',
      networkIdentity: identity,
      updatedAt: DateTime.utc(2026, 12, 12),
    );
  }

  test('a preserved-ledger intent is not read from the isolated validator', () async {
    final calls = <String>[];
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        calls.add(method);
        if (method == 'getGenesisHash') return isolated;
        fail('A mismatched intent was sent to $url');
      },
    );
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'preserved', identity: preserved));
    await reconcileOpenSolanaIntents(
      client: client,
      store: store,
      rpcUrl: 'http://127.0.0.1:8898',
    );
    expect(calls, ['getGenesisHash']);
    expect((await store.read('preserved'))?.state, TransferIntentState.unknown);
  });

  test('an intent without a network identity is left unresolved', () async {
    final calls = <String>[];
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        calls.add(method);
        if (method == 'getGenesisHash') return isolated;
        fail('An unidentified intent was queried');
      },
    );
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'blank', identity: null));
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect(calls, ['getGenesisHash']);
    expect((await store.read('blank'))?.state, TransferIntentState.unknown);
  });

  test('a failed genesis lookup does not change unresolved records', () async {
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        throw const SolanaRpcException('validator unavailable');
      },
    );
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'open', identity: isolated));
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect((await store.read('open'))?.state, TransferIntentState.unknown);
  });

  test('a matching genesis can confirm, and malformed history cannot', () async {
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'good', identity: isolated));
    await store.save(intent(id: 'bad', identity: isolated));
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getGenesisHash') return isolated;
        if (method == 'getTransaction') return {'meta': 'malformed'};
        if (method == 'getSignatureStatuses') {
          final signature = (params.first as List).first as String;
          if (signature == 'sig-good') {
            return {
              'value': [
                {'confirmationStatus': 'finalized', 'err': null},
              ],
            };
          }
          return {'value': [null]};
        }
        return null;
      },
    );
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect((await store.read('good'))?.state, TransferIntentState.confirmed);
    expect((await store.read('bad'))?.state, TransferIntentState.unknown);
  });

  Map<String, dynamic> receipt({
    required String signature,
    required bool includeErr,
    Object? err = null,
    bool includeSlot = true,
    bool includeSignature = true,
  }) {
    return {
      if (includeSlot) 'slot': 120,
      'transaction': {
        'signatures': includeSignature ? [signature] : <String>[],
      },
      'meta': {
        if (includeErr) 'err': err,
        'fee': 5000,
      },
    };
  }

  test('a historical receipt without an error field is not confirmation', () async {
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'missing-err', identity: isolated));
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getGenesisHash') return isolated;
        if (method == 'getSignatureStatuses') return {'value': [null]};
        if (method == 'getTransaction') {
          return receipt(signature: 'sig-missing-err', includeErr: false);
        }
        return null;
      },
    );
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect((await store.read('missing-err'))?.state, TransferIntentState.unknown);
  });

  test('a historical receipt for another signature is not confirmation', () async {
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'other', identity: isolated));
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getGenesisHash') return isolated;
        if (method == 'getSignatureStatuses') return {'value': [null]};
        if (method == 'getTransaction') {
          return receipt(signature: 'different-signature', includeErr: true);
        }
        return null;
      },
    );
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect((await store.read('other'))?.state, TransferIntentState.unknown);
  });

  test('a complete historical receipt can confirm, and an explicit error fails', () async {
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'complete', identity: isolated));
    await store.save(intent(id: 'failed', identity: isolated));
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getGenesisHash') return isolated;
        if (method == 'getSignatureStatuses') return {'value': [null]};
        if (method == 'getTransaction') {
          final signature = params.first as String;
          if (signature == 'sig-failed') {
            return receipt(signature: signature, includeErr: true, err: 'InstructionError');
          }
          return receipt(signature: signature, includeErr: true);
        }
        return null;
      },
    );
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect((await store.read('complete'))?.state, TransferIntentState.confirmed);
    expect((await store.read('failed'))?.state, TransferIntentState.failed);
  });

  test('a status without an error field is not confirmation', () async {
    final store = TransferIntentStore(MemoryIntentKeyValue());
    await store.save(intent(id: 'status', identity: isolated));
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getGenesisHash') return isolated;
        if (method == 'getSignatureStatuses') {
          return {
            'value': [
              {'confirmationStatus': 'finalized'},
            ],
          };
        }
        fail('Incomplete status must not fall through to history');
      },
    );
    await reconcileOpenSolanaIntents(client: client, store: store, rpcUrl: 'http://127.0.0.1:8898');
    expect((await store.read('status'))?.state, TransferIntentState.unknown);
  });
}
