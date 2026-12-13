import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../account/ui/account_sync_banner.dart';
import '../portfolio/portfolio_controller.dart';
import '../preferences/preferences_controller.dart';
import '../release/network_env.dart';
import '../release/qa_app_identity.dart';
import '../release/release_config.dart';
import '../reliability/startup_timing.dart';
import '../state/wallet_controller.dart';
import '../theme/aether_theme.dart';
import '../wallet_engine/sync_coordinator.dart';
import 'home/activity_tab.dart';
import 'home/assets_tab.dart';
import 'home/home_tab.dart';
import 'home/more_tab.dart';
import 'home/search_screen.dart';
import 'testnet_banner.dart';

/// Post-unlock shell — four destinations keep thumb reach calm.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _bootstrapped = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootstrapped) return;
    _bootstrapped = true;
    final address = context.read<WalletController>().address;
    final wallet = context.read<WalletController>();
    final portfolio = context.read<PortfolioController>();
    final sync = context.read<SyncCoordinator>();
    final syncEngine = sync.syncEngine;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      StartupTiming.mark('homeShellFirstFrame');
      final cold = wallet.coldStartMs;
      if (cold != null) {
        syncEngine.recordColdStart(Duration(milliseconds: cold));
      }
      // Start lifecycle listeners immediately so the dashboard is interactive
      // even if RPC/market probes are slow or Alchemy is unavailable.
      sync.start(address: address, initialRefresh: false);
      try {
        await portfolio
            .bootstrap(address, accountAddresses: wallet.networkAddresses)
            .timeout(const Duration(seconds: 22));
      } catch (_) {
        // PortfolioController keeps cache on timeout; still finalize receipts.
      }
      if (ReleaseConfig.canBroadcastTestnet) {
        await portfolio.resumePendingEvmReceipts();
        await context.read<PreferencesController>().syncCompletedTransferNotifications();
      }
      StartupTiming.mark('homePortfolioBootstrapDone');
    });
  }

  @override
  void dispose() {
    // Coordinator lives in the provider tree for the app lifetime.
    super.dispose();
  }

  void openTab(int index) => setState(() => _index = index);

  void openSearch() {
    final portfolio = context.read<PortfolioController>();
    portfolio.setGlobalQuery('');
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => const SearchScreen(),
          ),
        )
        .then((_) {
      if (mounted) portfolio.setGlobalQuery('');
    });
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = context.watch<WalletController>().unlocked;
    if (!unlocked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final wallet = context.read<WalletController>();
        if (!wallet.unlocked && wallet.stage == AppStage.dashboard) {
          wallet.lock();
        }
      });
      return const Scaffold(
        body: Center(child: Text('Wallet locked. Enter your passcode to continue.')),
      );
    }
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (QaAppIdentity.isQaApp)
              const Material(
                color: Color(0xFFB54708),
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'AUVORA WALLET QA · TESTNET',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                ),
              ),
            if (AuvoraNetworkEnv.isTestnet) const TestnetBanner(),
            const AccountSyncBanner(),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1120 : double.infinity),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            NavigationRail(
                              selectedIndex: _index,
                              onDestinationSelected: openTab,
                              labelType: NavigationRailLabelType.all,
                              backgroundColor: Colors.transparent,
                              leading: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: IconButton(
                                  tooltip: 'Search',
                                  onPressed: openSearch,
                                  style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                                  icon: const Icon(Icons.search_rounded),
                                ),
                              ),
                              destinations: const [
                                NavigationRailDestination(
                                  icon: Icon(Icons.home_outlined),
                                  selectedIcon: Icon(Icons.home_rounded),
                                  label: Text('Home'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.pie_chart_outline_rounded),
                                  selectedIcon: Icon(Icons.pie_chart_rounded),
                                  label: Text('Assets'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.receipt_long_outlined),
                                  selectedIcon: Icon(Icons.receipt_long_rounded),
                                  label: Text('Activity'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.person_outline_rounded),
                                  selectedIcon: Icon(Icons.person_rounded),
                                  label: Text('More'),
                                ),
                              ],
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(child: _pageAt(_index, desktop: true)),
                          ],
                        )
                      : IndexedStack(
                          index: _index,
                          children: [
                            _pageAt(0, desktop: false),
                            const AssetsTab(),
                            const ActivityTab(),
                            const MoreTab(),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: AetherColors.borderFor(context).withValues(alpha: 0.85)),
                ),
              ),
              child: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: openTab,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.pie_chart_outline_rounded),
                    selectedIcon: Icon(Icons.pie_chart_rounded),
                    label: 'Assets',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long_rounded),
                    label: 'Activity',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline_rounded),
                    selectedIcon: Icon(Icons.person_rounded),
                    label: 'More',
                  ),
                ],
              ),
            ),
    );
  }

  Widget _pageAt(int index, {required bool desktop}) {
    switch (index) {
      case 0:
        return HomeTab(
          desktop: desktop,
          onOpenAssets: () => openTab(1),
          onOpenActivity: () => openTab(2),
          onOpenSearch: openSearch,
          onOpenMore: () => openTab(3),
        );
      case 1:
        return const AssetsTab();
      case 2:
        return const ActivityTab();
      default:
        return const MoreTab();
    }
  }
}
