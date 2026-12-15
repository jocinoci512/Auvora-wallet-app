import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../account/account_controller.dart';
import '../account/auth_api_client.dart';
import '../account/auvora_api_config.dart';
import '../intelligence/catalog.dart';
import '../intelligence/intelligence_controller.dart';
import '../intelligence/models.dart';
import '../portfolio/models.dart';
import '../portfolio/portfolio_controller.dart';
import '../release/qa_disposable_wallet.dart';
import '../release/auvora_qa_bitcoin_regtest.dart';
import '../release/auvora_qa_local_erc20.dart';
import '../release/auvora_qa_local_trc20.dart';
import '../release/auvora_qa_local_evm.dart';
import '../release/auvora_qa_isolated_solana.dart';
import '../release/auvora_qa_local_solana.dart';
import '../release/auvora_qa_tron_local.dart';
import '../release/network_env.dart';
import '../release/qa_app_identity.dart';
import '../release/release_config.dart';
import '../wallet_engine/token_transfer.dart';
import '../wallet_engine/transfer_intent_store.dart';
import '../state/wallet_controller.dart';
import '../state/wallet_session_restore.dart';
import '../theme/aether_theme.dart';
import '../transfer/address_book.dart';
import '../transfer/authorized_transfer_plan.dart';
import '../transfer/address_validation.dart';
import '../transfer/domain_resolution.dart';
import '../transfer/customer_transfer_status.dart';
import '../transfer/large_transfer_policy.dart';
import '../transfer/live_quote_key.dart';
import '../transfer/local_qa_transfer_display.dart';
import '../transfer/transfer_prepare_client.dart';
import '../engine/quote_engine.dart';
import '../wallet_engine/blockchain_adapter.dart';
import '../wallet_engine/asset_amount.dart';
import '../wallet_engine/local_trc20_broadcast.dart';
import '../connections/tron_local_signer.dart';
import '../wallet_engine/bitcoin_receipt_confirmer.dart';
import '../wallet_engine/local_bitcoin_transfer.dart';
import '../wallet_engine/evm_json_rpc.dart';
import '../wallet_engine/evm_live_fee_quote.dart';
import '../wallet_engine/evm_receipt_confirmer.dart';
import '../wallet_engine/solana_qa_identity.dart';
import '../wallet_engine/solana_rpc_adapter.dart';
import '../wallet_engine/solana_receipt_confirmer.dart';
import '../wallet_engine/tron_receipt_confirmer.dart';
import '../wallet_engine/tron_testnet_broadcast.dart';
import '../wallet_engine/evm_testnet_broadcast.dart';
import '../wallet_engine/solana_testnet_broadcast.dart';
import '../wallet_engine/models.dart';
import '../wallet_engine/network_manager.dart';
import '../wallet_engine/transaction_engine.dart';
import 'home/home_shared.dart';
import 'send_failure_report.dart';
import 'intelligence/intelligence_tip.dart';
import 'intelligence/learning_center_screen.dart';
import 'qr_scanner_screen.dart';
import 'transaction_detail_screen.dart';
import 'widgets/passcode_entry.dart';

enum _TxProgressPhase { broadcasting, pending, confirming, recorded }

enum _SendStep { wallet, asset, recipient, amount, review, ready, auth, status, blocked, done }

/// Guided send — wallet → asset → recipient → amount → checklist → auth → status → receipt.
class SendFlowScreen extends StatefulWidget {
  const SendFlowScreen({super.key, this.initialAssetId, this.initialTo});

  final String? initialAssetId;
  final String? initialTo;

  /// Customer-safe send failure copy. Never surfaces keys or raw RPC dumps.
  @visibleForTesting
  static String customerSendFailureMessageForTest(Object error) =>
      customerSendFailureMessage(error);

  /// Customer-safe send failure copy used by the send flow UI.
  static String customerSendFailureMessage(Object error) {
    if (error is QuoteException && error.message.toLowerCase().contains('keys are unavailable')) {
      return 'Transaction could not be signed on this device. Unlock Auvora and try again. Nothing was sent.';
    }
    if (error is RpcBalanceException) {
      return 'Network temporarily unavailable. Nothing was broadcast.';
    }
    return SendFailureReport.classify(error).message;
  }

  @override
  State<SendFlowScreen> createState() => _SendFlowScreenState();
}

class _SendFlowScreenState extends State<SendFlowScreen> with WidgetsBindingObserver {
  _SendStep _step = _SendStep.asset;
  AssetHolding? _asset;
  bool _fiatMode = false;
  String _assetQuery = '';
  bool _hideUnsupported = true;
  final Set<String> _checks = {};
  bool _submitting = false;
  String? _pinError;
  PortfolioTx? _result;
  bool _submissionPreview = false;
  bool _doubleTapGuard = false;
  String? _transferIntentId;
  bool _offline = false;
  String? _addrWarning;
  FeeSpeed _feeSpeed = FeeSpeed.standard;
  /// Live EVM gas quote shared with the signer (null until fetched / non-EVM).
  FeeEstimate? _liveEvmFee;
  /// Live Local Solana QA fee (null until fetched / non-Solana-QA).
  FeeEstimate? _liveSolanaFee;
  LiveQuoteKey? _liveSolanaQuoteKey;
  FeeEstimate? _liveTronFee;
  LiveQuoteKey? _liveTronQuoteKey;
  FeeEstimate? _liveBitcoinFee;
  LiveQuoteKey? _liveBitcoinQuoteKey;
  String _bitcoinInputsFingerprint = '';
  AuthorizedTransferPlan? _authorizedPlan;
  int _feeGeneration = 0;
  int _tronFeeGeneration = 0;
  int _bitcoinFeeGeneration = 0;
  bool _feeRefreshing = false;
  bool _feeRefreshQueued = false;
  String? _resolvedFromName;
  String? _domainProviderNote;
  _TxProgressPhase _progress = _TxProgressPhase.broadcasting;
  String? _prepareIdempotencyKey;
  String? _pendingReviewId;
  String? _pendingReviewStatus;
  String? _pendingReviewAt;
  String? _pendingReviewMessage;
  SendFailureReport? _failure;
  final _prepareClient = TransferPrepareClient();
  Timer? _reviewPoll;

  final _toCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _domainResolver = PreviewDomainResolver();

  AddressBookStore get _book => context.read<AddressBookStore>();
  PortfolioController get _portfolio => context.read<PortfolioController>();
  WalletController get _wallet => context.read<WalletController>();

  bool get _hasDraft =>
      _asset != null || _toCtrl.text.trim().isNotEmpty || _amountCtrl.text.trim().isNotEmpty;

  bool get _showWalletStep => _wallet.vaults.length > 1;

  bool get _qaValuationEnabled =>
      AuvoraApiConfig.allowLocalApi && AuvoraNetworkEnv.isTestnet;

  /// Isolated QA broadcast. Cloud account review does not apply, and mainnet stays off.
  bool _isolatedQaSend(AssetHolding asset) {
    if (!QaAppIdentity.isQaApp ||
        !ReleaseConfig.canBroadcastTestnet ||
        ReleaseConfig.liveBroadcastEnabled) {
      return false;
    }
    final ticker = asset.ticker.toUpperCase();
    if (asset.network == AssetNetwork.bitcoin &&
        AuvoraQaBitcoinRegtest.isActive &&
        ticker == 'BTC') {
      return true;
    }
    if (AuvoraQaLocalEvm.isActive) {
      if (asset.network == AssetNetwork.ethereum && ticker == 'ETH') return true;
      if (asset.network == AssetNetwork.bnbSmartChain && ticker == 'BNB') return true;
      if (asset.network == AssetNetwork.polygon && (ticker == 'POL' || ticker == 'MATIC')) {
        return true;
      }
    }
    if (TronTestnetBroadcast.enabledNow &&
        asset.network == AssetNetwork.tron &&
        ticker == 'TRX') {
      return true;
    }
    return AuvoraQaLocalErc20.forAsset(asset) != null ||
        AuvoraQaLocalTrc20.forAsset(asset) != null;
  }

  bool _localNativeSol(AssetHolding asset) => SolanaQaIdentity.localNativeSolOnDevicePrepare(
        qaApp: QaAppIdentity.isQaApp,
        localSolanaActive: AuvoraQaLocalSolana.isActive,
        networkName: asset.network.name,
        ticker: asset.ticker,
      );

  String _networkLabelFor(AssetHolding asset) => AuvoraNetworkEnv.displayName(asset.network);

  int? _qaNotionalUsdCents(AssetHolding asset) {
    if (!_qaValuationEnabled) return null;
    final raw = _amountCtrl.text.replaceAll(',', '').trim();
    final n = double.tryParse(raw) ?? 0;
    if (n <= 0) return null;
    if (_fiatMode) return (n * 100).round();
    if (asset.priceUsd > 0) return (n * asset.priceUsd * 100).round();
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_qaValuationEnabled) {
      _hideUnsupported = false;
      // Local QA uses real on-chain amounts; keep crypto mode (no USD entry).
      _fiatMode = !(AuvoraQaLocalEvm.isActive ||
          AuvoraQaLocalSolana.isActive ||
          AuvoraQaBitcoinRegtest.isActive ||
          TronTestnetBroadcast.enabledNow);
    }
    _toCtrl.addListener(() => setState(() {}));
    _amountCtrl.addListener(() {
      setState(() {});
      if ((_step == _SendStep.amount || _step == _SendStep.review) &&
          _amountCtrl.text.trim().isNotEmpty) {
        unawaited(_refreshLiveSolanaFee());
        unawaited(_refreshLiveTronFee());
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _book.load();
      await _checkConnectivity();
      if (_showWalletStep) {
        setState(() => _step = _SendStep.wallet);
      }
      if (widget.initialTo != null && widget.initialTo!.trim().isNotEmpty) {
        _setTo(widget.initialTo!);
      }
      if (widget.initialAssetId != null) {
        final a = _portfolio.assetById(widget.initialAssetId!);
        if (a != null && (a.balance > 0 || _qaValuationEnabled)) {
          setState(() {
            _asset = a;
            _step = _SendStep.recipient;
          });
        }
      }
      await _restoreLastReview();
    });
  }

  Future<void> _restoreLastReview() async {
    if (widget.initialAssetId != null || (widget.initialTo?.trim().isNotEmpty ?? false)) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString('auvora_last_transfer_review_id_v1');
    if (id == null || id.isEmpty) return;
    await _applyReview(id);
  }

  Future<void> _refreshPendingReview() async {
    final id = _pendingReviewId;
    if (id == null || id.isEmpty) return;
    await _applyReview(id);
  }

  Future<void> _applyReview(String id) async {
    if (!mounted) return;
    final account = context.read<AccountController>();
    final token = await account.ensureAccessToken();
    if (token == null || token.isEmpty) return;
    try {
      final review = await _prepareClient.getReview(accessToken: token, reviewId: id);
      if (!mounted) return;
      final status = (review.reviewStatus ?? review.customerStatus ?? '').toUpperCase();
      if (status == 'EXPIRED') {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('auvora_last_transfer_review_id_v1');
        if (!mounted) return;
        return;
      }
      setState(() {
        _pendingReviewId = review.reviewId ?? id;
        _pendingReviewStatus = review.reviewStatus ?? review.customerStatus;
        _pendingReviewAt = review.requestedAt;
        _pendingReviewMessage = review.customerReason ?? review.message;
        _step = _SendStep.done;
      });
      _startReviewPoll();
    } catch (_) {
      // Keep the local send flow if the review cannot be refreshed.
    }
  }

  void _startReviewPoll() {
    _reviewPoll?.cancel();
    final status = (_pendingReviewStatus ?? '').toUpperCase();
    if (_pendingReviewId == null || status == 'REJECTED' || status == 'APPROVED') {
      return;
    }
    _reviewPoll = Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_refreshPendingReview());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshPendingReview());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reviewPoll?.cancel();
    _toCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkConnectivity() async {
    if (kIsWeb) {
      setState(() => _offline = false);
      return;
    }
    final network = context.read<NetworkManager>();
    await network.refresh();
    if (mounted) setState(() => _offline = network.offline);
  }

  void _setTo(String raw) {
    final parsed = AddressValidation.parsePaymentUri(raw);
    _toCtrl.text = parsed.address;
    _toCtrl.selection = TextSelection.collapsed(offset: _toCtrl.text.length);
    if (parsed.embeddedAmount != null && parsed.embeddedAmount! > 0) {
      _amountCtrl.text = parsed.embeddedAmount!.toStringAsFixed(6);
    }
    setState(() {});
  }

  Future<bool> _confirmDiscard() async {
    if (_step == _SendStep.done || !_hasDraft) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave this transfer?'),
        content: const Text('Your progress on this send will be cleared.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    return ok == true;
  }

  void _go(_SendStep s) {
    if (s == _SendStep.amount || s == _SendStep.recipient || s == _SendStep.asset || s == _SendStep.review) {
      _prepareIdempotencyKey = null;
      _pendingReviewId = null;
      _authorizedPlan = null;
    }
    setState(() => _step = s);
    if (s == _SendStep.asset) {
      unawaited(
        context.read<PortfolioController>().refresh(
              _wallet.address,
              soft: true,
              accountAddresses: _wallet.networkAddresses,
            ),
      );
    }
    if (s == _SendStep.amount || s == _SendStep.review || s == _SendStep.ready) {
      unawaited(_refreshLiveEvmFee());
      unawaited(_refreshLiveSolanaFee());
      unawaited(_refreshLiveTronFee());
      unawaited(_refreshRegtestBitcoinFee());
    }
  }

  bool get _usesLiveEvmFee {
    final asset = _asset;
    return asset != null &&
        (asset.network == AssetNetwork.ethereum ||
            asset.network == AssetNetwork.bnbSmartChain ||
            asset.network == AssetNetwork.polygon) &&
        EvmTestnetBroadcast.enabledNow;
  }

  bool get _usesRegtestBitcoinFee {
    final asset = _asset;
    return asset != null &&
        asset.network == AssetNetwork.bitcoin &&
        asset.ticker.toUpperCase() == 'BTC' &&
        AuvoraQaBitcoinRegtest.isActive;
  }

  String? _feeAuthorizationKey() {
    if (_usesRegtestBitcoinFee) return _liveBitcoinFee?.feeMinorUnits;
    if (_usesLiveEvmFee) {
      final fee = _liveEvmFee;
      if (fee == null || !fee.isLive || fee.gasPriceWei == null || fee.gasLimit == null) {
        return null;
      }
      return '${fee.gasPriceWei}:${fee.gasLimit}';
    }
    if (_usesLiveTronFee) return _liveTronFee?.feeMinorUnits;
    if (_usesLiveSolanaFee) {
      final fee = _liveSolanaFee;
      if (fee == null || !fee.isLive) return null;
      return fee.feeMinorUnits ?? fee.feeCrypto.toStringAsFixed(12);
    }
    return null;
  }

  bool get _requiresAuthorizedFee =>
      _usesRegtestBitcoinFee || _usesLiveEvmFee || _usesLiveTronFee || _usesLiveSolanaFee;

  AuthorizedTransferPlan? _capturePlan() {
    final asset = _asset;
    final feeKey = _feeAuthorizationKey();
    final from = asset == null ? null : _wallet.addressFor(asset.network);
    if (asset == null || feeKey == null || feeKey.isEmpty || from == null || from.isEmpty) {
      return null;
    }
    final account = _wallet.wallet?.activeAccount;
    final localToken = AuvoraQaLocalErc20.forAsset(asset) ?? AuvoraQaLocalTrc20.forAsset(asset);
    return AuthorizedTransferPlan(
      walletId: _wallet.wallet?.walletId ?? '',
      accountId: account?.id ?? '',
      accountAddress: from,
      chainIdentity: _chainIdentityFor(asset),
      recipient: _toCtrl.text.trim(),
      amountMinor: _amountDecimalString(asset),
      asset: asset.ticker,
      contract: localToken?.contract ?? '',
      feeKey: feeKey,
      inputsFingerprint: _usesRegtestBitcoinFee ? _bitcoinInputsFingerprint : '',
      expiresAt: DateTime.now().add(AuthorizedTransferPlan.lifetime),
    );
  }

  String _chainIdentityFor(AssetHolding asset) {
    if (asset.network == AssetNetwork.bitcoin && AuvoraQaBitcoinRegtest.isActive) {
      return LocalBitcoinTransfer.regtestGenesis;
    }
    if (AuvoraQaLocalEvm.isActive) {
      final chainId = AuvoraQaLocalEvm.chainIdFor(asset.network);
      if (chainId != null) return 'chain:$chainId';
    }
    final tron = AuvoraQaTronLocal.trustedGenesis;
    if (asset.network == AssetNetwork.tron && tron != null) return tron;
    return asset.network.name;
  }

  /// Compares a fresh quote with the plan approved on Review.
  /// A changed quote is not stored as a new approval.
  Future<bool> _feeStillAuthorized() async {
    final approved = _authorizedPlan;
    await _refreshLiveEvmFee();
    await _refreshLiveSolanaFee();
    await _refreshLiveTronFee();
    await _refreshRegtestBitcoinFee();
    if (!mounted) return false;
    if (!_requiresAuthorizedFee) return true;
    final current = _capturePlan();
    final mismatch = approved == null || current == null
        ? AuthorizationMismatch.fee
        : approved.compare(current, DateTime.now());
    if (mismatch == AuthorizationMismatch.accepted) return true;
    setState(() {
      _submitting = false;
      _doubleTapGuard = false;
      _authorizedPlan = null;
      _step = _SendStep.review;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_authorizationMessage(mismatch))),
    );
    return false;
  }

  String _authorizationMessage(AuthorizationMismatch mismatch) {
    return switch (mismatch) {
      AuthorizationMismatch.expired =>
        'The approved fee expired. Review the transfer again. Nothing was signed.',
      AuthorizationMismatch.recipient =>
        'The recipient changed. Review the transfer again. Nothing was signed.',
      AuthorizationMismatch.amount =>
        'The amount changed. Review the transfer again. Nothing was signed.',
      AuthorizationMismatch.account || AuthorizationMismatch.wallet =>
        'The wallet account changed. Review the transfer again. Nothing was signed.',
      AuthorizationMismatch.inputs =>
        'The Bitcoin inputs changed. Review the transfer again. Nothing was signed.',
      _ => 'The approved transfer changed. Review it again. Nothing was signed.',
    };
  }

  bool get _bitcoinFeeReady {
    final fee = _liveBitcoinFee;
    final key = _liveBitcoinQuoteKey;
    final asset = _asset;
    return fee != null &&
        fee.isLive &&
        !fee.rpcUnavailable &&
        fee.feeMinorUnits != null &&
        key != null &&
        asset != null &&
        key.matches(_quoteKeyFor(asset));
  }

  bool get _usesLiveTronFee {
    final asset = _asset;
    if (asset == null || asset.network != AssetNetwork.tron || !TronTestnetBroadcast.enabledNow) {
      return false;
    }
    return asset.ticker.toUpperCase() == 'TRX' || AuvoraQaLocalTrc20.forAsset(asset) != null;
  }

  bool get _usesLiveSolanaFee {
    final asset = _asset;
    return asset != null &&
        asset.network == AssetNetwork.solana &&
        SolanaTestnetBroadcast.enabledNow &&
        AuvoraQaLocalSolana.isActive;
  }

  LiveQuoteKey _quoteKeyFor(AssetHolding asset) {
    return LiveQuoteKey(
      amountText: _amountCtrl.text.trim(),
      recipient: _toCtrl.text.trim(),
      assetId: asset.id,
      networkName: asset.network.name,
    );
  }

  FeeEstimate? get _acceptedLiveSolanaFee {
    final asset = _asset;
    final quoted = _liveSolanaQuoteKey;
    final fee = _liveSolanaFee;
    if (asset == null || quoted == null || fee == null) return null;
    if (!quoted.matches(_quoteKeyFor(asset))) return null;
    return fee;
  }

  bool get _tronFeeReady {
    final asset = _asset;
    final quoted = _liveTronQuoteKey;
    final fee = _liveTronFee;
    if (asset == null || quoted == null || fee == null) return false;
    if (!quoted.matches(_quoteKeyFor(asset))) return false;
    return fee.isLive && !fee.rpcUnavailable && fee.feeMinorUnits != null;
  }

  bool get _solanaFeeReady {
    final fee = _acceptedLiveSolanaFee;
    return fee != null && fee.isLive && !fee.rpcUnavailable;
  }

  FeeEstimate _feeFor(AssetHolding asset) {
    if (_usesLiveEvmFee && _liveEvmFee != null) return _liveEvmFee!;
    if (_usesLiveSolanaFee) {
      final accepted = _acceptedLiveSolanaFee;
      if (accepted != null) return accepted;
    }
    if (_usesLiveTronFee) {
      final quoted = _liveTronQuoteKey;
      final fee = _liveTronFee;
      if (quoted != null && fee != null && quoted.matches(_quoteKeyFor(asset))) return fee;
    }
    if (_usesRegtestBitcoinFee) {
      final quoted = _liveBitcoinQuoteKey;
      final fee = _liveBitcoinFee;
      if (quoted != null && fee != null && quoted.matches(_quoteKeyFor(asset))) return fee;
      return const FeeEstimate(
        feeCrypto: 0,
        feeUsd: 0,
        feeAsset: 'BTC',
        arrivalLabel: 'Bitcoin fee unavailable until the selected coins are read',
        isLive: false,
        rpcUnavailable: true,
      );
    }
    return estimateFee(asset: asset, amount: _parsedAmount(asset), speed: _feeSpeed);
  }

  String _feeDisplayLine(FeeEstimate fee, PortfolioController p) {
    return LocalQaTransferDisplay.feeLine(fee: fee, money: p.money, asset: _asset);
  }

  Future<void> _refreshLiveSolanaFee() async {
    if (!_usesLiveSolanaFee || _asset == null || !mounted) return;
    if (_amountCtrl.text.trim().isEmpty) return;
    if (_feeRefreshing) {
      _feeRefreshQueued = true;
      return;
    }
    final asset = _asset!;
    final from = _wallet.addressFor(asset.network);
    if (from == null || from.isEmpty) return;
    final generation = ++_feeGeneration;
    final quotedFor = _quoteKeyFor(asset);
    setState(() => _feeRefreshing = true);
    try {
      final layer = context.read<BlockchainLayer>();
      final chain = ChainIdMeta.fromAssetNetwork(asset.network);
      final adapter = layer.adapterFor(chain);
      final estimate = adapter is SolanaRpcBlockchainAdapter
          ? await adapter.quoteLiveLocalFee(
              fromAddress: from,
              toAddress: quotedFor.recipient,
              amount: _parsedAmount(asset),
              amountText: quotedFor.amountText,
            )
          : await adapter.estimateFee(
              from: WalletAddressRecord(chain: chain, address: from, derivationPath: 'preview'),
              assetSymbol: asset.ticker,
              amount: _parsedAmount(asset),
            );
      if (!mounted || generation != _feeGeneration) return;
      final currentAsset = _asset;
      if (currentAsset == null || !quotedFor.matches(_quoteKeyFor(currentAsset))) return;
      setState(() {
        _liveSolanaQuoteKey = quotedFor;
        _liveSolanaFee = FeeEstimate(
          feeCrypto: estimate.networkFee,
          feeUsd: 0,
          feeAsset: AuvoraQaLocalSolana.feeAssetLabel,
          arrivalLabel: estimate.arrivalLabel,
          speed: _feeSpeed,
          isLive: estimate.isLive,
          rpcUnavailable: !estimate.isLive,
        );
      });
    } catch (_) {
      if (!mounted || generation != _feeGeneration) return;
      final currentAsset = _asset;
      if (currentAsset == null || !quotedFor.matches(_quoteKeyFor(currentAsset))) return;
      setState(() {
        _liveSolanaQuoteKey = quotedFor;
        _liveSolanaFee = FeeEstimate(
          feeCrypto: 0,
          feeUsd: 0,
          feeAsset: AuvoraQaLocalSolana.feeAssetLabel,
          arrivalLabel: 'Network fee unavailable — reconnect and refresh',
          speed: _feeSpeed,
          isLive: false,
          rpcUnavailable: true,
        );
      });
    } finally {
      if (mounted && generation == _feeGeneration) {
        setState(() => _feeRefreshing = false);
      }
      if (_feeRefreshQueued && mounted) {
        _feeRefreshQueued = false;
        unawaited(_refreshLiveSolanaFee());
      }
    }
  }

  Future<void> _refreshLiveTronFee() async {
    if (!_usesLiveTronFee || _asset == null || !mounted) return;
    if (_amountCtrl.text.trim().isEmpty) return;
    final asset = _asset!;
    final from = _wallet.addressFor(asset.network);
    if (from == null || from.isEmpty) return;
    final generation = ++_tronFeeGeneration;
    final quotedFor = _quoteKeyFor(asset);
    setState(() => _feeRefreshing = true);
    try {
      final localToken = AuvoraQaLocalTrc20.forAsset(asset);
      if (localToken != null && quotedFor.recipient.isNotEmpty) {
        final amountMinor = AssetAmount.parseDecimal(
          _amountDecimalString(asset),
          decimals: localToken.decimals,
          maxMinor: AssetAmount.maxUint256,
        );
        final feeSun = await LocalTrc20Broadcast().quoteFeeSun(
          rpcUrl: 'http://127.0.0.1:9090',
          contract: localToken.contract,
          fromAddress: from,
          to: quotedFor.recipient,
          amountMinor: amountMinor,
        );
        if (!mounted || generation != _tronFeeGeneration) return;
        final currentAsset = _asset;
        if (currentAsset == null || !quotedFor.matches(_quoteKeyFor(currentAsset))) return;
        setState(() {
          _liveTronQuoteKey = quotedFor;
          _liveTronFee = FeeEstimate(
            feeCrypto: feeSun / TronLocalSigner.sunPerTrx,
            feeUsd: 0,
            feeAsset: 'TRX',
            arrivalLabel: 'Maximum network fee · local TRC20',
            speed: _feeSpeed,
            isLive: true,
            feeMinorUnits: '$feeSun',
          );
        });
        return;
      }
      final layer = context.read<BlockchainLayer>();
      final chain = ChainIdMeta.fromAssetNetwork(asset.network);
      final estimate = await layer.adapterFor(chain).estimateFee(
            from: WalletAddressRecord(chain: chain, address: from, derivationPath: 'preview'),
            assetSymbol: asset.ticker,
            amount: _parsedAmount(asset),
            toAddress: quotedFor.recipient,
          );
      if (!mounted || generation != _tronFeeGeneration) return;
      final currentAsset = _asset;
      if (currentAsset == null || !quotedFor.matches(_quoteKeyFor(currentAsset))) return;
      setState(() {
        _liveTronQuoteKey = quotedFor;
        _liveTronFee = FeeEstimate(
          feeCrypto: estimate.networkFee,
          feeUsd: 0,
          feeAsset: 'TRX',
          arrivalLabel: estimate.arrivalLabel,
          speed: _feeSpeed,
          isLive: estimate.isLive,
          feeMinorUnits: estimate.feeMinorUnits,
          rpcUnavailable: !estimate.isLive,
        );
      });
    } catch (_) {
      if (!mounted || generation != _tronFeeGeneration) return;
      final currentAsset = _asset;
      if (currentAsset == null || !quotedFor.matches(_quoteKeyFor(currentAsset))) return;
      setState(() {
        _liveTronQuoteKey = quotedFor;
        _liveTronFee = const FeeEstimate(
          feeCrypto: 0,
          feeUsd: 0,
          feeAsset: 'TRX',
          arrivalLabel: 'Network fee unavailable — reconnect and refresh',
          isLive: false,
          rpcUnavailable: true,
        );
      });
    } finally {
      if (mounted && generation == _tronFeeGeneration) {
        setState(() => _feeRefreshing = false);
      }
    }
  }

  Future<void> _refreshLiveEvmFee() async {
    if (!_usesLiveEvmFee || _asset == null || !mounted) return;
    final asset = _asset!;
    final from = _wallet.addressFor(asset.network);
    if (from == null || from.isEmpty) return;
    setState(() => _feeRefreshing = true);
    try {
      final layer = context.read<BlockchainLayer>();
      final chain = ChainIdMeta.fromAssetNetwork(asset.network);
      final adapter = layer.adapterFor(chain);
      final estimate = await adapter.estimateFee(
        from: WalletAddressRecord(chain: chain, address: from, derivationPath: 'preview'),
        assetSymbol: asset.ticker,
        amount: _parsedAmount(asset),
      );
      final speedPct = switch (_feeSpeed) {
        FeeSpeed.slow => 70,
        FeeSpeed.standard => 100,
        FeeSpeed.fast => 155,
      };
      BigInt? gasPrice = estimate.gasPriceWei;
      if (gasPrice != null && speedPct != 100) {
        gasPrice = EvmLiveFeeQuote.applySpeedMultiplier(gasPrice, speedPct);
      }
      final quote = gasPrice != null && estimate.isLive
          ? EvmLiveFeeQuote.fromGasPrice(
              gasPriceWei: gasPrice,
              gasLimit: estimate.gasLimit ?? EvmLiveFeeQuote.nativeTransferGasLimit,
            )
          : null;
      if (!mounted) return;
      setState(() {
        _feeRefreshing = false;
        if (quote != null) {
          _liveEvmFee = FeeEstimate(
            feeCrypto: quote.feeNative,
            feeUsd: AuvoraQaLocalEvm.isActive ? 0 : quote.feeNative * asset.priceUsd,
            feeAsset: quote.feeAssetLabel,
            arrivalLabel: estimate.arrivalLabel,
            speed: _feeSpeed,
            elevated: false,
            isLive: true,
            gasPriceWei: quote.gasPriceWei,
            gasLimit: quote.gasLimit,
          );
        } else {
          // Do not silently keep a successful live quote's look with a stale static 0.0012.
          _liveEvmFee = FeeEstimate(
            feeCrypto: estimate.networkFee,
            feeUsd: estimate.networkFeeUsd,
            feeAsset: estimate.networkFeeAsset,
            arrivalLabel: '${estimate.arrivalLabel} · live quote unavailable',
            speed: _feeSpeed,
            isLive: false,
            rpcUnavailable: true,
          );
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _feeRefreshing = false;
        _liveEvmFee = FeeEstimate(
          feeCrypto: 0,
          feeUsd: 0,
          feeAsset: EvmLiveFeeQuote.nativeAssetLabel,
          arrivalLabel: 'Network fee unavailable — reconnect and refresh',
          speed: _feeSpeed,
          isLive: false,
          rpcUnavailable: true,
        );
      });
    }
  }

  Future<void> _refreshRegtestBitcoinFee() async {
    if (!_usesRegtestBitcoinFee || _asset == null || !mounted) return;
    if (_amountCtrl.text.trim().isEmpty || _toCtrl.text.trim().isEmpty) return;
    if (AuvoraQaBitcoinRegtest.rpcUser.isEmpty || AuvoraQaBitcoinRegtest.rpcPassword.isEmpty) {
      return;
    }
    final asset = _asset!;
    final from = _wallet.addressFor(asset.network);
    if (from == null || from.isEmpty) return;
    final generation = ++_bitcoinFeeGeneration;
    final quotedFor = _quoteKeyFor(asset);
    final amountMinor = AssetAmount.parseDecimal(
      _amountDecimalString(asset),
      decimals: AssetAmount.btcDecimals,
      maxMinor: AssetAmount.maxBitcoinSats,
    );
    setState(() => _feeRefreshing = true);
    try {
      final plan = await LocalBitcoinTransfer().quote(
        rpcUrl: AuvoraQaBitcoinRegtest.rpcUrl,
        rpcUser: AuvoraQaBitcoinRegtest.rpcUser,
        rpcPassword: AuvoraQaBitcoinRegtest.rpcPassword,
        fromAddress: from,
        amountSat: amountMinor.toInt(),
      );
      if (!mounted || generation != _bitcoinFeeGeneration) return;
      final current = _asset;
      if (current == null || !quotedFor.matches(_quoteKeyFor(current))) return;
      setState(() {
        _liveBitcoinQuoteKey = quotedFor;
        _bitcoinInputsFingerprint = plan.inputsFingerprint;
        _liveBitcoinFee = FeeEstimate(
          feeCrypto: plan.feeSat / 100000000,
          feeUsd: 0,
          feeAsset: 'BTC',
          arrivalLabel: 'Signing plan · ${plan.vsize} vB · ${LocalBitcoinTransfer.estimatedSatPerVb} sat/vB',
          speed: _feeSpeed,
          isLive: true,
          feeMinorUnits: '${plan.feeSat}',
        );
      });
    } catch (_) {
      if (!mounted || generation != _bitcoinFeeGeneration) return;
      final current = _asset;
      if (current == null || !quotedFor.matches(_quoteKeyFor(current))) return;
      setState(() {
        _liveBitcoinQuoteKey = quotedFor;
        _liveBitcoinFee = const FeeEstimate(
          feeCrypto: 0,
          feeUsd: 0,
          feeAsset: 'BTC',
          arrivalLabel: 'Bitcoin fee unavailable — the selected coins could not be read',
          isLive: false,
          rpcUnavailable: true,
        );
      });
    } finally {
      if (mounted && generation == _bitcoinFeeGeneration) {
        setState(() => _feeRefreshing = false);
      }
    }
  }

  TransactionFeeEstimate? _confirmedFeeQuote() {
    final bitcoin = _liveBitcoinFee;
    if (_usesRegtestBitcoinFee &&
        bitcoin != null &&
        bitcoin.isLive &&
        bitcoin.feeMinorUnits != null &&
        _liveBitcoinQuoteKey != null &&
        _asset != null &&
        _liveBitcoinQuoteKey!.matches(_quoteKeyFor(_asset!))) {
      return TransactionFeeEstimate(
        networkFee: bitcoin.feeCrypto,
        networkFeeAsset: 'BTC',
        networkFeeUsd: 0,
        arrivalLabel: bitcoin.arrivalLabel,
        feeMinorUnits: bitcoin.feeMinorUnits,
        isLive: true,
      );
    }
    final tron = _liveTronFee;
    if (_usesLiveTronFee &&
        tron != null &&
        tron.isLive &&
        tron.feeMinorUnits != null &&
        _liveTronQuoteKey != null &&
        _asset != null &&
        _liveTronQuoteKey!.matches(_quoteKeyFor(_asset!))) {
      return TransactionFeeEstimate(
        networkFee: tron.feeCrypto,
        networkFeeAsset: tron.feeAsset,
        networkFeeUsd: 0,
        arrivalLabel: tron.arrivalLabel,
        feeMinorUnits: tron.feeMinorUnits,
        isLive: true,
      );
    }
    final fee = _liveEvmFee;
    if (fee == null || !fee.isLive || fee.gasPriceWei == null) return null;
    return TransactionFeeEstimate(
      networkFee: fee.feeCrypto,
      networkFeeAsset: fee.feeAsset,
      networkFeeUsd: fee.feeUsd,
      arrivalLabel: fee.arrivalLabel,
      gasPriceWei: fee.gasPriceWei,
      gasLimit: fee.gasLimit,
      isLive: true,
    );
  }

  List<_SendStep> get _visibleSteps => [
        if (_showWalletStep) _SendStep.wallet,
        _SendStep.asset,
        _SendStep.recipient,
        _SendStep.amount,
        _SendStep.review,
        _SendStep.ready,
        _SendStep.auth,
        _SendStep.status,
        _SendStep.done,
      ];

  int get _stepIndex {
    final i = _visibleSteps.indexOf(_step);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final reduce = MediaQuery.disableAnimationsOf(context) || _wallet.reduceMotion;
    final total = _visibleSteps.length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmDiscard() && mounted) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title),
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Close',
            onPressed: () async {
              final nav = Navigator.of(context);
              if (await _confirmDiscard() && mounted) nav.pop();
            },
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 560 : double.infinity),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: _StepDots(index: _stepIndex, total: total, animate: !reduce),
                  ),
                  if (SolanaTestnetBroadcast.enabledNow && AuvoraQaIsolatedSolana.isActive)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: SoftBanner(
                        tone: BannerTone.info,
                        message:
                            'Isolated Solana QA on port 8898 · no real value · preserved ledger is not used · mainnet OFF',
                      ),
                    )
                  else if (SolanaTestnetBroadcast.enabledNow && AuvoraQaLocalSolana.isActive)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: SoftBanner(
                        tone: BannerTone.info,
                        message: 'Local Solana QA on port 8899 · no real value · mainnet OFF',
                      ),
                    )
                  else if (SolanaTestnetBroadcast.enabledNow)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: SoftBanner(
                        tone: BannerTone.warn,
                        message:
                            'Only the verified local Solana validator can accept a broadcast. Mainnet stays off.',
                      ),
                    )
                  else if (ReleaseConfig.canBroadcastTestnet)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: SoftBanner(
                        tone: BannerTone.info,
                        message:
                            'Test-network sending is on for this build. Public mainnet sending stays off.',
                      ),
                    )
                  else if (!ReleaseConfig.liveBroadcastEnabled)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: SoftBanner(
                        tone: BannerTone.warn,
                        message: 'Sending is not broadcast in this release. Nothing you prepare leaves this phone.',
                      ),
                    ),
                  if (_offline)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: SoftBanner(
                        tone: BannerTone.warn,
                        message:
                            'You appear offline. You can still prepare a transfer; submission waits until you’re back online.',
                      ),
                    ),
                  Expanded(child: _body()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String get _title {
    switch (_step) {
      case _SendStep.wallet:
        return 'Wallet';
      case _SendStep.asset:
        return 'Send';
      case _SendStep.recipient:
        return 'Recipient';
      case _SendStep.amount:
        return 'Amount';
      case _SendStep.review:
        return 'Review';
      case _SendStep.ready:
        return CustomerTransferStatus.ready;
      case _SendStep.auth:
        return 'Confirm';
      case _SendStep.status:
        return 'Status';
      case _SendStep.blocked:
        return _failure?.title ?? 'Not sent';
      case _SendStep.done:
        if (_pendingReviewId != null) {
          return CustomerTransferStatus.fromPrepare(
            allowed: false,
            prepareStatus: _pendingReviewStatus,
            reviewStatus: _pendingReviewStatus,
          );
        }
        final recorded = _result;
        if (recorded != null) return _transferOutcome(recorded).title;
        return 'Submitted';
    }
  }

  Widget _body() {
    switch (_step) {
      case _SendStep.wallet:
        return _walletStep();
      case _SendStep.asset:
        return _assetStep();
      case _SendStep.recipient:
        return _recipientStep();
      case _SendStep.amount:
        return _amountStep();
      case _SendStep.review:
        return _reviewStep();
      case _SendStep.ready:
        return _readyStep();
      case _SendStep.auth:
        return _authStep();
      case _SendStep.status:
        return _statusStep();
      case _SendStep.blocked:
        return _blockedStep();
      case _SendStep.done:
        return _doneStep();
    }
  }

  Widget _walletStep() {
    final vaults = _wallet.vaults;
    final activeId = _wallet.wallet?.walletId;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        const Text(
          'Choose which wallet on this device will send the transfer.',
          style: TextStyle(color: AetherColors.muted, height: 1.4),
        ),
        const SizedBox(height: 16),
        for (final v in vaults)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                leading: Icon(
                  v.walletId == activeId ? Icons.check_circle : Icons.account_balance_wallet_outlined,
                  color: AetherColors.lagoon,
                ),
                title: Text(v.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(v.backupConfirmed ? 'Backup confirmed' : 'Backup not confirmed'),
                onTap: () async {
                  if (v.walletId != activeId) {
                    await _wallet.switchWallet(v.walletId);
                  }
                  if (mounted) _go(_SendStep.asset);
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _assetStep() {
    final p = context.watch<PortfolioController>();
    var assets = [...(p.snapshot?.assets ?? const <AssetHolding>[])];
    if (_hideUnsupported) assets = assets.where((a) => a.balance > 0).toList();
    final q = _assetQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      assets = assets
          .where((a) => a.name.toLowerCase().contains(q) || a.ticker.toLowerCase().contains(q))
          .toList();
    }
    assets.sort((a, b) {
      final af = p.favorites.contains(a.id) ? 0 : 1;
      final bf = p.favorites.contains(b.id) ? 0 : 1;
      if (af != bf) return af.compareTo(bf);
      return b.fiatValue.compareTo(a.fiatValue);
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Text(
          _qaValuationEnabled
              ? 'Choose what to send. QA policy valuation can use a USD amount without a live testnet balance.'
              : 'Choose what to send. Only assets with a balance can move.',
          style: const TextStyle(color: AetherColors.muted, height: 1.4),
        ),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => _assetQuery = v),
          decoration: const InputDecoration(
            hintText: 'Search assets',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Hide empty balances'),
          value: _hideUnsupported,
          onChanged: (v) => setState(() => _hideUnsupported = v),
        ),
        if (assets.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              ReleaseConfig.allowFundingAddresses
                  ? 'Nothing available to send yet. Receive funds first.'
                  : 'Nothing is available to send. Receiving is not available in this release.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AetherColors.mutedFor(context), height: 1.45),
            ),
          )
        else
          for (final a in assets)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: (OfficialTokenTransfer.identityFor(network: a.network, symbol: a.ticker) ==
                              null &&
                          a.ticker != a.network.short) ||
                          (a.balance <= 0 && !_qaValuationEnabled)
                      ? null
                      : () {
                          setState(() {
                            _asset = a;
                            _checks.clear();
                            _addrWarning = null;
                          });
                          _go(_SendStep.recipient);
                        },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        AssetAvatar(asset: a),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                '${a.ticker} · ${a.network.label}',
                                style: const TextStyle(color: AetherColors.muted, fontSize: 13),
                              ),
                              if (AuvoraQaLocalErc20.forAsset(a) != null)
                                const Text(
                                  'Isolated test token. Not an official contract. No monetary value.',
                                  style: TextStyle(color: AetherColors.muted, fontSize: 12, height: 1.3),
                                )
                              else if (OfficialTokenTransfer.identityFor(network: a.network, symbol: a.ticker) !=
                                  null)
                                const Text(
                                  'Official contract. Signed on this device. Nothing is broadcast.',
                                  style: TextStyle(color: AetherColors.muted, fontSize: 12, height: 1.3),
                                )
                              else if (a.ticker != a.network.short)
                                const Text(
                                  'Transfers for this asset are not available yet.',
                                  style: TextStyle(color: AetherColors.muted, fontSize: 12, height: 1.3),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              a.balanceUnavailable ? 'Not confirmed' : p.crypto(a.balance, a.ticker),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(p.money(a.fiatValue), style: const TextStyle(color: AetherColors.muted, fontSize: 13)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _recipientStep() {
    final asset = _asset!;
    final book = context.watch<AddressBookStore>();
    final validation = AddressValidation.validate(_toCtrl.text, expected: asset.network);
    final self = AddressValidation.looksLikeSameWallet(
      _toCtrl.text,
      _wallet.addressFor(_asset?.network ?? AssetNetwork.ethereum) ?? '',
    );
    final contacts = book.forNetwork(asset.network);
    final recent = book.recentFor(asset.network);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Text('Sending ${asset.ticker} on ${_networkLabelFor(asset)}', style: const TextStyle(color: AetherColors.muted)),
        const SizedBox(height: 12),
        TextField(
          controller: _toCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Paste ${_networkLabelFor(asset)} address',
            suffixIcon: IconButton(
              tooltip: 'Paste',
              onPressed: () async {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (data?.text != null) _setTo(data!.text!);
              },
              icon: const Icon(Icons.content_paste_rounded),
            ),
          ),
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.visiblePassword,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final scanned = await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => QrScannerScreen(expectedNetwork: asset.network)),
            );
            if (scanned != null && scanned.isNotEmpty) {
              _setTo(scanned);
              HapticFeedback.mediumImpact();
            }
          },
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Scan QR'),
        ),
        if (_toCtrl.text.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          SoftBanner(
            tone: validation.ok
                ? (self ? BannerTone.warn : BannerTone.info)
                : BannerTone.error,
            message: validation.ok
                ? (self
                    ? 'This looks like your own address. You’ll need an extra confirmation on Review.'
                    : (validation.warning ?? 'Address looks valid for ${asset.network.label}.'))
                : (validation.message ?? 'Check the address.'),
          ),
        ],
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text('Recent', style: Theme.of(context).textTheme.titleMedium),
          for (final c in recent)
            _ContactTile(contact: c, onTap: () => _setTo(c.address)),
        ],
        if (contacts.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Address book', style: Theme.of(context).textTheme.titleMedium),
          for (final c in contacts)
            _ContactTile(contact: c, onTap: () => _setTo(c.address)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: validation.ok
              ? () async {
                  final raw = validation.normalized ?? _toCtrl.text.trim();
                  if (_domainResolver.isNameLike(raw)) {
                    final resolved = await _domainResolver.resolve(raw, network: asset.network);
                    if (!mounted) return;
                    if (!resolved.ok || resolved.previewOnly || resolved.address == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(resolved.message ?? 'Could not resolve that name.')),
                      );
                      return;
                    }
                    setState(() {
                      _resolvedFromName = raw;
                      _domainProviderNote = resolved.message;
                      _toCtrl.text = resolved.address!;
                      _addrWarning = resolved.message;
                    });
                  } else {
                    setState(() {
                      _resolvedFromName = null;
                      _domainProviderNote = null;
                      _toCtrl.text = raw;
                      _addrWarning = validation.warning;
                    });
                  }
                  final risk = assessAddressRisk(_toCtrl.text.trim());
                  if (risk.level != AddressRiskLevel.ok && mounted) {
                    setState(() {
                      _addrWarning = [
                        if (_addrWarning != null) _addrWarning!,
                        ...risk.reasons,
                      ].join(' ');
                    });
                  }
                  final known = _book.contacts.any(
                    (c) =>
                        c.network == asset.network &&
                        c.address.toLowerCase() == _toCtrl.text.trim().toLowerCase(),
                  );
                  final recentHit = _book.recent.any(
                    (c) =>
                        c.network == asset.network &&
                        c.address.toLowerCase() == _toCtrl.text.trim().toLowerCase(),
                  );
                  if (!known && !recentHit && mounted) {
                    setState(() {
                      _addrWarning = [
                        if (_addrWarning != null) _addrWarning!,
                        'You’re sending to a new address for the first time on this device.',
                      ].join(' ');
                    });
                  }
                  _go(_SendStep.amount);
                }
              : null,
          child: const Text('Continue'),
        ),
        TextButton(
          onPressed: () => _go(_showWalletStep ? _SendStep.wallet : _SendStep.asset),
          child: const Text('Change asset'),
        ),
      ],
    );
  }

  Widget _amountStep() {
    final asset = _asset!;
    final p = context.watch<PortfolioController>();
    final amount = _parsedAmount(asset);
    final fee = _feeFor(asset);
    final feeInSame =
        fee.feeAsset == asset.ticker ||
        (fee.feeAsset == 'QA ETH' && asset.ticker == 'ETH') ||
        (fee.feeAsset == 'QA SOL' && asset.ticker == 'SOL');
    final insufficient = feeInSame ? amount + fee.feeCrypto > asset.balance : amount > asset.balance;
    final large = asset.balance > 0 && amount / asset.balance >= 0.5;
    final remaining = (asset.balance - amount - (feeInSame ? fee.feeCrypto : 0)).clamp(0.0, asset.balance);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Text(
          LocalQaTransferDisplay.availableLine(
            asset: asset,
            cryptoBalance: p.crypto(asset.balance, asset.ticker),
            money: p.money,
          ),
          style: const TextStyle(color: AetherColors.muted),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amountCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: _fiatMode ? 'Amount (USD)' : 'Amount (${asset.ticker})',
            suffixIcon: TextButton(
              onPressed: () {
                final amt = _parsedAmount(asset);
                setState(() {
                  _fiatMode = !_fiatMode;
                  _amountCtrl.text = _fiatMode
                      ? (amt * asset.priceUsd).toStringAsFixed(2)
                      : (amt == 0 ? '' : amt.toStringAsFixed(6));
                  _amountCtrl.selection = TextSelection.collapsed(offset: _amountCtrl.text.length);
                });
              },
              child: Text(_fiatMode ? asset.ticker : 'USD'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final r in [0.25, 0.5, 0.75, 1.0])
              ActionChip(
                label: Text(r == 1 ? 'MAX' : '${(r * 100).toInt()}%'),
                onPressed: () {
                  var value = asset.balance * r;
                  if (r == 1.0 && feeInSame) {
                    value = (asset.balance - fee.feeCrypto).clamp(0.0, asset.balance);
                  }
                  setState(() {
                    _fiatMode = false;
                    _amountCtrl.text = value.toStringAsFixed(6);
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Network fee speed', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in FeeSpeed.values)
              ChoiceChip(
                label: Text(s.label),
                selected: _feeSpeed == s,
                onSelected: (_) {
                  setState(() => _feeSpeed = s);
                  unawaited(_refreshLiveEvmFee());
                },
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(
            _feeSpeed.detail,
            style: const TextStyle(color: AetherColors.muted, fontSize: 13, height: 1.35),
          ),
        ),
        _kv(
          'Estimated network fee',
          _feeRefreshing ? 'Refreshing live fee…' : _feeDisplayLine(fee, p),
        ),
        if (fee.rpcUnavailable) ...[
          const SizedBox(height: 8),
          SoftBanner(
            tone: BannerTone.warn,
            message: AuvoraQaLocalSolana.isActive && asset.network == AssetNetwork.solana
                ? 'Live network fee is unavailable. Reconnect to the isolated Solana validator before signing. A stale fee will not be used.'
                : 'Live network fee is unavailable. Reconnect to Auvora Local EVM QA before signing — a stale fee will not be used.',
          ),
        ],
        if (AuvoraQaLocalEvm.isActive && fee.isLive) ...[
          const SizedBox(height: 6),
          Text(
            'LOCAL QA fee from live gas · no real monetary value · Mainnet OFF',
            style: TextStyle(color: AetherColors.muted, fontSize: 12, height: 1.35),
          ),
        ],
        if (!feeInSame)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Fee is paid in ${fee.feeAsset}, separate from the ${asset.ticker} you send.',
              style: const TextStyle(color: AetherColors.muted, fontSize: 13, height: 1.4),
            ),
          ),
        _kv('Recipient receives', amount <= 0 ? '—' : '${amount.toStringAsFixed(6)} ${asset.ticker}'),
        _kv('You’ll have left', p.crypto(remaining, asset.ticker)),
        _kv('Estimated arrival', fee.arrivalLabel),
        if (context.watch<IntelligenceController>().shouldShowExplanation(IntelligenceKind.transaction)) ...[
          const SizedBox(height: 12),
          if (fee.elevated || fee.feeUsd >= 8)
            IntelligenceExplainPanel(
              explanation: IntelligenceCatalog.explainFeeEstimate(
                networkLabel: _networkLabelFor(asset),
                elevated: true,
              ),
              onLearnMore: () => openLesson(context, 'gas-fees'),
            )
          else
            Text(
              'You’re sending on ${_networkLabelFor(asset)}. Network fee estimate pays the network to include your transfer. Timing is never guaranteed.',
              style: const TextStyle(color: AetherColors.muted, fontSize: 13, height: 1.4),
            ),
        ],
        if (insufficient && !_qaValuationEnabled) ...[
          const SizedBox(height: 10),
          SoftBanner(
            tone: BannerTone.error,
            message: feeInSame
                ? 'Amount plus network fee is more than your available balance.'
                : 'That amount is more than your available balance.',
          ),
        ],
        if (_qaValuationEnabled && !AuvoraQaLocalEvm.isActive && !_localNativeSol(asset)) ...[
          const SizedBox(height: 10),
          const SoftBanner(
            tone: BannerTone.warn,
            message:
                'QA policy valuation uses this USD amount. Local testnet balance is not required for review. Nothing will be signed or broadcast.',
          ),
        ],
        if (AuvoraQaLocalEvm.isActive && asset.network == AssetNetwork.ethereum) ...[
          const SizedBox(height: 10),
          SoftBanner(
            tone: BannerTone.info,
            message:
                'Auvora Local EVM QA: amount is real on the isolated QA chain only. Mainnet stays OFF. Use a tiny QA ETH amount (not USD notional).',
          ),
        ],
        if (AuvoraQaLocalSolana.isActive && asset.network == AssetNetwork.solana) ...[
          const SizedBox(height: 10),
          SoftBanner(
            tone: BannerTone.info,
            message:
                'Auvora Local Solana QA: amount is real on the isolated QA validator only. Mainnet stays OFF. Use a tiny QA SOL amount.',
          ),
        ],
        if (large && !insufficient) ...[
          const SizedBox(height: 10),
          const SoftBanner(
            tone: BannerTone.warn,
            message: 'This is half or more of your balance. Pause and confirm the recipient.',
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: ((amount > 0 && !insufficient) ||
                      (_qaNotionalUsdCents(asset) != null && _qaNotionalUsdCents(asset)! > 0)) &&
                  !(_usesRegtestBitcoinFee && !_bitcoinFeeReady)
              ? () {
                  setState(() => _checks.clear());
                  _go(_SendStep.review);
                }
              : null,
          child: const Text('Review transfer'),
        ),
        TextButton(onPressed: () => _go(_SendStep.recipient), child: const Text('Back')),
      ],
    );
  }

  double _parsedAmount(AssetHolding asset) {
    final n = double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
    if (_fiatMode) {
      if (asset.priceUsd <= 0) return 0;
      return n / asset.priceUsd;
    }
    return n;
  }

  String _amountDecimalString(AssetHolding asset) {
    if (_qaValuationEnabled && _parsedAmount(asset) <= 0 && _qaNotionalUsdCents(asset) != null) {
      return '0.000001';
    }
    if (!_fiatMode) {
      final raw = _amountCtrl.text.replaceAll(',', '').trim();
      return raw.isEmpty ? '0' : raw;
    }
    final decimals = LargeTransferPolicy.nativeDecimals(asset.ticker);
    return _parsedAmount(asset).toStringAsFixed(decimals);
  }

  Widget _reviewStep() {
    final asset = _asset!;
    final p = context.watch<PortfolioController>();
    final amount = _parsedAmount(asset);
    final fee = _feeFor(asset);
    final to = _toCtrl.text.trim();
    final self = AddressValidation.looksLikeSameWallet(
      to,
      _wallet.addressFor(asset.network) ?? '',
    );
    final short = to.length > 10 ? '…${to.substring(to.length - 6)}' : to;
    final walletLabel = _wallet.wallet?.name ?? 'Primary wallet';
    final risk = assessAddressRisk(to);
    final qaCents = _qaNotionalUsdCents(asset);
    final transferReview = qaCents != null
        ? LargeTransferPolicy.evaluate(
            amountSmallest: BigInt.from(qaCents),
            assetDecimals: 0,
            usdCentsPerWholeToken: 1,
            priceAt: DateTime.now(),
            now: DateTime.now(),
          )
        : LargeTransferPolicy.evaluateDisplayAmount(
            amount: amount,
            ticker: asset.ticker,
            priceUsd: asset.priceUsd,
            quoteAt: p.snapshot?.updatedAt,
          );

    final items = <(String, String)>[
      ('recipient', 'I checked the full recipient address (ends $short)'),
      ('network', 'I confirmed this is ${_networkLabelFor(asset)}'),
      ('amount', 'I confirmed ${amount.toStringAsFixed(6)} ${asset.ticker} is correct'),
      ('irreversible', 'I understand this transfer cannot be reversed'),
      if (self) ('self', 'I intentionally want to send to my own address'),
      if (risk.level == AddressRiskLevel.high) ('risk', 'I understand the address risk warnings above'),
    ];
    final allChecked = items.every((e) => _checks.contains(e.$1));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        if (!(AuvoraQaLocalSolana.isActive && asset.network == AssetNetwork.solana)) ...[
          const SoftBanner(
            tone: BannerTone.warn,
            message:
                'This transaction cannot be reversed. Double-check the recipient address before you continue.',
          ),
          const SizedBox(height: 10),
          SoftBanner(
            tone: ReleaseConfig.canBroadcastTestnet ? BannerTone.info : BannerTone.warn,
            message: ReleaseConfig.broadcastStatusMessage,
          ),
        ],
        if (transferReview.blocksUnauditedBroadcast) ...[
          const SizedBox(height: 10),
          const SoftBanner(
            tone: BannerTone.warn,
            message:
                'This amount may require Auvora administrator review. '
                'A review request is created only after you continue and the backend confirms a Review ID. '
                'Keys stay on this device.',
          ),
        ],
        const SizedBox(height: 16),
        _kv('Wallet used', walletLabel),
        _kv('Asset', '${asset.name} (${asset.ticker})'),
        _kv('Network', _networkLabelFor(asset)),
        if (_resolvedFromName != null) ...[
          _kv('Resolved from', _resolvedFromName!),
          if (_domainProviderNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _domainProviderNote!,
                style: const TextStyle(color: AetherColors.muted, fontSize: 13, height: 1.35),
              ),
            ),
        ],
        const Text('To', style: TextStyle(color: AetherColors.muted)),
        const SizedBox(height: 4),
        SelectableText(to, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, height: 1.4)),
        const SizedBox(height: 10),
        _kv(
          'Amount',
          LocalQaTransferDisplay.amountLine(
            amount: amount,
            asset: asset,
            money: p.money,
            qaNotionalUsdCents: qaCents,
          ),
        ),
        _kv('Fee speed', fee.speed.label),
        _kv(
          'Network fee',
          _feeRefreshing ? 'Refreshing live fee…' : _feeDisplayLine(fee, p),
        ),
        _kv('Estimated arrival', fee.arrivalLabel),
        if (fee.rpcUnavailable) ...[
          const SizedBox(height: 10),
          const SoftBanner(
            tone: BannerTone.warn,
            message:
                'Network fee is temporarily unavailable. Try again in a moment.',
          ),
        ],
        if (AuvoraQaLocalEvm.isActive && fee.isLive) ...[
          const SizedBox(height: 8),
          const SoftBanner(
            tone: BannerTone.info,
            message: 'Network fee is from live Local QA gas. QA ETH has no monetary value. Mainnet stays OFF.',
          ),
        ],
        if (AuvoraQaLocalSolana.isActive && asset.network == AssetNetwork.solana) ...[
          const SizedBox(height: 8),
          Text(
            'Fee is QA SOL on the isolated validator. Mainnet stays off.',
            style: TextStyle(color: AetherColors.mutedFor(context), fontSize: 13, height: 1.35),
          ),
        ],
        if (_addrWarning != null) ...[
          const SizedBox(height: 10),
          SoftBanner(message: _addrWarning!),
        ],
        if (self) ...[
          const SizedBox(height: 10),
          const SoftBanner(tone: BannerTone.warn, message: 'Sending to yourself.'),
        ],
        if (risk.level != AddressRiskLevel.ok) ...[
          const SizedBox(height: 10),
          SoftBanner(
            tone: risk.level == AddressRiskLevel.high ? BannerTone.error : BannerTone.warn,
            message: risk.reasons.join(' · '),
          ),
        ],
        if (fee.elevated) ...[
          const SizedBox(height: 10),
          SoftBanner(
            tone: BannerTone.warn,
            message: 'Gas fees look higher than usual for ${asset.network.label} at this speed.',
          ),
        ],
        const SizedBox(height: 18),
        Text('Before you continue', style: Theme.of(context).textTheme.titleMedium),
        for (final item in items)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            dense: true,
            value: _checks.contains(item.$1),
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _checks.add(item.$1);
                } else {
                  _checks.remove(item.$1);
                }
              });
            },
            title: Text(item.$2),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: allChecked &&
                  !_submitting &&
                  !(_usesLiveEvmFee &&
                      (_liveEvmFee == null ||
                          _liveEvmFee!.rpcUnavailable ||
                          !_liveEvmFee!.isLive)) &&
                  !(_usesLiveSolanaFee && !_solanaFeeReady)
              ? () => _prepareFromReview()
              : null,
          child: Text(_submitting ? 'Checking…' : 'Continue'),
        ),
        if (!_wallet.hasPin)
          const SoftBanner(
            tone: BannerTone.error,
            message: 'A passcode is required before any transfer. Set one up from security settings.',
          ),
        TextButton(onPressed: () => _go(_SendStep.amount), child: const Text('Back')),
      ],
    );
  }

  Widget _readyStep() {
    final asset = _asset!;
    final p = context.watch<PortfolioController>();
    final amount = _parsedAmount(asset);
    final fee = _feeFor(asset);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Text(CustomerTransferStatus.ready, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'This transfer can continue. Signing happens on this device. Nothing has been signed or broadcast.',
          style: TextStyle(color: AetherColors.muted, height: 1.45),
        ),
        const SizedBox(height: 16),
        _kv('Status', CustomerTransferStatus.ready),
        _kv(
          'Amount',
          LocalQaTransferDisplay.amountLine(
            amount: amount,
            asset: asset,
            money: p.money,
          ),
        ),
        _kv('Network', _networkLabelFor(asset)),
        _kv(
          'Network fee',
          _feeRefreshing ? 'Refreshing live fee…' : _feeDisplayLine(fee, p),
        ),
        _kv('To', _toCtrl.text.trim()),
        const SizedBox(height: 16),
        SoftBanner(
          tone: BannerTone.warn,
          message: ReleaseConfig.canBroadcastTestnet
              ? (AuvoraQaLocalSolana.isActive && asset.network == AssetNetwork.solana
                  ? 'Auvora Local Solana QA broadcast is ON. Signing submits only to the local QA validator. Mainnet stays OFF.'
                  : AuvoraQaLocalEvm.isActive
                      ? 'Auvora Local EVM QA broadcast is ON. Signing submits only to the local QA chain. Mainnet stays OFF.'
                      : TronTestnetBroadcast.enabledNow && asset.network == AssetNetwork.tron
                          ? 'TRX test broadcast is ON. Signing submits only to the configured test node. Mainnet stays OFF.'
                          : 'TESTNET broadcast is ON for this QA build. Signing submits to the selected testnet. Mainnet broadcast stays OFF.')
              : 'Outgoing transfers are not sent to public networks in this release. Review carefully before you continue.',
        ),
        if (AuvoraQaLocalEvm.isActive && fee.isLive) ...[
          const SizedBox(height: 10),
          const SoftBanner(
            tone: BannerTone.info,
            message: 'LOCAL QA · fee from live gas · QA ETH has no monetary value.',
          ),
        ],
        if (AuvoraQaLocalSolana.isActive && asset.network == AssetNetwork.solana) ...[
          const SizedBox(height: 10),
          const SoftBanner(
            tone: BannerTone.info,
            message: 'LOCAL QA · No monetary value · fee in QA SOL · Mainnet stays OFF.',
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _wallet.hasPin &&
                  !(_usesLiveEvmFee && (_liveEvmFee == null || !_liveEvmFee!.isLive)) &&
                  !(_usesLiveSolanaFee && !_solanaFeeReady) &&
                  !(_usesLiveTronFee && !_tronFeeReady) &&
                  !(_usesRegtestBitcoinFee && !_bitcoinFeeReady)
              ? () async {
                  if (_requiresAuthorizedFee && _authorizedPlan == null) {
                    _showBlocked(
                      SendFailureReport.preSign(
                        stage: SendFailureStage.feeUnavailable,
                        message: 'An approved fee is required. Nothing was signed.',
                      ),
                    );
                    return;
                  }
                  if (!await _feeStillAuthorized()) return;
                  if (!mounted) return;
                  if (_usesLiveEvmFee && (_liveEvmFee == null || !_liveEvmFee!.isLive)) {
                    _showBlocked(
                      SendFailureReport.preSign(
                        stage: SendFailureStage.feeUnavailable,
                        message: 'Live network fee could not be refreshed. Nothing was signed.',
                      ),
                    );
                    return;
                  }
                  if (_usesLiveTronFee && !_tronFeeReady) {
                    _showBlocked(
                      SendFailureReport.preSign(
                        stage: SendFailureStage.feeUnavailable,
                        message: 'Live Nile fee could not be refreshed. Nothing was signed.',
                      ),
                    );
                    return;
                  }
                  if (_usesLiveSolanaFee && !_solanaFeeReady) {
                    _showBlocked(
                      SendFailureReport.preSign(
                        stage: SendFailureStage.feeUnavailable,
                        message: 'Live Local Solana fee could not be refreshed. Nothing was signed.',
                      ),
                    );
                    return;
                  }
                  _go(_SendStep.auth);
                }
              : null,
          child: const Text('Sign on this device'),
        ),
        TextButton(onPressed: () => _go(_SendStep.review), child: const Text('Back')),
      ],
    );
  }

  void _showBlocked(SendFailureReport report) {
    setState(() {
      _submitting = false;
      _doubleTapGuard = false;
      _failure = report;
      _step = _SendStep.blocked;
    });
  }

  SendFailureReport _localSolFailure(SolanaQaAccess access) {
    return switch (access) {
      SolanaQaAccess.validatorUnavailable => SendFailureReport.preSign(
          stage: SendFailureStage.validatorUnavailable,
          message: 'The local Solana validator did not respond. Nothing was signed.',
        ),
      SolanaQaAccess.identityRejected => SendFailureReport.preSign(
          stage: SendFailureStage.identityMismatch,
          message: 'The local Solana validator identity was not verified. Nothing was signed.',
        ),
      SolanaQaAccess.packageRejected => SendFailureReport.preSign(
          stage: SendFailureStage.identityMismatch,
          message: 'This install is not allowed to prepare local SOL. Nothing was signed.',
        ),
      SolanaQaAccess.inactive || SolanaQaAccess.wrongEndpoint || SolanaQaAccess.allowed =>
        SendFailureReport.preSign(
          stage: SendFailureStage.preparation,
          message: 'Local Solana preparation is not available for this transfer. Nothing was signed.',
        ),
    };
  }

  Widget _blockedStep() {
    final report = _failure;
    final uncertain = report?.outcomeUncertain ?? false;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Icon(
          uncertain ? Icons.help_outline_rounded : Icons.error_outline_rounded,
          size: 48,
          color: uncertain ? AetherColors.lagoon : AetherColors.danger,
        ),
        const SizedBox(height: 12),
        Text(report?.title ?? 'Not sent', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          report?.message ?? 'The transfer stopped before it was signed. Nothing was broadcast.',
          style: const TextStyle(height: 1.45),
        ),
        const SizedBox(height: 12),
        SoftBanner(
          tone: BannerTone.warn,
          message: uncertain
              ? 'This outcome is unknown. It was not submitted again, and it is not shown as confirmed.'
              : 'Nothing was signed and nothing was broadcast. No receipt was created.',
        ),
        if (report != null) ...[
          const SizedBox(height: 16),
          _kv('Reference', report.reference),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: uncertain
              ? null
              : () => setState(() {
                    _failure = null;
                    _step = _SendStep.review;
                  }),
          child: Text(uncertain ? 'Wait for reconciliation' : 'Back to review'),
        ),
      ],
    );
  }

  Future<void> _prepareFromReview() async {
    if (_submitting) return;
    await _checkConnectivity();
    if (_offline) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("You're offline. Reconnect, then try again.")),
        );
      }
      return;
    }
    if (!mounted) return;
    final reviewAsset = _asset;
    if (reviewAsset != null && _isolatedQaSend(reviewAsset)) {
      final approved = _capturePlan();
      if (_requiresAuthorizedFee && approved == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('An approved fee is required. Nothing was signed.'),
            ),
          );
        }
        return;
      }
      setState(() {
        _submitting = false;
        _pendingReviewId = null;
        _authorizedPlan = approved;
        _step = _SendStep.ready;
      });
      return;
    }
    if (reviewAsset != null && _localNativeSol(reviewAsset)) {
      setState(() => _submitting = true);
      final access = await SolanaQaIdentity.readAccess();
      if (!mounted) return;
      if (access != SolanaQaAccess.allowed) {
        _showBlocked(_localSolFailure(access));
        return;
      }
      setState(() {
        _submitting = false;
        _pendingReviewId = null;
        _step = _SendStep.ready;
      });
      return;
    }
    final account = context.read<AccountController>();
    if (!account.isConfigured || !account.isSignedIn) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign in to your Auvora account is required. Nothing was signed.')),
        );
      }
      return;
    }
    if (AuvoraApiConfig.allowLocalApi && AuvoraNetworkEnv.isTestnet) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('auvora_qa_expire_access_once_v1') == true) {
        await account.markAccessExpiredForQa();
        await prefs.remove('auvora_qa_expire_access_once_v1');
      }
    }
    final token = await account.ensureAccessToken();
    if (token == null || token.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              account.isSessionExpired
                  ? WalletSessionRestore.sessionExpiredMessage
                  : 'Sign in to your Auvora account is required. Nothing was signed.',
            ),
          ),
        );
      }
      return;
    }
    _prepareIdempotencyKey ??= const Uuid().v4();
    setState(() => _submitting = true);
    try {
      final asset = _asset!;
      final prepared = await _prepareClient.prepare(
        accessToken: token,
        assetCode: asset.ticker,
        destinationAddress: _toCtrl.text.trim(),
        amount: _amountDecimalString(asset),
        idempotencyKey: _prepareIdempotencyKey!,
        fromAddress: _wallet.addressFor(asset.network),
        qaNotionalUsdCents: _qaNotionalUsdCents(asset),
      );
      if (!mounted) return;
      if (!prepared.allowed) {
        if (prepared.status == 'kyc_required') {
          setState(() => _submitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Identity verification required. Complete verification in Auvora Account before this transfer can continue. Nothing was signed.',
              ),
            ),
          );
          return;
        }
        final reviewId = prepared.reviewId?.trim();
        if (reviewId == null || reviewId.isEmpty) {
          setState(() => _submitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Review request could not be created. Please try again.')),
          );
          return;
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('auvora_last_transfer_review_id_v1', reviewId);
        setState(() {
          _pendingReviewId = reviewId;
          _pendingReviewStatus = prepared.reviewStatus;
          _pendingReviewAt = prepared.requestedAt;
          _pendingReviewMessage = prepared.message;
          _submitting = false;
          _step = _SendStep.done;
        });
        _startReviewPoll();
        return;
      }
      setState(() {
        _submitting = false;
        _pendingReviewId = null;
        _step = _SendStep.ready;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _authStep() {
    final asset = _asset!;
    final amount = _parsedAmount(asset);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Text(
          'Authorize ${amount.toStringAsFixed(6)} ${asset.ticker}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Biometrics or your passcode prove it’s you — never share either.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AetherColors.muted, height: 1.45),
        ),
        const SizedBox(height: 16),
        if (_isolatedQaSend(asset) &&
            _wallet.unlocked &&
            QaDisposableWallet.allowsUnlockedSession(
              _wallet.addressFor(AssetNetwork.ethereum),
            ))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: FilledButton(
              onPressed: _submitting
                  ? null
                  : () async {
                      _wallet.unlockSessionForTransfer();
                      await _submit();
                    },
              child: const Text('Confirm with this unlocked session'),
            ),
          ),
        if (_wallet.biometricsEnabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: OutlinedButton.icon(
              onPressed: _submitting
                  ? null
                  : () async {
                      final ok = await _wallet.authenticateForTransfer(
                        reason: 'Confirm sending ${amount.toStringAsFixed(4)} ${asset.ticker}',
                      );
                      if (ok && mounted) await _submit();
                    },
              icon: const Icon(Icons.fingerprint),
              label: const Text('Use biometrics'),
            ),
          ),
        PasscodeEntry(
          errorText: _pinError,
          enabled: !_submitting,
          onCompleted: (pin) async {
            final ok = await _wallet.verifyPin(pin);
            if (!mounted) return;
            if (!ok) {
              setState(() {
                _pinError = _wallet.pinTemporarilyLocked
                    ? 'Too many attempts. Wait and try again.'
                    : 'Incorrect passcode. Try again.';
              });
              return;
            }
            // PIN success must restore the signing session (pause auto-lock may
            // have cleared it while the auth UI was shown).
            _wallet.unlockSessionForTransfer();
            await _submit();
          },
        ),
        TextButton(
          onPressed: _submitting ? null : () => _go(_SendStep.review),
          child: const Text('Back'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_doubleTapGuard || _submitting) return;
    final engine = context.read<TransactionEngine>();
    final account = context.read<AccountController>();
    final reduce = MediaQuery.disableAnimationsOf(context) || _wallet.reduceMotion;
    // Keep signing session available through local sign + broadcast (biometric
    // overlays and brief pauses must not auto-lock mid-submit).
    _wallet.suppressAutoLock = true;
    await _checkConnectivity();
    if (_offline) {
      _wallet.suppressAutoLock = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You’re offline. Reconnect, then try again.')),
        );
      }
      return;
    }
    _doubleTapGuard = true;
    setState(() {
      _submitting = true;
      _pinError = null;
      _result = null;
    });
    try {
      final asset = _asset!;
      final amount = _parsedAmount(asset);
      final localSol = _localNativeSol(asset);
      final isolatedQa = _isolatedQaSend(asset);
      if (localSol) {
        final access = await SolanaQaIdentity.readAccess();
        if (!mounted) return;
        if (access != SolanaQaAccess.allowed) {
          _showBlocked(_localSolFailure(access));
          return;
        }
      } else if (!isolatedQa) {
        _prepareIdempotencyKey ??= const Uuid().v4();
        if (!account.isConfigured) {
          throw StateError(
            'Review request could not be created. This build is not connected to the Auvora account API.',
          );
        }
        if (!account.isSignedIn) {
          throw StateError(
            'Sign in to your Auvora account is required before large transfers can be reviewed. Nothing was signed.',
          );
        }
        final token = await account.ensureAccessToken();
        if (token == null || token.isEmpty) {
          throw StateError('Sign in is required before this transfer can be prepared.');
        }
        TransferPrepareResult prepared;
        try {
          prepared = await _prepareClient.prepare(
            accessToken: token,
            assetCode: asset.ticker,
            destinationAddress: _toCtrl.text.trim(),
            amount: _amountDecimalString(asset),
            idempotencyKey: _prepareIdempotencyKey!,
            fromAddress: _wallet.addressFor(asset.network),
            qaNotionalUsdCents: _qaNotionalUsdCents(asset),
          );
        } on AuthException catch (e) {
          throw StateError(
            e.kind == AuthErrorKind.notConfigured
                ? 'Review request could not be created. Account API is not configured.'
                : 'Review request could not be created. ${e.message}',
          );
        }
        if (!prepared.allowed) {
          if (prepared.status == 'kyc_required') {
            throw StateError(
              'Identity verification required. Complete verification in Auvora Account before this transfer can continue. Nothing was signed.',
            );
          }
          final reviewId = prepared.reviewId?.trim();
          if (reviewId == null || reviewId.isEmpty) {
            // Fail closed: never claim Admin is waiting without a persisted review.
            throw StateError(
              'Review request could not be created. Please try again.',
            );
          }
          if (!mounted) return;
          setState(() {
            _pendingReviewId = reviewId;
            _pendingReviewStatus = prepared.reviewStatus;
            _pendingReviewAt = prepared.requestedAt;
            _pendingReviewMessage = prepared.message;
            _submitting = false;
            _doubleTapGuard = false;
            _step = _SendStep.done;
          });
          return;
        }
      }
      // Account review passed, or this is local native SOL. Continue on device.
      final pause = reduce ? Duration.zero : const Duration(milliseconds: 420);

      await Future<void>.delayed(pause);
      if (!mounted) return;
      setState(() => _progress = _TxProgressPhase.pending);

      if (_requiresAuthorizedFee && _authorizedPlan == null) {
        _showBlocked(
          SendFailureReport.preSign(
            stage: SendFailureStage.feeUnavailable,
            message: 'An approved fee is required. Nothing was signed.',
          ),
        );
        return;
      }
      if (!await _feeStillAuthorized()) return;
      if (!mounted) return;
      if (!mounted) return;
      if (_usesLiveTronFee && !_tronFeeReady) {
        _showBlocked(
          SendFailureReport.preSign(
            stage: SendFailureStage.feeUnavailable,
            message: 'Live Nile fee could not be refreshed. Nothing was signed.',
          ),
        );
        return;
      }
      if (_usesLiveEvmFee && (_liveEvmFee == null || !_liveEvmFee!.isLive)) {
        _showBlocked(
          SendFailureReport.preSign(
            stage: SendFailureStage.feeUnavailable,
            message: 'Live network fee could not be refreshed. Nothing was signed.',
          ),
        );
        return;
      }
      if (_usesLiveSolanaFee && !_solanaFeeReady) {
        _showBlocked(
          SendFailureReport.preSign(
            stage: SendFailureStage.feeUnavailable,
            message: 'Live Local Solana fee could not be refreshed. Nothing was signed.',
          ),
        );
        return;
      }
      if (_usesRegtestBitcoinFee && !_bitcoinFeeReady) {
        _showBlocked(
          SendFailureReport.preSign(
            stage: SendFailureStage.feeUnavailable,
            message: 'The Bitcoin signing plan could not be refreshed. Nothing was signed.',
          ),
        );
        return;
      }

      setState(() {
        _progress = _TxProgressPhase.broadcasting;
        _step = _SendStep.status;
      });

      _transferIntentId ??= TransferIntentIds.create();
      final result = await engine.submitSend(
        asset: asset,
        to: _toCtrl.text.trim(),
        amount: amount,
        amountText: _amountDecimalString(asset),
        intentId: _transferIntentId,
        memo: 'Sent from Auvora',
        confirmedFeeQuote: _confirmedFeeQuote(),
        authorization: _authorizedPlan,
      );
      if (result.submission.status != TxStatus.unknown) {
        _transferIntentId = null;
      }

      if (!mounted) return;
      setState(() => _progress = _TxProgressPhase.confirming);
      await Future<void>.delayed(pause);
      if (!mounted) return;

      final tx = result.tx;
      final snap = _portfolio.snapshot;
      final nextAssets = snap == null
          ? const <AssetHolding>[]
          : ReleaseConfig.liveBroadcastEnabled
              ? snap.assets.map((item) {
                  if (item.id != asset.id) return item;
                  return item.copyWith(
                    balance: (item.balance - amount).clamp(0, double.infinity).toDouble(),
                  );
                }).toList()
              : snap.assets;
      final localChain = AuvoraQaLocalEvm.chainIdFor(asset.network);
      await _portfolio.applyLocalSnapshot(
        assets: nextAssets,
        prependTx: tx,
        walletId: _wallet.wallet?.walletId,
        accountId: _wallet.wallet?.activeAccount?.id,
        chainIdentity: localChain == null ? asset.network.name : 'chain:$localChain',
      );
      var recorded = tx;
      if (!result.submission.preview && ReleaseConfig.canBroadcastTestnet) {
        if (EvmReceiptConfirmer.isLiveEvmTxHash(tx.hash)) {
          await _portfolio.confirmLiveEvmTransaction(txId: tx.id);
        } else if (SolanaReceiptConfirmer.isLiveSolanaSignature(tx.hash)) {
          await _portfolio.confirmLiveSolanaTransaction(txId: tx.id);
        } else if (BitcoinReceiptConfirmer.isLiveBitcoinTxid(tx.hash)) {
          await _portfolio.confirmLiveBitcoinTransaction(txId: tx.id);
        } else if (TronReceiptConfirmer.isLiveTronTxid(tx.hash)) {
          await _portfolio.confirmLiveTronTransaction(txId: tx.id);
        }
        recorded = _portfolio.txById(tx.id) ?? tx;
      }
      await _book.rememberRecipient(address: _toCtrl.text.trim(), network: asset.network);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      setState(() {
        _result = recorded;
        _submissionPreview = result.submission.preview;
        _progress = _TxProgressPhase.recorded;
      });
      await Future<void>.delayed(reduce ? Duration.zero : const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _step = _SendStep.done;
      });
      if (mounted) {
        context.read<IntelligenceController>().noteEvent('afterFirstTx');
        context.read<IntelligenceController>().noteEvent('onSend');
      }
    } catch (error) {
      if (!mounted) return;
      _showBlocked(SendFailureReport.classify(error));
    } finally {
      _wallet.suppressAutoLock = false;
    }
  }

  Widget _statusStep() {
    final asset = _asset!;
    final amount = _parsedAmount(asset);
    final reduce = MediaQuery.disableAnimationsOf(context) || _wallet.reduceMotion;
    final phases = _TxProgressPhase.values;
    final idx = phases.indexOf(_progress);

    String title;
    String body;
    IconData icon;
    final liveTestnet = ReleaseConfig.canBroadcastTestnet;
    switch (_progress) {
      case _TxProgressPhase.broadcasting:
        title = liveTestnet ? 'Signing' : 'Preparing preview';
        body = liveTestnet
            ? 'Signing on this device. Nothing has been broadcast yet.'
            : 'Building a local preview transfer for ${asset.network.label}. Nothing is sent on-chain.';
        icon = Icons.cloud_upload_outlined;
      case _TxProgressPhase.pending:
        title = liveTestnet ? 'Submitted' : 'Recording locally';
        body = liveTestnet
            ? 'Submitted on this device. Waiting for a receipt. This is not confirmed.'
            : 'Waiting for the on-device transaction engine to accept the preview request.';
        icon = Icons.hourglass_top_rounded;
      case _TxProgressPhase.confirming:
        title = liveTestnet ? 'Confirming' : 'Finalizing preview';
        body = liveTestnet
            ? 'Waiting for TESTNET confirmation. Mainnet broadcast remains off.'
            : 'Saving status on this device. Live network confirmation stays off until audited.';
        icon = Icons.sync_rounded;
      case _TxProgressPhase.recorded:
        title = liveTestnet ? 'Completed' : 'Preview recorded';
        body = liveTestnet
            ? 'TESTNET transfer recorded. Open the receipt for the hash and next steps.'
            : 'Preview recorded. Open the receipt for the reference and next steps.';
        icon = Icons.check_circle_outline_rounded;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        Semantics(
          liveRegion: true,
          label: '$title. $body',
          child: Column(
            children: [
              AnimatedSwitcher(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
                child: Icon(icon, key: ValueKey(_progress), size: 56, color: AetherColors.lagoon),
              ),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AetherColors.muted, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        for (var i = 0; i < phases.length; i++) ...[
          Row(
            children: [
              Icon(
                i < idx
                    ? Icons.check_circle_rounded
                    : i == idx
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: i <= idx ? AetherColors.lagoon : AetherColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  switch (phases[i]) {
                    _TxProgressPhase.broadcasting =>
                      liveTestnet ? 'Signing' : 'Preparing preview',
                    _TxProgressPhase.pending =>
                      liveTestnet ? 'Submitted' : 'Recording locally',
                    _TxProgressPhase.confirming =>
                      liveTestnet ? 'Pending receipt' : 'Finalizing preview',
                    _TxProgressPhase.recorded =>
                      liveTestnet ? 'Receipt checked' : 'Preview recorded',
                  },
                  style: TextStyle(
                    fontWeight: i == idx ? FontWeight.w700 : FontWeight.w500,
                    color: i <= idx ? AetherColors.ink : AetherColors.muted,
                  ),
                ),
              ),
            ],
          ),
          if (i < phases.length - 1) const SizedBox(height: 10),
        ],
        const SizedBox(height: 24),
        _kv('Amount', '${amount.toStringAsFixed(6)} ${asset.ticker}'),
        _kv('Network', AuvoraNetworkEnv.displayName(asset.network)),
        _kv('To', _toCtrl.text.trim()),
        if (_result != null) ...[
          const SizedBox(height: 8),
          const SoftBanner(
            message: 'Preview only — public explorer links open after network sending is enabled.',
          ),
        ],
      ],
    );
  }

  ({String title, String message, String referenceLabel, String banner, bool confirmed})
      _transferOutcome(PortfolioTx tx) {
    if (_submissionPreview || tx.status == TxStatus.preview) {
      return (
        title: 'Preview',
        message: 'Nothing was signed or broadcast. Status: ${tx.status.label}.',
        referenceLabel: 'Preview reference',
        banner: 'This transfer was not sent to a public network.',
        confirmed: false,
      );
    }
    final network = AuvoraNetworkEnv.displayName(tx.network);
    final verified = tx.confirmedAt != null || (tx.blockNumber != null && tx.blockNumber! > 0);
    switch (tx.status) {
      case TxStatus.completed:
        if (!verified) {
          return (
            title: 'Submitted',
            message:
                'The transfer is recorded on this device. A receipt has not confirmed it on $network.',
            referenceLabel: 'Transaction',
            banner: 'Not confirmed. Public mainnet stays off.',
            confirmed: false,
          );
        }
        return (
          title: 'Confirmed',
          message:
              'A verified receipt accepted this transfer on $network. Public mainnet stays off.',
          referenceLabel: 'Transaction',
          banner: 'Confirmed on the isolated test network only.',
          confirmed: true,
        );
      case TxStatus.confirming:
        return (
          title: 'Pending',
          message: 'Waiting for a verified receipt on $network. This is not confirmed.',
          referenceLabel: 'Transaction',
          banner: 'Pending. A receipt has not confirmed this transfer.',
          confirmed: false,
        );
      case TxStatus.pending:
        return (
          title: 'Submitted',
          message:
              'This device signed and submitted the transfer on $network. It is not confirmed yet.',
          referenceLabel: 'Transaction',
          banner: 'Submitted. Waiting for a receipt. This is not confirmed.',
          confirmed: false,
        );
      case TxStatus.failed:
        return (
          title: 'Failed',
          message: 'The network did not accept this transfer. Nothing further was broadcast.',
          referenceLabel: 'Transaction',
          banner: 'Failed. The receipt did not succeed.',
          confirmed: false,
        );
      case TxStatus.unknown:
        return (
          title: 'Unknown',
          message:
              'This device does not know whether $network accepted the transfer. It was not submitted again.',
          referenceLabel: 'Reference',
          banner: 'Unknown. Do not treat this as confirmed.',
          confirmed: false,
        );
      case TxStatus.cancelled:
      case TxStatus.expired:
      case TxStatus.preview:
        return (
          title: tx.status.label,
          message: 'This transfer did not complete. Status: ${tx.status.label}.',
          referenceLabel: 'Reference',
          banner: 'Not confirmed.',
          confirmed: false,
        );
    }
  }

  Widget _doneStep() {
    if (_pendingReviewId != null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          const Icon(Icons.hourglass_top_rounded, size: 48, color: AetherColors.lagoon),
          const SizedBox(height: 12),
          Text(
            CustomerTransferStatus.fromPrepare(
              allowed: false,
              prepareStatus: _pendingReviewStatus,
              reviewStatus: _pendingReviewStatus,
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            _pendingReviewMessage ??
                'An administrator must approve this transfer before this device can sign. Keys stay on this device.',
            style: const TextStyle(color: AetherColors.muted, height: 1.45),
          ),
          const SizedBox(height: 16),
          _kv('Review ID', _pendingReviewId!),
          _kv(
            'Status',
            CustomerTransferStatus.fromPrepare(
              allowed: false,
              prepareStatus: _pendingReviewStatus,
              reviewStatus: _pendingReviewStatus,
            ),
          ),
          if (_pendingReviewAt != null) _kv('Requested', _pendingReviewAt!),
          const SizedBox(height: 12),
          const SoftBanner(
            tone: BannerTone.warn,
            message:
                'Nothing was signed or broadcast. After approval, you still sign locally on this device.',
          ),
        ],
      );
    }
    final tx = _result!;
    final asset = _asset!;
    final outcome = _transferOutcome(tx);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        const Icon(Icons.check_circle_outline_rounded, size: 48, color: Color(0xFF067647)),
        const SizedBox(height: 12),
        Text(outcome.title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          outcome.message,
          style: const TextStyle(color: AetherColors.muted, height: 1.45),
        ),
        const SizedBox(height: 16),
        _kv('Amount', '${tx.amount} ${asset.ticker}'),
        _kv('To', tx.to),
        _kv('Network', AuvoraNetworkEnv.displayName(asset.network)),
        Text(outcome.referenceLabel, style: const TextStyle(color: AetherColors.muted)),
        const SizedBox(height: 4),
        SelectableText(tx.hash, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        SoftBanner(
          tone: outcome.confirmed ? BannerTone.info : BannerTone.warn,
          message: outcome.banner,
        ),
        if (context.watch<IntelligenceController>().pendingTip case final tip?) ...[
          const SizedBox(height: 12),
          IntelligenceTipCard(
            title: tip.title,
            body: tip.body,
            onDismiss: () => context.read<IntelligenceController>().dismissTip(tip.id),
            onLearnMore: tip.learnTopicId == null
                ? null
                : () => openLesson(context, tip.learnTopicId),
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => copyText(context, tx.hash, label: 'Reference copied'),
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Copy reference'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Share.share(
            'PREVIEW — not sent on-chain\nAuvora transfer preview\n${tx.amount} ${asset.ticker}\nTo: ${tx.to}\nRef: ${tx.hash}\nNetwork sending is not enabled in this release.',
            subject: 'Auvora transfer preview',
          ),
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text('Share receipt'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(builder: (_) => TransactionDetailScreen(txId: tx.id)),
            );
          },
          child: const Text('View transaction'),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Return home')),
      ],
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(k, style: const TextStyle(color: AetherColors.muted))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _StepDots extends StatelessWidget {
  const _StepDots({required this.index, required this.total, this.animate = true});

  final int index;
  final int total;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Step ${index + 1} of $total',
      child: Row(
        children: [
          for (var i = 0; i < total; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
                height: 4,
                decoration: BoxDecoration(
                  color: i <= index ? AetherColors.lagoon : AetherColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({required this.contact, required this.onTap});

  final SavedContact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: AetherColors.lagoon.withValues(alpha: 0.12),
        child: Text(contact.initials, style: const TextStyle(color: AetherColors.lagoon, fontWeight: FontWeight.w700)),
      ),
      title: Text(contact.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('${contact.preview} · ${contact.network.label}'),
      trailing: contact.favorite ? const Icon(Icons.star_rounded, color: AetherColors.lagoon, size: 18) : null,
    );
  }
}
