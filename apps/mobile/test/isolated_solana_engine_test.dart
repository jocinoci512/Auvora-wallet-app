import 'dart:io';

import 'package:auvora_wallet/connections/solana_local_signer.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/auvora_qa_isolated_solana.dart';
import 'package:auvora_wallet/release/qa_app_identity.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/key_store.dart';
import 'package:auvora_wallet/wallet_engine/solana_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/solana_qa_identity.dart';
import 'package:auvora_wallet/wallet_engine/solana_rpc_adapter.dart';
import 'package:auvora_wallet/wallet_engine/transaction_engine.dart';
import 'package:auvora_wallet/wallet_engine/transfer_intent_store.dart';
import 'package:auvora_wallet/wallet_engine/wallet_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mobile TransactionEngine send against auvora-solana-isolated.
///
/// The preserved ledger is never an accepted genesis for this test.
void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const preservedGenesis = 'Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn';
  const preservedRecipient = 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk';
  const preservedSender = 'AVnGybWvqoQXuqYMTNo2s6y25miLnDMpmRh4a1msEFC';
  final lane = AuvoraQaIsolatedSolana.isActive &&
      QaAppIdentity.isQaApp &&
      ReleaseConfig.canBroadcastTestnet;

  test(
    'the mobile send path confirms an isolated Solana transfer once',
    () async {
      SolanaQaIdentity.debugPackageName = SolanaQaIdentity.qaPackageName;
      addTearDown(() => SolanaQaIdentity.debugPackageName = null);

      const signer = SolanaLocalSigner();
      final from = signer.addressFromMnemonic(mnemonic);
      final to = signer.addressFromMnemonic(mnemonic, accountIndex: 6);
      expect(from, preservedRecipient);
      expect(to, isNot(preservedRecipient));
      expect(to, isNot(preservedSender));

      final rpc = SolanaJsonRpcClient();
      final genesis = await rpc.getGenesisHash(AuvoraQaIsolatedSolana.rpcUrl);
      expect(genesis, isNot(preservedGenesis));
      expect(genesis, AuvoraQaIsolatedSolana.genesis);

      Future<void> fund(String address) async {
        if (await rpc.getBalance(AuvoraQaIsolatedSolana.rpcUrl, address) > 0) return;
        await rpc.requestAirdrop(AuvoraQaIsolatedSolana.rpcUrl, address, 2000000000);
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(seconds: 1));
          if (await rpc.getBalance(AuvoraQaIsolatedSolana.rpcUrl, address) > 0) return;
        }
        fail('The isolated faucet did not fund a disposable account. Nothing was sent.');
      }

      await fund(from);
      final beforeTo = await rpc.getBalance(AuvoraQaIsolatedSolana.rpcUrl, to);
      final directory = Directory.systemTemp.createTempSync('auvora-isolated-sol');
      addTearDown(() => directory.deleteSync(recursive: true));
      final engine = TransactionEngine(
        walletEngine: _Wallet(from),
        blockchainLayer: BlockchainLayer(
          adapters: [
            SolanaRpcBlockchainAdapter(
              providerCode: 'isolated-solana',
              explorerBaseUrl: 'http://127.0.0.1:8898/tx/',
            ),
          ],
        ),
        openIntents: () async => TransferIntentStore(FileIntentKeyValue(directory)),
      );
      const intentId = 'isolated-sol-1';
      final result = await engine.submitSend(
        asset: AssetHolding(
          id: 'sol',
          name: 'Solana',
          ticker: 'SOL',
          network: AssetNetwork.solana,
          balance: 2,
          priceUsd: 0,
          change24hPct: 0,
          color: 0xFF14F195,
          marketValueExcluded: true,
        ),
        to: to,
        amount: 0.001,
        amountText: '0.001',
        intentId: intentId,
      );
      expect(result.submission.preview, isFalse);
      expect(result.submission.hash, isNot(startsWith('preview')));
      final stored = await TransferIntentStore(FileIntentKeyValue(directory)).read(intentId);
      expect(stored?.chainReference, result.submission.hash);
      expect(stored?.networkIdentity, AuvoraQaIsolatedSolana.genesis);
      await expectLater(
        engine.submitSend(
          asset: AssetHolding(
            id: 'sol',
            name: 'Solana',
            ticker: 'SOL',
            network: AssetNetwork.solana,
            balance: 2,
            priceUsd: 0,
            change24hPct: 0,
            color: 0xFF14F195,
          ),
          to: to,
          amount: 0.001,
          amountText: '0.001',
          intentId: intentId,
        ),
        throwsA(isA<QuoteException>()),
      );
      var received = beforeTo;
      for (var i = 0; i < 20; i++) {
        received = await rpc.getBalance(AuvoraQaIsolatedSolana.rpcUrl, to);
        if (received > beforeTo) break;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      expect(received, greaterThan(beforeTo));
      try {
        expect(await rpc.getBalance('http://127.0.0.1:8899', preservedRecipient), 1999679000);
        expect(await rpc.getBalance('http://127.0.0.1:8899', preservedSender), 1000000000);
      } on SolanaRpcException {
        // The preserved validator is a separate process. This lane does not require it.
      }
    },
    skip: !lane,
    tags: const ['isolated-solana-engine'],
  );
}

class _Wallet extends WalletEngine {
  _Wallet(this.from)
      : super(
          keyStore: SecureKeyStore(),
          blockchainLayer: BlockchainLayer(adapters: const []),
        );

  final String from;

  @override
  Future<String?> mnemonic() async =>
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  @override
  String? addressForNetwork(AssetNetwork network) => from;
}
