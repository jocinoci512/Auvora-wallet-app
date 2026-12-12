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
}
