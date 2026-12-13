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

  static const String _rpcUserDefine = String.fromEnvironment(
    'AUVORA_QA_BITCOIN_RPC_USER',
    defaultValue: '',
  );

  static const String _rpcPasswordDefine = String.fromEnvironment(
    'AUVORA_QA_BITCOIN_RPC_PASSWORD',
    defaultValue: '',
  );

  static String get rpcUser {
    if (_rpcUserDefine.isNotEmpty) return _rpcUserDefine;
    return Platform.environment['AUVORA_QA_BITCOIN_RPC_USER'] ?? '';
  }

  static String get rpcPassword {
    if (_rpcPasswordDefine.isNotEmpty) return _rpcPasswordDefine;
    return Platform.environment['AUVORA_QA_BITCOIN_RPC_PASSWORD'] ?? '';
  }

  static bool get isActive =>
      _enabled && AuvoraNetworkEnv.isTestnet && !ReleaseConfig.liveBroadcastEnabled;
}
