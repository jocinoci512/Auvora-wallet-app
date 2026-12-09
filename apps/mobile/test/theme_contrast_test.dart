import 'dart:math' as math;

import 'package:auvora_wallet/portfolio/portfolio_controller.dart';
import 'package:auvora_wallet/theme/aether_theme.dart';
import 'package:auvora_wallet/ui/home/activity_tab.dart';
import 'package:auvora_wallet/ui/home/assets_tab.dart';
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

  test('theme text pairs meet WCAG AA for normal text', () {
    expect(_contrast(AetherColors.muted, AetherColors.mist), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.muted, Colors.white), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.mutedOnDark, AetherColors.surfaceDark), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.ink, AetherColors.mist), greaterThanOrEqualTo(4.5));
    expect(_contrast(const Color(0xFFF2F4F7), AetherColors.surfaceDark), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.success, Colors.white), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.successOnDark, AetherColors.surfaceDark), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.danger, Colors.white), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.dangerOnDark, AetherColors.surfaceDark), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.warn, Colors.white), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.warnOnDark, const Color(0xFF0F1318)), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.warnOnDark, AetherColors.surfaceDark), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.lagoonOnDark, AetherColors.surfaceDark), greaterThanOrEqualTo(4.5));
    expect(_contrast(AetherColors.lagoonOnDark, const Color(0xFF0F1318)), greaterThanOrEqualTo(4.5));
    expect(_contrast(Colors.white, AetherColors.lagoon), greaterThanOrEqualTo(4.5));
  });

  test('status bar icons follow theme brightness', () {
    final light = buildAetherTheme(brightness: Brightness.light);
    final dark = buildAetherTheme(brightness: Brightness.dark);
    expect(light.appBarTheme.systemOverlayStyle?.statusBarIconBrightness, Brightness.dark);
    expect(dark.appBarTheme.systemOverlayStyle?.statusBarIconBrightness, Brightness.light);
    expect(light.appBarTheme.systemOverlayStyle?.systemNavigationBarIconBrightness, Brightness.dark);
    expect(dark.appBarTheme.systemOverlayStyle?.systemNavigationBarIconBrightness, Brightness.light);
  });

  testWidgets('asset and activity filters stay on screen at a narrow large-font width', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final portfolio = PortfolioController();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: MaterialApp(
          theme: buildAetherTheme(brightness: Brightness.light),
          home: MultiProvider(
            providers: [
              ChangeNotifierProvider<PortfolioController>.value(value: portfolio),
              Provider<PriceService>(create: (_) => PriceService(providers: const [])),
            ],
            child: const Scaffold(
              body: Column(
                children: [
                  SizedBox(height: 280, child: AssetsTab()),
                  Expanded(child: ActivityTab()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Balance'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final width = tester.view.physicalSize.width;
    expect(tester.getRect(find.text('Balance')).right, lessThanOrEqualTo(width + 1));
    expect(tester.getRect(find.text('Cancelled')).right, lessThanOrEqualTo(width + 1));
  });
}

double _contrast(Color foreground, Color background) {
  final lighter = math.max(_luminance(foreground), _luminance(background));
  final darker = math.min(_luminance(foreground), _luminance(background));
  return (lighter + 0.05) / (darker + 0.05);
}

double _luminance(Color color) {
  double channel(double value) {
    return value <= 0.03928 ? value / 12.92 : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b);
}
