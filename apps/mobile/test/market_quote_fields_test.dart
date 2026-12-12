import 'dart:convert';

import 'package:auvora_wallet/wallet_engine/coincap_market_data_provider.dart';
import 'package:auvora_wallet/wallet_engine/coingecko_market_data_provider.dart';
import 'package:auvora_wallet/wallet_engine/price_service.dart';
import 'package:auvora_wallet/wallet_engine/seeded_market_data_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CoinGecko quotes keep market cap and volume and do not invent a chart', () async {
    final provider = CoinGeckoMarketDataProvider(
      apiKey: '',
      client: MockClient((request) async {
        expect(request.url.queryParameters['include_market_cap'], 'true');
        expect(request.url.queryParameters['include_24hr_vol'], 'true');
        return http.Response(
          jsonEncode({
            'tether': {
              'usd': 0.9998,
              'usd_24h_change': -0.02,
              'usd_market_cap': 140000000000,
              'usd_24h_vol': 52000000000,
            },
          }),
          200,
        );
      }),
    );

    final quotes = await provider.fetchQuotes(const ['USDT']);
    expect(quotes['USDT']!.priceUsd, closeTo(0.9998, 0.0000001));
    expect(quotes['USDT']!.marketCapUsd, 140000000000);
    expect(quotes['USDT']!.volume24hUsd, 52000000000);
    expect(quotes['USDT']!.sparkline7d, isEmpty);
  });

  test('CoinCap quotes keep market cap and volume', () async {
    final provider = CoinCapMarketDataProvider(
      apiKey: '',
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'bitcoin',
                'priceUsd': '97000.12',
                'changePercent24Hr': '1.25',
                'marketCapUsd': '1900000000000',
                'volumeUsd24Hr': '28000000000',
              },
            ],
          }),
          200,
        );
      }),
    );

    final quotes = await provider.fetchQuotes(const ['BTC']);
    expect(quotes['BTC']!.priceUsd, closeTo(97000.12, 0.001));
    expect(quotes['BTC']!.marketCapUsd, 1900000000000);
    expect(quotes['BTC']!.volume24hUsd, 28000000000);
  });

  test('a seeded failover is not shown as a live quote', () async {
    SharedPreferences.setMockInitialValues({});
    final service = PriceService(providers: [SeededMarketDataProvider()]);
    await service.refreshQuotes(const ['BTC']);
    expect(service.liveQuote('BTC'), isNull);
    expect(service.activeProviderId, 'seeded-offline');
  });
}
