import 'auvora_qa_isolated_solana.dart';
import 'auvora_qa_local_solana.dart';
import 'network_env.dart';
import 'qa_app_identity.dart';

/// GitHub-hosted Solana validator.
///
/// This is neither the preserved ledger nor the local isolated ledger on
/// port 8898. Production and local QA leave both defines empty. A CI job
/// sets them only after it has refused those two genesis identities.
abstract final class AuvoraCiSolana {
  static const String genesis = String.fromEnvironment(
    'AUVORA_CI_SOLANA_GENESIS',
    defaultValue: '',
  );

  static const String rpcUrl = String.fromEnvironment(
    'AUVORA_CI_SOLANA_RPC',
    defaultValue: '',
  );

  static const String preservedGenesis = 'Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn';

  static bool get isActive {
    if (!QaAppIdentity.isQaApp || !AuvoraNetworkEnv.isTestnet || !AuvoraQaLocalSolana.isActive) {
      return false;
    }
    if (genesis.isEmpty || rpcUrl.isEmpty) return false;
    if (genesis == preservedGenesis || genesis == AuvoraQaIsolatedSolana.genesis) return false;
    final uri = Uri.tryParse(rpcUrl);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final loopback = host == '127.0.0.1' || host == 'localhost' || host == '::1';
    return loopback && uri.port == 8899;
  }
}
