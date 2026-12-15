@Tags(['isolated-bitcoin-engine'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/auvora_qa_bitcoin_regtest.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/key_store.dart';
import 'package:auvora_wallet/wallet_engine/local_bitcoin_transfer.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:auvora_wallet/wallet_engine/transaction_engine.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:auvora_wallet/wallet_engine/wallet_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// One confirmed regtest payment. The node credentials come from the environment.
void main() {
  const phrase =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  test(
    'a regtest Bitcoin transfer is confirmed once',
    () async {
      final require = Platform.environment['AUVORA_REQUIRE_BITCOIN'] == 'true';
      if (!AuvoraQaBitcoinRegtest.isActive) {
        if (require) fail('Bitcoin regtest was required and the lane was not enabled.');
        markTestSkipped('Bitcoin regtest lane is not enabled.');
        return;
      }
      final user = AuvoraQaBitcoinRegtest.rpcUser;
      final password = AuvoraQaBitcoinRegtest.rpcPassword;
      if (user.isEmpty || password.isEmpty) {
        if (require) fail('Bitcoin regtest credentials were not configured.');
        markTestSkipped('Bitcoin regtest credentials were not configured.');
        return;
      }
      if (!await _ready(user, password)) {
        if (require) fail('Local Bitcoin regtest was required and was not available.');
        markTestSkipped('Local Bitcoin regtest is not available.');
        return;
      }

      final from = HdDerivation.deriveAddress(mnemonic: phrase, network: AssetNetwork.bitcoin);
      final to = HdDerivation.deriveAddress(
        mnemonic: phrase,
        network: AssetNetwork.bitcoin,
        accountIndex: 1,
      );
      final miner = HdDerivation.deriveAddress(
        mnemonic: phrase,
        network: AssetNetwork.bitcoin,
        accountIndex: 2,
      );
      expect(from.startsWith('bcrt1'), isTrue);
      await _rpc(user, password, 'generatetoaddress', [110, from]);

      final directory = Directory.systemTemp.createTempSync('auvora-bitcoin-regtest');
      addTearDown(() => directory.deleteSync(recursive: true));
      TransactionEngine engine() {
        return TransactionEngine(
          walletEngine: _PhraseWallet(phrase, from),
          blockchainLayer: BlockchainLayer(adapters: const []),
          openIntents: () async => TransferIntentStore(FileIntentKeyValue(directory)),
        );
      }

      const amountSat = 100000;
      final planned = await LocalBitcoinTransfer().quote(
        rpcUrl: AuvoraQaBitcoinRegtest.rpcUrl,
        rpcUser: user,
        rpcPassword: password,
        fromAddress: from,
        amountSat: amountSat,
      );
      final result = await engine().submitSend(
        asset: _btc(50),
        to: to,
        amount: 0.001,
        amountText: '0.001',
        intentId: 'regtest-btc-1',
        confirmedFeeQuote: TransactionFeeEstimate(
          networkFee: planned.feeSat / 100000000,
          networkFeeAsset: 'BTC',
          networkFeeUsd: 0,
          arrivalLabel: 'Signing plan',
          feeMinorUnits: '${planned.feeSat}',
          isLive: true,
        ),
        authorization: AuthorizedTransferPlan(
          walletId: 'wallet-2',
          accountId: 'account-0',
          accountAddress: from,
          chainIdentity: LocalBitcoinTransfer.regtestGenesis,
          recipient: to,
          amountMinor: '0.001',
          asset: 'BTC',
          contract: '',
          feeKey: '${planned.feeSat}',
          inputsFingerprint: planned.inputsFingerprint,
          expiresAt: DateTime.now().add(AuthorizedTransferPlan.lifetime),
        ),
      );
      expect(result.submission.preview, isFalse);
      expect(result.submission.status, TxStatus.pending);
      expect(result.submission.hash, matches(RegExp(r'^[a-fA-F0-9]{64}$')));
      expect(result.tx.feeAsset, 'BTC');
      final feeSat = (result.tx.fee! * 100000000).round();

      await _rpc(user, password, 'generatetoaddress', [1, miner]);
      final decoded = await _rpc(user, password, 'getrawtransaction', [
        result.submission.hash,
        true,
      ]);
      expect(decoded, isA<Map>());
      final vout = (decoded as Map)['vout'];
      expect(vout, isA<List>());
      var changeSat = 0;
      for (final output in vout as List) {
        if (output is! Map) continue;
        final script = output['scriptPubKey'];
        final value = output['value'];
        if (script is! Map || value is! num) continue;
        final address = script['address']?.toString();
        final sats = btcToSats(value);
        if (address == to && sats == amountSat) continue;
        if (address == from) changeSat = sats;
      }
      final confirmed = await LocalBitcoinTransfer().confirm(
        journal: TransferIntentStore(FileIntentKeyValue(directory)),
        intentId: 'regtest-btc-1',
        rpcUrl: AuvoraQaBitcoinRegtest.rpcUrl,
        rpcUser: user,
        rpcPassword: password,
        txid: result.submission.hash,
        recipient: to,
        changeAddress: from,
        amountSat: amountSat,
        feeSat: feeSat,
        changeSat: changeSat,
      );
      expect(confirmed.confirmations, greaterThanOrEqualTo(1));
      expect(confirmed.feeSat, feeSat);

      final recipient = await _rpc(user, password, 'scantxoutset', [
        'start',
        ['addr($to)'],
      ]);
      expect(recipient, isA<Map>());
      final total = (recipient as Map)['total_amount'];
      expect(btcToSats(total as num), amountSat);

      final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read('regtest-btc-1');
      expect(stored?.state, TransferIntentState.confirmed);
      expect(stored?.feeMinor, '$feeSat');
      expect(stored?.feeLive, isFalse);
      expect(stored?.blockchainIdentity, LocalBitcoinTransfer.regtestGenesis);
      expect(
        () => engine().submitSend(
          asset: _btc(49),
          to: to,
          amount: 0.001,
          amountText: '0.001',
          intentId: 'regtest-btc-1',
        ),
        throwsA(isA<QuoteException>()),
      );

      // ignore: avoid_print
      print(
        'REGTEST_BTC txid=${result.submission.hash} amountSat=$amountSat feeSat=$feeSat '
        'confirmations=${confirmed.confirmations} recipientSat=${btcToSats(total)}',
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

AssetHolding _btc(double balance) {
  return AssetHolding(
    id: 'btc',
    name: 'Bitcoin',
    ticker: 'BTC',
    network: AssetNetwork.bitcoin,
    balance: balance,
    priceUsd: 0,
    change24hPct: 0,
    color: 0xFFF7931A,
    marketValueExcluded: true,
  );
}

Future<bool> _ready(String user, String password) async {
  try {
    final info = await _rpc(user, password, 'getblockchaininfo', const []);
    return info is Map && info['chain'] == 'regtest';
  } on Object {
    return false;
  }
}

Future<Object?> _rpc(String user, String password, String method, List<Object?> params) async {
  final response = await http
      .post(
        Uri.parse(AuvoraQaBitcoinRegtest.rpcUrl),
        headers: {
          'content-type': 'application/json',
          'authorization': 'Basic ${base64Encode(utf8.encode('$user:$password'))}',
        },
        body: jsonEncode({'jsonrpc': '1.0', 'id': 'auvora', 'method': method, 'params': params}),
      )
      .timeout(const Duration(seconds: 30));
  final decoded = jsonDecode(response.body);
  if (decoded is! Map || decoded['error'] != null) {
    throw StateError('The local Bitcoin node rejected $method.');
  }
  return decoded['result'];
}

class _PhraseWallet extends WalletEngine {
  _PhraseWallet(this.phrase, this.from)
      : super(
          keyStore: SecureKeyStore(),
          blockchainLayer: BlockchainLayer(adapters: const []),
        );

  final String phrase;
  final String from;

  @override
  Future<String?> mnemonic() async => phrase;

  @override
  String? addressForNetwork(AssetNetwork network) => from;
}
