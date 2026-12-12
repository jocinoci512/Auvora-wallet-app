import 'package:auvora_wallet/account/auth_api_client.dart';
import 'package:auvora_wallet/engine/quote_engine.dart';
import 'package:auvora_wallet/ui/send_failure_report.dart';
import 'package:auvora_wallet/ui/send_flow_screen.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/ui/settings/qa_recovery_address_screen.dart';
import 'package:auvora_wallet/wallet_engine/solana_qa_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const genesis = 'Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn';

  test('local SOL stops before signing when the validator does not respond', () {
    expect(
      LocalSolPreSignGate.stop(
        validatorReachable: false,
        packageMatches: true,
        genesisMatches: true,
        feeLive: true,
      ),
      SendFailureStage.validatorUnavailable,
    );
    final report = SendFailureReport.classify(
      StateError('The local Solana validator did not respond. Nothing was signed.'),
    );
    expect(report.stage, SendFailureStage.validatorUnavailable);
    expect(report.signed, isFalse);
    expect(report.outcomeUncertain, isFalse);
    expect(report.message, contains('Nothing was signed'));
    expect(report.reference, startsWith('send-'));
  });

  test('a live fee failure stays a pre-sign stop', () {
    expect(
      LocalSolPreSignGate.stop(
        validatorReachable: true,
        packageMatches: true,
        genesisMatches: true,
        feeLive: false,
      ),
      SendFailureStage.feeUnavailable,
    );
    final message = SendFlowScreen.customerSendFailureMessageForTest(
      QuoteException('A live network fee is not available. Nothing was signed.'),
    );
    expect(message, contains('Nothing was signed'));
    expect(message.toLowerCase(), contains('fee'));
  });

  test('an uncertain broadcast is not described as unsent', () {
    final report = SendFailureReport.classify(
      QuoteException(
        'The network did not confirm whether this transfer was accepted. It was not submitted again.',
      ),
    );
    expect(report.stage, SendFailureStage.unknownOutcome);
    expect(report.outcomeUncertain, isTrue);
    expect(report.signed, isTrue);
    expect(report.message.toLowerCase(), isNot(contains('confirmed')));
  });

  test('a stablecoin send stops before signing and says why', () {
    final report = SendFailureReport.classify(
      QuoteException('Transfers for this asset are not available yet. Nothing was signed.'),
    );
    expect(report.stage, SendFailureStage.notSubmitted);
    expect(report.signed, isFalse);
    expect(report.message, 'Transfers for this asset are not available yet. Nothing was signed.');
    expect(AssetNetwork.ethereum.short, 'ETH');
    expect(AssetNetwork.tron.short, 'TRX');
    expect(AssetNetwork.solana.short, 'SOL');
  });

  test('review service outage is still a pre-sign failure', () {
    final message = SendFlowScreen.customerSendFailureMessageForTest(
      const AuthException(AuthErrorKind.network, 'offline'),
    );
    expect(message, 'The transaction review service is unavailable. Nothing was signed.');
  });

  test('validator, package, and genesis failures are distinct', () {
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8899',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: null,
        rpcFailed: true,
      ),
      SolanaQaAccess.validatorUnavailable,
    );
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8899',
        packageName: 'com.auvora.auvora_wallet',
        genesisHash: genesis,
        rpcFailed: false,
      ),
      SolanaQaAccess.packageRejected,
    );
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8899',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: '5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d',
        rpcFailed: false,
      ),
      SolanaQaAccess.identityRejected,
    );
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8899',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: genesis,
        rpcFailed: false,
      ),
      SolanaQaAccess.allowed,
    );
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8898',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: '4NPxJw9C2zBaFZVA9z1UzLmHtAjexSiVgafSE47VGThu',
        rpcFailed: false,
        isolatedLane: true,
      ),
      SolanaQaAccess.allowed,
    );
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8898',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: genesis,
        rpcFailed: false,
        isolatedLane: true,
      ),
      SolanaQaAccess.identityRejected,
    );
    expect(
      SolanaQaIdentity.classifyAccess(
        qaLocalActive: true,
        rpcUrl: 'http://127.0.0.1:8899',
        packageName: SolanaQaIdentity.qaPackageName,
        genesisHash: '4NPxJw9C2zBaFZVA9z1UzLmHtAjexSiVgafSE47VGThu',
        rpcFailed: false,
        isolatedLane: true,
      ),
      SolanaQaAccess.wrongEndpoint,
    );
  });

  test('QA recovery comparison covers the six wallet networks and no others', () {
    expect(
      QaRecoveryAddressScreen.networks,
      [
        AssetNetwork.bitcoin,
        AssetNetwork.ethereum,
        AssetNetwork.tron,
        AssetNetwork.bnbSmartChain,
        AssetNetwork.solana,
        AssetNetwork.polygon,
      ],
    );
  });
}
