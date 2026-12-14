import 'dart:io';

import 'package:auvora_wallet/connections/bitcoin_local_signer.dart';
import 'package:auvora_wallet/wallet_engine/local_bitcoin_transfer.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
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

  test('signing without an approved fee is refused before any broadcast', () async {
    final directory = Directory.systemTemp.createTempSync('auvora-btc-fee');
    addTearDown(() => directory.deleteSync(recursive: true));
    expect(
      LocalBitcoinTransfer().send(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'missing-fee',
        rpcUrl: 'http://127.0.0.1:18443',
        rpcUser: 'auvora',
        rpcPassword: 'unused',
        mnemonic:
            'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about',
        fromAddress: 'bcrt1qexample',
        to: 'bcrt1qexample2',
        amountSat: 100000,
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('approved Bitcoin fee'),
        ),
      ),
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
