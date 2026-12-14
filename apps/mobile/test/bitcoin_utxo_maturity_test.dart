import 'package:auvora_wallet/connections/bitcoin_local_signer.dart';
import 'package:auvora_wallet/wallet_engine/local_bitcoin_transfer.dart';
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

  test('a one-input regtest plan at 2 sat per vbyte charges 280 sats', () {
    final selection = BitcoinLocalSigner.selectCoins(
      utxos: const [
        BitcoinUtxo(
          txid: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          vout: 0,
          valueSatoshis: 5000000000,
          confirmations: 120,
        ),
      ],
      targetSatoshis: 100000,
      satPerVb: LocalBitcoinTransfer.estimatedSatPerVb,
    );
    expect(selection.inputs, hasLength(1));
    expect(selection.changeSatoshis, greaterThan(0));
    expect(selection.estimatedVsize, 140);
    expect(selection.feeSatoshis, 280);
    expect(
      selection.inputs.single.valueSatoshis - selection.amountSatoshis - selection.changeSatoshis,
      selection.feeSatoshis,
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
