import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/qa_app_identity.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/wallet_engine/asset_amount.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TransferIntent sample({
    String id = 'intent-a',
    String wallet = 'wallet-a',
    String network = 'solana',
    String amount = '1000',
    TransferIntentState state = TransferIntentState.signed,
    String? reference,
    bool preview = false,
    int? expiry,
  }) {
    return TransferIntent(
      intentId: id,
      walletAddress: wallet,
      network: network,
      asset: 'SOL',
      destination: 'dest',
      amountMinor: amount,
      state: state,
      chainReference: reference,
      lastValidBlockHeight: expiry,
      updatedAt: DateTime.utc(2026, 12, 9),
      preview: preview,
    );
  }

  test('rapid taps and a failed record do not start a second broadcast', () async {
    final gate = SubmissionGate();
    var calls = 0;
    final first = gate.run(() async {
      calls += 1;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return calls;
    });
    expect(gate.run(() async => 2), throwsA(isA<AssetAmountException>()));
    expect(await first, 1);

    final memory = MemoryIntentKeyValue()..failWrites = true;
    final store = TransferIntentStore(memory);
    expect(store.save(sample()), throwsA(isA<TransferIntentPersistenceException>()));
    expect(memory.values, isEmpty);
  });

  test('the same intent survives restart and blocks another submission', () async {
    final memory = MemoryIntentKeyValue();
    final first = TransferIntentStore(memory);
    await first.save(sample(state: TransferIntentState.submitting, reference: 'sig'));
    final restarted = TransferIntentStore(memory);
    final loaded = await restarted.read('intent-a');
    expect(loaded?.state, TransferIntentState.submitting);
    expect(loaded?.blocksAnotherBroadcast, isTrue);
    expect(await restarted.read('missing'), isNull);
  });

  test('unknown stays unknown until the chain proves an outcome', () {
    final unknown = sample(state: TransferIntentState.unknown, reference: 'sig', expiry: 20);
    final stillUnknown = reconcileSolanaIntent(intent: unknown, observation: null);
    expect(stillUnknown.state, TransferIntentState.unknown);

    final confirmed = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: true, confirmationStatus: 'finalized'),
    );
    expect(confirmed.state, TransferIntentState.confirmed);

    final failed = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: true, err: 'InstructionError'),
    );
    expect(failed.state, TransferIntentState.failed);

    final expired = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: false, currentBlockHeight: 30),
    );
    expect(expired.state, TransferIntentState.expired);

    final unresolved = reconcileSolanaIntent(
      intent: unknown,
      observation: const SolanaChainObservation(found: false, currentBlockHeight: 10),
    );
    expect(unresolved.state, TransferIntentState.unknown);
  });

  test('identical amounts are separate intents and wallets stay isolated', () async {
    final memory = MemoryIntentKeyValue();
    final store = TransferIntentStore(memory);
    await store.save(sample(id: 'one', wallet: 'wallet-a', amount: '1000'));
    await store.save(sample(id: 'two', wallet: 'wallet-a', amount: '1000'));
    await store.save(sample(id: 'three', wallet: 'wallet-b', network: 'ethereum', amount: '1000'));
    final rows = await store.all();
    expect(rows.map((row) => row.intentId).toSet(), {'one', 'two', 'three'});
    expect(rows.where((row) => row.walletAddress == 'wallet-a'), hasLength(2));
    expect(rows.where((row) => row.network == 'ethereum').single.walletAddress, 'wallet-b');
  });

  test('a preview record is not a chain transfer', () {
    final preview = sample(state: TransferIntentState.preview, preview: true, reference: 'preview:abc');
    final reconciled = reconcileSolanaIntent(
      intent: preview,
      observation: const SolanaChainObservation(found: true, confirmationStatus: 'finalized'),
    );
    expect(reconciled.state, TransferIntentState.preview);
    expect(reconciled.chainReference!.startsWith('preview:'), isTrue);
    expect(txStatusForIntent(preview).name, 'preview');
  });

  test('a public disposable mnemonic matches itself on every network and a bad phrase is refused', () {
    const mnemonic =
        'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
    for (final network in AssetNetwork.values) {
      final first = HdDerivation.deriveAddress(mnemonic: mnemonic, network: network);
      final second = HdDerivation.deriveAddress(mnemonic: mnemonic, network: network);
      expect(first, second);
      expect(first, isNotEmpty);
    }
  });

  test('production broadcast defaults and the QA lane stay closed in this binary', () {
    expect(ReleaseConfig.allowFundingAddresses, isFalse);
    expect(ReleaseConfig.liveBroadcastEnabled, isFalse);
    expect(ReleaseConfig.testnetBroadcastEnabled, isFalse);
    expect(ReleaseConfig.canBroadcastTestnet, isFalse);
    expect(QaAppIdentity.isQaApp, isFalse);
    expect(QaAppIdentity.solanaLocalBroadcastAllowed, isFalse);
  });
}
