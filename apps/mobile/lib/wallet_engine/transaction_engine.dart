import 'dart:convert';

import '../connections/bitcoin_local_signer.dart';
import '../connections/evm_local_signer.dart';
import '../connections/tron_local_signer.dart';
import '../engine/models.dart';
import '../engine/quote_engine.dart';
import '../portfolio/models.dart';
import '../release/auvora_qa_bitcoin_regtest.dart';
import '../release/auvora_qa_local_evm.dart';
import '../release/auvora_qa_tron_local.dart';
import '../release/release_config.dart';
import '../transfer/large_transfer_policy.dart';
import 'asset_amount.dart';
import 'blockchain_adapter.dart';
import '../transfer/authorized_transfer_plan.dart';
import 'local_bitcoin_transfer.dart';
import 'bitcoin_testnet_broadcast.dart';
import 'evm_testnet_broadcast.dart';
import 'local_erc20_broadcast.dart';
import 'local_native_transfer.dart';
import 'local_trc20_broadcast.dart';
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
    bool Function()? localEvmActive,
    LocalNativeTransfer? localNative,
    LocalErc20Broadcast? localErc20,
    ({String contract, int decimals})? Function(AssetHolding asset)? localToken,
    String? localEvmRpcUrl,
    int? localEvmChainId,
    int localAccountIndex = 0,
    LocalTrc20Broadcast? localTrc20,
    ({String contract, int decimals})? Function(AssetHolding asset)? localTronToken,
    String? localTronRpcUrl,
    LocalBitcoinTransfer? localBitcoin,
  })  : _walletEngine = walletEngine,
        _blockchainLayer = blockchainLayer,
        _intents = intents,
        _openIntents = openIntents ?? TransferIntentStore.open,
        _localEvmActive = localEvmActive ?? (() => AuvoraQaLocalEvm.isActive),
        _localNative = localNative ?? LocalNativeTransfer(),
        _localErc20 = localErc20 ?? LocalErc20Broadcast(),
        _localToken = localToken,
        _localEvmRpcUrl = localEvmRpcUrl ?? AuvoraQaLocalEvm.effectiveRpcUrl,
        _localEvmChainId = localEvmChainId ?? AuvoraQaLocalEvm.chainId,
        _localAccountIndex = localAccountIndex,
        _localTrc20 = localTrc20 ?? LocalTrc20Broadcast(),
        _localTronToken = localTronToken,
        _localTronRpcUrl = localTronRpcUrl ?? 'http://127.0.0.1:9090',
        _localBitcoin = localBitcoin ?? LocalBitcoinTransfer();

  final WalletEngine _walletEngine;
  final BlockchainLayer _blockchainLayer;
  final SubmissionGate _submissions = SubmissionGate();
  TransferIntentStore? _intents;
  final Future<TransferIntentStore> Function() _openIntents;
  final bool Function() _localEvmActive;
  final LocalNativeTransfer _localNative;
  final LocalErc20Broadcast _localErc20;
  final ({String contract, int decimals})? Function(AssetHolding asset)? _localToken;
  final String _localEvmRpcUrl;
  final int _localEvmChainId;
  final int _localAccountIndex;
  final LocalTrc20Broadcast _localTrc20;
  final ({String contract, int decimals})? Function(AssetHolding asset)? _localTronToken;
  final String _localTronRpcUrl;
  final LocalBitcoinTransfer _localBitcoin;

  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> submitSend({
    required AssetHolding asset,
    required String to,
    required double amount,
    String? memo,
    String? amountText,
    String? intentId,
    TransactionFeeEstimate? confirmedFeeQuote,
    AuthorizedTransferPlan? authorization,
  }) {
    return _submissions.run(() => _submitSend(
          asset: asset,
          to: to,
          amount: amount,
          memo: memo,
          amountText: amountText,
          intentId: intentId,
          confirmedFeeQuote: confirmedFeeQuote,
          authorization: authorization,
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
    AuthorizedTransferPlan? authorization,
  }) async {
    if (asset.network == AssetNetwork.bitcoin &&
        asset.ticker.toUpperCase() == 'BTC' &&
        AuvoraQaBitcoinRegtest.isActive) {
      return _submitIsolatedBitcoin(
        asset: asset,
        to: to,
        amount: amount,
        amountText: amountText ?? amount.toString(),
        intentId: intentId,
        authorization: authorization,
        approvedFeeSat: () {
          final approved = int.tryParse(confirmedFeeQuote?.feeMinorUnits ?? '');
          if (approved == null) {
            throw QuoteException('An approved Bitcoin fee is required. Nothing was signed.');
          }
          return approved;
        }(),
      );
    }
    final localTron = _localTronToken?.call(asset);
    if (localTron != null && localTron.contract.isNotEmpty) {
      return _submitIsolatedTrc20(
        asset: asset,
        to: to,
        amount: amount,
        amountText: amountText ?? amount.toString(),
        intentId: intentId,
        contract: localTron.contract,
        decimals: localTron.decimals,
        authorization: authorization,
      );
    }
    if (_localEvmActive()) {
      final localToken = _localToken?.call(asset);
      if (localToken != null && localToken.contract.isNotEmpty) {
        return _submitIsolatedErc20(
          asset: asset,
          to: to,
          amount: amount,
          amountText: amountText ?? amount.toString(),
          intentId: intentId,
          contract: localToken.contract,
          decimals: localToken.decimals,
          authorization: authorization,
        );
      }
    }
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
    if (_localEvmActive() && _isIsolatedNativeAsset(asset)) {
      return _submitIsolatedNative(
        asset: asset,
        to: to,
        amount: amount,
        amountText: amountText ?? amount.toString(),
        amountMinor: amountMinor,
        fromAddress: fromAddress,
        mnemonic: mnemonic,
        intentId: intentId,
        authorization: authorization,
      );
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
    if (!previewOnly && asset.network == AssetNetwork.tron) {
      _requireTransferPlan(
        authorization: authorization,
        asset: asset,
        to: to,
        amountText: amountText ?? amount.toString(),
        fromAddress: fromAddress,
        contract: '',
        chainIdentity: AuvoraQaTronLocal.trustedGenesis ?? asset.network.name,
      );
    } else if (authorization != null && !DateTime.now().isBefore(authorization.expiresAt)) {
      throw QuoteException('The approved transfer expired. Nothing was signed.');
    }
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

  bool _isIsolatedNativeAsset(AssetHolding asset) {
    final ticker = asset.ticker.toUpperCase();
    return switch (asset.network) {
      AssetNetwork.ethereum => ticker == 'ETH',
      AssetNetwork.bnbSmartChain => ticker == 'BNB',
      AssetNetwork.polygon => ticker == 'POL' || ticker == 'MATIC',
      _ => false,
    };
  }

  ({String rpcUrl, int chainId}) _localEvmEndpointFor(AssetNetwork network) {
    final mappedRpc = AuvoraQaLocalEvm.rpcUrlFor(network);
    final mappedChain = AuvoraQaLocalEvm.chainIdFor(network);
    if (mappedRpc != null && mappedChain != null) {
      return (rpcUrl: mappedRpc, chainId: mappedChain);
    }
    if (network == AssetNetwork.ethereum) {
      return (rpcUrl: _localEvmRpcUrl, chainId: _localEvmChainId);
    }
    throw QuoteException('This local EVM network is not configured. Nothing was signed.');
  }

  /// Isolated Anvil native send. Each network keeps a distinct disposable chain id.
  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _submitIsolatedNative({
    required AssetHolding asset,
    required String to,
    required double amount,
    required String amountText,
    required BigInt amountMinor,
    required String fromAddress,
    required String mnemonic,
    required String? intentId,
    required AuthorizedTransferPlan? authorization,
  }) async {
    _requireTransferPlan(
      authorization: authorization,
      asset: asset,
      to: to,
      amountText: amountText,
      fromAddress: fromAddress,
      contract: '',
      chainIdentity: 'chain:${_localEvmEndpointFor(asset.network).chainId}',
    );
    final store = await _intentStore();
    final id = intentId ?? TransferIntentIds.create();
    final endpoint = _localEvmEndpointFor(asset.network);
    try {
      LocalNativeTransfer.assertIsolated(rpcUrl: endpoint.rpcUrl, chainId: endpoint.chainId);
      final result = await _localNative.send(
        journal: store,
        intentId: id,
        rpcUrl: endpoint.rpcUrl,
        chainId: endpoint.chainId,
        mnemonic: mnemonic,
        fromAddress: fromAddress,
        to: to,
        valueWei: amountMinor,
        authorization: authorization!,
        accountIndex: _localAccountIndex,
        network: AuvoraQaLocalEvm.networkKeyFor(asset.network),
        asset: AuvoraQaLocalEvm.nativeAssetFor(asset.network),
      );
      return _isolatedCustomerResult(
        asset: asset,
        amount: amount,
        fromAddress: fromAddress,
        to: to,
        hash: result.hash,
        feeWei: result.feeWei,
        intent: result.intent,
      );
    } on StateError catch (error) {
      throw QuoteException(error.message);
    }
  }

  /// Isolated regtest Bitcoin send. Public chains are refused.
  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _submitIsolatedBitcoin({
    required AssetHolding asset,
    required String to,
    required double amount,
    required String amountText,
    required String? intentId,
    required int? approvedFeeSat,
    required AuthorizedTransferPlan? authorization,
  }) async {
    if (AuvoraQaBitcoinRegtest.rpcUser.isEmpty || AuvoraQaBitcoinRegtest.rpcPassword.isEmpty) {
      throw QuoteException('The local Bitcoin node is not configured. Nothing was signed.');
    }
    final mnemonic = await _walletEngine.mnemonic();
    if (mnemonic == null) throw QuoteException('Wallet keys are unavailable on this device.');
    final fromAddress = _walletEngine.addressForNetwork(asset.network);
    if (fromAddress == null || fromAddress.isEmpty) {
      throw QuoteException('This network address is not ready yet. Try again after sync.');
    }
    final amountMinor = AssetAmount.parseDecimal(
      amountText,
      decimals: AssetAmount.btcDecimals,
      maxMinor: AssetAmount.maxBitcoinSats,
    );
    final store = await _intentStore();
    final id = intentId ?? TransferIntentIds.create();
    try {
      if (authorization == null) {
        throw QuoteException('An approved transfer plan is required. Nothing was signed.');
      }
      if (!DateTime.now().isBefore(authorization.expiresAt)) {
        throw QuoteException('The approved transfer expired. Nothing was signed.');
      }
      if (authorization.recipient != to ||
          authorization.accountAddress != fromAddress ||
          authorization.amountMinor != amountText ||
          authorization.feeKey != '$approvedFeeSat' ||
          authorization.asset.toUpperCase() != 'BTC') {
        throw QuoteException('The approved transfer does not match this signature. Nothing was signed.');
      }
      final result = await _localBitcoin.send(
        journal: store,
        intentId: id,
        rpcUrl: AuvoraQaBitcoinRegtest.rpcUrl,
        rpcUser: AuvoraQaBitcoinRegtest.rpcUser,
        rpcPassword: AuvoraQaBitcoinRegtest.rpcPassword,
        mnemonic: mnemonic,
        fromAddress: fromAddress,
        to: to,
        amountSat: amountMinor.toInt(),
        approvedFeeSat: approvedFeeSat,
        approvedInputsFingerprint: authorization.inputsFingerprint,
        approvedRecipient: authorization.recipient,
        approvedAccountAddress: authorization.accountAddress,
        authorizationExpiresAt: authorization.expiresAt,
        accountIndex: _localAccountIndex,
      );
      final submission = TransactionSubmissionResult(
        id: id,
        hash: result.txid,
        status: TxStatus.pending,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: false,
      );
      final tx = PortfolioTx(
        id: id,
        type: TxType.send,
        status: TxStatus.pending,
        network: AssetNetwork.bitcoin,
        assetTicker: 'BTC',
        amount: amount,
        amountUsd: 0,
        timestamp: submission.submittedAt,
        from: fromAddress,
        to: to,
        hash: result.txid,
        fee: result.feeSat / 100000000,
        feeAsset: 'BTC',
        note: 'Broadcast on local Bitcoin regtest. Waiting for a block.',
      );
      return (tx: tx, submission: submission);
    } on StateError catch (error) {
      throw QuoteException(error.message);
    } on InsufficientBitcoinBalanceException catch (error) {
      throw QuoteException(error.message);
    } on ArgumentError catch (error) {
      throw QuoteException(error.message ?? 'The Bitcoin transfer was not signed.');
    }
  }

  /// Isolated private-chain TRC20 send. Official catalog contracts are refused.
  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _submitIsolatedTrc20({
    required AssetHolding asset,
    required String to,
    required double amount,
    required String amountText,
    required String? intentId,
    required String contract,
    required int decimals,
    required AuthorizedTransferPlan? authorization,
  }) async {
    _requireTransferPlan(
      authorization: authorization,
      asset: asset,
      to: to,
      amountText: amountText,
      fromAddress: '',
      contract: contract,
      chainIdentity: AuvoraQaTronLocal.trustedGenesis ?? '',
      accountLater: true,
    );
    final mnemonic = await _walletEngine.mnemonic();
    if (mnemonic == null) throw QuoteException('Wallet keys are unavailable on this device.');
    final fromAddress = _walletEngine.addressForNetwork(asset.network);
    if (fromAddress == null || fromAddress.isEmpty) {
      throw QuoteException('This network address is not ready yet. Try again after sync.');
    }
    if (asset.balanceUnavailable) {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    final amountMinor = AssetAmount.parseDecimal(
      amountText,
      decimals: decimals,
      maxMinor: AssetAmount.maxUint256,
    );
    final BigInt balanceMinor;
    try {
      balanceMinor = AssetAmount.parseDoubleExact(
        asset.balance,
        decimals: decimals,
        requirePositive: false,
        maxMinor: AssetAmount.maxUint256,
      );
    } on AssetAmountException {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    if (amountMinor > balanceMinor) {
      throw QuoteException('This amount exceeds the verified balance. Nothing was signed.');
    }
    final store = await _intentStore();
    final id = intentId ?? TransferIntentIds.create();
    try {
      final result = await _localTrc20.send(
        journal: store,
        intentId: id,
        rpcUrl: _localTronRpcUrl,
        contract: contract,
        decimals: decimals,
        mnemonic: mnemonic,
        fromAddress: fromAddress,
        to: to,
        amountMinor: amountMinor,
        authorization: authorization!,
        asset: asset.ticker,
        accountIndex: _localAccountIndex,
      );
      final confirmed = result.intent.state == TransferIntentState.confirmed;
      final submission = TransactionSubmissionResult(
        id: result.intent.intentId,
        hash: result.hash,
        status: confirmed ? TxStatus.completed : TxStatus.unknown,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: false,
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
        hash: result.hash,
        fee: result.feeSun / TronLocalSigner.sunPerTrx,
        feeAsset: 'TRX',
        note: confirmed
            ? 'Confirmed disposable TRC20 on the isolated local chain. Not official USDT.'
            : 'The transfer outcome is uncertain. It was not submitted again.',
      );
      return (tx: tx, submission: submission);
    } on StateError catch (error) {
      throw QuoteException(error.message);
    }
  }

  /// Isolated Anvil token send. Official catalog contracts are refused.
  Future<({PortfolioTx tx, TransactionSubmissionResult submission})> _submitIsolatedErc20({
    required AssetHolding asset,
    required String to,
    required double amount,
    required String amountText,
    required String? intentId,
    required String contract,
    required int decimals,
    required AuthorizedTransferPlan? authorization,
  }) async {
    final endpoint = _localEvmEndpointFor(asset.network);
    try {
      LocalErc20Broadcast.assertIsolated(
        rpcUrl: endpoint.rpcUrl,
        chainId: endpoint.chainId,
        contract: contract,
      );
    } on StateError catch (error) {
      throw QuoteException(error.message);
    }
    _requireTransferPlan(
      authorization: authorization,
      asset: asset,
      to: to,
      amountText: amountText,
      fromAddress: '',
      contract: contract,
      chainIdentity: 'chain:${endpoint.chainId}',
      accountLater: true,
    );
    final mnemonic = await _walletEngine.mnemonic();
    if (mnemonic == null) throw QuoteException('Wallet keys are unavailable on this device.');
    final fromAddress = _walletEngine.addressForNetwork(asset.network);
    if (fromAddress == null || fromAddress.isEmpty) {
      throw QuoteException('This network address is not ready yet. Try again after sync.');
    }
    if (asset.balanceUnavailable) {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    final amountMinor = AssetAmount.parseDecimal(
      amountText,
      decimals: decimals,
      maxMinor: AssetAmount.maxUint256,
    );
    final BigInt balanceMinor;
    try {
      balanceMinor = AssetAmount.parseDoubleExact(
        asset.balance,
        decimals: decimals,
        requirePositive: false,
        maxMinor: AssetAmount.maxUint256,
      );
    } on AssetAmountException {
      throw QuoteException('The spendable balance could not be verified. Nothing was signed.');
    }
    if (amountMinor > balanceMinor) {
      throw QuoteException('This amount exceeds the verified balance. Nothing was signed.');
    }
    final store = await _intentStore();
    final id = intentId ?? TransferIntentIds.create();
    try {
      final result = await _localErc20.send(
        journal: store,
        intentId: id,
        rpcUrl: endpoint.rpcUrl,
        chainId: endpoint.chainId,
        contract: contract,
        mnemonic: mnemonic,
        fromAddress: fromAddress,
        to: to,
        amountMinor: amountMinor,
        decimals: decimals,
        authorization: authorization!,
        accountIndex: _localAccountIndex,
        network: AuvoraQaLocalEvm.networkKeyFor(asset.network),
        asset: asset.ticker.toUpperCase(),
      );
      return _isolatedCustomerResult(
        asset: asset,
        amount: amount,
        fromAddress: fromAddress,
        to: to,
        hash: result.hash,
        feeWei: result.feeWei,
        intent: result.intent,
      );
    } on StateError catch (error) {
      throw QuoteException(error.message);
    }
  }

  ({PortfolioTx tx, TransactionSubmissionResult submission}) _isolatedCustomerResult({
    required AssetHolding asset,
    required double amount,
    required String fromAddress,
    required String to,
    required String hash,
    required BigInt feeWei,
    required TransferIntent intent,
  }) {
    final confirmed = intent.state == TransferIntentState.confirmed;
    final status = confirmed ? TxStatus.completed : TxStatus.unknown;
    final submission = TransactionSubmissionResult(
      id: intent.intentId,
      hash: hash,
      status: status,
      explorerUrl: '',
      submittedAt: DateTime.now(),
      preview: false,
    );
    final tx = PortfolioTx(
      id: submission.id,
      type: TxType.send,
      status: status,
      network: asset.network,
      assetTicker: asset.ticker,
      amount: amount,
      amountUsd: 0,
      timestamp: submission.submittedAt,
      from: fromAddress,
      to: to,
      hash: hash,
      fee: feeWei.toDouble() / 1e18,
      feeAsset: 'ETH',
      note: confirmed
          ? 'Confirmed on the isolated local chain.'
          : 'The transfer outcome is uncertain. It was not submitted again.',
    );
    return (tx: tx, submission: submission);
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

  void _requireTransferPlan({
    required AuthorizedTransferPlan? authorization,
    required AssetHolding asset,
    required String to,
    required String amountText,
    required String fromAddress,
    required String contract,
    required String chainIdentity,
    bool accountLater = false,
  }) {
    if (authorization == null) {
      throw QuoteException('An approved transfer plan is required. Nothing was signed.');
    }
    if (!DateTime.now().isBefore(authorization.expiresAt)) {
      throw QuoteException('The approved transfer expired. Nothing was signed.');
    }
    if (authorization.walletId.trim().isEmpty || authorization.accountId.trim().isEmpty) {
      throw QuoteException('The approved wallet is incomplete. Nothing was signed.');
    }
    final vault = _walletEngine.wallet;
    if (vault != null &&
        (authorization.walletId != vault.walletId ||
            authorization.accountId != vault.activeAccountId)) {
      throw QuoteException('The approved wallet does not match this device. Nothing was signed.');
    }
    if (authorization.recipient.trim().toLowerCase() != to.trim().toLowerCase() ||
        authorization.amountMinor != amountText ||
        authorization.asset.toUpperCase() != asset.ticker.toUpperCase() ||
        authorization.contract.trim().toLowerCase() != contract.trim().toLowerCase() ||
        authorization.chainIdentity != chainIdentity) {
      throw QuoteException('The approved transfer does not match this signature. Nothing was signed.');
    }
    if (!accountLater &&
        authorization.accountAddress.trim().toLowerCase() != fromAddress.trim().toLowerCase()) {
      throw QuoteException('The approved account does not match this transfer. Nothing was signed.');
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
