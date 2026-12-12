import 'dart:convert';

import 'package:http/http.dart' as http;

import '../release/integration_config.dart';
import 'models.dart';
import 'market_data_provider.dart';

/// CoinGecko simple price + market_chart provider. Fails soft on network errors.
///
/// Optional compile-time key (never commit secrets):
/// `--dart-define=COINGECKO_API_KEY=...` → [IntegrationConfig.coinGeckoApiKey]
class CoinGeckoMarketDataProvider extends MarketDataProvider {
  CoinGeckoMarketDataProvider({
    http.Client? client,
    String? apiKey,
  })  : _client = client ?? http.Client(),
        _apiKey = apiKey ?? IntegrationConfig.coinGeckoApiKey;

  final http.Client _client;
  final String _apiKey;

  static const _ids = {
    'BTC': 'bitcoin',
    'ETH': 'ethereum',
    'SOL': 'solana',
    'BNB': 'binancecoin',
    'TRX': 'tron',
    'POL': 'polygon-ecosystem-token',
    'AVAX': 'avalanche-2',
    'USDC': 'usd-coin',
    'USDT': 'tether',
  };

  @override
  String get id => 'coingecko';

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'AuvoraWallet/1.0-alpha (Flutter; Android)',
    };
    if (_apiKey.isNotEmpty) {
      // Demo keys use x-cg-demo-api-key; Pro keys use x-cg-pro-api-key.
      headers[_apiKey.startsWith('CG-') ? 'x-cg-demo-api-key' : 'x-cg-pro-api-key'] = _apiKey;
    }
    return headers;
  }

  @override
  Future<Map<String, PricePoint>> fetchQuotes(Iterable<String> symbols) async {
    final wanted = [
      for (final symbol in symbols)
        if (_ids.containsKey(symbol)) symbol,
    ];
    if (wanted.isEmpty) return {};

    final ids = [for (final s in wanted) _ids[s]!].join(',');
    final uri = Uri.parse(
      'https://api.coingecko.com/api/v3/simple/price'
      '?ids=$ids&vs_currencies=usd&include_24hr_change=true'
      '&include_market_cap=true&include_24hr_vol=true',
    );
    final response = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (response.statusCode == 429) {
      throw StateError('CoinGecko rate limited (429)');
    }
    if (response.statusCode != 200) {
      throw StateError('CoinGecko HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return {};

    final now = DateTime.now();
    final out = <String, PricePoint>{};
    for (final symbol in wanted) {
      final id = _ids[symbol]!;
      final row = decoded[id];
      if (row is! Map) continue;
      final price = (row['usd'] as num?)?.toDouble();
      if (price == null) continue;
      final change = (row['usd_24h_change'] as num?)?.toDouble() ?? 0;
      out[symbol] = PricePoint(
        symbol: symbol,
        priceUsd: price,
        change24hPct: change,
        sparkline7d: const [],
        updatedAt: now,
        marketCapUsd: (row['usd_market_cap'] as num?)?.toDouble(),
        volume24hUsd: (row['usd_24h_vol'] as num?)?.toDouble(),
      );
    }
    if (out.isEmpty) {
      throw StateError('CoinGecko returned no usable quotes');
    }
    return out;
  }

  @override
  Future<List<double>> fetchHistory(String symbol, ChartRange range) async {
    final id = _ids[symbol];
    if (id == null) return const [];
    final days = switch (range) {
      ChartRange.d1 => '1',
      ChartRange.d7 => '7',
      ChartRange.d30 => '30',
      ChartRange.y1 => '365',
      ChartRange.all => 'max',
    };
    final uri = Uri.parse(
      'https://api.coingecko.com/api/v3/coins/$id/market_chart'
      '?vs_currency=usd&days=$days',
    );
    final response = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
    if (response.statusCode == 429) {
      throw StateError('CoinGecko rate limited (429)');
    }
    if (response.statusCode != 200) {
      throw StateError('CoinGecko HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final prices = decoded['prices'];
    if (prices is! List) return const [];
    final values = <double>[
      for (final row in prices)
        if (row is List && row.length >= 2) (row[1] as num).toDouble(),
    ];
    if (values.length <= 64) return values;
    // Downsample for chart rendering.
    final step = (values.length / 64).ceil();
    return [for (var i = 0; i < values.length; i += step) values[i]];
  }

  @override
  Future<List<MarketObservation>> fetchObservations(String symbol, ChartRange range) async {
    final id = _ids[symbol];
    if (id == null) return const [];
    final days = switch (range) {
      ChartRange.d1 => '1',
      ChartRange.d7 => '7',
      ChartRange.d30 => '30',
      ChartRange.y1 => '365',
      ChartRange.all => 'max',
    };
    final uri = Uri.parse(
      'https://api.coingecko.com/api/v3/coins/$id/market_chart'
      '?vs_currency=usd&days=$days',
    );
    final response = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final prices = decoded['prices'];
    if (prices is! List) return const [];
    final points = <MarketObservation>[];
    for (final row in prices) {
      if (row is! List || row.length < 2 || row[0] is! num || row[1] is! num) continue;
      final close = (row[1] as num).toDouble();
      if (!close.isFinite || close <= 0) continue;
      points.add(
        MarketObservation(
          at: DateTime.fromMillisecondsSinceEpoch((row[0] as num).toInt(), isUtc: true),
          close: close,
        ),
      );
    }
    if (points.length < 2) return const [];
    if (points.length <= 64) return points;
    final step = (points.length / 64).ceil();
    return [for (var i = 0; i < points.length; i += step) points[i]];
  }
}
