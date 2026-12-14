import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'account/account_controller.dart';
import 'account/vault_recovery_service.dart';
import 'account/vault_sync_service.dart';
import 'account/wallet_backend_sync.dart';
import 'connections/connections_controller.dart';
import 'connections/deep_link_router.dart';
import 'connections/wallet_connect_bootstrap.dart';
import 'connections/wallet_connect_provider.dart';
import 'connections/wc_chain_catalog.dart';
import 'intelligence/intelligence_controller.dart';
import 'portfolio/portfolio_controller.dart';
import 'portfolio/portfolio_repository.dart';
import 'preferences/models.dart';
import 'preferences/preferences_controller.dart';
import 'release/auvora_qa_local_evm.dart';
import 'release/qa_app_identity.dart';
import 'release/auvora_qa_local_solana.dart';
import 'release/integration_config.dart';
import 'reliability/startup_timing.dart';
import 'security/security_controller.dart';
import 'state/wallet_controller.dart';
import 'theme/aether_theme.dart';
import 'transfer/address_book.dart';
import 'ui/update_aware_shell.dart';
import 'ui/connections/deep_link_listener.dart';
import 'wallet_engine/asset_registry.dart';
import 'wallet_engine/bitcoin_rpc_adapter.dart';
import 'wallet_engine/blockchain_adapter.dart';
import 'wallet_engine/evm_rpc_adapter.dart';
import 'wallet_engine/key_store.dart';
import 'wallet_engine/network_manager.dart';
import 'wallet_engine/price_service.dart';
import 'wallet_engine/solana_intent_reconciliation.dart';
import 'wallet_engine/sync_coordinator.dart';
import 'wallet_engine/sync_engine.dart';
import 'release/auvora_qa_local_erc20.dart';
import 'release/auvora_qa_local_trc20.dart';
import 'wallet_engine/transaction_engine.dart';
import 'wallet_engine/models.dart';
import 'wallet_engine/solana_rpc_adapter.dart';
import 'wallet_engine/tron_rpc_adapter.dart';
import 'wallet_engine/wallet_engine.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  QaAppIdentity.assertConfigured();
  StartupTiming.markAppStart();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  // Status-bar icon color follows the active theme inside MaterialApp.
  // Never block first frame on Reown WalletKit (can take many seconds on
  // Android). Preview shell is instant; live upgrade runs after first paint.
  // Never log WC_PROJECT_ID value. Never inject Alchemy key here.
  final wcBootstrap = WalletConnectBootstrap.previewShell(
    projectId: IntegrationConfig.wcProjectId,
  );
  StartupTiming.mark('runApp');
  runApp(AuvoraApp(wcBootstrap: wcBootstrap));
}

class AuvoraApp extends StatefulWidget {
  AuvoraApp({
    super.key,
    WalletConnectBootstrapResult? wcBootstrap,
  }) : wcBootstrap = wcBootstrap ??
            WalletConnectBootstrapResult(
              provider: PreviewWalletConnectProvider(),
              liveInitAttempted: false,
              liveInitSucceeded: false,
              fallbackReason: 'test/default preview',
            );

  final WalletConnectBootstrapResult wcBootstrap;

  @override
  State<AuvoraApp> createState() => _AuvoraAppState();
}

class _AuvoraAppState extends State<AuvoraApp> {
  late WalletConnectBootstrapResult _wcBootstrap;
  bool _liveUpgradeStarted = false;
  ThemeData? _cachedLight;
  ThemeData? _cachedDark;
  Object? _themeCacheKey;

  @override
  void initState() {
    super.initState();
    _wcBootstrap = widget.wcBootstrap;
    if (_wcBootstrap.liveInitDeferred) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // ignore: discarded_futures
        _upgradeWalletConnect();
      });
    }
  }

  Future<void> _upgradeWalletConnect() async {
    if (_liveUpgradeStarted || !mounted) return;
    _liveUpgradeStarted = true;
    StartupTiming.mark('wcLiveInitStart');
    final result = await WalletConnectBootstrap.upgradeToLive(
      projectId: IntegrationConfig.wcProjectId,
    );
    StartupTiming.mark('wcLiveInitDone');
    if (!mounted) {
      await result.provider.dispose();
      return;
    }
    setState(() => _wcBootstrap = result);
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(create: (_) => AssetRegistry()),
        Provider(
          create: (_) => BlockchainLayer(
            adapters: [
              BitcoinRpcBlockchainAdapter(
                providerCode: 'btc-rpc',
                explorerBaseUrl: 'https://mempool.space/testnet/tx/',
              ),
              EvmRpcBlockchainAdapter(
                chain: ChainId.ethereum,
                providerCode: 'eth-rpc',
                explorerBaseUrl: AuvoraQaLocalEvm.isActive
                    ? 'auvora-local-evm://tx/'
                    : 'https://sepolia.etherscan.io/tx/',
              ),
              SolanaRpcBlockchainAdapter(
                providerCode: 'sol-rpc',
                explorerBaseUrl: AuvoraQaLocalSolana.isActive
                    ? 'auvora-local-solana://tx/'
                    : 'https://solscan.io/tx/',
              ),
              EvmRpcBlockchainAdapter(
                chain: ChainId.bnbSmartChain,
                providerCode: 'bsc-rpc',
                explorerBaseUrl: 'https://testnet.bscscan.com/tx/',
              ),
              TronRpcBlockchainAdapter(
                providerCode: 'tron-rpc',
                explorerBaseUrl: 'https://nile.tronscan.org/#/transaction/',
              ),
              EvmRpcBlockchainAdapter(
                chain: ChainId.polygon,
                providerCode: 'polygon-rpc',
                explorerBaseUrl: 'https://amoy.polygonscan.com/tx/',
              ),
            ],
          ),
        ),
        Provider(create: (_) => SecureKeyStore()),
        ChangeNotifierProvider(
          create: (context) => NetworkManager(
            blockchainLayer: context.read<BlockchainLayer>(),
          ),
        ),
        Provider(create: (_) => PriceService()),
        Provider(
          create: (context) => WalletEngine(
            keyStore: context.read<SecureKeyStore>(),
            blockchainLayer: context.read<BlockchainLayer>(),
          ),
        ),
        ProxyProvider2<WalletEngine, BlockchainLayer, TransactionEngine>(
          update: (_, walletEngine, blockchainLayer, __) => TransactionEngine(
            walletEngine: walletEngine,
            blockchainLayer: blockchainLayer,
            localToken: AuvoraQaLocalErc20.forAsset,
            localTronToken: AuvoraQaLocalTrc20.forAsset,
          ),
        ),
        ProxyProvider5<WalletEngine, BlockchainLayer, AssetRegistry,
            PriceService, NetworkManager, SyncEngine>(
          update: (_, walletEngine, blockchainLayer, assetRegistry,
              priceService, networkManager, previous) {
            // Reuse the same SyncEngine so coordinator diagnostics and portfolio
            // refreshes share one cache / status surface across rebuilds.
            return previous ??
                SyncEngine(
                  walletEngine: walletEngine,
                  blockchainLayer: blockchainLayer,
                  assetRegistry: assetRegistry,
                  priceService: priceService,
                  networkManager: networkManager,
                );
          },
        ),
        ProxyProvider<SyncEngine, PortfolioRepository>(
          update: (_, syncEngine, previous) =>
              previous ?? PortfolioRepository(syncEngine: syncEngine),
        ),
        ChangeNotifierProxyProvider<WalletEngine, WalletController>(
          create: (_) => WalletController(),
          update: (_, walletEngine, controller) =>
              controller!..attachEngine(walletEngine),
        ),
        ChangeNotifierProxyProvider<PortfolioRepository, PortfolioController>(
          create: (_) => PortfolioController(),
          update: (_, repository, controller) =>
              controller!..attachRepository(repository),
        ),
        // Auvora account (backend identity) — before prefs/security so they can attach.
        ChangeNotifierProvider(
          create: (_) {
            final c = AccountController();
            // ignore: discarded_futures
            c.bootstrap();
            return c;
          },
        ),
        ChangeNotifierProxyProvider2<PortfolioController, AccountController,
            PreferencesController>(
          create: (_) {
            final controller = PreferencesController();
            // ignore: discarded_futures
            controller.bootstrap();
            return controller;
          },
          update: (_, portfolio, account, controller) => controller!
            ..attachPortfolio(portfolio)
            ..attachAccount(account),
        ),
        ChangeNotifierProxyProvider4<SyncEngine, NetworkManager,
            PortfolioController, PreferencesController, SyncCoordinator>(
          create: (context) => SyncCoordinator(
            syncEngine: context.read<SyncEngine>(),
            networkManager: context.read<NetworkManager>(),
            portfolio: context.read<PortfolioController>(),
            preferences: context.read<PreferencesController>(),
            reconcileIntents: () => reconcileOpenSolanaIntents(
              onIntents: context.read<PortfolioController>().mergeIntentActivity,
            ),
          ),
          update: (_, syncEngine, networkManager, portfolio, preferences,
              coordinator) {
            coordinator ??= SyncCoordinator(
              syncEngine: syncEngine,
              networkManager: networkManager,
              portfolio: portfolio,
              preferences: preferences,
              reconcileIntents: () => reconcileOpenSolanaIntents(
                onIntents: portfolio.mergeIntentActivity,
              ),
            );
            coordinator.attachPreferences(preferences);
            return coordinator;
          },
        ),
        ChangeNotifierProvider(
          create: (_) {
            final c =
                ConnectionsController(walletConnect: _wcBootstrap.provider);
            c.liveRelayStatus = _wcBootstrap.usingLiveRelay
                ? 'Live Reown WalletKit'
                : (_wcBootstrap.fallbackReason ?? 'Preview WalletConnect');
            c.bootstrapFallbackReason = _wcBootstrap.fallbackReason;
            // ignore: discarded_futures
            c.bootstrap();
            return c;
          },
        ),
        ChangeNotifierProvider(
          create: (_) => DeepLinkRouter(provider: _wcBootstrap.provider),
        ),
        ChangeNotifierProxyProvider2<WalletController, ConnectionsController,
            _WcAccountBinder>(
          create: (_) => _WcAccountBinder(_wcBootstrap),
          update: (_, wallet, connections, binder) => binder!
            ..bind(
                wallet: wallet,
                connections: connections,
                bootstrap: _wcBootstrap),
        ),
        ChangeNotifierProvider(
          create: (_) {
            final controller = IntelligenceController();
            // ignore: discarded_futures
            controller.bootstrap();
            return controller;
          },
        ),
        ChangeNotifierProxyProvider4<WalletController, WalletEngine,
            ConnectionsController, AccountController, SecurityController>(
          create: (_) => SecurityController(),
          update: (_, walletController, walletEngine, connections, account,
                  controller) =>
              controller!
                ..attach(
                    walletController: walletController,
                    walletEngine: walletEngine)
                ..attachConnections(connections)
                ..attachAccount(account),
        ),
        ChangeNotifierProvider(create: (_) => AddressBookStore()),
        ChangeNotifierProxyProvider2<AccountController, WalletController,
            WalletBackendSync>(
          create: (_) => WalletBackendSync(),
          update: (_, account, wallet, sync) => (sync ?? WalletBackendSync())
            ..attach(account: account, wallet: wallet),
        ),
        ChangeNotifierProvider(create: (_) => VaultSyncService()),
        ChangeNotifierProvider(create: (_) => VaultRecoveryService()),
        ChangeNotifierProxyProvider3<AccountController, WalletController,
            VaultSyncService, _VaultSyncBinder>(
          create: (_) => _VaultSyncBinder(),
          update: (_, account, wallet, vaultSync, binder) => binder!
            ..bind(
              account: account,
              wallet: wallet,
              vaultSync: vaultSync,
            ),
        ),
        ChangeNotifierProxyProvider2<AccountController, VaultRecoveryService,
            _VaultRecoveryBinder>(
          create: (_) => _VaultRecoveryBinder(),
          update: (_, account, recovery, binder) => binder!
            ..bind(account: account, recovery: recovery),
        ),
        // Applies deferred live WC provider without rebuilding the whole tree.
        ChangeNotifierProxyProvider2<ConnectionsController, DeepLinkRouter,
            _WcLiveUpgrader>(
          create: (_) => _WcLiveUpgrader(),
          update: (_, connections, deepLinks, upgrader) => upgrader!
            ..apply(
              connections: connections,
              deepLinks: deepLinks,
              bootstrap: _wcBootstrap,
            ),
        ),
      ],
      child: Consumer<PreferencesController>(
        builder: (context, prefs, _) {
          // Ensure WC account registration + mnemonic binding when wallet unlocks.
          context.watch<_WcAccountBinder>();
          context.watch<_WcLiveUpgrader>();
          context.watch<WalletBackendSync>();
          context.watch<_VaultSyncBinder>();
          context.watch<_VaultRecoveryBinder>();
          final a11y = prefs.accessibility;
          final scale = a11y.textScale.clamp(0.85, 1.35);
          // GoogleFonts + ThemeData copy is expensive — rebuild only when inputs change.
          final themeKey = (
            a11y.highContrast,
            a11y.largeTouchTargets,
            prefs.accent,
          );
          if (_themeCacheKey != themeKey ||
              _cachedLight == null ||
              _cachedDark == null) {
            _themeCacheKey = themeKey;
            final accent = accentColorFor(prefs.accent);
            _cachedLight = buildAetherTheme(
              brightness: Brightness.light,
              highContrast: a11y.highContrast,
              largeTouchTargets: a11y.largeTouchTargets,
              accentColor: accent,
            );
            _cachedDark = buildAetherTheme(
              brightness: Brightness.dark,
              highContrast: a11y.highContrast,
              largeTouchTargets: a11y.largeTouchTargets,
              accentColor: accent,
            );
          }
          return MaterialApp(
            title: 'Auvora Wallet',
            debugShowCheckedModeBanner: false,
            theme: _cachedLight!,
            darkTheme: _cachedDark!,
            themeMode: prefs.materialThemeMode,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: [
              for (final code in kSupportedUiLanguageCodes)
                if (code == 'zh-Hant')
                  const Locale.fromSubtags(
                      languageCode: 'zh', scriptCode: 'Hant')
                else
                  Locale(code),
            ],
            locale: prefs.locale.languageCode == 'zh-Hant'
                ? Locale.fromSubtags(
                    languageCode: 'zh',
                    scriptCode: 'Hant',
                    countryCode: prefs.locale.regionCode,
                  )
                : Locale(prefs.locale.languageCode, prefs.locale.regionCode),
            builder: (context, child) {
              final media = MediaQuery.of(context);
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
                  statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
                ),
                child: MediaQuery(
                data: media.copyWith(
                  textScaler: TextScaler.linear(
                    (media.textScaler.scale(1.0) * scale).clamp(0.85, 1.6),
                  ),
                  boldText: a11y.highContrast ? true : media.boldText,
                ),
                child: Directionality(
                  textDirection: const {'ar', 'he', 'fa', 'ur'}
                          .contains(prefs.locale.languageCode)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  child: AnimatedTheme(
                    data: Theme.of(context),
                    duration: a11y.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: DeepLinkListener(
                        child: child ?? const SizedBox.shrink()),
                  ),
                ),
              ),
              );
            },
            home: const UpdateAwareShell(),
          );
        },
      ),
    );
  }
}

/// Swaps ConnectionsController onto the live provider once deferred Reown init
/// completes. Scheduled post-frame — never starts async work during build.
class _WcLiveUpgrader extends ChangeNotifier {
  WalletConnectBootstrapResult? _applied;
  bool _attachScheduled = false;

  void apply({
    required ConnectionsController connections,
    required DeepLinkRouter deepLinks,
    required WalletConnectBootstrapResult bootstrap,
  }) {
    if (identical(_applied?.provider, bootstrap.provider) &&
        _applied?.liveInitSucceeded == bootstrap.liveInitSucceeded &&
        _applied?.liveInitDeferred == bootstrap.liveInitDeferred) {
      return;
    }
    if (bootstrap.liveInitDeferred) {
      _applied = bootstrap;
      return;
    }
    if (_attachScheduled) return;
    _attachScheduled = true;
    final target = bootstrap;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _attachScheduled = false;
      if (identical(_applied?.provider, target.provider)) return;
      _applied = target;
      deepLinks.attachProvider(target.provider);
      await connections.attachWalletConnectProvider(
        target.provider,
        fallbackReason: target.fallbackReason,
      );
      notifyListeners();
    });
  }
}

/// Registers EVM CAIP accounts with Reown and binds mnemonic for local WC signing.
class _WcAccountBinder extends ChangeNotifier {
  _WcAccountBinder(this._bootstrap);

  WalletConnectBootstrapResult _bootstrap;
  String? _lastAddress;
  bool _boundMnemonic = false;
  bool _lastLive = false;

  void bind({
    required WalletController wallet,
    required ConnectionsController connections,
    required WalletConnectBootstrapResult bootstrap,
  }) {
    _bootstrap = bootstrap;

    if (!_boundMnemonic) {
      connections.attachMnemonicProvider(() async {
        try {
          return await wallet.revealRecoveryPhrase();
        } catch (_) {
          return null;
        }
      });
      _boundMnemonic = true;
    }

    final address = wallet.address;
    final live = _bootstrap.usingLiveRelay;
    if (address == null || address.isEmpty) return;
    if (!live) return;
    if (address == _lastAddress && live == _lastLive) return;
    _lastAddress = address;
    _lastLive = live;

    final accounts = <String, String>{
      for (final caip in WcChainCatalog.supportedEip155Chains) caip: address,
    };
    // Same ETH derivation for BSC/Polygon (m/44'/60').
    // ignore: discarded_futures
    connections.walletConnect.registerAccounts(accounts);
  }
}

/// After sign-in + unlock (or sign-in with empty local vault), sync encrypted vault.
/// Auto-uploads after first-device wallet create when [AccountPasswordSession] is fresh.
/// Poll pending vault recovery requests when signed in (trusted device).
class _VaultRecoveryBinder extends ChangeNotifier {
  String? _lastUserId;
  bool _scheduled = false;

  void bind({
    required AccountController account,
    required VaultRecoveryService recovery,
  }) {
    if (!account.isSignedIn) return;
    final userId = account.profile?.id;
    if (userId == null || userId.isEmpty || userId == _lastUserId) return;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _scheduled = false;
      _lastUserId = userId;
      await recovery.refreshPending(account: account);
      notifyListeners();
    });
  }
}

class _VaultSyncBinder extends ChangeNotifier {
  String? _lastKey;
  bool _scheduled = false;

  void bind({
    required AccountController account,
    required WalletController wallet,
    required VaultSyncService vaultSync,
  }) {
    if (!account.isSignedIn) return;
    final key =
        '${account.profile?.id}|${wallet.unlocked}|${wallet.vaults.length}|${wallet.wallet?.walletId}|${vaultSync.remoteEpoch}';
    if (key == _lastKey) return;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _scheduled = false;
      _lastKey = key;
      await vaultSync.reconcileFlags(account: account, wallet: wallet);
      notifyListeners();
    });
  }
}
