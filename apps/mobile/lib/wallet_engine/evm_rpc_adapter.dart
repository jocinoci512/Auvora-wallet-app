import 'package:convert/convert.dart';

import '../connections/evm_local_signer.dart';
import '../crypto/wallet_crypto.dart';
import '../portfolio/models.dart';
import '../release/auvora_qa_local_erc20.dart';
import '../release/auvora_qa_local_evm.dart';
import '../release/network_env.dart';
import '../release/release_config.dart';
import 'blockchain_adapter.dart';
import 'evm_json_rpc.dart';
import 'evm_live_fee_quote.dart';
import 'evm_testnet_broadcast.dart';
import 'models.dart';
import 'rpc_endpoints.dart';
import 'token_balance.dart';

/// Live EVM adapter: native balances via `eth_getBalance` (Sepolia / Amoy / BSC Testnet
/// when [AuvoraNetworkEnv.isTestnet]). Does not invent preview amounts.
///
/// Verified ERC-20 and BEP-20 balances use `balanceOf`. An unavailable read throws
/// [RpcBalanceException] so sync does not write a confirmed zero.
class EvmRpcBlockchainAdapter implements BlockchainAdapter {
  EvmRpcBlockchainAdapter({
    required this.chain,
    required this.providerCode,
    required this.explorerBaseUrl,
    EvmJsonRpcClient? rpcClient,
  }) : _rpc = rpcClient ?? EvmJsonRpcClient();

  @override
  final ChainId chain;

  @override
  final String providerCode;

  final String explorerBaseUrl;
  final EvmJsonRpcClient _rpc;

  int get expectedChainId => EvmJsonRpcClient.expectedChainId(chain);

  @override
  WalletAddressRecord deriveAddress({
    required String mnemonic,
    required int accountIndex,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) {
    final network = chain.assetNetwork;
    final path = WalletCrypto.derivationPathFor(network, accountIndex: accountIndex);
    return WalletAddressRecord(
      chain: chain,
      address: WalletCrypto.deriveAddressForNetwork(
        mnemonic,
        network,
        index: accountIndex,
        derivation: secpDerivation,
      ),
      derivationPath: path,
      label: AuvoraNetworkEnv.displayName(network),
    );
  }

  @override
  Future<double> getBalance({
    required WalletAddressRecord address,
    required String assetSymbol,
  }) async {
    if (assetSymbol.toUpperCase() != chain.nativeTicker.toUpperCase()) {
      final localToken = AuvoraQaLocalErc20.lookup(
        network: chain.assetNetwork,
        ticker: assetSymbol,
      );
      if (localToken != null) {
        final minor = await _rpc.getTokenBalance(
          chain: chain,
          holder: address.address,
          contract: localToken.contract,
        );
        return double.parse(formatTokenUnits(minor, localToken.decimals));
      }
      final token = verifiedEvmToken(chainKey: _catalogChain(chain), symbol: assetSymbol);
      if (token == null || token.contractOrMint.startsWith('preview-')) {
        throw RpcBalanceException(
          'Token balance RPC not available for $assetSymbol on ${chain.key}',
          chainId: expectedChainId,
        );
      }
      final minor = await _rpc.getTokenBalance(
        chain: chain,
        holder: address.address,
        contract: token.contractOrMint,
      );
      return double.parse(formatTokenUnits(minor, token.decimals));
    }
    final result = await _rpc.getNativeBalanceWei(
      chain: chain,
      address: address.address,
    );
    return EvmAmountCodec.weiToEth(result.wei);
  }

  @override
  Future<List<PortfolioTx>> getHistory({
    required WalletAddressRecord address,
  }) async {
    // History indexing not wired for live RPC yet — empty is honest (not fake preview txs).
    return const [];
  }

  @override
  Future<TransactionFeeEstimate> estimateFee({
    required WalletAddressRecord from,
    required String assetSymbol,
    required double amount,
    String? toAddress,
  }) async {
    if (EvmTestnetBroadcast.enabledNow) {
      try {
        final rpcUrl = await _rpc.resolveLiveTestnetRpc(chain: chain);
        final gasPrice = await _rpc.ethGasPrice(rpcUrl);
        final quote = EvmLiveFeeQuote.fromGasPrice(
          gasPriceWei: gasPrice,
          gasLimit: EvmLiveFeeQuote.gasLimitForSymbol(assetSymbol),
        );
        return TransactionFeeEstimate(
          networkFee: quote.feeNative,
          networkFeeAsset: quote.feeAssetLabel,
          // Local QA fee has no monetary value — do not invent a USD sticker.
          networkFeeUsd: AuvoraQaLocalEvm.isActive ? 0 : quote.feeNative * 0,
          arrivalLabel: 'Usually 1–3 minutes',
          explorerBaseUrl: explorerBaseUrl,
          gasPriceWei: quote.gasPriceWei,
          gasLimit: quote.gasLimit,
          isLive: true,
        );
      } catch (_) {
        // Fall through — caller must treat static fallback as non-live.
      }
    }
    return switch (chain) {
      ChainId.bnbSmartChain => TransactionFeeEstimate(
          networkFee: 0.0003,
          networkFeeAsset: 'BNB',
          networkFeeUsd: 0.05,
          arrivalLabel: 'Usually under a minute',
          explorerBaseUrl: explorerBaseUrl,
        ),
      ChainId.polygon => TransactionFeeEstimate(
          networkFee: 0.02,
          networkFeeAsset: 'POL',
          networkFeeUsd: 0.01,
          arrivalLabel: 'Usually under 2 minutes',
          explorerBaseUrl: explorerBaseUrl,
        ),
      _ => TransactionFeeEstimate(
          networkFee: 0.0012,
          networkFeeAsset: AuvoraQaLocalEvm.isActive ? 'QA ETH' : 'ETH',
          networkFeeUsd: AuvoraQaLocalEvm.isActive ? 0 : 0.5,
          arrivalLabel: 'Usually 1–3 minutes',
          explorerBaseUrl: explorerBaseUrl,
          isLive: false,
        ),
    };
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
    final minor = EvmAmountCodec.weiFromDecimal(amountText ?? amount.toString());
    if (minor <= BigInt.zero) {
      throw ArgumentError('Enter an amount greater than zero.');
    }
    final fee = await estimateFee(from: from, assetSymbol: assetSymbol, amount: amount);
    if (EvmTestnetBroadcast.enabledNow && !fee.isLive) {
      throw ArgumentError('A live network fee is not available. Nothing was signed.');
    }
    return TransactionDraft(
      chain: chain,
      fromAddress: from.address,
      toAddress: toAddress,
      assetSymbol: assetSymbol,
      amount: amount,
      memo: memo,
      estimatedFee: fee,
      unsignedPayload: 'evm:${chain.key}:${from.address}:$toAddress:$assetSymbol:$minor',
      amountMinor: minor,
    );
  }

  @override
  Future<String> signTransaction({
    required TransactionDraft draft,
    required String mnemonic,
    SecpDerivation secpDerivation = SecpDerivation.bip32,
  }) async {
    if (!EvmTestnetBroadcast.enabledNow) {
      return 'signed:${WalletCrypto.shortHash('${draft.fromAddress}:${draft.unsignedPayload}')}:local';
    }
    final expected = expectedChainId;
    final rpcUrl = await _rpc.resolveLiveTestnetRpc(chain: chain);
    EvmTestnetBroadcast.assertAllowed(
      chainId: expected,
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: rpcUrl,
    );
    final nonce = await _rpc.ethGetTransactionCount(rpcUrl, draft.fromAddress);
    // Prefer the same gas quote the customer confirmed; refresh only if missing.
    final gasPrice = draft.estimatedFee.gasPriceWei ?? await _rpc.ethGasPrice(rpcUrl);
    final gasLimit = draft.estimatedFee.gasLimit ?? EvmLiveFeeQuote.nativeTransferGasLimit;
    final valueWei = draft.amountMinor ?? EvmAmountCodec.weiFromDecimal(draft.amount.toString());
    if (valueWei <= BigInt.zero) {
      throw ArgumentError('Enter an amount greater than zero.');
    }
    final signed = const EvmLocalSigner().signLegacyNativeTransfer(
      mnemonic: mnemonic,
      fromAddress: draft.fromAddress,
      derivation: secpDerivation,
      to: draft.toAddress,
      valueWei: valueWei,
      nonce: nonce,
      gasPriceWei: gasPrice,
      chainId: expected,
      gasLimit: gasLimit,
    );
    return '0x${hex.encode(signed)}';
  }

  @override
  Future<TransactionSubmissionResult> broadcast({
    required TransactionDraft draft,
    required String signedPayload,
  }) async {
    if (!EvmTestnetBroadcast.enabledNow) {
      return TransactionSubmissionResult(
        id: 'preview-${chain.key}-${DateTime.now().millisecondsSinceEpoch}',
        hash: previewReference('${draft.unsignedPayload}:$signedPayload'),
        status: TxStatus.preview,
        explorerUrl: '',
        submittedAt: DateTime.now(),
        preview: true,
      );
    }
    if (!signedPayload.startsWith('0x') || signedPayload.length < 20) {
      throw RpcBalanceException('Missing locally signed payload. Nothing was broadcast.');
    }
    final expected = expectedChainId;
    final rpcUrl = await _rpc.resolveLiveTestnetRpc(chain: chain);
    EvmTestnetBroadcast.assertAllowed(
      chainId: expected,
      canBroadcastTestnet: ReleaseConfig.canBroadcastTestnet,
      liveBroadcastEnabled: ReleaseConfig.liveBroadcastEnabled,
      isTestnetEnv: AuvoraNetworkEnv.isTestnet,
      rpcUrl: rpcUrl,
    );
    final hash = await _rpc.ethSendRawTransaction(rpcUrl, signedPayload);
    return TransactionSubmissionResult(
      id: '${chain.key}-$hash',
      hash: hash,
      status: TxStatus.pending,
      explorerUrl: '$explorerBaseUrl$hash',
      submittedAt: DateTime.now(),
      preview: false,
    );
  }

  @override
  Future<EndpointHealth> ping() async {
    try {
      final urls = RpcEndpoints.urlsFor(chain);
      if (urls.isEmpty) {
        throw RpcBalanceException('No RPC endpoints');
      }
      final id = await _rpc.ethChainId(urls.first);
      final ok = id == expectedChainId;
      return EndpointHealth(
        chain: chain,
        endpoint: RpcEndpoints.displayLabel(urls.first),
        latencyMs: 120,
        state: ok ? EndpointState.healthy : EndpointState.degraded,
        lastCheckedAt: DateTime.now(),
        failoverCount: ok ? 0 : 1,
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

  String _catalogChain(ChainId id) => switch (id) {
        ChainId.ethereum => 'ethereum',
        ChainId.bnbSmartChain => 'bnbSmartChain',
        ChainId.polygon => 'polygon',
        _ => '',
      };
}
