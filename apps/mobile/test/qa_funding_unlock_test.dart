@Tags(['qa-send-screen'])
library;

import 'package:auvora_wallet/release/release_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// Compiled only with QA + testnet defines (see flutter-mobile.yml QA Send step).
void main() {
  test('QA testnet unlocks funding while mainnet broadcast stays off', () {
    expect(ReleaseConfig.liveBroadcastEnabled, isFalse);
    expect(ReleaseConfig.canBroadcastTestnet, isTrue);
    expect(ReleaseConfig.allowFundingAddresses, isTrue);
  });
}
