import 'dart:convert';

import 'package:auvora_wallet/wallet_engine/auvora_market_data_provider.dart';
import 'package:auvora_wallet/wallet_engine/market_data_provider.dart';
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

  test('Auvora quotes keep the production fields and genuine chart closes', () async {
    final provider = AuvoraMarketDataProvider(
      baseUrl: 'https://api.auvorawallet.com',
      client: MockClient((request) async {
        expect(request.url.host, 'api.auvorawallet.com');
        if (request.url.path.endsWith('/overview')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'assets': [
                  {
                    'symbol': 'BTC',
                    'priceUsd': '47387.12',
                    'change24hPct': '0.613',
                    'marketCapUsd': '953600000000',
                    'volume24hUsd': '28200000000',
                    'asOf': '2026-12-12T01:47:08.782Z',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/charts')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'bars': [
                  {'bucketStart': '2026-12-12T00:00:00.000Z', 'close': '47131.2'},
                  {'bucketStart': '2026-12-12T02:00:00.000Z', 'close': '47429.8'},
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{"success":false,"data":null}', 404);
      }),
    );

    final quotes = await provider.fetchQuotes(const ['BTC', 'USDT']);
    expect(quotes['BTC']!.priceUsd, closeTo(47387.12, 0.001));
    expect(quotes['BTC']!.change24hPct, closeTo(0.613, 0.0001));
    expect(quotes['BTC']!.marketCapUsd, 953600000000);
    expect(quotes['BTC']!.volume24hUsd, 28200000000);
    expect(quotes.containsKey('USDT'), isFalse);
    final chart = await provider.fetchHistory('BTC', ChartRange.d1);
    expect(chart, [47131.2, 47429.8]);
    final observations = await provider.fetchObservations('BTC', ChartRange.d1);
    expect(observations.last.at.difference(observations.first.at), const Duration(hours: 2));
    expect(quotes['BTC']!.changeKnown, isTrue);
    expect(quotes['BTC']!.timestampKnown, isTrue);
  });

  test('a missing market timestamp or change is not invented', () async {
    final provider = AuvoraMarketDataProvider(
      baseUrl: 'https://api.auvorawallet.com',
      client: MockClient((request) async {
        final symbol = request.url.queryParameters['symbol'];
        if (symbol == 'ETH') {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'symbol': 'ETH',
                'priceUsd': '1500',
                'change24hPct': '1',
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'symbol': 'BTC',
              'priceUsd': '48000',
              'asOf': '2026-12-12T16:13:45.599Z',
            },
          }),
          200,
        );
      }),
    );
    final quotes = await provider.fetchQuotes(const ['BTC', 'ETH']);
    expect(quotes.containsKey('ETH'), isFalse);
    expect(quotes['BTC']!.changeKnown, isFalse);
    expect(quotes['BTC']!.priceUsd, 48000);
  });

  test('POL and USDT quotes use their own production networks', () async {
    final provider = AuvoraMarketDataProvider(
      baseUrl: 'https://api.auvorawallet.com',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/overview')) {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'assets': []},
            }),
            200,
          );
        }
        final symbol = request.url.queryParameters['symbol'];
        final network = request.url.queryParameters['network'];
        if (symbol == 'POL') expect(network, 'POLYGON');
        if (symbol == 'USDT') expect(network, 'ETHEREUM');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'symbol': symbol,
              'network': network,
              'priceUsd': symbol == 'USDT' ? '0.9998' : '0.42',
              'change24hPct': '0.01',
              'marketCapUsd': '100',
              'volume24hUsd': '50',
              'asOf': '2026-12-12T16:13:45.599Z',
              'contractAddress': symbol == 'USDT'
                  ? '0xdac17f958d2ee523a2206206994597c13d831ec7'
                  : null,
            },
          }),
          200,
        );
      }),
    );
    final quotes = await provider.fetchQuotes(const ['POL', 'USDT']);
    expect(quotes['USDT']!.priceUsd, closeTo(0.9998, 0.0000001));
    expect(quotes['POL']!.priceUsd, closeTo(0.42, 0.0000001));
    expect(quotes['POL']!.marketCapUsd, 100);
  });

  test('missing Auvora assets are filled by the next live provider', () async {
    SharedPreferences.setMockInitialValues({});
    final auvora = AuvoraMarketDataProvider(
      baseUrl: 'https://api.auvorawallet.com',
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'assets': [
                {
                  'symbol': 'ETH',
                  'priceUsd': '1455.33',
                  'change24hPct': '1.2',
                  'marketCapUsd': '175000000000',
                  'volume24hUsd': '9000000000',
                  'asOf': '2026-12-12T01:47:08.782Z',
                },
              ],
            },
          }),
          200,
        );
      }),
    );
    final gecko = CoinGeckoMarketDataProvider(
      apiKey: '',
      client: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'tether': {
              'usd': 1.0,
              'usd_24h_change': 0.01,
              'usd_market_cap': 140000000000,
              'usd_24h_vol': 50000000000,
            },
          }),
          200,
        );
      }),
    );
    final service = PriceService(providers: [auvora, gecko, SeededMarketDataProvider()]);
    await service.refreshQuotes(const ['ETH', 'USDT']);
    expect(service.liveQuote('ETH')!.priceUsd, closeTo(1455.33, 0.001));
    expect(service.liveQuote('USDT')!.priceUsd, closeTo(1, 0.000001));
    expect(service.liveQuote('USDT')!.providerId, 'coingecko');
    expect(service.priceSourceLabel, 'Live');
  });

  test('a seeded failover is not shown as a live quote', () async {
    SharedPreferences.setMockInitialValues({});
    final service = PriceService(providers: [SeededMarketDataProvider()]);
    await service.refreshQuotes(const ['BTC']);
    expect(service.liveQuote('BTC'), isNull);
    expect(service.activeProviderId, 'seeded-offline');
  });
}
