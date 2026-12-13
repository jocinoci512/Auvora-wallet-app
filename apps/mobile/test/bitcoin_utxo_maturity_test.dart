import 'package:auvora_wallet/connections/bitcoin_local_signer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('coinbase outputs require 100 confirmations', () {
    expect(
      const BitcoinUtxo(
        txid: 'aa',
        vout: 0,
        valueSatoshis: 5000000000,
        coinbase: true,
        confirmations: 99,
      ).isMature,
      isFalse,
    );
    expect(
      const BitcoinUtxo(
        txid: 'aa',
        vout: 0,
        valueSatoshis: 5000000000,
        coinbase: true,
        confirmations: 100,
      ).isMature,
      isTrue,
    );
  });

  test('ordinary confirmed outputs are mature after one confirmation', () {
    expect(
      const BitcoinUtxo(
        txid: 'bb',
        vout: 1,
        valueSatoshis: 100000,
        coinbase: false,
        confirmations: 0,
      ).isMature,
      isFalse,
    );
    expect(
      const BitcoinUtxo(
        txid: 'bb',
        vout: 1,
        valueSatoshis: 100000,
        coinbase: false,
        confirmations: 1,
      ).isMature,
      isTrue,
    );
  });

  test('missing confirmation depth is never mature', () {
    expect(
      const BitcoinUtxo(
        txid: 'cc',
        vout: 0,
        valueSatoshis: 100000,
        coinbase: false,
      ).isMature,
      isFalse,
    );
  });
}
