import 'package:flutter/foundation.dart';

enum TxType {
  send,
  receive,
  swap,
  buy,
  sell,
  bridge,
  stake,
  unstake;

  String get label {
    switch (this) {
      case TxType.send:
        return 'Sent';
      case TxType.receive:
        return 'Received';
      case TxType.swap:
        return 'Swapped';
      case TxType.buy:
        return 'Bought';
      case TxType.sell:
        return 'Sold';
      case TxType.bridge:
        return 'Bridged';
      case TxType.stake:
        return 'Staked';
      case TxType.unstake:
        return 'Unstaked';
    }
  }
}

enum TxStatus {
  pending,
  confirming,
  completed,
  failed,
  cancelled,
  /// Local review only. Not a blockchain transaction.
  preview,
  /// The device does not know whether a previous submission was accepted.
  unknown,
  /// A signed transaction expired before it was accepted.
  expired;

  String get label {
    switch (this) {
      case TxStatus.pending:
        return 'Pending';
      case TxStatus.confirming:
        return 'Confirming';
      case TxStatus.completed:
        return 'Completed';
      case TxStatus.failed:
        return 'Failed';
      case TxStatus.cancelled:
        return 'Cancelled';
      case TxStatus.preview:
        return 'Preview';
      case TxStatus.unknown:
        return 'Unknown';
      case TxStatus.expired:
        return 'Expired';
    }
  }

  /// Activity filter: "Pending" includes in-flight confirmation.
  bool matchesActivityFilter(TxStatus filter) {
    if (filter == TxStatus.pending) {
      return this == TxStatus.pending || this == TxStatus.confirming;
    }
    if (filter == TxStatus.preview) {
      return this == TxStatus.preview;
    }
    return this == filter;
  }
}

enum AssetNetwork {
  ethereum,
  bitcoin,
  solana,
  bnbSmartChain,
  tron,
  polygon;

  String get label {
    switch (this) {
      case AssetNetwork.ethereum:
        return 'Ethereum';
      case AssetNetwork.bitcoin:
        return 'Bitcoin';
      case AssetNetwork.solana:
        return 'Solana';
      case AssetNetwork.bnbSmartChain:
        return 'BNB Smart Chain';
      case AssetNetwork.tron:
        return 'Tron';
      case AssetNetwork.polygon:
        return 'Polygon';
    }
  }

  String get short {
    switch (this) {
      case AssetNetwork.ethereum:
        return 'ETH';
      case AssetNetwork.bitcoin:
        return 'BTC';
      case AssetNetwork.solana:
        return 'SOL';
      case AssetNetwork.bnbSmartChain:
        return 'BNB';
      case AssetNetwork.tron:
        return 'TRX';
      case AssetNetwork.polygon:
        return 'POL';
    }
  }
}

@immutable
class AssetHolding {
  const AssetHolding({
    required this.id,
    required this.name,
    required this.ticker,
    required this.network,
    required this.balance,
    required this.priceUsd,
    required this.change24hPct,
    required this.color,
    this.sparkline = const [],
    this.balanceUnavailable = false,
    this.marketValueExcluded = false,
    this.balanceAsOf,
  });

  final String id;
  final String name;
  final String ticker;
  final AssetNetwork network;
  final double balance;
  final double priceUsd;
  final double change24hPct;
  final int color;
  final List<double> sparkline;

  /// True when the latest RPC refresh failed — [balance] is last-known (may be 0
  /// only if never successfully fetched). Never treat this as a confirmed zero.
  final bool balanceUnavailable;

  /// Local test assets must not be valued as real holdings.
  final bool marketValueExcluded;

  /// When this balance was last confirmed. Null means it has not been refreshed.
  final DateTime? balanceAsOf;

  double get fiatValue => marketValueExcluded ? 0 : balance * priceUsd;

  AssetHolding copyWith({
    String? name,
    double? balance,
    double? priceUsd,
    double? change24hPct,
    bool? balanceUnavailable,
    bool? marketValueExcluded,
    DateTime? balanceAsOf,
    List<double>? sparkline,
  }) {
    return AssetHolding(
      id: id,
      name: name ?? this.name,
      ticker: ticker,
      network: network,
      balance: balance ?? this.balance,
      priceUsd: priceUsd ?? this.priceUsd,
      change24hPct: change24hPct ?? this.change24hPct,
      color: color,
      sparkline: sparkline ?? this.sparkline,
      balanceUnavailable: balanceUnavailable ?? this.balanceUnavailable,
      marketValueExcluded: marketValueExcluded ?? this.marketValueExcluded,
      balanceAsOf: balanceAsOf ?? this.balanceAsOf,
    );
  }
}

@immutable
class PortfolioTx {
  const PortfolioTx({
    required this.id,
    required this.type,
    required this.status,
    required this.network,
    required this.assetTicker,
    required this.amount,
    required this.amountUsd,
    required this.timestamp,
    required this.from,
    required this.to,
    required this.hash,
    this.fee,
    this.feeAsset,
    this.note,
    this.blockNumber,
    this.confirmedAt,
  });

  final String id;
  final TxType type;
  final TxStatus status;
  final AssetNetwork network;
  final String assetTicker;
  final double amount;
  final double amountUsd;
  final DateTime timestamp;
  final String from;
  final String to;
  final String hash;
  final double? fee;
  final String? feeAsset;
  final String? note;
  final int? blockNumber;
  final DateTime? confirmedAt;

  PortfolioTx copyWith({
    TxType? type,
    TxStatus? status,
    double? amount,
    double? amountUsd,
    DateTime? timestamp,
    String? from,
    String? to,
    String? hash,
    double? fee,
    String? feeAsset,
    String? note,
    int? blockNumber,
    DateTime? confirmedAt,
  }) {
    return PortfolioTx(
      id: id,
      type: type ?? this.type,
      status: status ?? this.status,
      network: network,
      assetTicker: assetTicker,
      amount: amount ?? this.amount,
      amountUsd: amountUsd ?? this.amountUsd,
      timestamp: timestamp ?? this.timestamp,
      from: from ?? this.from,
      to: to ?? this.to,
      hash: hash ?? this.hash,
      fee: fee ?? this.fee,
      feeAsset: feeAsset ?? this.feeAsset,
      note: note ?? this.note,
      blockNumber: blockNumber ?? this.blockNumber,
      confirmedAt: confirmedAt ?? this.confirmedAt,
    );
  }
}

@immutable
class AddressContact {
  const AddressContact({
    required this.id,
    required this.name,
    required this.address,
    required this.network,
  });

  final String id;
  final String name;
  final String address;
  final AssetNetwork network;
}

@immutable
class PortfolioSnapshot {
  const PortfolioSnapshot({
    required this.assets,
    required this.transactions,
    required this.contacts,
    required this.trend7d,
    required this.change24hUsd,
    required this.change24hPct,
    required this.updatedAt,
    required this.isPreview,
    this.offline = false,
    this.priceError = false,
    this.syncDelayed = false,
    this.fromCache = false,
    this.failedChains = const [],
  });

  final List<AssetHolding> assets;
  final List<PortfolioTx> transactions;
  final List<AddressContact> contacts;
  final List<double> trend7d;
  final double change24hUsd;
  final double change24hPct;
  final DateTime updatedAt;
  final bool isPreview;
  final bool offline;
  final bool priceError;
  final bool syncDelayed;
  final bool fromCache;
  final List<String> failedChains;

  double get totalUsd => assets.fold(0, (s, a) => s + a.fiatValue);

  List<AssetHolding> get nonZero => assets.where((a) => a.balance > 0).toList();

  String get cacheAgeLabel {
    final age = DateTime.now().difference(updatedAt);
    if (age.inSeconds < 45) return 'Updated just now';
    if (age.inMinutes < 60) return 'Cached ${age.inMinutes}m ago';
    if (age.inHours < 48) return 'Cached ${age.inHours}h ago';
    return 'Cached ${age.inDays}d ago';
  }

  PortfolioSnapshot copyWith({
    List<AssetHolding>? assets,
    List<PortfolioTx>? transactions,
    List<AddressContact>? contacts,
    List<double>? trend7d,
    double? change24hUsd,
    double? change24hPct,
    DateTime? updatedAt,
    bool? isPreview,
    bool? offline,
    bool? priceError,
    bool? syncDelayed,
    bool? fromCache,
    List<String>? failedChains,
  }) {
    return PortfolioSnapshot(
      assets: assets ?? this.assets,
      transactions: transactions ?? this.transactions,
      contacts: contacts ?? this.contacts,
      trend7d: trend7d ?? this.trend7d,
      change24hUsd: change24hUsd ?? this.change24hUsd,
      change24hPct: change24hPct ?? this.change24hPct,
      updatedAt: updatedAt ?? this.updatedAt,
      isPreview: isPreview ?? this.isPreview,
      offline: offline ?? this.offline,
      priceError: priceError ?? this.priceError,
      syncDelayed: syncDelayed ?? this.syncDelayed,
      fromCache: fromCache ?? this.fromCache,
      failedChains: failedChains ?? this.failedChains,
    );
  }
}
