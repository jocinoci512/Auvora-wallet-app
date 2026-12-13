import 'qa_app_identity.dart';
import 'release_config.dart';

/// The public BIP39 test wallet used for disposable QA transfers.
///
/// Production builds and the Primary wallet never match this gate.
abstract final class QaDisposableWallet {
  static const String publicTestEthereumAddress =
      '0x9858effd232b4033e47d90003d41ec34ecaeda94';

  /// True only for the designated disposable wallet on a QA testnet build.
  static bool allowsUnlockedSession(String? ethereumAddress) {
    if (!QaAppIdentity.isQaApp) return false;
    if (!ReleaseConfig.canBroadcastTestnet || ReleaseConfig.liveBroadcastEnabled) {
      return false;
    }
    final value = ethereumAddress?.trim().toLowerCase() ?? '';
    return value == publicTestEthereumAddress;
  }
}
