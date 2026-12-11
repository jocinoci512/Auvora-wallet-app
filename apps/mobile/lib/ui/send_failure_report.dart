import 'package:uuid/uuid.dart';

import '../account/auth_api_client.dart';
import '../engine/quote_engine.dart';
import '../wallet_engine/evm_json_rpc.dart';

/// Why a send stopped, in terms a customer can act on.
enum SendFailureStage {
  recipient,
  validatorUnavailable,
  identityMismatch,
  preparation,
  authentication,
  feeUnavailable,
  expired,
  insufficientFunds,
  journal,
  signing,
  notSubmitted,
  unknownOutcome,
}

/// Sanitized send failure. [reference] is a local correlation id, never a signature.
class SendFailureReport {
  const SendFailureReport({
    required this.stage,
    required this.title,
    required this.message,
    required this.reference,
    this.signed = false,
    this.outcomeUncertain = false,
  });

  final SendFailureStage stage;
  final String title;
  final String message;
  final String reference;
  final bool signed;
  final bool outcomeUncertain;

  static const _uuid = Uuid();

  static String newReference() {
    final raw = _uuid.v4().replaceAll('-', '');
    return 'send-${raw.substring(0, 12)}';
  }

  factory SendFailureReport.preSign({
    required SendFailureStage stage,
    required String message,
    String? reference,
  }) {
    return SendFailureReport(
      stage: stage,
      title: 'Not sent',
      message: message,
      reference: reference ?? newReference(),
    );
  }

  /// Maps an engine or review error onto a visible stop. Does not invent a receipt.
  factory SendFailureReport.classify(Object error, {String? reference}) {
    final ref = reference ?? newReference();
    if (error is AuthException &&
        (error.kind == AuthErrorKind.network || error.kind == AuthErrorKind.timeout)) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.preparation,
        message: 'The transaction review service is unavailable. Nothing was signed.',
        reference: ref,
      );
    }
    if (error is RpcBalanceException) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.validatorUnavailable,
        message: 'The network balance could not be read. Nothing was broadcast.',
        reference: ref,
      );
    }
    final text = switch (error) {
      QuoteException(:final message) => message,
      StateError() || ArgumentError() => error
          .toString()
          .replaceFirst(RegExp(r'^(Bad state|Invalid argument):\s*'), ''),
      _ => error.toString(),
    };
    final lower = text.toLowerCase();
    if (lower.contains('did not confirm whether') || lower.contains('still unresolved')) {
      return SendFailureReport(
        stage: SendFailureStage.unknownOutcome,
        title: 'Unknown',
        message:
            'The network did not confirm whether this transfer was accepted. It was not submitted again.',
        reference: ref,
        signed: true,
        outcomeUncertain: true,
      );
    }
    if (lower.contains('expired')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.expired,
        message: 'This transaction expired before it was submitted. Nothing was broadcast.',
        reference: ref,
      );
    }
    if (lower.contains('fee') && (lower.contains('not available') || lower.contains('changed') || lower.contains('could not'))) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.feeUnavailable,
        message: 'The live network fee could not be confirmed. Nothing was signed.',
        reference: ref,
      );
    }
    if (lower.contains('exceeds the verified balance') || lower.contains('insufficient')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.insufficientFunds,
        message: 'The amount plus the network fee exceeds the verified balance. Nothing was signed.',
        reference: ref,
      );
    }
    if (lower.contains('journal') || lower.contains('could not be saved')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.journal,
        message: 'The transfer record could not be saved on this device. Nothing was signed.',
        reference: ref,
      );
    }
    if (lower.contains('keys are unavailable') || lower.contains('could not be signed')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.signing,
        message: 'The transfer could not be signed on this device. Nothing was broadcast.',
        reference: ref,
      );
    }
    if (lower.contains('validator') &&
        (lower.contains('unavailable') || lower.contains('did not respond'))) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.validatorUnavailable,
        message: 'The local Solana validator did not respond. Nothing was signed.',
        reference: ref,
      );
    }
    if (lower.contains('identity') || lower.contains('genesis')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.identityMismatch,
        message: 'The local Solana validator identity was not verified. Nothing was signed.',
        reference: ref,
      );
    }
    if (lower.contains('passcode') || lower.contains('biometric') || lower.contains('sign in')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.authentication,
        message: 'Authentication did not finish. Nothing was signed.',
        reference: ref,
      );
    }
    if (lower.contains('recipient') || lower.contains('address')) {
      return SendFailureReport.preSign(
        stage: SendFailureStage.recipient,
        message: 'The recipient could not be verified. Nothing was signed.',
        reference: ref,
      );
    }
    if (text.length < 160 &&
        !lower.contains('mnemonic') &&
        !lower.contains('private') &&
        !lower.contains('seed') &&
        !lower.contains('0x')) {
      final message = text.contains('Nothing was signed') || text.contains('Nothing was broadcast')
          ? text
          : '$text Nothing was signed.';
      return SendFailureReport.preSign(
        stage: SendFailureStage.notSubmitted,
        message: message,
        reference: ref,
      );
    }
    return SendFailureReport.preSign(
      stage: SendFailureStage.notSubmitted,
      message: 'The transfer stopped before it was signed. Nothing was broadcast.',
      reference: ref,
    );
  }
}

/// Same checks the Send screen runs before it creates an intent or asks for a signature.
class LocalSolPreSignGate {
  static SendFailureStage? stop({
    required bool validatorReachable,
    required bool packageMatches,
    required bool genesisMatches,
    required bool feeLive,
  }) {
    if (!validatorReachable) return SendFailureStage.validatorUnavailable;
    if (!packageMatches || !genesisMatches) return SendFailureStage.identityMismatch;
    if (!feeLive) return SendFailureStage.feeUnavailable;
    return null;
  }
}
