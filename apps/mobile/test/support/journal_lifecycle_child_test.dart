import 'dart:io';

import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// Spawned by the journal interruption test and killed after the durable write.
/// A normal suite run has no phase, so this test does nothing.
void main() {
  test('journal lifecycle child', () async {
    final directory = Platform.environment['AUVORA_JOURNAL_DIR'];
    final phase = Platform.environment['AUVORA_JOURNAL_PHASE'];
    if (directory == null || phase == null || phase.isEmpty) return;

    final store = TransferIntentStore(FileIntentKeyValue(Directory(directory)));
    final hash = '0x${'ab' * 32}';
    final intent = TransferIntent(
      intentId: 'process-intent',
      walletAddress: 'wallet-a',
      network: 'ethereum',
      asset: 'ETH',
      destination: '0x70997970C51812dc3A010C7d01b50e0d17dc79C8',
      amountMinor: '1',
      state: switch (phase) {
        'before-submit' => TransferIntentState.signed,
        'after-submit' => TransferIntentState.submitting,
        'before-receipt' => TransferIntentState.submitted,
        _ => throw StateError('Unknown journal phase.'),
      },
      chainReference: phase == 'before-submit' ? null : hash,
      blockchainIdentity: 'chain:31337',
      sequence: switch (phase) {
        'before-submit' => 7,
        'after-submit' => 8,
        _ => 9,
      },
      updatedAt: DateTime.utc(2026, 12, 12),
    );
    await store.save(intent);
    File('${directory}${Platform.pathSeparator}$phase.ready').writeAsStringSync('ready');
    await Future<void>.delayed(const Duration(minutes: 5));
    final current = await store.read('process-intent');
    if (current != null) {
      await store.save(current.copyWith(state: TransferIntentState.confirmed));
    }
  });
}
