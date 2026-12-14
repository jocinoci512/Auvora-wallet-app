import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../release/qa_app_identity.dart';
import '../release/release_config.dart';
import '../search/fuzzy.dart';
import '../wallet_engine/bitcoin_receipt_confirmer.dart';
import '../wallet_engine/evm_receipt_confirmer.dart';
import '../wallet_engine/solana_receipt_confirmer.dart';
import '../wallet_engine/tron_receipt_confirmer.dart';
import 'device_transaction_journal.dart';
import 'qa_chain_history.dart';
import 'models.dart';
import '../wallet_engine/transfer_intent_store.dart';
import 'portfolio_repository.dart';

typedef PortfolioTxCompletedHandler = Future<void> Function(PortfolioTx tx);

enum AssetSort { valueDesc, nameAsc, changeDesc, balanceDesc }

class PortfolioController extends ChangeNotifier {
  PortfolioController({PortfolioRepository? repository}) : _repo = repository ?? PortfolioRepository();

  PortfolioRepository _repo;

  static const _kHideBalances = 'auvora_hide_balances_v1';
  static const _kHideZero = 'auvora_hide_zero_v1';
  static const _kFavorites = 'auvora_favorites_v1';
  static const _kPinned = 'auvora_pinned_v1';
  static const _kSort = 'auvora_asset_sort_v1';
  static const _kEmptyMode = 'auvora_empty_portfolio_v1';
  static const _kJournal = 'auvora_device_tx_journal_v1';
  static const _kHistoryFloors = 'auvora_qa_history_floor_v1';

  PortfolioSnapshot? snapshot;
  bool loading = true;
  bool refreshing = false;
  String? lastSyncError;
  bool hideBalances = false;
  bool hideZeroBalances = false;
  AssetNetwork? assetNetworkFilter;
  bool emptyMode = false;
  Set<String> favorites = {};
  Set<String> pinned = {};
  AssetSort sort = AssetSort.valueDesc;
  String assetQuery = '';
  String globalQuery = '';
  String activityQuery = '';
  TxStatus? activityStatusFilter;
  TxType? activityTypeFilter;
  AssetNetwork? activityNetworkFilter;

  final EvmReceiptConfirmer _receiptConfirmer = EvmReceiptConfirmer();
  final SolanaReceiptConfirmer _solanaReceiptConfirmer = SolanaReceiptConfirmer();
  final BitcoinReceiptConfirmer _bitcoinReceiptConfirmer = BitcoinReceiptConfirmer();
  final TronReceiptConfirmer _tronReceiptConfirmer = TronReceiptConfirmer();
  final Set<String> _activeReceiptPolls = {};
  final Set<String> _finalizedReceiptHashes = {};
  final DeviceTransactionJournal _journal = DeviceTransactionJournal();
  final Map<int, int> _historyFloors = {};
  bool historyBackfillPending = false;
  bool _historyRunning = false;
  int _historyChainCursor = 0;

  /// Optional hook for deduped completion notifications (wired from [PreferencesController]).
  PortfolioTxCompletedHandler? txCompletedHandler;

  void attachRepository(PortfolioRepository repository) {
    if (identical(_repo, repository)) return;
    _repo = repository;
  }

  Future<void> bootstrap(String? address, {Set<String>? accountAddresses}) async {
    if (accountAddresses != null && accountAddresses.isNotEmpty) {
      _knownAddresses = accountAddresses;
    }
    final prefs = await SharedPreferences.getInstance();
    hideBalances = prefs.getBool(_kHideBalances) ?? false;
    hideZeroBalances = prefs.getBool(_kHideZero) ?? false;
    emptyMode = prefs.getBool(_kEmptyMode) ?? false;
    favorites = (prefs.getStringList(_kFavorites) ?? []).toSet();
    pinned = (prefs.getStringList(_kPinned) ?? []).toSet();
    final sortName = prefs.getString(_kSort);
    sort = AssetSort.values.firstWhere(
      (s) => s.name == sortName,
      orElse: () => AssetSort.valueDesc,
    );
    _journal.replaceFromEncoded(prefs.getString(_kJournal));
    _readHistoryFloors(prefs.getString(_kHistoryFloors));

    // Cache-first paint — never block the first frame on RPC.
    final cached = await _repo.loadCached();
    if (cached != null) {
      snapshot = cached;
      loading = false;
      notifyListeners();
    } else {
      loading = true;
      notifyListeners();
    }
    // Soft refresh must never stall first paint — hard timeout + keep cache.
    try {
      await refresh(address, soft: snapshot != null, accountAddresses: _knownAddresses)
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      loading = false;
      refreshing = false;
      lastSyncError ??=
          'Network sync timed out. Your wallet is available; balances may be cached.';
      notifyListeners();
    }
  }

  /// [soft] keeps existing holdings visible while a background sync runs.
  int _refreshGeneration = 0;
  Set<String> _knownAddresses = {};

  Future<void> refresh(
    String? address, {
    bool soft = false,
    Set<String>? accountAddresses,
  }) async {
    if (accountAddresses != null && accountAddresses.isNotEmpty) {
      _knownAddresses = accountAddresses;
    }
    final refreshId = ++_refreshGeneration;
    if (!soft || snapshot == null) {
      loading = true;
    }
    refreshing = true;
    lastSyncError = null;
    notifyListeners();
    final previous = snapshot;
    try {
      final loaded = await _repo
          .load(
            walletAddress: address,
            empty: emptyMode,
            onProgress: (partial) {
              if (refreshId != _refreshGeneration) return;
              snapshot = mergeDeviceActivity(
                partial,
                previous: previous,
                accountAddresses: {
                  ..._knownAddresses,
                  if (address != null && address.isNotEmpty) address,
                },
              );
              notifyListeners();
            },
          )
          .timeout(const Duration(seconds: 18));
      if (refreshId != _refreshGeneration) return;
      final owners = {
        ..._knownAddresses,
        if (address != null && address.isNotEmpty) address,
      };
      // Keep a transfer that was recorded while this refresh was already running.
      final during = snapshot;
      var merged = mergeDeviceActivity(
        loaded,
        previous: previous,
        accountAddresses: owners,
      );
      if (during != null && !identical(during, previous)) {
        merged = mergeDeviceActivity(
          merged,
          previous: during,
          accountAddresses: owners,
        );
      }
      snapshot = _withJournal(merged, owners);
      await _persistJournal();
      if (QaAppIdentity.isQaApp && owners.isNotEmpty) {
        unawaited(_runHistoryBatches(owners, refreshId));
      }
      lastSyncError = null;
    } catch (_) {
      if (refreshId != _refreshGeneration) return;
      lastSyncError =
          'Couldn’t refresh balances. Check your connection and try again. Cached figures stay visible when available.';
      // Keep prior snapshot when soft refresh fails.
      if (snapshot == null) {
        final cached = await _repo.loadCached();
        if (cached != null && refreshId == _refreshGeneration) snapshot = cached;
      }
    } finally {
      if (refreshId != _refreshGeneration) return;
      loading = false;
      refreshing = false;
      notifyListeners();
    }
  }

  /// Shows journal records in Activity without adding a second row for the same transfer.
  void mergeIntentActivity(List<TransferIntent> intents) {
    final current = snapshot;
    if (current == null) return;
    final next = [...current.transactions];
    for (final intent in intents) {
      if (intent.preview || intent.state == TransferIntentState.preview) continue;
      AssetNetwork? network;
      for (final value in AssetNetwork.values) {
        if (value.name == intent.network) network = value;
      }
      if (network == null) continue;
      final row = PortfolioTx(
        id: 'intent:${intent.intentId}',
        type: TxType.send,
        status: txStatusForIntent(intent),
        network: network,
        assetTicker: intent.asset,
        amount: _intentAmount(intent),
        amountUsd: 0,
        timestamp: intent.updatedAt,
        from: intent.walletAddress,
        to: intent.destination,
        hash: intent.chainReference ?? 'intent:${intent.intentId}',
        note: 'Recorded transfer ${intent.state.name}',
      );
      final index = next.indexWhere(
        (tx) =>
            tx.id == row.id ||
            (intent.chainReference != null &&
                intent.chainReference!.isNotEmpty &&
                tx.hash == intent.chainReference),
      );
      if (index >= 0) {
        final existing = next[index];
        next[index] = PortfolioTx(
          id: existing.id == row.id ? row.id : existing.id,
          type: row.type,
          status: row.status,
          network: row.network,
          assetTicker: row.assetTicker,
          amount: row.amount,
          amountUsd: existing.amountUsd,
          timestamp: existing.timestamp,
          from: row.from,
          to: row.to,
          hash: row.hash,
          fee: existing.fee,
          feeAsset: existing.feeAsset,
          note: row.note,
        );
      } else {
        next.add(row);
      }
    }
    next.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    snapshot = current.copyWith(transactions: next);
    notifyListeners();
  }

  double _intentAmount(TransferIntent intent) {
    final minor = BigInt.tryParse(intent.amountMinor);
    if (minor == null) return 0;
    final decimals = switch (intent.asset) {
      'SOL' => 9,
      'BTC' => 8,
      'TRX' => 6,
      'ETH' || 'BNB' || 'POL' => 18,
      _ => null,
    };
    if (decimals == null) return 0;
    final scale = BigInt.from(10).pow(decimals);
    return minor.toDouble() / scale.toDouble();
  }

  /// Unions [previous] device txs into [loaded] by id (loaded wins on collision).
  static PortfolioSnapshot mergeDeviceActivity(
    PortfolioSnapshot loaded, {
    PortfolioSnapshot? previous,
    Set<String>? accountAddresses,
  }) {
    if (previous == null || previous.transactions.isEmpty) return loaded;
    final seen = {for (final t in loaded.transactions) t.id};
    final seenHashes = {
      for (final tx in loaded.transactions) '${tx.network.name}:${tx.hash.trim().toLowerCase()}',
    };
    final owners = accountAddresses ?? const <String>{};
    bool owned(PortfolioTx tx) {
      if (owners.isEmpty) return true;
      bool matches(String value) =>
          owners.any((owner) => owner.trim().toLowerCase() == value.trim().toLowerCase());
      return matches(tx.from) || matches(tx.to);
    }

    final extras = [
      for (final tx in previous.transactions)
        if (!seen.contains(tx.id) &&
            !seenHashes.contains('${tx.network.name}:${tx.hash.trim().toLowerCase()}') &&
            owned(tx))
          tx,
    ];
    if (extras.isEmpty) return loaded;
    final merged = [...extras, ...loaded.transactions]
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return loaded.copyWith(transactions: merged);
  }

  Future<void> setHideBalances(bool value) async {
    hideBalances = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideBalances, value);
    notifyListeners();
  }

  void setAssetNetworkFilter(AssetNetwork? value) {
    assetNetworkFilter = value;
    notifyListeners();
  }

  Future<void> setHideZero(bool value) async {
    hideZeroBalances = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideZero, value);
    notifyListeners();
  }

  Future<void> setEmptyMode(bool value) async {
    emptyMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEmptyMode, value);
    notifyListeners();
  }

  Future<void> setSort(AssetSort value) async {
    sort = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSort, value.name);
    notifyListeners();
  }

  void setAssetQuery(String q) {
    assetQuery = q;
    notifyListeners();
  }

  void setGlobalQuery(String q) {
    globalQuery = q;
    notifyListeners();
  }

  void setActivityQuery(String q) {
    activityQuery = q;
    notifyListeners();
  }

  void setActivityStatusFilter(TxStatus? status) {
    activityStatusFilter = status;
    notifyListeners();
  }

  void setActivityTypeFilter(TxType? type) {
    activityTypeFilter = type;
    notifyListeners();
  }

  void setActivityNetworkFilter(AssetNetwork? network) {
    activityNetworkFilter = network;
    notifyListeners();
  }

  void clearActivityFilters() {
    activityQuery = '';
    activityStatusFilter = null;
    activityTypeFilter = null;
    activityNetworkFilter = null;
    notifyListeners();
  }

  /// Fiat share of each non-zero holding for allocation UI.
  List<({AssetHolding asset, double pct})> get allocationSlices {
    final assets = snapshot?.nonZero ?? const <AssetHolding>[];
    final total = assets.fold<double>(0, (sum, a) => sum + a.fiatValue);
    if (total <= 0) return const [];
    return [
      for (final asset in assets)
        (asset: asset, pct: (asset.fiatValue / total) * 100),
    ]..sort((a, b) => b.pct.compareTo(a.pct));
  }

  List<PortfolioTx> get filteredTransactions {
    final txs = [...(snapshot?.transactions ?? const <PortfolioTx>[])];
    final q = activityQuery.trim().toLowerCase();
    return txs.where((tx) {
      if (activityStatusFilter != null && !tx.status.matchesActivityFilter(activityStatusFilter!)) {
        return false;
      }
      if (activityTypeFilter != null && tx.type != activityTypeFilter) return false;
      if (activityNetworkFilter != null && tx.network != activityNetworkFilter) return false;
      if (q.isEmpty) return true;
      return tx.assetTicker.toLowerCase().contains(q) ||
          tx.hash.toLowerCase().contains(q) ||
          tx.from.toLowerCase().contains(q) ||
          tx.to.toLowerCase().contains(q) ||
          tx.type.label.toLowerCase().contains(q) ||
          tx.status.label.toLowerCase().contains(q) ||
          tx.network.label.toLowerCase().contains(q) ||
          (tx.note?.toLowerCase().contains(q) ?? false);
    }).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Future<void> toggleFavorite(String id) async {
    if (favorites.contains(id)) {
      favorites.remove(id);
    } else {
      favorites.add(id);
    }
    favorites = {...favorites};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFavorites, favorites.toList());
    notifyListeners();
  }

  Future<void> togglePinned(String id) async {
    if (pinned.contains(id)) {
      pinned.remove(id);
    } else {
      pinned.add(id);
    }
    pinned = {...pinned};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kPinned, pinned.toList());
    notifyListeners();
  }

  String mask(String value) => hideBalances ? '••••••' : value;

  /// Stablecoin quotes stay precise enough that a real depeg is visible.
  String unitPrice(double v) {
    if (v > 0 && v < 2) return money(v, digits: 6);
    return money(v);
  }

  String money(double v, {int digits = 2}) {
    if (hideBalances) return '••••••';
    final fixed = v.toStringAsFixed(digits);
    final parts = fixed.split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '\$$whole.${parts[1]}';
  }

  String crypto(double v, String ticker, {int digits = 4}) {
    if (hideBalances) return '•••• $ticker';
    final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(digits);
    return '$s $ticker';
  }

  List<AssetHolding> get visibleAssets {
    final snap = snapshot;
    if (snap == null) return const [];
    var list = [...snap.assets];
    if (hideZeroBalances) {
      list = list.where((a) => a.balanceUnavailable || a.balance > 0).toList();
    }
    if (assetNetworkFilter != null) {
      list = list.where((a) => a.network == assetNetworkFilter).toList();
    }
    final q = assetQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list
          .where(
            (a) =>
                a.name.toLowerCase().contains(q) ||
                a.ticker.toLowerCase().contains(q) ||
                a.network.label.toLowerCase().contains(q),
          )
          .toList();
    }
    list.sort((a, b) {
      final ap = pinned.contains(a.id) ? 0 : 1;
      final bp = pinned.contains(b.id) ? 0 : 1;
      if (ap != bp) return ap.compareTo(bp);
      final af = favorites.contains(a.id) ? 0 : 1;
      final bf = favorites.contains(b.id) ? 0 : 1;
      if (af != bf) return af.compareTo(bf);
      switch (sort) {
        case AssetSort.valueDesc:
          return b.fiatValue.compareTo(a.fiatValue);
        case AssetSort.nameAsc:
          return a.name.compareTo(b.name);
        case AssetSort.changeDesc:
          return b.change24hPct.compareTo(a.change24hPct);
        case AssetSort.balanceDesc:
          return b.balance.compareTo(a.balance);
      }
    });
    return list;
  }

  bool get isEmptyPortfolio {
    final snap = snapshot;
    if (snap == null) return true;
    return snap.nonZero.isEmpty;
  }

  AssetHolding? assetById(String id) {
    final list = snapshot?.assets;
    if (list == null) return null;
    for (final a in list) {
      if (a.id == id) return a;
    }
    return null;
  }

  PortfolioTx? txById(String id) {
    final list = snapshot?.transactions;
    if (list != null) {
      for (final tx in list) {
        if (tx.id == id && _journal.owns(tx, _knownAddresses)) return tx;
      }
    }
    return _journal.findById(id, ownerAddresses: _knownAddresses);
  }

  /// Test hook for the addresses of the wallet currently on screen.
  void bindKnownAddresses(Set<String> addresses) {
    _knownAddresses = addresses;
  }

  PortfolioSnapshot _withJournal(PortfolioSnapshot loaded, Set<String> owners) {
    final journalView = PortfolioSnapshot(
      assets: loaded.assets,
      transactions: _journal.visibleTo(owners),
      contacts: loaded.contacts,
      trend7d: loaded.trend7d,
      change24hUsd: loaded.change24hUsd,
      change24hPct: loaded.change24hPct,
      updatedAt: loaded.updatedAt,
      isPreview: loaded.isPreview,
    );
    return mergeDeviceActivity(
      loaded,
      previous: journalView,
      accountAddresses: owners,
    );
  }

  Future<void> _persistJournal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kJournal, _journal.encode());
    await prefs.setString(
      _kHistoryFloors,
      _historyFloors.entries.map((entry) => '${entry.key}:${entry.value}').join(','),
    );
  }

  Future<void> _runHistoryBatches(Set<String> owners, int generation) async {
    if (_historyRunning || owners.isEmpty) return;
    _historyRunning = true;
    try {
      try {
        final known = await QaChainHistory.receiptsForKnownHashes(ownerAddresses: owners)
            .timeout(const Duration(seconds: 8));
        if (generation == _refreshGeneration && known.isNotEmpty) {
          for (final record in known) {
            _journal.remember(record);
          }
          final current = snapshot;
          if (current != null) {
            snapshot = _withJournal(current, owners);
            notifyListeners();
          }
          await _persistJournal();
        }
      } catch (_) {
        // The ledger may be gone. Leave Activity empty rather than invent a receipt.
      }
      const chainIds = [31337, 97, 80002];
      for (var batch = 0; batch < 4; batch++) {
        if (generation != _refreshGeneration) return;
        final chainId = chainIds[_historyChainCursor % chainIds.length];
        _historyChainCursor += 1;
        final nextFloors = <int, int>{};
        List<DeviceTxRecord> recovered;
        try {
          recovered = await QaChainHistory.recentTransfers(
            ownerAddresses: owners,
            floors: _historyFloors,
            nextFloors: nextFloors,
            onlyChainId: chainId,
          ).timeout(const Duration(seconds: 6));
        } catch (_) {
          return;
        }
        if (generation != _refreshGeneration) return;
        final progressed = nextFloors.isNotEmpty || recovered.isNotEmpty;
        if (!progressed) continue;
        _historyFloors.addAll(nextFloors);
        historyBackfillPending = _historyFloors.values.any((floor) => floor > 0);
        for (final record in recovered) {
          _journal.remember(record);
        }
        final current = snapshot;
        if (current != null) {
          snapshot = _withJournal(current, owners);
          notifyListeners();
        }
        await _persistJournal();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    } finally {
      _historyRunning = false;
    }
  }

  void _readHistoryFloors(String? raw) {
    _historyFloors.clear();
    if (raw == null || raw.isEmpty) return;
    for (final part in raw.split(',')) {
      final bits = part.split(':');
      if (bits.length != 2) continue;
      final chain = int.tryParse(bits[0]);
      final floor = int.tryParse(bits[1]);
      if (chain == null || floor == null) continue;
      _historyFloors[chain] = floor;
    }
    historyBackfillPending = _historyFloors.values.any((floor) => floor > 0);
  }

  void _rememberTx(
    PortfolioTx tx, {
    String? walletId,
    String? accountId,
    String? chainIdentity,
    String? tokenContract,
    String? outputIdentity,
  }) {
    _journal.remember(
      DeviceTxRecord(
        walletId: walletId ?? '',
        accountId: accountId ?? '',
        chainIdentity: chainIdentity ?? tx.network.name,
        tokenContract: tokenContract,
        outputIdentity: outputIdentity,
        tx: tx,
      ),
    );
  }

  /// Records an outgoing transfer locally and deducts available balance.
  Future<PortfolioTx> recordOutgoingSend({
    required AssetHolding asset,
    required String to,
    required String from,
    required double amount,
    required double feeCrypto,
    required String feeAsset,
  }) async {
    final snap = snapshot;
    if (snap == null) {
      throw StateError('Portfolio not loaded');
    }
    final id = 'local-${DateTime.now().millisecondsSinceEpoch}';
    final hash =
        '0x${id.hashCode.toRadixString(16).padLeft(8, '0')}${amount.hashCode.toRadixString(16).padLeft(8, '0')}${to.hashCode.abs().toRadixString(16)}';
    final tx = PortfolioTx(
      id: id,
      type: TxType.send,
      status: TxStatus.pending,
      network: asset.network,
      assetTicker: asset.ticker,
      amount: amount,
      amountUsd: amount * asset.priceUsd,
      timestamp: DateTime.now(),
      from: from,
      to: to,
      hash: hash,
      fee: feeCrypto,
      feeAsset: feeAsset,
      note: 'Submitted from this device',
    );

    final assets = snap.assets.map((a) {
      if (a.id != asset.id) return a;
      return a.copyWith(balance: (a.balance - amount).clamp(0, double.infinity));
    }).toList();

    snapshot = PortfolioSnapshot(
      assets: assets,
      transactions: [tx, ...snap.transactions],
      contacts: snap.contacts,
      trend7d: snap.trend7d,
      change24hUsd: snap.change24hUsd,
      change24hPct: snap.change24hPct,
      updatedAt: DateTime.now(),
      isPreview: snap.isPreview,
      offline: snap.offline,
      priceError: snap.priceError,
      syncDelayed: snap.syncDelayed,
    );
    notifyListeners();
    await _persistSnapshot();

    // Preview-only sends auto-complete; live EVM uses receipt polling.
    if (!ReleaseConfig.canBroadcastTestnet) {
      Future<void>.delayed(const Duration(seconds: 3), () {
        // ignore: discarded_futures
        finalizeTxStatus(id, TxStatus.completed);
      });
    }
    return tx;
  }

  /// Polls chain receipts for pending live EVM / Solana transactions (resume on cold start).
  Future<void> resumePendingEvmReceipts({PortfolioTxCompletedHandler? onCompleted}) async {
    final snap = snapshot;
    if (snap == null) return;
    for (final tx in snap.transactions) {
      if (!_isAwaitingReceipt(tx)) continue;
      if (SolanaReceiptConfirmer.isLiveSolanaSignature(tx.hash)) {
        // ignore: discarded_futures
        confirmLiveSolanaTransaction(txId: tx.id, onCompleted: onCompleted);
      } else if (BitcoinReceiptConfirmer.isLiveBitcoinTxid(tx.hash)) {
        // ignore: discarded_futures
        confirmLiveBitcoinTransaction(txId: tx.id, onCompleted: onCompleted);
      } else if (TronReceiptConfirmer.isLiveTronTxid(tx.hash)) {
        // ignore: discarded_futures
        confirmLiveTronTransaction(txId: tx.id, onCompleted: onCompleted);
      } else {
        // ignore: discarded_futures
        confirmLiveEvmTransaction(txId: tx.id, onCompleted: onCompleted);
      }
    }
    for (final tx in snap.transactions) {
      if (tx.status != TxStatus.completed) continue;
      if (EvmReceiptConfirmer.isLiveEvmTxHash(tx.hash) ||
          SolanaReceiptConfirmer.isLiveSolanaSignature(tx.hash) ||
          BitcoinReceiptConfirmer.isLiveBitcoinTxid(tx.hash) ||
          TronReceiptConfirmer.isLiveTronTxid(tx.hash)) {
        await txCompletedHandler?.call(tx);
      }
    }
  }

  bool _isAwaitingReceipt(PortfolioTx tx) {
    if (tx.status != TxStatus.pending && tx.status != TxStatus.confirming) return false;
    return EvmReceiptConfirmer.isLiveEvmTxHash(tx.hash) ||
        SolanaReceiptConfirmer.isLiveSolanaSignature(tx.hash) ||
        BitcoinReceiptConfirmer.isLiveBitcoinTxid(tx.hash) ||
        TronReceiptConfirmer.isLiveTronTxid(tx.hash);
  }

  /// Bounded receipt polling — never rebroadcasts.
  Future<void> confirmLiveEvmTransaction({
    required String txId,
    PortfolioTxCompletedHandler? onCompleted,
  }) async {
    final tx = txById(txId);
    if (tx == null || !_isAwaitingReceipt(tx)) return;
    if (!EvmReceiptConfirmer.isLiveEvmTxHash(tx.hash)) return;
    final hashKey = tx.hash.toLowerCase();
    if (_finalizedReceiptHashes.contains(hashKey)) return;
    if (_activeReceiptPolls.contains(txId)) return;
    _activeReceiptPolls.add(txId);

    try {
      if (tx.status == TxStatus.pending) {
        await finalizeTxStatus(txId, TxStatus.confirming);
      }
      final chain = EvmReceiptConfirmer.chainForNetwork(tx.network);
      final receipt = await _receiptConfirmer.pollUntilFinal(
        chain: chain,
        txHash: tx.hash,
        isCancelled: () {
          final current = txById(txId);
          return current == null ||
              current.status == TxStatus.completed ||
              current.status == TxStatus.failed;
        },
      );
      if (receipt == null) {
        // Timeout — leave pending/confirming; resume on next app open.
        return;
      }
      final status = receipt.success ? TxStatus.completed : TxStatus.failed;
      final finalized = await finalizeTxFromReceipt(
        txId: txId,
        status: status,
        receipt: receipt,
      );
      if (status == TxStatus.completed && finalized != null) {
        _finalizedReceiptHashes.add(hashKey);
        await txCompletedHandler?.call(finalized);
        await onCompleted?.call(finalized);
      }
    } finally {
      _activeReceiptPolls.remove(txId);
    }
  }

  /// Bounded Solana signature confirmation — never rebroadcasts.
  Future<void> confirmLiveSolanaTransaction({
    required String txId,
    PortfolioTxCompletedHandler? onCompleted,
  }) async {
    final tx = txById(txId);
    if (tx == null || !_isAwaitingReceipt(tx)) return;
    if (!SolanaReceiptConfirmer.isLiveSolanaSignature(tx.hash)) return;
    final hashKey = tx.hash;
    if (_finalizedReceiptHashes.contains(hashKey)) return;
    if (_activeReceiptPolls.contains(txId)) return;
    _activeReceiptPolls.add(txId);

    try {
      if (tx.status == TxStatus.pending) {
        await finalizeTxStatus(txId, TxStatus.confirming);
      }
      final receipt = await _solanaReceiptConfirmer.pollUntilFinal(
        signature: tx.hash,
        isCancelled: () {
          final current = txById(txId);
          return current == null ||
              current.status == TxStatus.completed ||
              current.status == TxStatus.failed;
        },
      );
      if (receipt == null) return;
      final status = receipt.success ? TxStatus.completed : TxStatus.failed;
      final finalized = await finalizeTxFromSolanaReceipt(
        txId: txId,
        status: status,
        receipt: receipt,
      );
      if (status == TxStatus.completed && finalized != null) {
        _finalizedReceiptHashes.add(hashKey);
        await txCompletedHandler?.call(finalized);
        await onCompleted?.call(finalized);
      }
    } finally {
      _activeReceiptPolls.remove(txId);
    }
  }

  /// Bounded Bitcoin confirmation polling.
  Future<void> confirmLiveBitcoinTransaction({
    required String txId,
    PortfolioTxCompletedHandler? onCompleted,
  }) async {
    final tx = txById(txId);
    if (tx == null || !_isAwaitingReceipt(tx)) return;
    if (!BitcoinReceiptConfirmer.isLiveBitcoinTxid(tx.hash)) return;
    final hashKey = tx.hash.toLowerCase();
    if (_finalizedReceiptHashes.contains(hashKey)) return;
    if (_activeReceiptPolls.contains(txId)) return;
    _activeReceiptPolls.add(txId);

    try {
      if (tx.status == TxStatus.pending) {
        await finalizeTxStatus(txId, TxStatus.confirming);
      }
      final receipt = await _bitcoinReceiptConfirmer.pollUntilFinal(
        txid: tx.hash,
        isCancelled: () {
          final current = txById(txId);
          return current == null ||
              current.status == TxStatus.completed ||
              current.status == TxStatus.failed;
        },
      );
      if (receipt == null) return;
      final status = receipt.success ? TxStatus.completed : TxStatus.failed;
      final finalized = await finalizeTxFromBitcoinReceipt(
        txId: txId,
        status: status,
        receipt: receipt,
      );
      if (status == TxStatus.completed && finalized != null) {
        _finalizedReceiptHashes.add(hashKey);
        await txCompletedHandler?.call(finalized);
        await onCompleted?.call(finalized);
      }
    } finally {
      _activeReceiptPolls.remove(txId);
    }
  }

  /// Bounded Tron confirmation polling.
  Future<void> confirmLiveTronTransaction({
    required String txId,
    PortfolioTxCompletedHandler? onCompleted,
  }) async {
    final tx = txById(txId);
    if (tx == null || !_isAwaitingReceipt(tx)) return;
    if (!TronReceiptConfirmer.isLiveTronTxid(tx.hash)) return;
    final hashKey = tx.hash.toLowerCase();
    if (_finalizedReceiptHashes.contains(hashKey)) return;
    if (_activeReceiptPolls.contains(txId)) return;
    _activeReceiptPolls.add(txId);

    try {
      if (tx.status == TxStatus.pending) {
        await finalizeTxStatus(txId, TxStatus.confirming);
      }
      final receipt = await _tronReceiptConfirmer.pollUntilFinal(
        txid: tx.hash,
        isCancelled: () {
          final current = txById(txId);
          return current == null ||
              current.status == TxStatus.completed ||
              current.status == TxStatus.failed;
        },
      );
      if (receipt == null) return;
      final status = receipt.success ? TxStatus.completed : TxStatus.failed;
      final finalized = await finalizeTxFromTronReceipt(
        txId: txId,
        status: status,
        receipt: receipt,
      );
      if (status == TxStatus.completed && finalized != null) {
        _finalizedReceiptHashes.add(hashKey);
        await txCompletedHandler?.call(finalized);
        await onCompleted?.call(finalized);
      }
    } finally {
      _activeReceiptPolls.remove(txId);
    }
  }

  Future<PortfolioTx?> finalizeTxFromBitcoinReceipt({
    required String txId,
    required TxStatus status,
    required BitcoinTransactionReceipt receipt,
  }) async {
    final snap = snapshot;
    if (snap == null) return null;
    PortfolioTx? updated;
    final txs = snap.transactions.map((t) {
      if (t.id != txId) return t;
      updated = t.copyWith(
        status: status,
        blockNumber: receipt.blockHeight,
        confirmedAt: DateTime.now(),
        note: status == TxStatus.failed
            ? 'This transfer could not be completed on-chain.'
            : t.note,
      );
      return updated!;
    }).toList();
    snapshot = PortfolioSnapshot(
      assets: snap.assets,
      transactions: txs,
      contacts: snap.contacts,
      trend7d: snap.trend7d,
      change24hUsd: snap.change24hUsd,
      change24hPct: snap.change24hPct,
      updatedAt: DateTime.now(),
      isPreview: snap.isPreview,
      offline: snap.offline,
      priceError: snap.priceError,
      syncDelayed: snap.syncDelayed,
    );
    notifyListeners();
    await _persistSnapshot();
    return updated;
  }

  Future<PortfolioTx?> finalizeTxFromTronReceipt({
    required String txId,
    required TxStatus status,
    required TronTransactionReceipt receipt,
  }) async {
    final snap = snapshot;
    if (snap == null) return null;
    PortfolioTx? updated;
    final txs = snap.transactions.map((t) {
      if (t.id != txId) return t;
      updated = t.copyWith(
        status: status,
        fee: receipt.feeTrx,
        feeAsset: receipt.feeAssetLabel,
        blockNumber: receipt.blockNumber,
        confirmedAt: DateTime.now(),
        note: status == TxStatus.failed
            ? 'This transfer could not be completed on-chain.'
            : t.note,
      );
      return updated!;
    }).toList();
    snapshot = PortfolioSnapshot(
      assets: snap.assets,
      transactions: txs,
      contacts: snap.contacts,
      trend7d: snap.trend7d,
      change24hUsd: snap.change24hUsd,
      change24hPct: snap.change24hPct,
      updatedAt: DateTime.now(),
      isPreview: snap.isPreview,
      offline: snap.offline,
      priceError: snap.priceError,
      syncDelayed: snap.syncDelayed,
    );
    notifyListeners();
    await _persistSnapshot();
    return updated;
  }

  Future<PortfolioTx?> finalizeTxFromReceipt({
    required String txId,
    required TxStatus status,
    required EvmTransactionReceipt receipt,
  }) async {
    final snap = snapshot;
    if (snap == null) return null;
    PortfolioTx? updated;
    final txs = snap.transactions.map((t) {
      if (t.id != txId) return t;
      updated = t.copyWith(
        status: status,
        fee: receipt.feeNative,
        feeAsset: receipt.feeAssetLabel,
        blockNumber: receipt.blockNumber,
        confirmedAt: DateTime.now(),
        note: status == TxStatus.failed
            ? 'This transfer could not be completed on-chain.'
            : t.note,
      );
      return updated!;
    }).toList();
    snapshot = PortfolioSnapshot(
      assets: snap.assets,
      transactions: txs,
      contacts: snap.contacts,
      trend7d: snap.trend7d,
      change24hUsd: snap.change24hUsd,
      change24hPct: snap.change24hPct,
      updatedAt: DateTime.now(),
      isPreview: snap.isPreview,
      offline: snap.offline,
      priceError: snap.priceError,
      syncDelayed: snap.syncDelayed,
    );
    notifyListeners();
    await _persistSnapshot();
    return updated;
  }

  Future<PortfolioTx?> finalizeTxFromSolanaReceipt({
    required String txId,
    required TxStatus status,
    required SolanaTransactionReceipt receipt,
  }) async {
    final snap = snapshot;
    if (snap == null) return null;
    PortfolioTx? updated;
    final txs = snap.transactions.map((t) {
      if (t.id != txId) return t;
      updated = t.copyWith(
        status: status,
        fee: receipt.feeNative,
        feeAsset: receipt.feeAssetLabel,
        blockNumber: receipt.slot,
        confirmedAt: DateTime.now(),
        note: status == TxStatus.failed
            ? 'This transfer could not be completed on-chain.'
            : t.note,
      );
      return updated!;
    }).toList();
    snapshot = PortfolioSnapshot(
      assets: snap.assets,
      transactions: txs,
      contacts: snap.contacts,
      trend7d: snap.trend7d,
      change24hUsd: snap.change24hUsd,
      change24hPct: snap.change24hPct,
      updatedAt: DateTime.now(),
      isPreview: snap.isPreview,
      offline: snap.offline,
      priceError: snap.priceError,
      syncDelayed: snap.syncDelayed,
    );
    notifyListeners();
    await _persistSnapshot();
    return updated;
  }

  Future<void> finalizeTxStatus(String id, TxStatus status) async {
    final snap = snapshot;
    if (snap == null) return;
    final txs = snap.transactions.map((t) {
      if (t.id != id) return t;
      return t.copyWith(status: status);
    }).toList();
    snapshot = PortfolioSnapshot(
      assets: snap.assets,
      transactions: txs,
      contacts: snap.contacts,
      trend7d: snap.trend7d,
      change24hUsd: snap.change24hUsd,
      change24hPct: snap.change24hPct,
      updatedAt: DateTime.now(),
      isPreview: snap.isPreview,
      offline: snap.offline,
      priceError: snap.priceError,
      syncDelayed: snap.syncDelayed,
    );
    notifyListeners();
    await _persistSnapshot();
    for (final tx in txs) {
      if (tx.id == id) _rememberTx(tx);
    }
    await _persistJournal();
  }

  /// Records a device-originated tx immediately and persists so sync cannot wipe it.
  Future<void> applyLocalSnapshot({
    required List<AssetHolding> assets,
    required PortfolioTx prependTx,
    String? walletId,
    String? accountId,
    String? chainIdentity,
    String? tokenContract,
    String? outputIdentity,
  }) async {
    final snap = snapshot;
    if (snap == null) {
      snapshot = PortfolioSnapshot(
        assets: assets,
        transactions: [prependTx],
        contacts: const [],
        trend7d: const [0, 0, 0, 0, 0, 0, 0],
        change24hUsd: 0,
        change24hPct: 0,
        updatedAt: DateTime.now(),
        isPreview: true,
      );
    } else {
      snapshot = PortfolioSnapshot(
        assets: assets,
        transactions: [prependTx, ...snap.transactions],
        contacts: snap.contacts,
        trend7d: snap.trend7d,
        change24hUsd: snap.change24hUsd,
        change24hPct: snap.change24hPct,
        updatedAt: DateTime.now(),
        isPreview: snap.isPreview,
        offline: snap.offline,
        priceError: snap.priceError,
        syncDelayed: snap.syncDelayed,
      );
    }
    notifyListeners();
    await _persistSnapshot();
    _rememberTx(
      prependTx,
      walletId: walletId,
      accountId: accountId,
      chainIdentity: chainIdentity,
      tokenContract: tokenContract,
      outputIdentity: outputIdentity,
    );
    await _persistJournal();
  }

  Future<void> _persistSnapshot() async {
    final snap = snapshot;
    if (snap == null) return;
    await _repo.persist(snap);
  }

  List<Object> get searchResults {
    final snap = snapshot;
    if (snap == null) return const [];
    final q = globalQuery.trim();
    if (q.isEmpty) return const [];
    final out = <Object>[];
    for (final a in snap.assets) {
      if (fuzzyMatchesAny(q, [a.name, a.ticker])) out.add(a);
    }
    for (final n in AssetNetwork.values) {
      if (fuzzyMatchesAny(q, [n.label, n.short])) out.add(n);
    }
    for (final t in snap.transactions) {
      if (fuzzyMatchesAny(q, [t.assetTicker, t.hash, t.type.label, t.status.label])) {
        out.add(t);
      }
    }
    for (final c in snap.contacts) {
      if (fuzzyMatchesAny(q, [c.name, c.address])) out.add(c);
    }
    return out;
  }
}
