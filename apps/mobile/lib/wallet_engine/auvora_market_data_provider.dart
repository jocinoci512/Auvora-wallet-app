import 'dart:convert';

import 'package:http/http.dart' as http;

import '../account/auvora_api_config.dart';
import 'market_data_provider.dart';
import 'models.dart';

/// Public Auvora market quotes. No account and no provider credential.
class AuvoraMarketDataProvider implements MarketDataProvider {
  AuvoraMarketDataProvider({
    http.Client? client,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _baseUrl = (baseUrl ?? AuvoraApiConfig.marketBaseUrl).replaceAll(RegExp(r'/+$'), '');

  final http.Client _client;
  final String _baseUrl;

  static const _networks = {
    'BTC': 'BITCOIN',
    'ETH': 'ETHEREUM',
    'BNB': 'BNB_SMART_CHAIN',
    'SOL': 'SOLANA',
    'TRX': 'TRON',
    'POL': 'POLYGON',
    'USDT': 'ETHEREUM',
    'USDC': 'ETHEREUM',
  };

  @override
  String get id => 'auvora-api';

  @override
  Future<Map<String, PricePoint>> fetchQuotes(Iterable<String> symbols) async {
    if (_baseUrl.isEmpty) {
      throw StateError('Auvora market API is not configured.');
    }
    final wanted = [
      for (final symbol in symbols)
        if (_networks.containsKey(symbol.toUpperCase())) symbol.toUpperCase(),
    ];
    if (wanted.isEmpty) return {};

    final overview = await _get('/api/v1/market-data/overview');
    final assets = overview['assets'];
    final out = <String, PricePoint>{};
    if (assets is List) {
      for (final row in assets) {
        final point = _quote(row);
        if (point != null && wanted.contains(point.symbol)) {
          out[point.symbol] = point;
        }
      }
    }
    for (final symbol in wanted) {
      if (out.containsKey(symbol)) continue;
      try {
        final row = await _get(
          '/api/v1/market-data/prices?symbol=$symbol&network=${_networks[symbol]}',
        );
        final point = _quote(row);
        if (point != null) out[symbol] = point;
      } catch (_) {
        // Keep the quotes that succeeded. Another provider can fill this symbol.
      }
    }
    if (out.isEmpty) {
      throw StateError('Auvora market API returned no usable quotes.');
    }
    return out;
  }

  @override
  Future<List<double>> fetchHistory(String symbol, ChartRange range) async {
    final network = _networks[symbol.toUpperCase()];
    if (network == null || _baseUrl.isEmpty) return const [];
    final apiRange = switch (range) {
      ChartRange.d1 => '1d',
      ChartRange.d7 => '7d',
      ChartRange.d30 => '30d',
      ChartRange.y1 => '1y',
      ChartRange.all => 'all',
    };
    final data = await _get(
      '/api/v1/market-data/charts?symbol=${symbol.toUpperCase()}&network=$network&range=$apiRange',
    );
    final bars = data['bars'];
    if (bars is! List || bars.length < 2) return const [];
    final closes = <double>[];
    for (final bar in bars) {
      if (bar is! Map) continue;
      final close = _number(bar['close']);
      if (close == null || close <= 0) continue;
      closes.add(close);
    }
    if (closes.length < 2) return const [];
    return closes;
  }

  Future<Map<String, Object?>> _get(String path) async {
    final response = await _client
        .get(
          Uri.parse('$_baseUrl$path'),
          headers: const {
            'Accept': 'application/json',
            'User-Agent': 'AuvoraWallet/1.0-alpha (Flutter; Android)',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError('Auvora market API HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['success'] != true || decoded['data'] is! Map) {
      throw StateError('Auvora market API returned an unexpected response.');
    }
    return Map<String, Object?>.from(decoded['data'] as Map);
  }

  PricePoint? _quote(Object? row) {
    if (row is! Map) return null;
    final symbol = row['symbol']?.toString().toUpperCase();
    final price = _number(row['priceUsd']);
    if (symbol == null || !_networks.containsKey(symbol) || price == null || price <= 0) {
      return null;
    }
    return PricePoint(
      symbol: symbol,
      priceUsd: price,
      change24hPct: _number(row['change24hPct']) ?? 0,
      sparkline7d: const [],
      updatedAt: DateTime.tryParse(row['asOf']?.toString() ?? '') ?? DateTime.now(),
      providerId: id,
      marketCapUsd: _number(row['marketCapUsd']),
      volume24hUsd: _number(row['volume24hUsd']),
    );
  }

  double? _number(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}
