import '../portfolio/models.dart';
import 'auvora_qa_local_evm.dart';

/// QA-only ERC-20 on the local Anvil chain.
///
/// The contract comes from `AUVORA_QA_LOCAL_ERC20`. It is empty in production.
/// The official Ethereum USDT contract is refused even if that define is set.
abstract final class AuvoraQaLocalErc20 {
  static const String contract = String.fromEnvironment(
    'AUVORA_QA_LOCAL_ERC20',
    defaultValue: '',
  );

  static const String bscContract = String.fromEnvironment(
    'AUVORA_QA_LOCAL_BEP20',
    defaultValue: '',
  );

  static const String polygonContract = String.fromEnvironment(
    'AUVORA_QA_LOCAL_POLYGON_USDC',
    defaultValue: '',
  );

  static const int decimals = 6;

  static const String officialEthereumUsdt = '0xdac17f958d2ee523a2206206994597c13d831ec7';

  static bool _usable(String value) {
    final trimmed = value.trim();
    if (!trimmed.startsWith('0x') || trimmed.length != 42) return false;
    return trimmed.toLowerCase() != officialEthereumUsdt;
  }

  static bool get isActive => AuvoraQaLocalEvm.isActive && _usable(contract);

  static ({String contract, int decimals})? lookup({
    required AssetNetwork network,
    required String ticker,
  }) {
    if (!AuvoraQaLocalEvm.isActive) return null;
    final symbol = ticker.toUpperCase();
    final selected = switch (network) {
      AssetNetwork.ethereum when symbol == 'USDT' => contract,
      AssetNetwork.bnbSmartChain when symbol == 'USDT' => bscContract,
      AssetNetwork.polygon when symbol == 'USDC' => polygonContract,
      _ => '',
    };
    if (!_usable(selected)) return null;
    return (contract: selected.trim(), decimals: decimals);
  }

  static ({String contract, int decimals})? forAsset(AssetHolding asset) =>
      lookup(network: asset.network, ticker: asset.ticker);
}
