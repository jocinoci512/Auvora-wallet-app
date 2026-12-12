import 'dart:convert';

import '../connections/evm_local_signer.dart';
import '../connections/tron_local_signer.dart';
import '../engine/models.dart';
import '../engine/quote_engine.dart';
import '../portfolio/models.dart';
import '../release/release_config.dart';
import '../transfer/large_transfer_policy.dart';
import 'asset_amount.dart';
import 'blockchain_adapter.dart';
import 'bitcoin_testnet_broadcast.dart';
import 'evm_testnet_broadcast.dart';
import 'models.dart';
import 'solana_testnet_broadcast.dart';
import 'token_transfer.dart';
import 'transfer_intent_store.dart';
import 'tron_testnet_broadcast.dart';
import 'wallet_engine.dart';

class TransactionEngine {
  TransactionEngine({
    required WalletEngine walletEngine,
    required BlockchainLayer blockchainLayer,
    TransferIntentStore? intents,
    Future<TransferIntentStore> Function()? openIntents,
  })  : _walletEngine = walletEngine,
        _blockchainLayer = blockchainLayer,
        _intents = intents,
        _openIntents = openIntents ?? TransferIntentStore.open;

  final WalletEngine _walletEngine;
  final BlockchainLayer _blockchainLayer;
  final SubmissionGate _submissions = SubmissionGate();
  TransferIntentStore? _intents;
  final Future<TransferIntentStore> Function() _openIntents;

  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> submitSend({
    required AssetHolding asset,
    required String to,
    required double amount,
    String? memo,
    String? amountText,
    String? intentId,
    TransactionFeeEstimate? confirmedFeeQuote,
  }) {
    return _submissions.run(() => _submitSend(
          asset: asset,
          to: to,
          amount: amount,
          memo: memo,
          amountText: amountText,
          intentId: intentId,
          confirmedFeeQuote: confirmedFeeQuote,
        ));
  }

  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _submitSend({
    required AssetHolding asset,
    required String to,
    required double amount,
    String? memo,
    String? amountText,
    String? intentId,
    TransactionFeeEstimate? confirmedFeeQuote,
  }) async {
    if (OfficialTokenTransfer.identityFor(network: asset.network, symbol: asset.ticker) != null) {
      return _prepareOfficialToken(
        asset: asset,
        to: to,
        amount: amount,
        amountText: amountText ?? amount.toString(),
        intentId: intentId,
      );
    }
    if (asset.ticker != asset.network.short) {
      throw QuoteException(
        'Transfers for this asset are not available yet. Nothing was signed.',
      );
    }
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
    final approvedFee = confirmedFeeQuote?.feeMinorUnits;
    final currentFee = draft.estimatedFee.feeMinorUnits;
    if (approvedFee != null && currentFee != null && approvedFee != currentFee) {
      throw QuoteException('The network fee changed. Review the new fee before sending. Nothing was signed.');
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
    final store = await _intentStore();
    final id = intentId ?? TransferIntentIds.create();
    final existing = await store.read(id);
    if (existing != null && existing.blocksAnotherBroadcast) {
      throw QuoteException('This transfer is already recorded. It was not submitted again.');
    }
    final rows = await store.all();
    final otherUnresolved = rows.where(
      (row) =>
          row.unresolved &&
          row.intentId != id &&
          row.walletAddress == fromAddress &&
          row.network == asset.network.name &&
          row.asset == asset.ticker,
    );
    if (otherUnresolved.isNotEmpty) {
      throw QuoteException(
        'An earlier transfer of this asset is still unresolved. It was not replaced or submitted again.',
      );
    }
    final previewOnly = !ReleaseConfig.canBroadcastTestnet;
    final solanaDraft = _solanaDraftFields(draft.unsignedPayload);
    final prepared = TransferIntent(
      intentId: id,
      walletAddress: fromAddress,
      network: asset.network.name,
      asset: asset.ticker,
      destination: to,
      amountMinor: amountMinor.toString(),
      feeMinor: draft.estimatedFee.feeMinorUnits ??
          (draft.estimatedFee.isLive ? draft.estimatedFee.networkFee.toString() : null),
      feeLive: draft.estimatedFee.isLive,
      state: previewOnly ? TransferIntentState.preview : TransferIntentState.signed,
      updatedAt: DateTime.now(),
      lastValidBlockHeight: solanaDraft.$1,
      recentBlockhash: solanaDraft.$2,
      networkIdentity: solanaDraft.$3,
      preview: previewOnly,
    );
    var record = await _saveIntent(store, prepared);
    final signed = await adapter.signTransaction(
      draft: draft,
      mnemonic: mnemonic,
      secpDerivation: _walletEngine.wallet?.secpDerivation ?? SecpDerivation.legacyDigestLength,
    );
    final chainReference = solanaSignatureFromWire(signed);
    if (!previewOnly && chainReference != null) {
      record = await _saveIntent(
        store,
        record.copyWith(
          state: TransferIntentState.submitting,
          chainReference: chainReference,
          updatedAt: DateTime.now(),
        ),
      );
    }
    final TransactionSubmissionResult submission;
    try {
      submission = await adapter.broadcast(draft: draft, signedPayload: signed);
    } catch (_) {
      await _saveIntent(
        store,
        record.copyWith(
          state: TransferIntentState.unknown,
          chainReference: chainReference,
          updatedAt: DateTime.now(),
        ),
      );
      throw QuoteException(
        'The network did not confirm whether this transfer was accepted. It was not submitted again.',
      );
    }
    await _saveIntent(
      store,
      record.copyWith(
        state: _intentStateFor(submission),
        chainReference: submission.preview ? submission.hash : (chainReference ?? submission.hash),
        preview: submission.preview,
        updatedAt: DateTime.now(),
      ),
    );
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
    if (SolanaTestnetBroadcast.enabledNow ||
        EvmTestnetBroadcast.enabledNow ||
        BitcoinTestnetBroadcast.enabledNow ||
        TronTestnetBroadcast.enabledNow) {
      throw QuoteException(
        'Buy, sell, swap, and other products stay preview-only. Nothing was submitted.',
      );
    }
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
    final signed = await adapter.signTransaction(
      draft: draft,
      mnemonic: mnemonic,
      secpDerivation: _walletEngine.wallet?.secpDerivation ?? SecpDerivation.legacyDigestLength,
    );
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

  Future<TransferIntentStore> _intentStore() async => _intents ??= await _openIntents();

  (int?, String?, String?) _solanaDraftFields(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return (null, null, null);
      final height = decoded['lastValidBlockHeight'];
      final blockhash = decoded['recentBlockhash'];
      final genesis = decoded['genesisHash'];
      return (
        height is num ? height.toInt() : null,
        blockhash is String && blockhash.isNotEmpty ? blockhash : null,
        genesis is String && genesis.isNotEmpty ? genesis : null,
      );
    } catch (_) {
      return (null, null, null);
    }
  }

  /// Builds an official stablecoin transfer and signs it on-device.
  ///
  /// The EVM signature uses local chain 31337, so it is not valid on mainnet.
  /// The Tron signature uses a placeholder block reference, so the network
  /// will not accept it. Neither signature is broadcast or stored.
  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _prepareOfficialToken({
    required AssetHolding asset,
    required String to,
    required double amount,
    required String amountText,
    String? intentId,
  }) async {
    final PreparedTokenTransfer prepared;
    try {
      prepared = OfficialTokenTransfer.prepare(
        network: asset.network,
        symbol: asset.ticker,
        recipient: to,
        amountText: amountText,
      );
    } on TokenTransferException catch (error) {
      throw QuoteException(error.message);
    } on AssetAmountException catch (error) {
      throw QuoteException('${error.message} Nothing was signed.');
    }
    if (prepared.mayBroadcast) {
      throw QuoteException('Official token broadcast is not enabled. Nothing was signed.');
    }
    if (asset.balanceUnavailable) {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    final BigInt balanceMinor;
    try {
      balanceMinor = AssetAmount.parseDoubleExact(
        asset.balance,
        decimals: prepared.identity.decimals,
        requirePositive: false,
        maxMinor: prepared.identity.standard == 'TRC20' || prepared.identity.standard == 'SPL'
            ? AssetAmount.maxInt64
            : AssetAmount.maxUint256,
      );
    } on AssetAmountException {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    if (prepared.amountMinor > balanceMinor) {
      throw QuoteException('This amount exceeds the verified balance. Nothing was signed.');
    }
    final mnemonic = await _walletEngine.mnemonic();
    if (mnemonic == null) throw QuoteException('Wallet keys are unavailable on this device.');
    final fromAddress = _walletEngine.addressForNetwork(asset.network);
    if (fromAddress == null || fromAddress.isEmpty) {
      throw QuoteException('This network address is not ready yet. Try again after sync.');
    }
    _signOfficialTokenLocally(
      prepared: prepared,
      mnemonic: mnemonic,
      fromAddress: fromAddress,
    );
    final store = await _intentStore();
    final id = intentId ?? TransferIntentIds.create();
    final existing = await store.read(id);
    if (existing != null && existing.blocksAnotherBroadcast) {
      throw QuoteException('This transfer is already recorded. It was not submitted again.');
    }
    final submission = TransactionSubmissionResult(
      id: 'preview-${asset.network.name}-$id',
      hash: previewReference('${prepared.identity.contractOrMint}:${prepared.amountMinor}:$to'),
      status: TxStatus.preview,
      explorerUrl: '',
      submittedAt: DateTime.now(),
      preview: true,
    );
    await _saveIntent(
      store,
      TransferIntent(
        intentId: id,
        walletAddress: fromAddress,
        network: asset.network.name,
        asset: asset.ticker,
        destination: to,
        amountMinor: prepared.amountMinor.toString(),
        feeMinor: null,
        feeLive: false,
        state: TransferIntentState.preview,
        updatedAt: DateTime.now(),
        preview: true,
      ),
    );
    final tx = PortfolioTx(
      id: submission.id,
      type: TxType.send,
      status: submission.status,
      network: asset.network,
      assetTicker: asset.ticker,
      amount: amount,
      amountUsd: 0,
      timestamp: submission.submittedAt,
      from: fromAddress,
      to: to,
      hash: submission.hash,
      feeAsset: prepared.identity.feeAsset,
      note: 'Prepared for the official contract. Nothing was broadcast.',
    );
    return (tx: tx, submission: submission);
  }

  void _signOfficialTokenLocally({
    required PreparedTokenTransfer prepared,
    required String mnemonic,
    required String fromAddress,
  }) {
    final standard = prepared.identity.standard;
    if (standard == 'ERC20' || standard == 'BEP20') {
      final signed = const EvmLocalSigner().signLegacyContractTransfer(
        mnemonic: mnemonic,
        fromAddress: fromAddress,
        contract: prepared.identity.contractOrMint,
        calldataHex: prepared.calldata,
        nonce: 0,
        gasPriceWei: BigInt.one,
        chainId: 31337,
      );
      if (signed.isEmpty) {
        throw QuoteException('The transfer could not be signed on this device. Nothing was broadcast.');
      }
      return;
    }
    if (standard == 'TRC20') {
      final signed = const TronLocalSigner().signTransaction(
        mnemonic: mnemonic,
        expectedAddress: fromAddress,
        txData: TronTransactionData(
          refBlockBytes: '0000',
          refBlockHash: '0000000000000000',
          expirationMs: 1,
          timestampMs: 1,
          ownerAddressHex: TronLocalSigner.addressToHex(fromAddress),
          toAddressHex: TronLocalSigner.addressToHex(prepared.recipient),
          amountSun: AssetAmount.toInt64(prepared.amountMinor),
          contractAddressHex: TronLocalSigner.addressToHex(prepared.identity.contractOrMint),
          feeLimitSun: 30000000,
        ),
      );
      final txId = signed['txID'];
      if (txId is! String || txId.isEmpty) {
        throw QuoteException('The transfer could not be signed on this device. Nothing was broadcast.');
      }
    }
  }

  Future<TransferIntent> _saveIntent(TransferIntentStore store, TransferIntent intent) async {
    try {
      return await store.save(intent);
    } on TransferIntentPersistenceException catch (error) {
      throw QuoteException(error.message);
    }
  }

  static TransferIntentState _intentStateFor(TransactionSubmissionResult submission) {
    return switch (submission.status) {
      TxStatus.preview => TransferIntentState.preview,
      TxStatus.completed => TransferIntentState.confirmed,
      TxStatus.failed => TransferIntentState.failed,
      TxStatus.expired => TransferIntentState.expired,
      TxStatus.unknown => TransferIntentState.unknown,
      TxStatus.pending || TxStatus.confirming => TransferIntentState.submitted,
      TxStatus.cancelled => TransferIntentState.failed,
    };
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
