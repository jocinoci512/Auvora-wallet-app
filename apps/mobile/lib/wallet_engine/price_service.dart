import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../reliability/cache_store.dart';
import 'alchemy_prices_market_data_provider.dart';
import 'auvora_market_data_provider.dart';
import 'coincap_market_data_provider.dart';
import 'coingecko_market_data_provider.dart';
import 'market_data_provider.dart';
import 'models.dart';
import 'seeded_market_data_provider.dart';

class PriceService {
  PriceService({
    SharedPreferences? prefs,
    List<MarketDataProvider>? providers,
    CacheStore? cacheStore,
    this.refreshInterval = const Duration(minutes: 2),
  })  : _prefs = prefs,
        _cacheStore = cacheStore ?? CacheStore(prefs: prefs),
        _providers = providers ??
            [
              AuvoraMarketDataProvider(),
              CoinGeckoMarketDataProvider(),
              CoinCapMarketDataProvider(),
              AlchemyPricesMarketDataProvider(),
              SeededMarketDataProvider(),
            ];

  SharedPreferences? _prefs;
  final CacheStore _cacheStore;
  final List<MarketDataProvider> _providers;
  final Duration refreshInterval;
  Map<String, PricePoint> _cache = {};
  String? activeProviderId;
  bool lastHistoryFromSeed = false;
  DateTime? lastSuccessfulRefreshAt;
  String? lastRefreshError;
  DateTime? _lastRefreshAttemptAt;
  final Map<String, Map<ChartRange, List<double>>> _history = {};

  static const _kCache = 'auvora_price_cache_v1';
  static const _minRefreshGap = Duration(seconds: 20);

  bool get usingLiveProvider =>
      activeProviderId != null &&
      activeProviderId != 'seeded-offline' &&
      activeProviderId != 'cached';

  /// Customer-safe source label (no provider / demo / engineering jargon).
  String get priceSourceLabel {
    switch (activeProviderId) {
      case 'auvora-api':
      case 'coingecko':
      case 'coincap':
      case 'alchemy-prices':
        return 'Live';
      case 'seeded-offline':
        return 'Unavailable';
      case null:
        return _cache.isEmpty ? 'Unavailable' : 'Last known';
      default:
        return usingLiveProvider ? 'Live' : 'Last known';
    }
  }

  /// Detailed source for Settings → Diagnostics only (never Home).
  String get diagnosticsPriceSourceLabel {
    switch (activeProviderId) {
      case 'auvora-api':
        return 'Auvora';
      case 'coingecko':
        return 'CoinGecko';
      case 'coincap':
        return 'CoinCap';
      case 'alchemy-prices':
        return 'Alchemy Prices';
      case 'seeded-offline':
        return 'Unavailable';
      case null:
        return _cache.isEmpty ? 'none' : 'cache';
      default:
        return activeProviderId!;
    }
  }

  /// Customer banner. Seeded fallback is unavailable, never "last known" or cached.
  String? customerPriceBanner({required bool priceError}) {
    if (activeProviderId == 'seeded-offline') {
      return 'Live prices are unavailable. Dollar amounts are not confirmed market prices.';
    }
    if (priceError) {
      return 'Prices are temporarily unavailable. Showing last known values when available.';
    }
    if (showingStaleOrDemo) {
      return 'Prices may be a few minutes old. Pull to refresh.';
    }
    return null;
  }

  bool get showingStaleOrDemo {
    if (activeProviderId == 'seeded-offline') return true;
    if (usingLiveProvider) return false;
    if (_cache.values.any((p) => p.stale)) return true;
    return _cache.isNotEmpty;
  }

  /// A live quote already in memory. Seeded and stale rows are omitted.
  PricePoint? liveQuote(String symbol) {
    final point = _cache[symbol];
    if (point == null || point.stale || point.providerId == 'seeded-offline') return null;
    if (!usingLiveProvider &&
        point.providerId != 'auvora-api' &&
        point.providerId != 'coingecko' &&
        point.providerId != 'coincap' &&
        point.providerId != 'alchemy-prices') {
      return null;
    }
    if (!point.timestampKnown) return null;
    return point;
  }

  static List<double> _sparkline(PricePoint next, PricePoint? prior, bool seededFallback) {
    if (seededFallback) return const [];
    if (next.sparkline7d.isNotEmpty) return next.sparkline7d;
    final previous = prior?.sparkline7d ?? const <double>[];
    if (previous.length < 2) return const [];
    final flat = previous.every((value) => value == previous.first);
    return flat ? const [] : previous;
  }

  bool get cacheNeedsRefresh {
    // A seed fallback is not a live refresh. The next online sync must try again.
    if (activeProviderId == 'seeded-offline') return true;
    if (_cache.isEmpty) return true;
    final anchor = lastSuccessfulRefreshAt ??
        _cache.values.map((p) => p.updatedAt).fold<DateTime?>(null, (best, at) {
          if (best == null || at.isBefore(best)) return at;
          return best;
        });
    if (anchor == null) return true;
    return DateTime.now().difference(anchor) > refreshInterval;
  }

  Future<void> bootstrap() async {
    _prefs ??= await SharedPreferences.getInstance();
    final namespaced = await _cacheStore.read<Map<String, Object?>>(
      ns: CacheStore.nsPrices,
      id: 'quotes',
      decode: (raw) => Map<String, Object?>.from(raw as Map),
      allowStale: true,
    );
    if (namespaced != null) {
      _cache = {
        for (final entry in namespaced.data.entries)
          if (entry.value is Map)
            entry.key: PricePoint.fromJson(Map<String, Object?>.from(entry.value as Map)),
      };
    }
    final raw = _prefs?.getString(_kCache);
    if (_cache.isEmpty && raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _cache = {
          for (final entry in decoded.entries)
            if (entry.value is Map)
              entry.key.toString(): PricePoint.fromJson(
                Map<String, Object?>.from(entry.value as Map),
              ),
        };
      }
    }
    if (_cache.isEmpty) {
      final seed = await SeededMarketDataProvider().fetchQuotes(SeededMarketDataProvider.seed.keys);
      _cache = {
        for (final e in seed.entries)
          e.key: PricePoint(
            symbol: e.value.symbol,
            priceUsd: e.value.priceUsd,
            change24hPct: e.value.change24hPct,
            sparkline7d: e.value.sparkline7d,
            updatedAt: e.value.updatedAt,
            stale: false,
            changeKnown: e.value.changeKnown,
            timestampKnown: e.value.timestampKnown,
            providerId: 'seeded-offline',
          ),
      };
      activeProviderId = 'seeded-offline';
      await _persist();
    }
    // Skip live provider round-trip when a non-seed disk cache is still within TTL.
    // Cold start previously always hit CoinGecko→… even with a fresh cache
    // because _lastRefreshAttemptAt was null. Always attempt live after seed.
    final seededOnly = activeProviderId == 'seeded-offline';
    if (cacheNeedsRefresh || seededOnly) {
      await refreshQuotes(_cache.keys);
    } else if (lastSuccessfulRefreshAt == null && _cache.isNotEmpty) {
      // Restore freshness anchor from persisted quote timestamps.
      lastSuccessfulRefreshAt = _cache.values
          .map((p) => p.updatedAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
      activeProviderId ??= _cache.values
          .map((p) => p.providerId)
          .whereType<String>()
          .firstWhere((id) => id.isNotEmpty, orElse: () => 'cached');
    }
  }

  Future<void> refreshQuotes(Iterable<String> symbols, {bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        !cacheNeedsRefresh &&
        _cache.isNotEmpty &&
        activeProviderId != 'seeded-offline') {
      return;
    }
    if (!force &&
        _lastRefreshAttemptAt != null &&
        now.difference(_lastRefreshAttemptAt!) < _minRefreshGap &&
        !cacheNeedsRefresh) {
      return;
    }
    _lastRefreshAttemptAt = now;

    final pending = (symbols.isEmpty ? SeededMarketDataProvider.seed.keys : symbols)
        .map((symbol) => symbol.toUpperCase())
        .toSet();
    Object? lastError;
    var filledLive = false;
    for (final provider in _providers) {
      if (pending.isEmpty) break;
      if (provider.id == 'seeded-offline' && filledLive) break;
      try {
        final quotes = await provider.fetchQuotes(pending);
        if (quotes.isEmpty) continue;
        final seededFallback = provider.id == 'seeded-offline';
        if (seededFallback) {
          lastRefreshError = 'Live price providers unavailable';
        } else {
          filledLive = true;
          lastRefreshError = null;
          lastSuccessfulRefreshAt = DateTime.now();
          activeProviderId = activeProviderId == 'auvora-api' ? activeProviderId : provider.id;
          if (provider.id == 'auvora-api') activeProviderId = 'auvora-api';
        }
        if (!filledLive) activeProviderId = provider.id;
        for (final entry in quotes.entries) {
          final prior = _cache[entry.key];
          _cache[entry.key] = PricePoint(
            symbol: entry.value.symbol,
            priceUsd: entry.value.priceUsd,
            change24hPct: entry.value.change24hPct,
            sparkline7d: _sparkline(entry.value, prior, seededFallback),
            updatedAt: entry.value.updatedAt,
            stale: seededFallback ? (prior?.stale ?? false) : entry.value.stale,
            changeKnown: entry.value.changeKnown,
            timestampKnown: entry.value.timestampKnown,
            providerId: provider.id,
            marketCapUsd: seededFallback ? null : entry.value.marketCapUsd,
            volume24hUsd: seededFallback ? null : entry.value.volume24hUsd,
          );
          pending.remove(entry.key.toUpperCase());
        }
      } catch (error) {
        lastError = error;
      }
    }
    if (filledLive || activeProviderId == 'seeded-offline') {
      await _persist();
      return;
    }
    lastRefreshError = lastError?.toString() ?? 'Price providers unavailable';
    await markOfflineFallback();
  }

  Future<PricePoint> quote(String symbol, {bool allowStale = true}) async {
    if (_cache.isEmpty) await bootstrap();
    return _quoteFromCache(symbol, allowStale: allowStale);
  }

  PricePoint _quoteFromCache(String symbol, {bool allowStale = true}) {
    final seed = _cache[symbol] ??
        PricePoint(
          symbol: symbol,
          priceUsd: 1,
          change24hPct: 0,
          sparkline7d: const [1, 1, 1, 1, 1, 1, 1],
          updatedAt: DateTime.now(),
          stale: true,
        );
    final age = DateTime.now().difference(seed.updatedAt);
    final tooOld = age > const Duration(minutes: 15);
    if ((!allowStale && age > const Duration(hours: 2)) || tooOld || seed.stale) {
      return PricePoint(
        symbol: seed.symbol,
        priceUsd: seed.priceUsd,
        change24hPct: seed.change24hPct,
        sparkline7d: seed.sparkline7d,
        updatedAt: seed.updatedAt,
        stale: true,
        providerId: seed.providerId,
      );
    }
    return seed;
  }

  Future<Map<String, PricePoint>> quotes(
    Iterable<String> symbols, {
    bool forceRefresh = false,
  }) async {
    if (_cache.isEmpty) await bootstrap();
    if (forceRefresh || cacheNeedsRefresh) {
      await refreshQuotes(symbols, force: forceRefresh);
    }
    // Sync map after cache warm — avoid N sequential microtask awaits.
    return {
      for (final symbol in symbols) symbol: _quoteFromCache(symbol),
    };
  }

  Future<List<double>> history(String symbol, ChartRange range) async {
    final cached = _history[symbol]?[range];
    if (cached != null && cached.isNotEmpty) {
      lastHistoryFromSeed = false;
      return cached;
    }

    for (final provider in _providers) {
      if (provider.id == 'seeded-offline') continue;
      try {
        final series = await provider.fetchHistory(symbol, range);
        if (series.isEmpty) continue;
        (_history[symbol] ??= {})[range] = series;
        activeProviderId = provider.id;
        lastHistoryFromSeed = false;
        return series;
      } catch (_) {
        // failover
      }
    }
    // The seed table is not market history. Callers must show an unavailable chart.
    lastHistoryFromSeed = true;
    return const [];
  }

  Future<List<MarketObservation>> observations(String symbol, ChartRange range) async {
    for (final provider in _providers) {
      if (provider.id == 'seeded-offline') continue;
      try {
        final series = await provider.fetchObservations(symbol, range);
        final ordered = <MarketObservation>[];
        for (final point in series) {
          if (ordered.isNotEmpty && !point.at.isAfter(ordered.last.at)) continue;
          ordered.add(point);
        }
        if (ordered.length < 2) continue;
        lastHistoryFromSeed = false;
        return ordered;
      } catch (_) {
        // The next provider can still supply timestamped history.
      }
    }
    lastHistoryFromSeed = true;
    return const [];
  }

  Future<void> markOfflineFallback() async {
    if (_cache.isEmpty) await bootstrap();
    _cache = {
      for (final entry in _cache.entries)
        entry.key: PricePoint(
          symbol: entry.value.symbol,
          priceUsd: entry.value.priceUsd,
          change24hPct: entry.value.change24hPct,
          sparkline7d: entry.value.sparkline7d,
          updatedAt: entry.value.updatedAt,
          stale: true,
          changeKnown: entry.value.changeKnown,
          timestampKnown: entry.value.timestampKnown,
          providerId: entry.value.providerId,
        ),
    };
    await _persist();
  }

  Future<void> _persist() async {
    _prefs ??= await SharedPreferences.getInstance();
    final map = {
      for (final entry in _cache.entries) entry.key: entry.value.toJson(),
    };
    final raw = jsonEncode(map);
    await _prefs?.setString(_kCache, raw);
    await _cacheStore.write(
      ns: CacheStore.nsPrices,
      id: 'quotes',
      payload: map,
      ttl: const Duration(minutes: 45),
    );
  }
}
