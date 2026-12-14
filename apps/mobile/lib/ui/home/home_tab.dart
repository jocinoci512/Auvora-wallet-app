import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../engine/models.dart';
import '../../intelligence/intelligence_controller.dart';
import '../../portfolio/models.dart';
import '../../portfolio/portfolio_controller.dart';
import '../../preferences/preferences_controller.dart';
import '../../release/auvora_qa_local_solana.dart';
import '../../release/release_config.dart';
import '../../account/ui/vault_recovery_approval_sheet.dart';
import '../../state/wallet_controller.dart';
import '../../theme/aether_theme.dart';
import '../../wallet_engine/models.dart';
import '../../wallet_engine/price_service.dart';
import '../asset_detail_screen.dart';
import '../engine/digital_asset_flow.dart';
import '../intelligence/intelligence_tip.dart';
import '../intelligence/learning_center_screen.dart';
import '../receive_flow_screen.dart';
import '../send_flow_screen.dart';
import '../transaction_detail_screen.dart';
import '../widgets/passcode_entry.dart';
import 'home_shared.dart';

String _balanceFreshness(PortfolioSnapshot snap) {
  DateTime? latest;
  for (final asset in snap.assets) {
    final at = asset.balanceAsOf;
    if (asset.balanceUnavailable || at == null) continue;
    if (latest == null || at.isAfter(latest)) latest = at;
  }
  if (latest == null) {
    if (snap.failedChains.isNotEmpty || snap.assets.any((asset) => asset.balanceUnavailable)) {
      return 'Balances were not updated';
    }
  }
  return 'Updated ${relativeTime(latest ?? snap.updatedAt)}';
}

void openDigitalAssetFlow(BuildContext context, EngineOp op, {String? initialFrom}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DigitalAssetFlowScreen(op: op, initialFrom: initialFrom),
    ),
  );
}

class HomeTab extends StatelessWidget {
  const HomeTab({
    super.key,
    required this.onOpenAssets,
    required this.onOpenActivity,
    required this.onOpenSearch,
    required this.onOpenMore,
    this.desktop = false,
  });

  final VoidCallback onOpenAssets;
  final VoidCallback onOpenActivity;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenMore;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletController>();
    final p = context.watch<PortfolioController>();
    final snap = p.snapshot;
    final reduce = wallet.reduceMotion;
    final fiatUnconfirmed = context.watch<PriceService>().activeProviderId == 'seeded-offline';

    if (p.loading && snap == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final body = desktop && snap != null && !p.isEmptyPortfolio
        ? _DesktopHome(
            wallet: wallet,
            portfolio: p,
            snap: snap,
            reduceMotion: reduce,
            onOpenAssets: onOpenAssets,
            onOpenActivity: onOpenActivity,
            onOpenSearch: onOpenSearch,
            onOpenMore: onOpenMore,
            fiatUnconfirmed: fiatUnconfirmed,
          )
        : _MobileHome(
            wallet: wallet,
            portfolio: p,
            snap: snap,
            reduceMotion: reduce,
            onOpenAssets: onOpenAssets,
            onOpenActivity: onOpenActivity,
            onOpenSearch: onOpenSearch,
            onOpenMore: onOpenMore,
            fiatUnconfirmed: fiatUnconfirmed,
          );

    return RefreshIndicator(
      onRefresh: () => p.refresh(wallet.address, accountAddresses: wallet.networkAddresses),
      child: body,
    );
  }
}

class _MobileHome extends StatelessWidget {
  const _MobileHome({
    required this.wallet,
    required this.portfolio,
    required this.snap,
    required this.reduceMotion,
    required this.onOpenAssets,
    required this.onOpenActivity,
    required this.onOpenSearch,
    required this.onOpenMore,
    required this.fiatUnconfirmed,
  });

  final WalletController wallet;
  final PortfolioController portfolio;
  final PortfolioSnapshot? snap;
  final bool reduceMotion;
  final bool fiatUnconfirmed;
  final VoidCallback onOpenAssets;
  final VoidCallback onOpenActivity;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _HomeHeader(
            wallet: wallet,
            portfolio: portfolio,
            onOpenSearch: onOpenSearch,
            onOpenMore: onOpenMore,
          ),
        ),
        const SliverToBoxAdapter(child: VaultRecoveryApprovalBanner()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: _StatusStack(
              snap: snap,
              portfolio: portfolio,
              address: wallet.address,
              needsBackupReminder: wallet.needsBackupReminder,
            ),
          ),
        ),
        ..._moneySection(context),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _IntelligenceHomeStrip(snap: snap),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
            child: _PrimaryActions(),
          ),
        ),
        if (!portfolio.isEmptyPortfolio) ..._assetsPreview(context),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 0),
            child: _MarketBoard(),
          ),
        ),
        ..._activityPreview(context),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }

  List<Widget> _moneySection(BuildContext context) {
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: portfolio.isEmptyPortfolio
              ? _EmptyPortfolio(
                  portfolio: portfolio,
                  assets: snap?.assets ?? const [],
                  balancesUnknown: snap?.assets.any((asset) => asset.balanceUnavailable) == true,
                  fundingUnlocked: ReleaseConfig.allowFundingAddresses,
                  fiatUnconfirmed: fiatUnconfirmed,
                )
              : _PortfolioHero(
                  portfolio: portfolio,
                  snap: snap!,
                  reduceMotion: reduceMotion,
                  fiatUnconfirmed: fiatUnconfirmed,
                ),
        ),
      ),
    ];
  }

  List<Widget> _assetsPreview(BuildContext context) {
    final assets = portfolio.visibleAssets.take(5).toList();
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 12, 8),
          child: Row(
            children: [
              Expanded(child: Text('Your assets', style: Theme.of(context).textTheme.titleLarge)),
              TextButton(onPressed: onOpenAssets, child: const Text('See all')),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: SliverList.separated(
          itemCount: assets.length,
          separatorBuilder: (_, __) => const SizedBox(height: 6),
          itemBuilder: (context, i) {
            final asset = assets[i];
            return HomeAssetTile(
              asset: asset,
              portfolio: portfolio,
              fiatUnconfirmed: fiatUnconfirmed,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => AssetDetailScreen(assetId: asset.id)),
              ),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _activityPreview(BuildContext context) {
    final txs = snap?.transactions.take(4).toList() ?? const <PortfolioTx>[];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 12, 8),
          child: Row(
            children: [
              Expanded(child: Text('Recent activity', style: Theme.of(context).textTheme.titleLarge)),
              TextButton(onPressed: onOpenActivity, child: const Text('See all')),
            ],
          ),
        ),
      ),
      if (txs.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: _QuietEmpty(
              title: 'No moves yet',
              body: 'Transfers recorded on this device will show up here.',
            ),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.separated(
            itemCount: txs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final tx = txs[i];
              return HomeTxTile(
                tx: tx,
                portfolio: portfolio,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => TransactionDetailScreen(txId: tx.id)),
                ),
              );
            },
          ),
        ),
    ];
  }
}

class _DesktopHome extends StatelessWidget {
  const _DesktopHome({
    required this.wallet,
    required this.portfolio,
    required this.snap,
    required this.reduceMotion,
    required this.onOpenAssets,
    required this.onOpenActivity,
    required this.onOpenSearch,
    required this.onOpenMore,
    required this.fiatUnconfirmed,
  });

  final WalletController wallet;
  final PortfolioController portfolio;
  final PortfolioSnapshot snap;
  final bool reduceMotion;
  final bool fiatUnconfirmed;
  final VoidCallback onOpenAssets;
  final VoidCallback onOpenActivity;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _HomeHeader(
            wallet: wallet,
            portfolio: portfolio,
            onOpenSearch: onOpenSearch,
            onOpenMore: onOpenMore,
          ),
        ),
        const SliverToBoxAdapter(child: VaultRecoveryApprovalBanner()),
        if (snap.isPreview)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Some balances are still syncing. Dollar values are shown only when a price can be confirmed.',
                style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 13),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          sliver: SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    children: [
                      _PortfolioHero(
                        portfolio: portfolio,
                        snap: snap,
                        reduceMotion: reduceMotion,
                        fiatUnconfirmed: fiatUnconfirmed,
                      ),
                      const SizedBox(height: 18),
                      _PrimaryActions(),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Your assets', style: Theme.of(context).textTheme.titleLarge)),
                          TextButton(onPressed: onOpenAssets, child: const Text('See all')),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final asset in portfolio.visibleAssets.take(6)) ...[
                        HomeAssetTile(
                          asset: asset,
                          portfolio: portfolio,
                          fiatUnconfirmed: fiatUnconfirmed,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => AssetDetailScreen(assetId: asset.id)),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(child: Text('Recent activity', style: Theme.of(context).textTheme.titleLarge)),
                          TextButton(onPressed: onOpenActivity, child: const Text('See all')),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (final tx in snap.transactions.take(5)) ...[
                        HomeTxTile(
                          tx: tx,
                          portfolio: portfolio,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => TransactionDetailScreen(txId: tx.id)),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.wallet,
    required this.portfolio,
    required this.onOpenSearch,
    required this.onOpenMore,
  });

  final WalletController wallet;
  final PortfolioController portfolio;
  final VoidCallback onOpenSearch;
  final VoidCallback onOpenMore;

  @override
  Widget build(BuildContext context) {
    final secured = wallet.biometricsEnabled || wallet.hasPin;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(greetingFor(DateTime.now()), style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                Semantics(
                  label: secured
                      ? (wallet.biometricsEnabled ? 'Protected with biometrics' : 'Protected with passcode')
                      : 'Wallet ready on this device',
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: secured ? AetherColors.success : AetherColors.mutedFor(context),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        secured
                            ? (wallet.biometricsEnabled ? 'Protected · biometrics' : 'Protected · passcode')
                            : 'Ready on this device',
                        style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: portfolio.hideBalances ? 'Show balances' : 'Hide balances',
            onPressed: () async {
              final revealing = portfolio.hideBalances;
              if (revealing) {
                final prefs = context.read<PreferencesController>();
                if (prefs.requireAuthToRevealBalances) {
                  final wallet = context.read<WalletController>();
                  var ok = false;
                  if (wallet.biometricsEnabled) {
                    ok = await wallet.authenticateForTransfer(reason: 'Reveal balances');
                  }
                  if (!ok && wallet.hasPin && context.mounted) {
                    ok = await showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          builder: (ctx) {
                            String? error;
                            return Padding(
                              padding: EdgeInsets.only(
                                left: 20,
                                right: 20,
                                top: 20,
                                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
                              ),
                              child: StatefulBuilder(
                                builder: (ctx, setModal) => Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Enter passcode to show balances',
                                      style: Theme.of(ctx).textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 16),
                                    PasscodeEntry(
                                      errorText: error,
                                      onCompleted: (pin) async {
                                        final match = await wallet.verifyPin(pin);
                                        if (!ctx.mounted) return;
                                        if (match) {
                                          Navigator.pop(ctx, true);
                                        } else {
                                          setModal(() => error = 'Incorrect passcode');
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ) ==
                        true;
                  }
                  if (!ok) return;
                }
              }
              await portfolio.setHideBalances(!portfolio.hideBalances);
            },
            icon: Icon(portfolio.hideBalances ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          ),
          IconButton(
            tooltip: 'Search',
            onPressed: onOpenSearch,
            icon: const Icon(Icons.search_rounded),
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          ),
          IconButton(
            tooltip: 'Profile and settings',
            onPressed: onOpenMore,
            icon: const Icon(Icons.account_circle_outlined),
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
          ),
        ],
      ),
    );
  }
}

class _IntelligenceHomeStrip extends StatelessWidget {
  const _IntelligenceHomeStrip({required this.snap});

  final PortfolioSnapshot? snap;

  @override
  Widget build(BuildContext context) {
    final intel = context.watch<IntelligenceController>();
    final summaries = intel.portfolioSummaries(snap);
    final tip = intel.pendingTip;
    if (summaries.isEmpty && tip == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summaries.isNotEmpty) ...[
          for (final line in summaries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line.text,
                style: TextStyle(height: 1.4, fontSize: 13, color: AetherColors.mutedFor(context)),
              ),
            ),
        ],
        if (tip != null) ...[
          if (summaries.isNotEmpty) const SizedBox(height: 8),
          IntelligenceTipCard(
            title: tip.title,
            body: tip.body,
            onDismiss: () => intel.dismissTip(tip.id),
            onLearnMore: tip.learnTopicId == null ? null : () => openLesson(context, tip.learnTopicId),
          ),
        ],
      ],
    );
  }
}

class _StatusStack extends StatelessWidget {
  const _StatusStack({
    required this.snap,
    required this.portfolio,
    required this.address,
    this.needsBackupReminder = false,
  });

  final PortfolioSnapshot? snap;
  final PortfolioController portfolio;
  final String? address;
  final bool needsBackupReminder;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    if (needsBackupReminder) {
      children.add(
        const SoftBanner(
          tone: BannerTone.warn,
          message:
              'Backup reminder: confirm your recovery phrase in Security Center so you can restore this wallet.',
        ),
      );
    }
    if (snap?.offline == true) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.warn,
          message:
              'You appear offline. ${snap!.cacheAgeLabel}. Figures may be outdated until you reconnect.',
          actionLabel: 'Retry',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    } else if (portfolio.lastSyncError != null) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.error,
          message: portfolio.lastSyncError!,
          actionLabel: 'Retry',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    } else if (snap?.fromCache == true && !portfolio.refreshing) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.warn,
          message: snap!.cacheAgeLabel,
          actionLabel: 'Refresh',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    }
    final hasLiveBalance = snap?.assets.any((asset) => !asset.balanceUnavailable) == true;
    if (portfolio.refreshing &&
        !hasLiveBalance &&
        snap != null &&
        snap?.fromCache != true &&
        snap?.offline != true) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        const SoftBanner(
          tone: BannerTone.warn,
          message: 'Updating balances…',
        ),
      );
    }
    final priceBanner = context.read<PriceService>().customerPriceBanner(
          priceError: snap?.priceError == true,
        );
    if (priceBanner != null) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.warn,
          message: priceBanner,
          actionLabel: priceBanner.contains('temporarily') ? 'Retry' : 'Refresh',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    }
    if (snap?.failedChains.isNotEmpty == true) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.warn,
          message: unavailableNetworksMessage(
            snap!.failedChains,
            localTestSolana: AuvoraQaLocalSolana.isActive,
          ),
          actionLabel: 'Retry',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    } else if (snap?.assets.any((a) => a.balanceUnavailable) == true) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.warn,
          message:
              'Unable to refresh some balances. Last known values stay visible.',
          actionLabel: 'Retry',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    } else if (snap?.syncDelayed == true) {
      // Proportionate notice — not a permanent red panel.
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(
        SoftBanner(
          tone: BannerTone.warn,
          message: 'Balances may take a moment to refresh.',
          actionLabel: 'Refresh',
          onAction: () => portfolio.refresh(address, soft: true),
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Column(children: children);
  }
}

class _PortfolioHero extends StatelessWidget {
  const _PortfolioHero({
    required this.portfolio,
    required this.snap,
    required this.reduceMotion,
    required this.fiatUnconfirmed,
  });

  final PortfolioController portfolio;
  final PortfolioSnapshot snap;
  final bool reduceMotion;
  final bool fiatUnconfirmed;

  @override
  Widget build(BuildContext context) {
    final up = snap.change24hPct >= 0;
    final changeColor = snap.totalUsd == 0
        ? AetherColors.mutedFor(context)
        : up
            ? AetherColors.successFor(context)
            : AetherColors.dangerFor(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalLabel = fiatUnconfirmed ? 'Unavailable' : portfolio.money(snap.totalUsd);
    return Semantics(
      label: portfolio.hideBalances
          ? 'Total portfolio hidden'
          : fiatUnconfirmed
              ? 'Total portfolio unavailable. Dollar amounts are not confirmed market prices.'
              : 'Total portfolio ${portfolio.money(snap.totalUsd)}, '
                  '${up ? 'up' : 'down'} ${snap.change24hPct.abs().toStringAsFixed(2)} percent today',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    const Color(0xFF1C2730),
                    AetherColors.surfaceDark,
                  ]
                : [
                    Colors.white,
                    const Color(0xFFF3F8F9),
                  ],
          ),
          border: Border.all(color: AetherColors.borderFor(context)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total balance',
                style: TextStyle(
                  color: AetherColors.mutedFor(context),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 8),
              AnimatedDefaultTextStyle(
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                style: Theme.of(context).textTheme.displaySmall!.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1,
                      height: 1.02,
                    ),
                child: Text(totalLabel),
              ),
              const SizedBox(height: 10),
              Text(
                portfolio.hideBalances
                    ? '•••• today'
                    : fiatUnconfirmed
                        ? 'Dollar value unavailable'
                        : snap.totalUsd == 0
                            ? 'No holdings to value'
                            : '${up ? '+' : ''}${snap.change24hPct.toStringAsFixed(2)}% · ${portfolio.money(snap.change24hUsd)} today',
                style: TextStyle(
                  color: fiatUnconfirmed ? AetherColors.mutedFor(context) : changeColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 18),
              if (!fiatUnconfirmed && snap.totalUsd > 0)
                ExcludeSemantics(
                  child: TrendChart(values: snap.trend7d, height: 64, color: AetherColors.lagoonSoft),
                ),
              if (snap.totalUsd > 0 || fiatUnconfirmed || snap.priceError) ...[
                const SizedBox(height: 6),
                Text(
                  fiatUnconfirmed || snap.priceError ? 'Price chart unavailable' : 'Market, last 7 days',
                  style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              if (!fiatUnconfirmed) AllocationBar(assets: snap.assets),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  for (final a in snap.nonZero.take(4))
                    Text(
                      fiatUnconfirmed || snap.totalUsd <= 0
                          ? a.ticker
                          : '${a.ticker} ${(a.fiatValue / snap.totalUsd * 100).toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 12,
                        color: AetherColors.mutedFor(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                _balanceFreshness(snap),
                style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 12),
              ),
              if (snap.isPreview) ...[
                const SizedBox(height: 8),
                Text(
                  'Some network balances may still be updating.',
                  style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyPortfolio extends StatelessWidget {
  const _EmptyPortfolio({
    required this.portfolio,
    required this.assets,
    required this.balancesUnknown,
    required this.fundingUnlocked,
    required this.fiatUnconfirmed,
  });

  final PortfolioController portfolio;
  final List<AssetHolding> assets;
  final bool balancesUnknown;
  final bool fundingUnlocked;
  final bool fiatUnconfirmed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final total = portfolio.hideBalances
        ? '••••'
        : balancesUnknown
            ? 'Balance unavailable'
            : portfolio.money(0);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AetherColors.lagoon.withValues(alpha: isDark ? 0.34 : 0.16),
            Theme.of(context).colorScheme.surface,
          ],
        ),
        border: Border.all(color: AetherColors.borderFor(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total balance',
              style: TextStyle(
                color: AetherColors.mutedFor(context),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(total, style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              balancesUnknown
                  ? 'Some balances could not be refreshed. A missing balance is not zero.'
                  : fundingUnlocked
                      ? 'Your wallet is ready. Receiving is available from the action below.'
                      : 'Your wallet is ready. Receiving and sending are not available in this release.',
              style: TextStyle(color: AetherColors.mutedFor(context), height: 1.45),
            ),
            if (assets.isNotEmpty) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: assets.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final asset = assets[index];
                    final quantity = asset.balanceUnavailable
                        ? 'Not confirmed'
                        : portfolio.hideBalances
                            ? '••••'
                            : portfolio.crypto(asset.balance, asset.ticker);
                    return SizedBox(
                      width: 108,
                      child: Row(
                        children: [
                          AssetAvatar(asset: asset, size: 36),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  asset.ticker,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  asset.marketValueExcluded
                                      ? 'No real value'
                                      : fiatUnconfirmed
                                          ? 'Price unavailable'
                                          : portfolio.unitPrice(asset.priceUsd),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 12),
                                ),
                                Text(
                                  quantity,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PrimaryActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // Swap / Buy / Sell stay off primary Home — deferred for Auvora 1.0.
    // Mainnet send-gate copy lives in Send flow only — not a permanent Home banner.
    return Row(
      children: [
        Expanded(
          child: _ActionButton(
            icon: Icons.arrow_upward_rounded,
            label: 'Send',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SendFlowScreen()),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ActionButton(
            icon: Icons.arrow_downward_rounded,
            label: 'Receive',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ReceiveFlowScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: Theme.of(context).colorScheme.surface,
              border: Border.all(color: AetherColors.borderFor(context)),
            ),
            child: SizedBox(
              height: 84,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AetherColors.softLagoon(context, alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: AetherColors.lagoon, size: 22),
                  ),
                  const SizedBox(height: 8),
                  Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuietEmpty extends StatelessWidget {
  const _QuietEmpty({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(color: AetherColors.mutedFor(context), height: 1.45)),
        ],
      ),
    );
  }
}

class HomeAssetTile extends StatelessWidget {
  const HomeAssetTile({
    super.key,
    required this.asset,
    required this.portfolio,
    required this.onTap,
    this.fiatUnconfirmed = false,
  });

  final AssetHolding asset;
  final PortfolioController portfolio;
  final VoidCallback onTap;
  final bool fiatUnconfirmed;

  @override
  Widget build(BuildContext context) {
    final up = asset.change24hPct >= 0;
    return Semantics(
      button: true,
      label: '${asset.name}, ${portfolio.crypto(asset.balance, asset.ticker)}, '
          '${fiatUnconfirmed ? 'dollar value unavailable' : portfolio.money(asset.fiatValue)}',
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AetherColors.borderFor(context).withValues(alpha: 0.9)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  AssetAvatar(asset: asset, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asset.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          asset.ticker,
                          style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        fiatUnconfirmed ? 'Unavailable' : portfolio.money(asset.fiatValue),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        portfolio.hideBalances
                            ? '••••'
                            : asset.balanceUnavailable
                                ? 'Unable to refresh'
                                : fiatUnconfirmed
                                    ? portfolio.crypto(asset.balance, asset.ticker)
                                    : '${portfolio.crypto(asset.balance, asset.ticker)} · ${up ? '+' : ''}${asset.change24hPct.toStringAsFixed(1)}%',
                        style: TextStyle(
                          color: up ? AetherColors.success : AetherColors.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeTxTile extends StatelessWidget {
  const HomeTxTile({super.key, required this.tx, required this.portfolio, required this.onTap});

  final PortfolioTx tx;
  final PortfolioController portfolio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inbound = tx.type == TxType.receive || tx.type == TxType.buy;
    return Semantics(
      button: true,
      label: '${tx.type.label} ${tx.assetTicker}, ${tx.status.label}, ${relativeTime(tx.timestamp)}',
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AetherColors.borderFor(context).withValues(alpha: 0.9)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Row(
                children: [
                  AssetAvatar.parts(
                    ticker: tx.assetTicker,
                    network: tx.network,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${tx.type.label} · ${tx.assetTicker}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          '${tx.status.label} · ${relativeTime(tx.timestamp)}',
                          style: TextStyle(color: statusColor(tx.status), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    portfolio.hideBalances
                        ? '••••'
                        : '${inbound ? '+' : '−'}${tx.amount} ${tx.assetTicker}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: inbound ? AetherColors.success : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MarketBoard extends StatelessWidget {
  const _MarketBoard();

  static const _rows = <(String, AssetNetwork)>[
    ('BTC', AssetNetwork.bitcoin),
    ('ETH', AssetNetwork.ethereum),
    ('SOL', AssetNetwork.solana),
    ('BNB', AssetNetwork.bnbSmartChain),
    ('TRX', AssetNetwork.tron),
    ('POL', AssetNetwork.polygon),
    ('USDT', AssetNetwork.ethereum),
    ('USDC', AssetNetwork.ethereum),
  ];

  @override
  Widget build(BuildContext context) {
    final prices = context.watch<PriceService>();
    final portfolio = context.watch<PortfolioController>();
    final live = prices.usingLiveProvider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Markets', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          live ? 'Live prices' : 'Live prices unavailable',
          style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 12),
        ),
        const SizedBox(height: 8),
        for (final row in _rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                AssetAvatar.parts(
                  ticker: row.$1,
                  network: row.$2,
                  size: 32,
                  showNetworkBadge: false,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(row.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                _quoteLabel(portfolio, prices.liveQuote(row.$1)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _quoteLabel(PortfolioController portfolio, PricePoint? quote) {
    if (quote == null) {
      return const Text('Unavailable', style: TextStyle(fontWeight: FontWeight.w600));
    }
    if (!quote.changeKnown) {
      return Text(portfolio.unitPrice(quote.priceUsd), style: const TextStyle(fontWeight: FontWeight.w700));
    }
    final up = quote.change24hPct >= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(portfolio.unitPrice(quote.priceUsd), style: const TextStyle(fontWeight: FontWeight.w700)),
        Text(
          '${up ? '+' : ''}${quote.change24hPct.toStringAsFixed(2)}%',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: up ? AetherColors.success : AetherColors.danger,
          ),
        ),
      ],
    );
  }
}
