import 'package:auvora_wallet/intelligence/intelligence_controller.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/portfolio/portfolio_controller.dart';
import 'package:auvora_wallet/release/auvora_qa_local_solana.dart';
import 'package:auvora_wallet/release/qa_app_identity.dart';
import 'package:auvora_wallet/release/release_config.dart';
import 'package:auvora_wallet/state/wallet_controller.dart';
import 'package:auvora_wallet/transfer/address_book.dart';
import 'package:auvora_wallet/ui/send_flow_screen.dart';
import 'package:auvora_wallet/wallet_engine/blockchain_adapter.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:auvora_wallet/wallet_engine/network_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Drives the Send screen through review and into the pre-sign stop.
///
/// The QA defines match the installed QA APK. Without them this test is
/// skipped so the default suite does not change mainnet derivation.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final qaSendPath = AuvoraQaLocalSolana.isActive &&
      QaAppIdentity.isQaApp &&
      ReleaseConfig.canBroadcastTestnet;

  test('QA testnet unlocks funding while mainnet broadcast stays off', () {
    if (!QaAppIdentity.isQaApp || !ReleaseConfig.canBroadcastTestnet) {
      markTestSkipped('QA funding unlock is compiled only with QA testnet defines.');
      return;
    }
    expect(ReleaseConfig.liveBroadcastEnabled, isFalse);
    expect(ReleaseConfig.allowFundingAddresses, isTrue);
  }, tags: ['qa-send-screen']);

  testWidgets(
    'Send screen stops before signing when the install is not the QA package',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      const packageChannel = MethodChannel('dev.fluttercommunity.plus/package_info');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(packageChannel, (call) async {
        if (call.method != 'getAll') return null;
        return <String, dynamic>{
          'appName': 'Auvora',
          'buildNumber': '37',
          'packageName': 'com.auvora.auvora_wallet',
          'version': '1.0.0-alpha.7',
          'installerStore': null,
        };
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(packageChannel, null);
      });

      final layer = BlockchainLayer(
        adapters: [
          _LiveSolanaFeeAdapter(),
        ],
      );
      final network = NetworkManager(blockchainLayer: layer)..forceOffline = false;
      const solanaAddress = 'AVnGybWvqoQXuqYMTNo2s6y25miLnDMpmRh4a1msEFC';
      final wallet = WalletController()
        ..hasPin = true
        ..unlocked = true
        ..address = solanaAddress
        ..wallet = WalletVaultRecord(
          walletId: 'qa-send',
          createdAt: DateTime.utc(2026, 1, 1),
          supportedChains: const [ChainId.solana],
          accounts: [
            WalletAccountRecord(
              id: 'main',
              name: 'Main',
              index: 0,
              addresses: const [
                WalletAddressRecord(
                  chain: ChainId.solana,
                  address: solanaAddress,
                  derivationPath: "m/44'/501'/0'/0'",
                ),
              ],
            ),
          ],
        );
      final portfolio = PortfolioController()
        ..loading = false
        ..snapshot = _solSnapshot();

      await tester.binding.setSurfaceSize(const Size(800, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: wallet),
              ChangeNotifierProvider.value(value: portfolio),
              ChangeNotifierProvider.value(value: IntelligenceController()..loading = false),
              ChangeNotifierProvider.value(value: AddressBookStore()),
              ChangeNotifierProvider.value(value: network),
              Provider.value(value: layer),
            ],
            child: const SendFlowScreen(
              initialAssetId: 'sol',
              initialTo: 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk',
            ),
          ),
        ),
      );
      await tester.pump();
      for (var i = 0; i < 30 && find.text('Recipient').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Recipient'), findsOneWidget, reason: _visibleText(tester));

      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).last, '0.1');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Review transfer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final boxes = find.byType(CheckboxListTile);
      expect(boxes, findsWidgets);
      for (var i = 0; i < tester.widgetList(boxes).length; i++) {
        await tester.ensureVisible(boxes.at(i));
        await tester.tap(boxes.at(i));
        await tester.pump();
      }

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue').last);
      await tester.tap(find.widgetWithText(FilledButton, 'Continue').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Not sent'), findsWidgets);
      expect(find.textContaining('Nothing was signed'), findsWidgets);
      expect(find.textContaining('No receipt was created'), findsOneWidget);
      expect(find.textContaining('send-'), findsOneWidget);
      expect(find.text('Confirmed'), findsNothing);
    },
    skip: !qaSendPath,
    tags: const ['qa-send-screen'],
  );
}

String _visibleText(WidgetTester tester) {
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data)
      .whereType<String>()
      .where((value) => value.trim().isNotEmpty)
      .take(40)
      .join(' | ');
}

PortfolioSnapshot _solSnapshot() {
  return PortfolioSnapshot(
    assets: const [
      AssetHolding(
        id: 'sol',
        name: 'Solana',
        ticker: 'SOL',
        network: AssetNetwork.solana,
        balance: 1,
        priceUsd: 0,
        change24hPct: 0,
        color: 0xFF9945FF,
        sparkline: [1, 1, 1],
      ),
    ],
    transactions: const [],
    contacts: const [],
    trend7d: const [0],
    change24hUsd: 0,
    change24hPct: 0,
    updatedAt: DateTime.utc(2026, 12, 11),
    isPreview: true,
  );
}

class _LiveSolanaFeeAdapter implements BlockchainAdapter {
  @override
  ChainId get chain => ChainId.solana;

  @override
  String get providerCode => 'test-live-fee';

  @override
  Future<TransactionFeeEstimate> estimateFee({
    required WalletAddressRecord from,
    required String assetSymbol,
    required double amount,
    String? toAddress,
  }) async {
    return const TransactionFeeEstimate(
      networkFee: 0.000005,
      networkFeeAsset: 'SOL',
      networkFeeUsd: 0,
      arrivalLabel: 'Local QA',
      isLive: true,
      feeMinorUnits: '5000',
    );
  }

  @override
  Future<TransactionSubmissionResult> broadcast({
    required TransactionDraft draft,
    required String signedPayload,
  }) {
    throw UnsupportedError('This screen test must not broadcast.');
  }

  @override
  Future<TransactionDraft> buildTransaction({
    required WalletAddressRecord from,
    required String toAddress,
    required String assetSymbol,
    required double amount,
    String? memo,
    String? amountText,
  }) {
    throw UnsupportedError('This screen test stops before a transaction is built.');
  }

  @override
  WalletAddressRecord deriveAddress({
    required String mnemonic,
    required int accountIndex,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) {
    throw UnsupportedError('This screen test does not derive keys.');
  }

  @override
  Future<double> getBalance({
    required WalletAddressRecord address,
    required String assetSymbol,
  }) {
    throw UnsupportedError('This screen test does not read a balance.');
  }

  @override
  Future<List<PortfolioTx>> getHistory({
    required WalletAddressRecord address,
  }) async {
    return const [];
  }

  @override
  Future<EndpointHealth> ping() async {
    return EndpointHealth(
      chain: chain,
      endpoint: '127.0.0.1:8899',
      latencyMs: 1,
      state: EndpointState.healthy,
      lastCheckedAt: DateTime.utc(2026, 12, 11),
      failoverCount: 0,
    );
  }

  @override
  Future<String> signTransaction({
    required TransactionDraft draft,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
    required String mnemonic,
  }) {
    throw UnsupportedError('This screen test must not sign.');
  }
}
