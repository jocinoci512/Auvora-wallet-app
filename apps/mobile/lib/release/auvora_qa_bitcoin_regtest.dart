import 'dart:io';

import 'network_env.dart';
import 'release_config.dart';

/// QA-only Bitcoin regtest. Production builds leave the define unset.
///
/// Addresses use the regtest bech32 prefix. Mainnet and public testnet
/// addresses are unchanged when this is inactive.
abstract final class AuvoraQaBitcoinRegtest {
  static const bool _enabled = bool.fromEnvironment(
    'AUVORA_QA_BITCOIN_REGTEST',
    defaultValue: false,
  );

  static const String rpcUrl = 'http://127.0.0.1:18443';

  static String get rpcUser => Platform.environment['AUVORA_QA_BITCOIN_RPC_USER'] ?? '';

  static String get rpcPassword => Platform.environment['AUVORA_QA_BITCOIN_RPC_PASSWORD'] ?? '';

  static bool get isActive =>
      _enabled && AuvoraNetworkEnv.isTestnet && !ReleaseConfig.liveBroadcastEnabled;
}
