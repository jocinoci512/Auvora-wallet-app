import 'auvora_qa_isolated_solana.dart';
import 'auvora_qa_local_solana.dart';
import 'network_env.dart';

/// Compile-time identity for the side-by-side QA application.
/// Production builds leave this unset.
abstract final class QaAppIdentity {
  static const bool isQaApp = bool.fromEnvironment(
    'AUVORA_QA_APP',
    defaultValue: false,
  );

  static const String label = 'Auvora Wallet QA';

  /// Local Solana QA is the only broadcast lane in this milestone.
  static bool get solanaLocalBroadcastAllowed {
    if (!isQaApp || !AuvoraNetworkEnv.isTestnet || !AuvoraQaLocalSolana.isActive) {
      return false;
    }
    if (AuvoraQaIsolatedSolana.isActive) {
      final isolated = Uri.tryParse(AuvoraQaIsolatedSolana.rpcUrl);
      if (isolated == null) return false;
      final host = isolated.host.toLowerCase();
      final loopback = host == '127.0.0.1' || host == 'localhost' || host == '::1';
      return loopback && isolated.port == AuvoraQaIsolatedSolana.port;
    }
    final uri = Uri.tryParse(AuvoraQaLocalSolana.effectiveRpcUrl);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final loopback = host == '127.0.0.1' || host == 'localhost' || host == '::1';
    return loopback && uri.port == 8899;
  }

  static void assertConfigured() {
    if (!isQaApp) return;
    if (!AuvoraNetworkEnv.isTestnet) {
      throw StateError('The QA app requires a testnet configuration.');
    }
    if (AuvoraQaLocalSolana.isActive && !solanaLocalBroadcastAllowed) {
      throw StateError('Local Solana QA must use the loopback validator.');
    }
  }
}
