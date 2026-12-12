import 'package:auvora_wallet/wallet_engine/chart_load_coordinator.dart';
import 'package:auvora_wallet/wallet_engine/market_data_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an earlier chart response cannot replace the selected range', () async {
    final coordinator = ChartLoadCoordinator();
    final slow = coordinator.load(
      range: ChartRange.d1,
      fetch: (range) async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        return [
          MarketObservation(at: DateTime.utc(2026, 12, 11), close: 1),
          MarketObservation(at: DateTime.utc(2026, 12, 12), close: 2),
        ];
      },
    );
    final latest = coordinator.load(
      range: ChartRange.d7,
      fetch: (range) async {
        return [
          MarketObservation(at: DateTime.utc(2026, 12, 5), close: 70),
          MarketObservation(at: DateTime.utc(2026, 12, 12), close: 77),
        ];
      },
    );

    final first = await slow;
    final second = await latest;
    expect(first.current, isFalse);
    expect(first.series, isEmpty);
    expect(first.range, ChartRange.d1);
    expect(second.current, isTrue);
    expect(second.range, ChartRange.d7);
    expect(second.series.last.close, 77);
  });
}
