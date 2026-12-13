import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../portfolio/portfolio_controller.dart';
import '../release/release_config.dart';
import '../transfer/receive_address_gate.dart';
import '../state/wallet_controller.dart';
import '../theme/aether_theme.dart';
import '../wallet_engine/market_data_provider.dart';
import '../wallet_engine/models.dart';
import '../wallet_engine/chart_load_coordinator.dart';
import '../wallet_engine/price_service.dart';
import 'home/home_shared.dart';
import 'receive_flow_screen.dart';
import 'send_flow_screen.dart';
import 'transaction_detail_screen.dart';

class AssetDetailScreen extends StatefulWidget {
  const AssetDetailScreen({super.key, required this.assetId});

  final String assetId;

  @override
  State<AssetDetailScreen> createState() => _AssetDetailScreenState();
}

class _AssetDetailScreenState extends State<AssetDetailScreen> {
  ChartRange _range = ChartRange.d7;
  List<double> _series = const [];
  List<DateTime> _times = const [];
  bool _loadingChart = true;
  bool _chartLive = false;
  final _chartLoads = ChartLoadCoordinator();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadChart());
  }

  Future<void> _loadChart() async {
    final p = context.read<PortfolioController>();
    final asset = p.assetById(widget.assetId);
    if (asset == null) return;
    final requested = _range;
    setState(() {
      _loadingChart = true;
      _chartLive = false;
      _series = const [];
      _times = const [];
    });
    ChartLoadResult? result;
    try {
      final prices = context.read<PriceService>();
      result = await _chartLoads.load(
        range: requested,
        fetch: (range) async {
          var series = await prices.observations(asset.ticker, range);
          if (series.length < 2) {
            await Future<void>.delayed(const Duration(seconds: 2));
            series = await prices.observations(asset.ticker, range);
          }
          return series;
        },
      );
      final loaded = result;
      if (!mounted || !loaded.current || loaded.range != _range) return;
      setState(() {
        _chartLive = loaded.series.length >= 2;
        _series = _chartLive ? [for (final point in loaded.series) point.close] : const [];
        _times = _chartLive ? [for (final point in loaded.series) point.at] : const [];
      });
    } finally {
      if (mounted && result?.current != false) setState(() => _loadingChart = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PortfolioController>();
    final wallet = context.watch<WalletController>();
    final asset = p.assetById(widget.assetId);

    if (asset == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Asset')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This asset is not in your portfolio yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AetherColors.muted),
            ),
          ),
        ),
      );
    }

    final fiatUnconfirmed = context.watch<PriceService>().activeProviderId == 'seeded-offline';
    final fav = p.favorites.contains(asset.id);
    final pin = p.pinned.contains(asset.id);
    final receive = ReceiveAddressDecision.evaluate(
      network: asset.network,
      activeAccountAddress: wallet.addressFor(asset.network),
      asset: asset,
      fundingUnlocked: ReleaseConfig.allowFundingAddresses,
    );
    final prices = context.watch<PriceService>();
    final live = prices.liveQuote(asset.ticker);
    final knownChange = live != null && live.changeKnown ? live.change24hPct : null;
    final up = (knownChange ?? asset.change24hPct) >= 0;
    final changeLabel = knownChange == null
        ? '24h change unavailable'
        : '24h market ${up ? '+' : ''}${knownChange.toStringAsFixed(2)}%';
    final chart = _chartLive ? _series : const <double>[];
    final txs = p.filteredTransactions
        .where((t) => t.assetTicker == asset.ticker && t.network == asset.network)
        .take(8)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(asset.name),
        actions: [
          IconButton(
            tooltip: fav ? 'Unfavorite' : 'Favorite',
            onPressed: () => p.toggleFavorite(asset.id),
            icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded),
          ),
          IconButton(
            tooltip: pin ? 'Unpin' : 'Pin',
            onPressed: () => p.togglePinned(asset.id),
            icon: Icon(pin ? Icons.push_pin_rounded : Icons.push_pin_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Row(
            children: [
              AssetAvatar(asset: asset, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(asset.ticker, style: Theme.of(context).textTheme.headlineSmall),
                    Text(asset.network.label, style: TextStyle(color: AetherColors.mutedFor(context))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Balance', style: TextStyle(color: AetherColors.mutedFor(context))),
          const SizedBox(height: 4),
          Text(
            asset.balanceUnavailable ? 'Not confirmed' : p.crypto(asset.balance, asset.ticker, digits: 6),
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 4),
          Text(
            asset.balanceUnavailable
                ? 'Value unavailable'
                : fiatUnconfirmed
                    ? 'Dollar value unavailable'
                    : p.money(asset.fiatValue),
            style: TextStyle(fontSize: 18, color: AetherColors.mutedFor(context)),
          ),
          const SizedBox(height: 12),
          Text(
            asset.balanceUnavailable
                ? 'Balance not confirmed'
                : p.hideBalances
                    ? '••••'
                    : fiatUnconfirmed
                        ? 'Live price unavailable'
                        : asset.marketValueExcluded
                            ? 'No real monetary value'
                            : '${p.unitPrice(asset.priceUsd)} each · $changeLabel'
                '${_marketStats(prices.liveQuote(asset.ticker))}',
            style: TextStyle(
              color: asset.balanceUnavailable || fiatUnconfirmed || p.hideBalances || asset.balance == 0
                  ? AetherColors.mutedFor(context)
                  : up
                      ? AetherColors.successFor(context)
                      : AetherColors.dangerFor(context),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            children: [
              for (final range in ChartRange.values)
                ChoiceChip(
                  label: Text(_rangeLabel(range)),
                  selected: _range == range,
                  onSelected: (_) {
                    setState(() => _range = range);
                    _loadChart();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loadingChart && chart.length < 2)
            const SizedBox(height: 96, child: Center(child: CircularProgressIndicator()))
          else if (fiatUnconfirmed || chart.length < 2)
            SizedBox(
              height: 96,
              child: Center(
                child: Text('Price chart unavailable', style: TextStyle(color: AetherColors.mutedFor(context))),
              ),
            )
          else
            TrendChart(values: chart, times: _times, height: 96, color: Color(asset.color)),
          const SizedBox(height: 8),
          Text(
            fiatUnconfirmed || chart.isEmpty ? 'Market history unavailable' : '${_rangeLabel(_range)} market price',
            style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 12),
          ),
          const SizedBox(height: 24),
          Text('Actions', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => SendFlowScreen(initialAssetId: asset.id)),
                ),
                child: const Text('Send'),
              ),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => ReceiveFlowScreen(initialAssetId: asset.id)),
                ),
                child: const Text('Receive'),
              ),
              OutlinedButton(
                onPressed: receive.canExpose
                    ? () => copyText(
                          context,
                          receive.address,
                          label: 'Address copied',
                        )
                    : null,
                child: Text(receive.canExpose ? 'Copy address' : 'Copy address (locked)'),
              ),
              OutlinedButton(
                onPressed: () => showActionSheet(
                  context,
                  title: 'Swap is unavailable',
                  body: 'Swap is not enabled in this release.',
                ),
                child: const Text('Swap unavailable'),
              ),
              OutlinedButton(
                onPressed: () => showActionSheet(
                  context,
                  title: 'Buy is unavailable',
                  body: 'Buying cryptocurrency in the app is not enabled in this release.',
                ),
                child: const Text('Buy unavailable'),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Text('Recent activity', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (txs.isEmpty)
            const SoftBanner(message: 'No transactions for this asset yet.')
          else
            ...[
              for (final tx in txs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${tx.type.label} · ${tx.status.label}'),
                  subtitle: Text(relativeTime(tx.timestamp)),
                  trailing: Text(p.crypto(tx.amount, tx.assetTicker)),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => TransactionDetailScreen(txId: tx.id)),
                  ),
                ),
            ],
          const SizedBox(height: 16),
          SoftBanner(
            tone: BannerTone.warn,
            message: ReleaseConfig.allowFundingAddresses
                ? 'Match the network before you receive. Sending from this phone is not broadcast.'
                : 'Receiving is unavailable in this release, and sending is not broadcast.',
          ),
        ],
      ),
    );
  }

  String _marketStats(PricePoint? quote) {
    if (quote == null) return '';
    final parts = <String>[];
    final cap = quote.marketCapUsd;
    final volume = quote.volume24hUsd;
    if (cap != null && cap > 0) parts.add('Mkt cap ${_compactUsd(cap)}');
    if (volume != null && volume > 0) parts.add('Vol ${_compactUsd(volume)}');
    if (parts.isEmpty) return '';
    return ' · ${parts.join(' · ')}';
  }

  String _compactUsd(double value) {
    if (value >= 1000000000000) return '\$${(value / 1000000000000).toStringAsFixed(2)}T';
    if (value >= 1000000000) return '\$${(value / 1000000000).toStringAsFixed(2)}B';
    if (value >= 1000000) return '\$${(value / 1000000).toStringAsFixed(2)}M';
    return '\$${value.toStringAsFixed(2)}';
  }

  String _rangeLabel(ChartRange range) => switch (range) {
        ChartRange.d1 => '1D',
        ChartRange.d7 => '7D',
        ChartRange.d30 => '30D',
        ChartRange.y1 => '1Y',
        ChartRange.all => 'All',
      };
}
