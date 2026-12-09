import 'package:package_info_plus/package_info_plus.dart';

import '../release/auvora_qa_local_solana.dart';
import 'solana_json_rpc.dart';

/// Runtime gate for the isolated local Solana validator.
///
/// A loopback port is not enough. The genesis hash must match the hash approved
/// for this QA session, and the Android package must be the QA application.
abstract final class SolanaQaIdentity {
  static const qaPackageName = 'com.auvora.auvora_wallet.qa';

  /// Previously observed local-validator genesis. A reset must fail closed.
  static const expectedGenesisHash = String.fromEnvironment(
    'AUVORA_QA_SOLANA_GENESIS',
    defaultValue: 'Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn',
  );

  static Future<String> readInstalledPackageName() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final name = info.packageName.trim();
      if (name.isEmpty) {
        throw const SolanaRpcException('The application identity was empty.');
      }
      return name;
    } catch (error) {
      if (error is SolanaRpcException) rethrow;
      throw const SolanaRpcException('The application identity could not be read.');
    }
  }

  static Future<String> verify({
    required SolanaJsonRpcClient rpc,
    required String rpcUrl,
    required String? packageName,
  }) async {
    if (!AuvoraQaLocalSolana.isActive) {
      throw const SolanaRpcException('Local Solana QA is not active.');
    }
    if (packageName != qaPackageName) {
      throw const SolanaRpcException('Local Solana QA refused the application identity.');
    }
    final hash = await rpc.getGenesisHash(rpcUrl);
    assertAccepted(packageName: packageName, genesisHash: hash);
    return hash;
  }

  static void assertAccepted({
    required String? packageName,
    required String genesisHash,
  }) {
    if (packageName != qaPackageName) {
      throw const SolanaRpcException('Local Solana QA refused the application identity.');
    }
    if (genesisHash != expectedGenesisHash) {
      throw const SolanaRpcException('Local Solana QA refused the validator identity.');
    }
  }
}
