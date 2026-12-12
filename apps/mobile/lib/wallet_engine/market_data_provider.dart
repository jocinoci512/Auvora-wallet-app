import 'models.dart';

enum ChartRange { d1, d7, d30, y1, all }

class MarketObservation {
  const MarketObservation({required this.at, required this.close});

  final DateTime at;
  final double close;
}

/// Pluggable market-data source. Implementations must never throw to callers —
/// return empty maps/lists so [PriceService] can fail over.
abstract class MarketDataProvider {
  String get id;

  Future<Map<String, PricePoint>> fetchQuotes(Iterable<String> symbols);

  Future<List<double>> fetchHistory(String symbol, ChartRange range);

  /// Timestamped closes. An empty result means the times are unknown.
  Future<List<MarketObservation>> fetchObservations(String symbol, ChartRange range) async {
    return const [];
  }
}
