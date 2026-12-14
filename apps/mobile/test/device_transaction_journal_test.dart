import 'package:auvora_wallet/portfolio/device_transaction_journal.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/portfolio/portfolio_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const from = '0x9858effd232b4033e47d90003d41ec34ecaeda94';
  const other = '0x3087549d2da4b6d1f959e7d2a3784c8382560ebb';

  PortfolioTx sample({String id = 'intent-1'}) {
    return PortfolioTx(
      id: id,
      type: TxType.send,
      status: TxStatus.pending,
      network: AssetNetwork.ethereum,
      assetTicker: 'ETH',
      amount: 0.001,
      amountUsd: 0,
      timestamp: DateTime.utc(2026, 12, 14),
      from: from,
      to: '0x70997970c51812dc3a010c7d01b50e0d17dc79c8',
      hash: '0x5e844454fb534c78bcced590d4b419ea740d0b621dda428a28aba2b670232bc8',
    );
  }

  PortfolioSnapshot snap(List<PortfolioTx> txs) {
    return PortfolioSnapshot(
      assets: const [],
      transactions: txs,
      contacts: const [],
      trend7d: const [0],
      change24hUsd: 0,
      change24hPct: 0,
      updatedAt: DateTime.utc(2026, 12, 14),
      isPreview: false,
    );
  }

  test('a refresh between submit and details does not drop the journal record', () {
    final journal = DeviceTransactionJournal();
    final sent = sample();
    journal.remember(
      DeviceTxRecord(walletId: from, chainIdentity: 'chain:31337', tx: sent),
    );
    final loaded = snap(const []);
    final during = snap([sent]);
    final merged = PortfolioController.mergeDeviceActivity(
      loaded,
      previous: during,
      accountAddresses: {from.toUpperCase()},
    );
    expect(merged.transactions.map((tx) => tx.id), contains(sent.id));
    expect(journal.findById(sent.id, ownerAddresses: {from.toUpperCase()})?.hash, sent.hash);
    expect(journal.findById(sent.id, ownerAddresses: {other}), isNull);
  });

  test('recovered receipts stay with the owning wallet and are not duplicated', () {
    final journal = DeviceTransactionJournal();
    journal.recoverKnownEvidence({other});
    expect(journal.visibleTo({other}), isEmpty);
    journal.recoverKnownEvidence({from});
    final visible = journal.visibleTo({from});
    expect(visible, hasLength(3));
    journal.recoverKnownEvidence({from});
    expect(journal.visibleTo({from}), hasLength(3));
  });
}
