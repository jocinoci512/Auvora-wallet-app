import 'package:auvora_wallet/intelligence/portfolio_summaries.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/demo_controls.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/state/wallet_controller.dart';
import 'package:auvora_wallet/ui/welcome_screen.dart';
import 'package:auvora_wallet/account/account_controller.dart';
import 'package:auvora_wallet/wallet_engine/price_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('seeded prices are unavailable and are not described as cached', () {
    final prices = PriceService(providers: []);
    prices.activeProviderId = 'seeded-offline';
    expect(prices.priceSourceLabel, 'Unavailable');
    expect(prices.diagnosticsPriceSourceLabel, 'Unavailable');
    expect(prices.priceSourceLabel, isNot('Last known'));
    expect(
      prices.customerPriceBanner(priceError: true),
      'Live prices are unavailable. Dollar amounts are not confirmed market prices.',
    );
    expect(prices.customerPriceBanner(priceError: true), isNot(contains('last known')));
    expect(prices.customerPriceBanner(priceError: true), isNot(contains('cached')));
  });

  test('a cached live quote is last known, and a live error is not called seeded', () {
    final prices = PriceService(providers: []);
    prices.activeProviderId = 'cached';
    expect(prices.priceSourceLabel, 'Last known');
    expect(prices.customerPriceBanner(priceError: false), anyOf(isNull, contains('few minutes old')));

    prices.activeProviderId = 'coingecko';
    expect(prices.priceSourceLabel, 'Live');
    final liveError = prices.customerPriceBanner(priceError: true);
    expect(liveError, contains('last known'));
    expect(liveError, isNot(contains('not confirmed market prices')));
  });

  test('an old seeded fallback stays unavailable after bootstrap', () async {
    final prices = PriceService(providers: []);
    await prices.bootstrap();
    expect(prices.activeProviderId, 'seeded-offline');
    expect(prices.priceSourceLabel, 'Unavailable');
    expect(prices.customerPriceBanner(priceError: true), isNot(contains('last known')));
  });

  test('confirmed zero holdings are not described as a market move', () {
    final snap = _snap([
      _asset(balance: 0, unavailable: false),
    ]);
    expect(PortfolioIntelligence.summarize(snap), isEmpty);
  });

  test('a local test balance with no market value is not a portfolio move', () {
    final snap = _snap([
      _asset(balance: 1, unavailable: false).copyWith(marketValueExcluded: true, priceUsd: 0),
    ]);
    expect(snap.totalUsd, 0);
    expect(PortfolioIntelligence.summarize(snap), isEmpty);
  });

  test('an unreadable zero is unknown, not a confirmed empty portfolio', () {
    final snap = _snap([
      _asset(balance: 0, unavailable: true),
    ]);
    final lines = PortfolioIntelligence.summarize(snap);
    expect(lines, hasLength(1));
    expect(lines.single.text, 'Some balances could not be refreshed.');
    expect(lines.single.text, isNot(contains('changed little')));
  });

  test('release builds hide demo controls', () {
    expect(internalDemoControlsVisible(false), isFalse);
    expect(internalDemoControlsVisible(true), isTrue);
    expect(ReleaseConfig.allowFundingAddresses, isFalse);
    expect(ReleaseConfig.liveBroadcastEnabled, isFalse);
  });

  testWidgets('create and import do not require an account', (tester) async {
    final wallet = WalletController();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<WalletController>.value(value: wallet),
          ChangeNotifierProvider(create: (_) => AccountController()),
        ],
        child: const MaterialApp(home: WelcomeScreen()),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Create a new wallet'));
    await tester.pump();
    expect(wallet.stage, AppStage.createExplain);

    wallet.goWelcome();
    await tester.pump();
    await tester.tap(find.text('Import an existing wallet'));
    await tester.pump();
    expect(wallet.stage, AppStage.importPhrase);
    expect(find.text('Create account'), findsOneWidget);
  });
}

AssetHolding _asset({required double balance, required bool unavailable}) {
  return AssetHolding(
    id: 'btc',
    name: 'Bitcoin',
    ticker: 'BTC',
    network: AssetNetwork.bitcoin,
    balance: balance,
    priceUsd: 47000,
    change24hPct: -0.6,
    color: 0xFFF7931A,
    balanceUnavailable: unavailable,
  );
}

PortfolioSnapshot _snap(List<AssetHolding> assets) {
  return PortfolioSnapshot(
    assets: assets,
    transactions: const [],
    contacts: const [],
    trend7d: const [0, 0, 0, 0, 0, 0, 0],
    change24hUsd: 0,
    change24hPct: 0,
    updatedAt: DateTime.utc(2026, 12, 8),
    isPreview: false,
  );
}
