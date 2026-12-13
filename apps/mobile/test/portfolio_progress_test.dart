import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/portfolio/portfolio_progress.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PortfolioSnapshot empty() {
    return PortfolioSnapshot(
      assets: const [],
      transactions: const [],
      contacts: const [],
      trend7d: const [1, 2, 3, 4, 5, 6, 7],
      change24hUsd: 10,
      change24hPct: 1,
      updatedAt: DateTime.utc(2026, 12, 12),
      isPreview: false,
    );
  }

  AssetHolding holding(String ticker, AssetNetwork network) {
    return AssetHolding(
      id: ticker.toLowerCase(),
      name: ticker,
      ticker: ticker,
      network: network,
      balance: 1,
      priceUsd: 0,
      change24hPct: 0,
      color: 0xFF000000,
      balanceUnavailable: false,
    );
  }

  test('a slow network does not hide a network that already finished', () async {
    final published = await publishChainsAsTheyFinish(
      initial: empty(),
      generation: 1,
      activeGeneration: 1,
      chains: [
        Future<ChainUpdate>.delayed(
          const Duration(milliseconds: 40),
          () => ChainUpdate(
            network: AssetNetwork.ethereum,
            assets: [holding('ETH', AssetNetwork.ethereum)],
            transactions: const [],
            failed: false,
          ),
        ),
        Future<ChainUpdate>.delayed(
          const Duration(milliseconds: 250),
          () => ChainUpdate(
            network: AssetNetwork.bitcoin,
            assets: [holding('BTC', AssetNetwork.bitcoin)],
            transactions: const [],
            failed: false,
          ),
        ),
      ],
    );
    expect(published, isNotEmpty);
    expect(published.first.assets.map((asset) => asset.ticker), ['ETH']);
    expect(published.last.assets.map((asset) => asset.ticker), containsAll(['ETH', 'BTC']));
    expect(published.first.trend7d, everyElement(0));
  });

  test('an older refresh cannot replace the current portfolio', () {
    final current = empty();
    final next = mergeChainIntoPortfolio(
      current: current,
      update: ChainUpdate(
        network: AssetNetwork.ethereum,
        assets: [holding('ETH', AssetNetwork.ethereum)],
        transactions: const [],
        failed: false,
      ),
      generation: 1,
      activeGeneration: 2,
    );
    expect(identical(next, current), isTrue);
  });

  test('market quotes are applied to valued holdings and not to local test assets', () {
    final priced = applyMarketQuotes(
      [
        holding('ETH', AssetNetwork.ethereum),
        holding('SOL', AssetNetwork.solana).copyWith(marketValueExcluded: true, priceUsd: 50),
      ],
      {
        'ETH': PricePoint(
          symbol: 'ETH',
          priceUsd: 100,
          change24hPct: 2,
          sparkline7d: const [1, 2],
          updatedAt: DateTime.utc(2026, 12, 12),
          stale: false,
        ),
      },
    );
    expect(priced.first.priceUsd, 100);
    expect(priced.first.sparkline, [1, 2]);
    expect(priced.last.priceUsd, 50);
    expect(priced.last.marketValueExcluded, isTrue);
  });
}
