import '../wallet_engine/models.dart';
import 'models.dart';

/// One network's balances and history, published as soon as that network finishes.
class ChainUpdate {
  const ChainUpdate({
    required this.network,
    required this.assets,
    required this.transactions,
    required this.failed,
  });

  final AssetNetwork network;
  final List<AssetHolding> assets;
  final List<PortfolioTx> transactions;
  final bool failed;
}

/// Merges one network into the portfolio the customer can already see.
///
/// A mismatched [generation] leaves [current] unchanged so an older refresh
/// cannot overwrite a newer wallet.
PortfolioSnapshot mergeChainIntoPortfolio({
  required PortfolioSnapshot current,
  required ChainUpdate update,
  required int generation,
  required int activeGeneration,
}) {
  if (generation != activeGeneration) return current;
  final assets = [
    ...current.assets.where((asset) => asset.network != update.network),
    ...update.assets,
  ];
  final transactions = [
    ...update.transactions,
    ...current.transactions.where((tx) => tx.network != update.network),
  ]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  final failed = [
    ...current.failedChains.where((key) => key != update.network.name),
    if (update.failed) update.network.name,
  ];
  return current.copyWith(
    assets: assets,
    transactions: transactions,
    trend7d: const [0, 0, 0, 0, 0, 0, 0],
    change24hUsd: 0,
    change24hPct: 0,
    updatedAt: DateTime.now(),
    fromCache: false,
    failedChains: failed,
  );
}

/// Puts the fetched market quote on holdings that are allowed to have a value.
List<AssetHolding> applyMarketQuotes(
  List<AssetHolding> assets,
  Map<String, PricePoint> quotes,
) {
  return [
    for (final asset in assets)
      if (asset.marketValueExcluded)
        asset
      else if (quotes[asset.ticker] case final quote?)
        asset.copyWith(
          priceUsd: quote.priceUsd,
          change24hPct: quote.change24hPct,
          sparkline: quote.sparkline7d,
        )
      else
        asset,
  ];
}

/// Publishes each network when it finishes. A slow network does not hold back
/// a network that already succeeded.
Future<List<PortfolioSnapshot>> publishChainsAsTheyFinish({
  required PortfolioSnapshot initial,
  required List<Future<ChainUpdate>> chains,
  required int generation,
  required int activeGeneration,
}) async {
  final published = <PortfolioSnapshot>[];
  var current = initial;
  await Future.wait([
    for (final chain in chains)
      () async {
        final update = await chain;
        final next = mergeChainIntoPortfolio(
          current: current,
          update: update,
          generation: generation,
          activeGeneration: activeGeneration,
        );
        if (!identical(next, current)) {
          current = next;
          published.add(next);
        }
      }(),
  ]);
  return published;
}
