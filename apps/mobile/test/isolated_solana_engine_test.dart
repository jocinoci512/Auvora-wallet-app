import 'dart:io';

import 'package:auvora_wallet/connections/solana_local_signer.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/auvora_ci_solana.dart';
import 'package:auvora_wallet/release/auvora_qa_isolated_solana.dart';
import 'package:auvora_wallet/release/qa_app_identity.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/key_store.dart';
import 'package:auvora_wallet/wallet_engine/solana_intent_reconciliation.dart';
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
  const lamports = 1000000;
  final ciRequested = AuvoraCiSolana.genesis.isNotEmpty || AuvoraCiSolana.rpcUrl.isNotEmpty;
  final useCi = AuvoraCiSolana.isActive &&
      !AuvoraQaIsolatedSolana.isActive &&
      ReleaseConfig.canBroadcastTestnet;
  final isolatedLane = AuvoraQaIsolatedSolana.isActive &&
      QaAppIdentity.isQaApp &&
      ReleaseConfig.canBroadcastTestnet;
  final lane = useCi || isolatedLane;
  final rpcUrl = useCi ? AuvoraCiSolana.rpcUrl : AuvoraQaIsolatedSolana.rpcUrl;
  final expectedGenesis = useCi ? AuvoraCiSolana.genesis : AuvoraQaIsolatedSolana.genesis;

  test(
    'the mobile send path confirms an isolated Solana transfer once',
    () async {
      if (ciRequested && !useCi) {
        fail('The CI Solana identity was set but it is not an accepted validator.');
      }
      SolanaQaIdentity.debugPackageName = SolanaQaIdentity.qaPackageName;
      addTearDown(() => SolanaQaIdentity.debugPackageName = null);

      const signer = SolanaLocalSigner();
      final from = signer.addressFromMnemonic(mnemonic);
      final to = signer.addressFromMnemonic(mnemonic, accountIndex: 6);
      expect(from, preservedRecipient);
      expect(to, isNot(preservedRecipient));
      expect(to, isNot(preservedSender));

      final rpc = SolanaJsonRpcClient();
      final genesis = await rpc.getGenesisHash(rpcUrl);
      expect(genesis, isNot(preservedGenesis));
      expect(genesis, expectedGenesis);
      if (useCi) expect(genesis, isNot(AuvoraQaIsolatedSolana.genesis));

      Future<void> fund(String address) async {
        if (await rpc.getBalance(rpcUrl, address) > 0) return;
        await rpc.requestAirdrop(rpcUrl, address, 2000000000);
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(seconds: 1));
          if (await rpc.getBalance(rpcUrl, address) > 0) return;
        }
        fail('The isolated faucet did not fund a disposable account. Nothing was sent.');
      }

      await fund(from);
      final beforeFrom = await rpc.getBalance(rpcUrl, from);
      final beforeTo = await rpc.getBalance(rpcUrl, to);
      final directory = Directory.systemTemp.createTempSync('auvora-isolated-sol');
      addTearDown(() => directory.deleteSync(recursive: true));
      final engine = TransactionEngine(
        walletEngine: _Wallet(from),
        blockchainLayer: BlockchainLayer(
          adapters: [
            SolanaRpcBlockchainAdapter(
              providerCode: 'isolated-solana',
              explorerBaseUrl: '$rpcUrl/tx/',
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
      expect(stored?.networkIdentity, expectedGenesis);
      expect(stored?.amountMinor, '$lamports');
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
      Map<String, dynamic>? receipt;
      String? confirmation;
      for (var i = 0; i < 20; i++) {
        received = await rpc.getBalance(rpcUrl, to);
        receipt = await rpc.getTransaction(rpcUrl, result.submission.hash);
        final statuses = await rpc.getSignatureStatuses(rpcUrl, [result.submission.hash]);
        confirmation = statuses.isEmpty ? null : statuses.first?['confirmationStatus'] as String?;
        if (received == beforeTo + lamports &&
            receipt != null &&
            (confirmation == 'confirmed' || confirmation == 'finalized')) {
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      expect(received - beforeTo, lamports);
      expect(receipt, isNotNull);
      final meta = receipt!['meta'];
      expect(meta, isA<Map>());
      final fee = (meta as Map)['fee'];
      expect(fee, isA<int>());
      expect(fee as int, greaterThan(0));
      expect(meta['err'], isNull);
      final afterFrom = await rpc.getBalance(rpcUrl, from);
      expect(beforeFrom - afterFrom, lamports + fee);
      expect(stored?.feeMinor, '$fee');
      expect(confirmation, anyOf('confirmed', 'finalized'));
      final reopened = TransferIntentStore(FileIntentKeyValue(directory));
      await reconcileOpenSolanaIntents(store: reopened, rpcUrl: rpcUrl);
      final reconciled = await reopened.read(intentId);
      expect(reconciled?.state, TransferIntentState.confirmed);
      expect(reconciled?.chainReference, result.submission.hash);
      expect(reconciled?.networkIdentity, expectedGenesis);
      expect(reconciled?.feeMinor, '$fee');
      if (!useCi) {
        try {
          expect(await rpc.getBalance('http://127.0.0.1:8899', preservedRecipient), 1999679000);
          expect(await rpc.getBalance('http://127.0.0.1:8899', preservedSender), 1000000000);
        } on SolanaRpcException {
          // The preserved validator is a separate process. This lane does not require it.
        }
      }
    },
    skip: ciRequested ? false : !lane,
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
