/// Compile-time and runtime gates for isolated private-chain Tron QA.
///
/// The trusted genesis must be established independently of the broadcast
/// path (for example by the test harness or CI after the disposable node
/// starts). Local TRC20 transfers refuse to treat a repeated node self-report
/// as that trust root.
library;

abstract final class AuvoraQaTronLocal {
  static const bool broadcastEnabled = bool.fromEnvironment(
    'AUVORA_QA_TRON_BROADCAST',
    defaultValue: false,
  );

  static const String rpcUrl = String.fromEnvironment(
    'AUVORA_QA_TRON_RPC',
    defaultValue: 'http://127.0.0.1:9090',
  );

  /// Independently established genesis block id (64 hex chars).
  ///
  /// Set via `--dart-define=AUVORA_QA_TRON_TRUSTED_GENESIS=...` after the
  /// disposable node is probed outside the transfer signer.
  static const String trustedGenesisFromDefine = String.fromEnvironment(
    'AUVORA_QA_TRON_TRUSTED_GENESIS',
    defaultValue: '',
  );

  static String? _runtimeTrustedGenesis;

  /// Pins a trusted genesis established outside the transfer broadcast path.
  static void establishTrustedGenesis(String genesisBlockId) {
    final normalized = genesisBlockId.trim().toLowerCase();
    if (!_looksLikeGenesis(normalized)) {
      throw StateError('The Tron trusted identity was incomplete.');
    }
    if (_runtimeTrustedGenesis != null && _runtimeTrustedGenesis != normalized) {
      throw StateError('The Tron trusted identity changed.');
    }
    _runtimeTrustedGenesis = normalized;
  }

  /// Clears a process-local pin. Tests only.
  static void clearTrustedGenesisForTests() {
    _runtimeTrustedGenesis = null;
  }

  static String? get trustedGenesis {
    final runtime = _runtimeTrustedGenesis;
    if (runtime != null && runtime.isNotEmpty) return runtime;
    final defined = trustedGenesisFromDefine.trim().toLowerCase();
    if (defined.isNotEmpty) return defined;
    return null;
  }

  static String requireTrustedGenesis() {
    final trusted = trustedGenesis;
    if (trusted == null || !_looksLikeGenesis(trusted)) {
      throw StateError(
        'An independently established Tron chain identity is required. Nothing was signed.',
      );
    }
    return trusted;
  }

  static bool _looksLikeGenesis(String value) =>
      RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
}
