import '../portfolio/models.dart';
import 'auvora_qa_tron_local.dart';

/// Disposable TRC20 on the private loopback Tron node.
///
/// The contract comes from `AUVORA_QA_LOCAL_TRC20`. It is empty in production.
/// The official Tron USDT contract is refused even if that define is set.
abstract final class AuvoraQaLocalTrc20 {
  static const String contract = String.fromEnvironment(
    'AUVORA_QA_LOCAL_TRC20',
    defaultValue: '',
  );

  static const int decimals = 6;

  static const String officialTronUsdt = 'TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t';

  static bool _usable(String value) {
    final trimmed = value.trim();
    if (trimmed.length < 30 || trimmed.toLowerCase() == officialTronUsdt.toLowerCase()) {
      return false;
    }
    return AuvoraQaTronLocal.broadcastEnabled;
  }

  static ({String contract, int decimals})? lookup(String ticker) {
    if (ticker.toUpperCase() != 'USDT' || !_usable(contract)) return null;
    return (contract: contract.trim(), decimals: decimals);
  }

  static ({String contract, int decimals})? forAsset(AssetHolding asset) {
    if (asset.network != AssetNetwork.tron) return null;
    return lookup(asset.ticker);
  }
}
