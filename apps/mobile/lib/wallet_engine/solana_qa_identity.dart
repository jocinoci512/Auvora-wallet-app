import 'package:package_info_plus/package_info_plus.dart';

import '../release/auvora_ci_solana.dart';
import '../release/auvora_qa_isolated_solana.dart';
import '../release/auvora_qa_local_solana.dart';
import 'solana_json_rpc.dart';

enum SolanaQaAccess {
  allowed,
  inactive,
  wrongEndpoint,
  packageRejected,
  validatorUnavailable,
  identityRejected,
}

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

  /// Test-only package identity. Production leaves this unset.
  static String? debugPackageName;

  static Future<String> readInstalledPackageName() async {
    final override = debugPackageName;
    if (override != null && override.isNotEmpty) return override;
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

  /// Native local SOL on the QA app. This is not a production or token send.
  static bool localNativeSolOnDevicePrepare({
    required bool qaApp,
    required bool localSolanaActive,
    required String networkName,
    required String ticker,
  }) {
    return qaApp &&
        localSolanaActive &&
        networkName == 'solana' &&
        ticker.toUpperCase() == 'SOL';
  }

  /// Why local SOL preparation stopped. A missing RPC result is not a matching genesis.
  static SolanaQaAccess classifyAccess({
    required bool qaLocalActive,
    required String rpcUrl,
    required String? packageName,
    required String? genesisHash,
    required bool rpcFailed,
    bool? isolatedLane,
  }) {
    if (!qaLocalActive) return SolanaQaAccess.inactive;
    final isolated = isolatedLane ?? AuvoraQaIsolatedSolana.isActive;
    final uri = Uri.tryParse(rpcUrl);
    if (uri == null) return SolanaQaAccess.wrongEndpoint;
    final host = uri.host.toLowerCase();
    final loopback = host == '127.0.0.1' || host == 'localhost' || host == '::1';
    final port = isolated ? AuvoraQaIsolatedSolana.port : 8899;
    if (!loopback || uri.port != port) return SolanaQaAccess.wrongEndpoint;
    if (rpcFailed || genesisHash == null || genesisHash.isEmpty) {
      return SolanaQaAccess.validatorUnavailable;
    }
    if (packageName != qaPackageName) return SolanaQaAccess.packageRejected;
    if (isolated) {
      if (genesisHash == expectedGenesisHash || genesisHash != AuvoraQaIsolatedSolana.genesis) {
        return SolanaQaAccess.identityRejected;
      }
      return SolanaQaAccess.allowed;
    }
    if (AuvoraCiSolana.isActive) {
      if (genesisHash == expectedGenesisHash ||
          genesisHash == AuvoraQaIsolatedSolana.genesis ||
          genesisHash != AuvoraCiSolana.genesis) {
        return SolanaQaAccess.identityRejected;
      }
      return SolanaQaAccess.allowed;
    }
    if (genesisHash != expectedGenesisHash) return SolanaQaAccess.identityRejected;
    return SolanaQaAccess.allowed;
  }

  /// Pure fail-closed check. A missing package or genesis hash denies the address.
  static bool testSolReceiveChecks({
    required bool qaLocalActive,
    required String rpcUrl,
    required String? packageName,
    required String? genesisHash,
  }) {
    if (!qaLocalActive) return false;
    final uri = Uri.tryParse(rpcUrl);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    final loopback = host == '127.0.0.1' || host == 'localhost' || host == '::1';
    final isolated = AuvoraQaIsolatedSolana.isActive;
    final port = isolated ? AuvoraQaIsolatedSolana.port : 8899;
    if (!loopback || uri.port != port) return false;
    if (packageName != qaPackageName) return false;
    if (genesisHash == null) return false;
    if (isolated) {
      return genesisHash != expectedGenesisHash && genesisHash == AuvoraQaIsolatedSolana.genesis;
    }
    if (AuvoraCiSolana.isActive) {
      return genesisHash != expectedGenesisHash &&
          genesisHash != AuvoraQaIsolatedSolana.genesis &&
          genesisHash == AuvoraCiSolana.genesis;
    }
    return genesisHash == expectedGenesisHash;
  }

  /// QA-only test-SOL receive. Fails closed unless the package, loopback
  /// endpoint, and approved genesis hash all match.
  static Future<SolanaQaAccess> readAccess({
    SolanaJsonRpcClient? rpc,
    String? packageName,
  }) async {
    if (!AuvoraQaLocalSolana.isActive) return SolanaQaAccess.inactive;
    String? installed = packageName;
    if (installed == null) {
      try {
        installed = await readInstalledPackageName();
      } catch (_) {
        return SolanaQaAccess.packageRejected;
      }
    }
    final rpcUrl = AuvoraQaIsolatedSolana.isActive
        ? AuvoraQaIsolatedSolana.rpcUrl
        : AuvoraCiSolana.isActive
            ? AuvoraCiSolana.rpcUrl
            : AuvoraQaLocalSolana.effectiveRpcUrl;
    String? hash;
    var rpcFailed = false;
    try {
      hash = await (rpc ?? SolanaJsonRpcClient()).getGenesisHash(rpcUrl);
    } catch (_) {
      rpcFailed = true;
    }
    return classifyAccess(
      qaLocalActive: true,
      rpcUrl: rpcUrl,
      packageName: installed,
      genesisHash: hash,
      rpcFailed: rpcFailed,
    );
  }

  static Future<bool> testSolReceiveAllowed({
    SolanaJsonRpcClient? rpc,
    String? packageName,
  }) async {
    final access = await readAccess(rpc: rpc, packageName: packageName);
    return access == SolanaQaAccess.allowed;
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
    if (AuvoraQaIsolatedSolana.isActive) {
      if (genesisHash == expectedGenesisHash) {
        throw const SolanaRpcException('Refusing to use the preserved Solana ledger for this transfer.');
      }
      if (genesisHash != AuvoraQaIsolatedSolana.genesis) {
        throw const SolanaRpcException('Isolated Solana QA refused the validator identity.');
      }
      return;
    }
    if (AuvoraCiSolana.isActive) {
      if (genesisHash == expectedGenesisHash || genesisHash == AuvoraQaIsolatedSolana.genesis) {
        throw const SolanaRpcException('Refusing a protected Solana ledger for the CI transfer.');
      }
      if (genesisHash != AuvoraCiSolana.genesis) {
        throw const SolanaRpcException('CI Solana refused the validator identity.');
      }
      return;
    }
    if (genesisHash != expectedGenesisHash) {
      throw const SolanaRpcException('Local Solana QA refused the validator identity.');
    }
  }
}
