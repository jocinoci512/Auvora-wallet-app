import '../release/release_config.dart';
import 'rpc_endpoints.dart';

/// Fail-closed gate for locally signed Tron Testnet (Nile) broadcast.
abstract final class TronTestnetBroadcast {
  static void assertAllowed({
    required bool canBroadcastTestnet,
    required bool liveBroadcastEnabled,
    required bool isTestnetEnv,
    required String rpcUrl,
  }) {
    if (liveBroadcastEnabled) {
      throw StateError('Mainnet broadcast kill switch must stay off.');
    }
    if (!isTestnetEnv || !canBroadcastTestnet) {
      throw StateError('Testnet broadcast is not enabled.');
    }
    if (RpcEndpoints.looksLikeMainnetUrl(rpcUrl)) {
      throw StateError('Refusing Tron mainnet RPC host.');
    }
    if (!isAllowedBroadcastHost(rpcUrl)) {
      throw StateError('Refusing Tron broadcast outside Nile or a local node.');
    }
  }

  /// Nile and a loopback node only. Public mainnet and other testnets are refused.
  static bool isAllowedBroadcastHost(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return false;
    final host = uri.host.toLowerCase();
    if (host == '127.0.0.1' || host == 'localhost') return true;
    return host == 'nile.trongrid.io' || host == 'tron-nile.g.alchemy.com';
  }

  /// Public chain identities. A loopback proxy to either chain is still refused.
  static const Set<String> refusedGenesisBlockIds = {
    '00000000000000001ebf88508a03865c71d452e25f4d51194196a1d22b6653dc',
    '0000000000000000d698d4192c56cb6be724a558448e2684802de4d6cd8690dc',
  };

  static const bool _laneEnabled = bool.fromEnvironment(
    'AUVORA_QA_TRON_BROADCAST',
    defaultValue: false,
  );

  static bool get enabledNow =>
      _laneEnabled && ReleaseConfig.canBroadcastTestnet && !ReleaseConfig.liveBroadcastEnabled;
}
