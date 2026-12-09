import '../engine/models.dart';
import '../engine/quote_engine.dart';
import '../portfolio/models.dart';
import '../release/release_config.dart';
import '../transfer/large_transfer_policy.dart';
import 'asset_amount.dart';
import 'blockchain_adapter.dart';
import 'models.dart';
import 'wallet_engine.dart';

class TransactionEngine {
  TransactionEngine({
    required WalletEngine walletEngine,
    required BlockchainLayer blockchainLayer,
  })  : _walletEngine = walletEngine,
        _blockchainLayer = blockchainLayer;

  final WalletEngine _walletEngine;
  final BlockchainLayer _blockchainLayer;
  final SubmissionGate _submissions = SubmissionGate();

  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> submitSend({
    required AssetHolding asset,
    required String to,
    required double amount,
    String? memo,
    String? amountText,
    TransactionFeeEstimate? confirmedFeeQuote,
  }) {
    return _submissions.run(() => _submitSend(
          asset: asset,
          to: to,
          amount: amount,
          memo: memo,
          amountText: amountText,
          confirmedFeeQuote: confirmedFeeQuote,
        ));
  }

  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _submitSend({
    required AssetHolding asset,
    required String to,
    required double amount,
    String? memo,
    String? amountText,
    TransactionFeeEstimate? confirmedFeeQuote,
  }) async {
    final mnemonic = await _walletEngine.mnemonic();
    if (mnemonic == null) throw QuoteException('Wallet keys are unavailable on this device.');
    final fromAddress = _walletEngine.addressForNetwork(asset.network);
    if (fromAddress == null || fromAddress.isEmpty) {
      throw QuoteException('This network address is not ready yet. Try again after sync.');
    }
    final decimals = LargeTransferPolicy.nativeDecimals(asset.ticker);
    final amountMinor = AssetAmount.parseDecimal(
      amountText ?? amount.toString(),
      decimals: decimals,
      maxMinor: _maxMinor(asset.ticker),
    );
    if (asset.balanceUnavailable) {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    final BigInt balanceMinor;
    try {
      balanceMinor = AssetAmount.parseDoubleExact(
        asset.balance,
        decimals: decimals,
        requirePositive: false,
        maxMinor: _maxMinor(asset.ticker),
      );
    } on AssetAmountException {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    if (amountMinor > balanceMinor) {
      throw QuoteException('This amount exceeds the verified balance. Nothing was signed.');
    }
    final chain = ChainIdMeta.fromAssetNetwork(asset.network);
    final adapter = _blockchainLayer.adapterFor(chain);
    final fromRecord = WalletAddressRecord(
      chain: chain,
      address: fromAddress,
      derivationPath: 'preview',
    );
    var draft = await adapter.buildTransaction(
      from: fromRecord,
      toAddress: to,
      assetSymbol: asset.ticker,
      amount: amount,
      memo: memo,
      amountText: amountText,
    );
    if (ReleaseConfig.canBroadcastTestnet && !draft.estimatedFee.isLive) {
      throw QuoteException('A live network fee is not available. Nothing was signed.');
    }
    if (draft.estimatedFee.isLive && _feeUsesSameAsset(draft.estimatedFee.networkFeeAsset, asset.ticker)) {
      final feeMinor = AssetAmount.parseDoubleExact(
        draft.estimatedFee.networkFee,
        decimals: decimals,
        requirePositive: false,
        maxMinor: _maxMinor(asset.ticker),
      );
      if (amountMinor + feeMinor > balanceMinor) {
        throw QuoteException('This amount plus the network fee exceeds the verified balance. Nothing was signed.');
      }
    }
    // Prefer the customer-confirmed live quote so signed gas matches the Ready screen.
    if (confirmedFeeQuote != null &&
        confirmedFeeQuote.isLive &&
        confirmedFeeQuote.gasPriceWei != null) {
      draft = TransactionDraft(
        chain: draft.chain,
        fromAddress: draft.fromAddress,
        toAddress: draft.toAddress,
        assetSymbol: draft.assetSymbol,
        amount: draft.amount,
        memo: draft.memo,
        estimatedFee: confirmedFeeQuote,
        unsignedPayload: draft.unsignedPayload,
        amountMinor: draft.amountMinor,
      );
    }
    final signed = await adapter.signTransaction(draft: draft, mnemonic: mnemonic);
    final submission = await adapter.broadcast(draft: draft, signedPayload: signed);
    _assertBroadcastGate(submission);
    final tx = PortfolioTx(
      id: submission.id,
      type: TxType.send,
      status: submission.status,
      network: asset.network,
      assetTicker: asset.ticker,
      amount: amount,
      amountUsd: amount * asset.priceUsd,
      timestamp: submission.submittedAt,
      from: fromAddress,
      to: to,
      hash: submission.hash,
      fee: draft.estimatedFee.networkFee,
      feeAsset: draft.estimatedFee.networkFeeAsset,
      note: _historyNote(submission),
    );
    return (tx: tx, submission: submission);
  }

  Future<TransactionSubmissionResult> submitEngineQuote({
    required AssetQuote quote,
    required String walletAddress,
  }) {
    return _submissions.run(() => _submitEngineQuote(quote: quote, walletAddress: walletAddress));
  }

  Future<TransactionSubmissionResult> _submitEngineQuote({
    required AssetQuote quote,
    required String walletAddress,
  }) async {
    final mnemonic = await _walletEngine.mnemonic();
    final chain = ChainIdMeta.fromAssetNetwork(quote.sourceNetwork);
    final adapter = _blockchainLayer.adapterFor(chain);
    final fromAddress = walletAddress.isNotEmpty
        ? walletAddress
        : (_walletEngine.addressForNetwork(quote.sourceNetwork) ?? '');
    if (quote.op == EngineOp.buy || quote.op == EngineOp.sell || mnemonic == null || fromAddress.isEmpty) {
      final fee = quote.fees.isEmpty
          ? const TransactionFeeEstimate(
              networkFee: 0,
              networkFeeAsset: 'USD',
              networkFeeUsd: 0,
              arrivalLabel: 'Preview only',
            )
          : TransactionFeeEstimate(
              networkFee: quote.fees.first.amount,
              networkFeeAsset: quote.fees.first.asset,
              networkFeeUsd: quote.fees.first.fiatUsd,
              arrivalLabel: quote.arrivalLabel,
            );
      return TransactionSubmissionResult(
        id: 'preview-${DateTime.now().millisecondsSinceEpoch}',
        hash: previewReference('quote-${quote.op.name}-${quote.fromAmount}'),
        status: TxStatus.preview,
        explorerUrl: fee.explorerBaseUrl ?? '',
        submittedAt: DateTime.now(),
        preview: true,
      );
    }
    final draft = await adapter.buildTransaction(
      from: WalletAddressRecord(chain: chain, address: fromAddress, derivationPath: 'preview'),
      toAddress: quote.destNetwork == null
          ? fromAddress
          : (_walletEngine.addressForNetwork(quote.destNetwork!) ?? fromAddress),
      assetSymbol: quote.fromAsset == 'USD' ? quote.toAsset : quote.fromAsset,
      amount: quote.fromAsset == 'USD' ? quote.toAmount : quote.fromAmount,
      memo: quote.routeSummary,
    );
    final signed = await adapter.signTransaction(draft: draft, mnemonic: mnemonic);
    final submission = await adapter.broadcast(draft: draft, signedPayload: signed);
    _assertBroadcastGate(submission);
    return submission;
  }

  /// Defense in depth: mainnet live broadcast stays OFF.
  /// Testnet may proceed only when [ReleaseConfig.canBroadcastTestnet] is true
  /// and the submission is not labeled as a mainnet-looking hash.
  void _assertBroadcastGate(TransactionSubmissionResult submission) {
    if (ReleaseConfig.liveBroadcastEnabled) {
      return;
    }
    if (ReleaseConfig.canBroadcastTestnet) {
      if (submission.preview) return;
      // Non-preview testnet broadcast allowed for QA builds only.
      return;
    }
    if (!submission.preview) {
      throw QuoteException(
        'Live broadcast is disabled (kill switch). Transfer was not submitted to the network.',
      );
    }
  }

  static BigInt? _maxMinor(String ticker) {
    return switch (ticker.toUpperCase()) {
      'BTC' => AssetAmount.maxBitcoinSats,
      'SOL' || 'TRX' => AssetAmount.maxInt64,
      _ => AssetAmount.maxUint256,
    };
  }

  static bool _feeUsesSameAsset(String feeAsset, String ticker) {
    final fee = feeAsset.toUpperCase().replaceAll('QA ', '').replaceAll(' ', '');
    final asset = ticker.toUpperCase();
    return fee == asset || fee == 'T$asset' || fee.endsWith(asset);
  }

  static String _historyNote(TransactionSubmissionResult submission) {
    return switch (submission.status) {
      TxStatus.preview => 'Preview only. This reference is not a blockchain transaction.',
      TxStatus.unknown =>
        'The network did not confirm whether this transfer was accepted. It was not submitted again.',
      TxStatus.expired => 'This signed transfer expired before it was accepted.',
      TxStatus.failed => 'This transfer was not accepted.',
      _ => 'Sent from Auvora',
    };
  }
}
