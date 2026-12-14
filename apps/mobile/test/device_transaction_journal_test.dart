import 'package:auvora_wallet/portfolio/device_transaction_journal.dart';
import 'package:auvora_wallet/portfolio/qa_chain_history.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/portfolio/portfolio_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  const from = '0x9858effd232b4033e47d90003d41ec34ecaeda94';
  const other = '0x3087549d2da4b6d1f959e7d2a3784c8382560ebb';
  const hash = '0x5e844454fb534c78bcced590d4b419ea740d0b621dda428a28aba2b670232bc8';

  PortfolioTx sample({
    String id = 'intent-1',
    TxStatus status = TxStatus.pending,
    int? blockNumber,
    DateTime? confirmedAt,
    DateTime? timestamp,
  }) {
    return PortfolioTx(
      id: id,
      type: TxType.send,
      status: status,
      network: AssetNetwork.ethereum,
      assetTicker: 'ETH',
      amount: 0.001,
      amountUsd: 0,
      timestamp: timestamp ?? DateTime.utc(2026, 12, 14, 1),
      from: from,
      to: '0x70997970c51812dc3a010c7d01b50e0d17dc79c8',
      hash: hash,
      blockNumber: blockNumber,
      confirmedAt: confirmedAt,
    );
  }

  DeviceTxRecord record(PortfolioTx tx) {
    return DeviceTxRecord(
      walletId: 'wallet-2',
      accountId: 'account-1',
      chainIdentity: 'chain:31337',
      tx: tx,
    );
  }

  test('dedup keeps the original details id and a weaker record cannot replace it', () {
    final journal = DeviceTransactionJournal();
    final original = sample();
    journal.remember(record(original));
    journal.remember(
      record(
        sample(
          id: 'chain:$hash',
          status: TxStatus.completed,
          blockNumber: 23906,
          confirmedAt: DateTime.utc(2026, 12, 14, 2),
          timestamp: DateTime.utc(2026, 12, 14, 2),
        ),
      ),
    );
    final opened = journal.findById('intent-1', ownerAddresses: {from.toUpperCase()});
    expect(opened?.id, 'intent-1');
    expect(opened?.blockNumber, 23906);
    expect(journal.findById('chain:$hash', ownerAddresses: {from})?.id, 'intent-1');

    journal.remember(record(sample(id: 'later-pending')));
    expect(
      journal.findById('intent-1', ownerAddresses: {from})?.blockNumber,
      23906,
    );
    expect(journal.findById('intent-1', ownerAddresses: {other}), isNull);
  });

  test('Tron addresses stay case-sensitive and the journal survives a restart', () {
    final journal = DeviceTransactionJournal();
    final tron = PortfolioTx(
      id: 'tron-1',
      type: TxType.send,
      status: TxStatus.pending,
      network: AssetNetwork.tron,
      assetTicker: 'TRX',
      amount: 1,
      amountUsd: 0,
      timestamp: DateTime.utc(2026, 12, 14),
      from: 'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH',
      to: 'TNGL2RKJxvd1oNuHd5hDnj2V9YVSnySCmS',
      hash: 'aa' * 32,
    );
    journal.remember(
      DeviceTxRecord(
        walletId: 'wallet-2',
        accountId: 'account-1',
        chainIdentity: 'tron:local',
        tx: tron,
      ),
    );
    expect(
      journal.findById('tron-1', ownerAddresses: {'tuezsdksoDHQMeZwihtdoBiN46zxhGWYdH'}),
      isNull,
    );
    final restored = DeviceTransactionJournal()..replaceFromEncoded(journal.encode());
    expect(
      restored.findById('tron-1', ownerAddresses: {'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH'})?.id,
      'tron-1',
    );
  });

  test('an unread block does not move the history checkpoint past it', () {
    expect(
      floorAfterUnreadHeight(frontier: 100, unreadHeight: 100, previousFloor: 116),
      116,
    );
    expect(
      floorAfterUnreadHeight(frontier: 100, unreadHeight: 90, previousFloor: 116),
      91,
    );
  });

  test('controller refresh and wallet switch keep the send-result link', () async {
    final controller = PortfolioController();
    final sent = sample();
    controller.bindKnownAddresses({from});
    await controller.applyLocalSnapshot(
      assets: const [],
      prependTx: sent,
      walletId: 'wallet-2',
      accountId: 'account-1',
      chainIdentity: 'chain:31337',
    );
    expect(controller.txById(sent.id)?.hash, hash);

    await controller.refresh(from, accountAddresses: {from});
    expect(controller.txById(sent.id)?.id, sent.id);

    controller.bindKnownAddresses({other});
    expect(controller.txById(sent.id), isNull);

    controller.bindKnownAddresses({from});
    expect(controller.txById(sent.id)?.id, sent.id);
  });
}
