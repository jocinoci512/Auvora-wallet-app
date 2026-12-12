import 'dart:convert';

import '../connections/solana_local_signer.dart';
import '../crypto/wallet_crypto.dart';
import '../portfolio/models.dart';
import '../release/auvora_qa_local_solana.dart';
import '../release/network_env.dart';
import '../release/release_config.dart';
import 'asset_amount.dart';
import 'blockchain_adapter.dart';
import 'models.dart';
import 'rpc_endpoints.dart';
import 'solana_json_rpc.dart';
import 'token_balance.dart';
import 'verified_token_catalog.dart';
import 'solana_qa_identity.dart';
import 'solana_testnet_broadcast.dart';

class SolanaRpcBlockchainAdapter implements BlockchainAdapter {
  SolanaRpcBlockchainAdapter({
    required this.providerCode,
    required this.explorerBaseUrl,
    SolanaJsonRpcClient? rpcClient,
  }) : _rpc = rpcClient ?? SolanaJsonRpcClient();

  @override
  ChainId get chain => ChainId.solana;

  @override
  final String providerCode;

  final String explorerBaseUrl;
  final SolanaJsonRpcClient _rpc;

  @override
  WalletAddressRecord deriveAddress({
    required String mnemonic,
    required int accountIndex,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) {
    return WalletAddressRecord(
      chain: chain,
      address: WalletCrypto.deriveAddressForNetwork(
        mnemonic,
        AssetNetwork.solana,
        index: accountIndex,
      ),
      derivationPath: WalletCrypto.derivationPathFor(
        AssetNetwork.solana,
        accountIndex: accountIndex,
      ),
      label: AuvoraNetworkEnv.displayName(AssetNetwork.solana),
    );
  }

  @override
  Future<double> getBalance({
    required WalletAddressRecord address,
    required String assetSymbol,
  }) async {
    if (assetSymbol.toUpperCase() != 'SOL') {
      final matches = VerifiedTokenCatalog.tokens.where(
        (token) =>
            token.network == 'solana' &&
            token.symbol.toUpperCase() == assetSymbol.toUpperCase() &&
            token.standard == 'SPL',
      );
      if (matches.length != 1) {
        throw SolanaRpcException('Token balance RPC not available for $assetSymbol.');
      }
      final token = matches.single;
      // Mainnet mints are not the local validator's test tokens.
      final tokenRpc = AuvoraQaLocalSolana.isActive
          ? (RpcEndpoints.publicMainnetUrl(ChainId.solana) ?? _rpcUrl)
          : _rpcUrl;
      final result = await _rpc.getTokenAccountsByOwner(tokenRpc, address.address, token.contractOrMint);
      final minor = splMintBalance(rpcResult: result, mint: token.contractOrMint);
      return double.parse(formatTokenUnits(minor, token.decimals));
    }
    final lamports = await _rpc.getBalance(_rpcUrl, address.address);
    return lamports / 1000000000;
  }

  @override
  Future<List<PortfolioTx>> getHistory({
    required WalletAddressRecord address,
  }) async {
    return const [];
  }

  @override
  Future<TransactionFeeEstimate> estimateFee({
    required WalletAddressRecord from,
    required String assetSymbol,
    required double amount,
    String? toAddress,
  }) async {
    return TransactionFeeEstimate(
      networkFee:
          SolanaJsonRpcClient.simpleTransferFallbackFeeLamports / 1000000000,
      networkFeeAsset: AuvoraQaLocalSolana.isActive ? 'QA SOL' : 'SOL',
      networkFeeUsd: 0,
      arrivalLabel: 'Usually under a minute',
      explorerBaseUrl: explorerBaseUrl,
      isLive: false,
    );
  }

  /// The fee the isolated validator quotes for this exact transfer.
  /// A missing quote stays non-live so the screen cannot sign a stale fee.
  Future<TransactionFeeEstimate> quoteLiveLocalFee({
    required String fromAddress,
    required String toAddress,
    required double amount,
    String? amountText,
  }) async {
    final fallback = await estimateFee(
      from: WalletAddressRecord(chain: chain, address: fromAddress, derivationPath: 'preview'),
      assetSymbol: 'SOL',
      amount: amount,
      toAddress: toAddress,
    );
    if (!SolanaTestnetBroadcast.enabledNow || toAddress.trim().isEmpty || !_loopbackRpc(_rpcUrl)) {
      return fallback;
    }
    final lamports = _lamports(amountText: amountText, amount: amount);
    final latest = await _rpc.getLatestBlockhash(_rpcUrl);
    final message = SolanaLocalSigner.buildTransferMessage(
      fromAddress: fromAddress,
      toAddress: toAddress.trim(),
      recentBlockhash: latest.blockhash,
      lamports: lamports,
    );
    final feeLamports = await _rpc.getFeeForMessage(_rpcUrl, base64Encode(message));
    if (!solanaFeeIsLive(feeLamports)) return fallback;
    return TransactionFeeEstimate(
      networkFee: feeLamports! / 1000000000,
      networkFeeAsset: AuvoraQaLocalSolana.feeAssetLabel,
      networkFeeUsd: 0,
      arrivalLabel: 'Usually under a minute',
      explorerBaseUrl: explorerBaseUrl,
      feeMinorUnits: '$feeLamports',
      isLive: true,
    );
  }

  @override
  Future<TransactionDraft> buildTransaction({
    required WalletAddressRecord from,
    required String toAddress,
    required String assetSymbol,
    required double amount,
    String? memo,
    String? amountText,
  }) async {
    final lamports = _lamports(amountText: amountText, amount: amount);
    final latest = await _rpc.getLatestBlockhash(_rpcUrl);
    var fee = await estimateFee(
      from: from,
      assetSymbol: assetSymbol,
      amount: amount,
      toAddress: toAddress,
    );
    String? genesis;
    if (SolanaTestnetBroadcast.enabledNow) {
      genesis = await SolanaQaIdentity.verify(
        rpc: _rpc,
        rpcUrl: _rpcUrl,
        packageName: await SolanaQaIdentity.readInstalledPackageName(),
      );
      final message = SolanaLocalSigner.buildTransferMessage(
        fromAddress: from.address,
        toAddress: toAddress,
        recentBlockhash: latest.blockhash,
        lamports: lamports,
      );
      final feeLamports = await _rpc.getFeeForMessage(_rpcUrl, base64Encode(message));
      if (!solanaFeeIsLive(feeLamports)) {
        throw ArgumentError('A live Solana fee is not available. Nothing was signed.');
      }
      fee = TransactionFeeEstimate(
        networkFee: feeLamports! / 1000000000,
        networkFeeAsset: AuvoraQaLocalSolana.feeAssetLabel,
        networkFeeUsd: 0,
        arrivalLabel: 'Usually under a minute',
        explorerBaseUrl: explorerBaseUrl,
        feeMinorUnits: '$feeLamports',
        isLive: true,
      );
    }
    final payload = jsonEncode({
      'type': 'solana-system-transfer',
      'from': from.address,
      'to': toAddress,
      'lamports': lamports,
      'recentBlockhash': latest.blockhash,
      'lastValidBlockHeight': latest.lastValidBlockHeight,
      if (genesis != null) 'genesisHash': genesis,
    });
    return TransactionDraft(
      chain: chain,
      fromAddress: from.address,
      toAddress: toAddress,
      assetSymbol: assetSymbol,
      amount: amount,
      memo: memo,
      estimatedFee: fee,
      unsignedPayload: payload,
      amountMinor: BigInt.from(lamports),
    );
  }

  @override
  Future<String> signTransaction({
    required TransactionDraft draft,
    required String mnemonic,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) async {
    if (!SolanaTestnetBroadcast.enabledNow) {
      return 'signed:${WalletCrypto.shortHash('${draft.fromAddress}:${draft.unsignedPayload}')}:local';
    }
    SolanaTestnetBroadcast.assertAllowed(
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: _rpcUrl,
    );
    await _recheckExactMessage(draft);
    final payload = _payload(draft);
    return const SolanaLocalSigner().signSystemTransfer(
      mnemonic: mnemonic,
      expectedFromAddress: draft.fromAddress,
      toAddress: draft.toAddress,
      lamports: payload.lamports,
      recentBlockhash: payload.blockhash,
    );
  }

  @override
  Future<TransactionSubmissionResult> broadcast({
    required TransactionDraft draft,
    required String signedPayload,
  }) async {
    if (!SolanaTestnetBroadcast.enabledNow) {
      return TransactionSubmissionResult(
        id: 'preview-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: previewReference('${draft.unsignedPayload}:$signedPayload'),
        status: TxStatus.preview,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: true,
      );
    }
    SolanaTestnetBroadcast.assertAllowed(
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: _rpcUrl,
    );
    if (signedPayload.trim().isEmpty) {
      throw const SolanaRpcException('Missing locally signed payload.');
    }
    await _recheckExactMessage(draft);
    final signature = await _rpc.sendTransaction(_rpcUrl, signedPayload);
    final suffix = AuvoraQaLocalSolana.isActive ? '' : '?cluster=devnet';
    return TransactionSubmissionResult(
      id: '${chain.key}-$signature',
      hash: signature,
      status: TxStatus.pending,
      explorerUrl: '$explorerBaseUrl$signature$suffix',
      submittedAt: DateTime.now(),
      preview: false,
    );
  }

  @override
  Future<EndpointHealth> ping() async {
    final started = Stopwatch()..start();
    try {
      final healthy = await _rpc.getHealth(_rpcUrl);
      started.stop();
      return EndpointHealth(
        chain: chain,
        endpoint: RpcEndpoints.displayLabel(_rpcUrl),
        latencyMs: started.elapsedMilliseconds,
        state: healthy ? EndpointState.healthy : EndpointState.degraded,
        lastCheckedAt: DateTime.now(),
        failoverCount: healthy ? 0 : 1,
      );
    } catch (_) {
      return EndpointHealth(
        chain: chain,
        endpoint: providerCode,
        latencyMs: 0,
        state: EndpointState.degraded,
        lastCheckedAt: DateTime.now(),
        failoverCount: 1,
      );
    }
  }

  static bool _loopbackRpc(String rpcUrl) {
    final uri = Uri.tryParse(rpcUrl);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host == '127.0.0.1' || host == 'localhost' || host == '::1';
  }

  String get _rpcUrl {
    final urls = RpcEndpoints.urlsFor(chain);
    if (urls.isEmpty)
      throw const SolanaRpcException('No Solana RPC endpoint configured.');
    return urls.first;
  }

  static int _lamports({required String? amountText, required double amount}) {
    final minor = AssetAmount.parseDecimal(
      amountText ?? amount.toString(),
      decimals: AssetAmount.solDecimals,
      maxMinor: AssetAmount.maxInt64,
    );
    return AssetAmount.toInt64(minor);
  }

  Future<void> _recheckExactMessage(TransactionDraft draft) async {
    final genesis = await SolanaQaIdentity.verify(
      rpc: _rpc,
      rpcUrl: _rpcUrl,
      packageName: await SolanaQaIdentity.readInstalledPackageName(),
    );
    final payload = _payload(draft);
    if (payload.genesis != null && payload.genesis != genesis) {
      throw const SolanaRpcException('The validator identity changed. Nothing was signed.');
    }
    if (payload.lastValidBlockHeight != null) {
      final height = await _rpc.getBlockHeight(_rpcUrl);
      if (height > payload.lastValidBlockHeight!) {
        throw const SolanaRpcException('This Solana transfer expired. Review it again.');
      }
    }
    final message = SolanaLocalSigner.buildTransferMessage(
      fromAddress: draft.fromAddress,
      toAddress: draft.toAddress,
      recentBlockhash: payload.blockhash,
      lamports: payload.lamports,
    );
    final fee = await _rpc.getFeeForMessage(_rpcUrl, base64Encode(message));
    if (!solanaFeeIsLive(fee) || '${fee!}' != draft.estimatedFee.feeMinorUnits) {
      throw const SolanaRpcException('The Solana fee changed. Review the transfer again.');
    }
    final balance = await _rpc.getBalance(_rpcUrl, draft.fromAddress);
    if (payload.lamports + fee > balance) {
      throw const SolanaRpcException('The spendable balance cannot cover the amount and fee.');
    }
  }

  static ({int lamports, String blockhash, String? genesis, int? lastValidBlockHeight}) _payload(
    TransactionDraft draft,
  ) {
    final decoded = jsonDecode(draft.unsignedPayload);
    if (decoded is! Map)
      throw const SolanaRpcException('Invalid unsigned Solana payload.');
    final from = decoded['from'];
    final to = decoded['to'];
    final lamports = decoded['lamports'];
    final blockhash = decoded['recentBlockhash'];
    if (from != draft.fromAddress ||
        to != draft.toAddress ||
        lamports is! num ||
        blockhash is! String) {
      throw const SolanaRpcException(
          'Unsigned Solana payload does not match draft.');
    }
    final genesis = decoded['genesisHash'];
    final height = decoded['lastValidBlockHeight'];
    return (
      lamports: lamports.toInt(),
      blockhash: blockhash,
      genesis: genesis is String && genesis.isNotEmpty ? genesis : null,
      lastValidBlockHeight: height is num ? height.toInt() : null,
    );
  }
}
