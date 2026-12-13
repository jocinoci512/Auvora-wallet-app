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

  static const int decimals = 6;

  static const String officialEthereumUsdt = '0xdac17f958d2ee523a2206206994597c13d831ec7';

  static bool get isActive {
    if (!AuvoraQaLocalEvm.isActive) return false;
    final value = contract.trim();
    if (!value.startsWith('0x') || value.length != 42) return false;
    return value.toLowerCase() != officialEthereumUsdt;
  }

  static ({String contract, int decimals})? forAsset(AssetHolding asset) {
    if (!isActive) return null;
    if (asset.network != AssetNetwork.ethereum || asset.ticker.toUpperCase() != 'USDT') {
      return null;
    }
    return (contract: contract.trim(), decimals: decimals);
  }
}
