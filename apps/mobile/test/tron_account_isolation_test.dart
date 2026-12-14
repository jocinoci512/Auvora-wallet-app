import 'package:auvora_wallet/wallet_engine/tron_rpc_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('isolated testnet refuses the public Tron mainnet account endpoint', () {
    expect(tronPublicAccountReadAllowed(testnet: true), isFalse);
    expect(tronPublicAccountReadAllowed(testnet: false), isTrue);
    expect(tronPublicMainnetHttp, 'https://api.trongrid.io');
  });
}
