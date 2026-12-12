/// Separate Solana QA lane for `auvora-solana-isolated`.
///
/// This does not replace the preserved validator on port 8899 or its genesis.
/// It is enabled only with `--dart-define=AUVORA_QA_ISOLATED_SOLANA=true`.
library;

abstract final class AuvoraQaIsolatedSolana {
  static const bool enabled = bool.fromEnvironment(
    'AUVORA_QA_ISOLATED_SOLANA',
    defaultValue: false,
  );

  static const String rpcUrl = 'http://127.0.0.1:8898';
  static const int port = 8898;

  /// Genesis of the separately created isolated validator. Not the preserved ledger.
  static const String genesis = '4NPxJw9C2zBaFZVA9z1UzLmHtAjexSiVgafSE47VGThu';

  static const String bannerLabel = 'ISOLATED SOL';

  static bool get isActive => enabled;
}
