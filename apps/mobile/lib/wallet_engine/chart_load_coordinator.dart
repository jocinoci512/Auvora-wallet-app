import 'market_data_provider.dart';

/// Result of one chart request. A stale result must not replace the selected range.
class ChartLoadResult {
  const ChartLoadResult({
    required this.requestId,
    required this.current,
    required this.range,
    required this.series,
  });

  final int requestId;
  final bool current;
  final ChartRange range;
  final List<MarketObservation> series;
}

/// Latest chart request wins. An earlier response cannot overwrite a newer range.
class ChartLoadCoordinator {
  int _generation = 0;

  Future<ChartLoadResult> load({
    required ChartRange range,
    required Future<List<MarketObservation>> Function(ChartRange range) fetch,
  }) async {
    final requestId = ++_generation;
    final selected = range;
    final series = await fetch(selected);
    final current = requestId == _generation;
    return ChartLoadResult(
      requestId: requestId,
      current: current,
      range: selected,
      series: current ? series : const [],
    );
  }
}
