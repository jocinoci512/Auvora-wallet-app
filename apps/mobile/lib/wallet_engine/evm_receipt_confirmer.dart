import 'dart:async';

import '../release/auvora_qa_local_evm.dart';
import '../release/release_config.dart';
import '../portfolio/models.dart';
import 'evm_json_rpc.dart';
import 'evm_live_fee_quote.dart';
import 'evm_testnet_broadcast.dart';
import 'models.dart' show ChainId, ChainIdMeta;

/// Parsed EVM transaction receipt — never includes raw signed bytes.
class EvmTransactionReceipt {
  const EvmTransactionReceipt({
    required this.success,
    required this.blockNumber,
    required this.gasUsed,
    required this.effectiveGasPrice,
    required this.feeWei,
    required this.feeNative,
  });

  final bool success;
  final int blockNumber;
  final BigInt gasUsed;
  final BigInt effectiveGasPrice;
  final BigInt feeWei;
  final double feeNative;

  String get feeAssetLabel => EvmLiveFeeQuote.nativeAssetLabel;
}

/// Bounded receipt polling for live EVM broadcasts.
class EvmReceiptConfirmer {
  EvmReceiptConfirmer({EvmJsonRpcClient? rpc}) : _rpc = rpc ?? EvmJsonRpcClient();

  final EvmJsonRpcClient _rpc;

  static final RegExp _quantity = RegExp(r'^0x[0-9a-fA-F]+$');
  static final RegExp _txHash = RegExp(r'^0x[0-9a-fA-F]{64}$');

  static EvmTransactionReceipt? parseReceipt(
    Map<String, dynamic> raw, {
    String? expectedHash,
  }) {
    final statusRaw = raw['status'];
    if (statusRaw is! String) return null;
    final statusHex = statusRaw.toLowerCase();
    // A missing or non-standard status is uncertain. Only 0x1 is success.
    if (statusHex != '0x1' && statusHex != '0x0') return null;
    final hashRaw = raw['transactionHash'];
    if (expectedHash != null) {
      if (hashRaw is! String || hashRaw.toLowerCase() != expectedHash.toLowerCase()) return null;
      if (!_txHash.hasMatch(hashRaw)) return null;
    } else if (hashRaw != null && (hashRaw is! String || !_txHash.hasMatch(hashRaw))) {
      return null;
    }
    final success = statusHex == '0x1';
    final blockHex = raw['blockNumber'];
    final gasHex = raw['gasUsed'];
    final priceRaw = raw['effectiveGasPrice'] ?? raw['gasPrice'];
    if (blockHex is! String || gasHex is! String || priceRaw is! String) return null;
    if (!_quantity.hasMatch(blockHex) || !_quantity.hasMatch(gasHex) || !_quantity.hasMatch(priceRaw)) {
      return null;
    }
    final BigInt block;
    final BigInt gasUsed;
    final BigInt effectiveGasPrice;
    try {
      block = EvmAmountCodec.parseHexQuantity(blockHex);
      gasUsed = EvmAmountCodec.parseHexQuantity(gasHex);
      effectiveGasPrice = EvmAmountCodec.parseHexQuantity(priceRaw);
    } on FormatException {
      return null;
    }
    if (gasUsed <= BigInt.zero || block.isNegative || effectiveGasPrice.isNegative) return null;
    final blockNumber = block.toInt();
    final feeWei = gasUsed * effectiveGasPrice;
    return EvmTransactionReceipt(
      success: success,
      blockNumber: blockNumber,
      gasUsed: gasUsed,
      effectiveGasPrice: effectiveGasPrice,
      feeWei: feeWei,
      feeNative: EvmAmountCodec.weiToEth(feeWei),
    );
  }

  Future<EvmTransactionReceipt?> _fetchReceipt(String rpcUrl, String txHash) async {
    final raw = await _rpc.ethGetTransactionReceiptRaw(rpcUrl, txHash);
    if (raw == null) return null;
    return parseReceipt(raw, expectedHash: txHash);
  }

  /// A mined receipt is not treated as final until another block is built on it.
  static bool hasConfirmationDepth({
    required int receiptBlock,
    required int headBlock,
  }) =>
      headBlock > receiptBlock;

  /// Restart reconciliation uses the same depth rule as live polling.
  static EvmTransactionReceipt? confirmedAtHead(
    EvmTransactionReceipt? receipt, {
    required int headBlock,
  }) {
    if (receipt == null) return null;
    if (!hasConfirmationDepth(receiptBlock: receipt.blockNumber, headBlock: headBlock)) return null;
    return receipt;
  }

  static const Duration pollInterval = Duration(seconds: 2);
  static const Duration pollTimeout = Duration(seconds: 90);
  static const int maxAttempts = 45;

  /// Polls until receipt is available, timeout, or [isCancelled] returns true.
  Future<EvmTransactionReceipt?> pollUntilFinal({
    required ChainId chain,
    required String txHash,
    bool Function()? isCancelled,
  }) async {
    if (!_isolatedReceiptsEnabled) return null;
    final normalized = txHash.trim().toLowerCase();
    if (!RegExp(r'^0x[a-f0-9]{64}$').hasMatch(normalized)) return null;

    final rpcUrl = await _rpc.resolveLiveTestnetRpc(chain: chain);
    final deadline = DateTime.now().add(pollTimeout);
    var attempts = 0;

    while (DateTime.now().isBefore(deadline) && attempts < maxAttempts) {
      if (isCancelled?.call() == true) return null;
      attempts++;
      try {
        final receipt = await _fetchReceipt(rpcUrl, normalized);
        if (receipt != null) {
          final accepted = confirmedAtHead(
            receipt,
            headBlock: await _rpc.ethBlockNumber(rpcUrl),
          );
          if (accepted != null) return accepted;
        }
      } catch (_) {
        // Transient RPC — keep polling until timeout.
      }
      await Future<void>.delayed(pollInterval);
    }
    return null;
  }

  /// Single-shot receipt fetch (repair / resume on app start).
  Future<EvmTransactionReceipt?> fetchReceipt({
    required ChainId chain,
    required String txHash,
  }) async {
    if (!_isolatedReceiptsEnabled) return null;
    final normalized = txHash.trim().toLowerCase();
    if (!RegExp(r'^0x[a-f0-9]{64}$').hasMatch(normalized)) return null;
    try {
      final rpcUrl = await _rpc.resolveLiveTestnetRpc(chain: chain);
      final receipt = await _fetchReceipt(rpcUrl, normalized);
      if (receipt == null) return null;
      return confirmedAtHead(receipt, headBlock: await _rpc.ethBlockNumber(rpcUrl));
    } catch (_) {
      return null;
    }
  }

  static bool get _isolatedReceiptsEnabled =>
      (EvmTestnetBroadcast.enabledNow || AuvoraQaLocalEvm.isActive) &&
      ReleaseConfig.canBroadcastTestnet &&
      !ReleaseConfig.liveBroadcastEnabled;

  static bool isLiveEvmTxHash(String hash) =>
      RegExp(r'^0x[a-fA-F0-9]{64}$').hasMatch(hash.trim());

  static ChainId chainForNetwork(AssetNetwork network) {
    if (network == AssetNetwork.ethereum && AuvoraQaLocalEvm.isActive) {
      return ChainId.ethereum;
    }
    return ChainIdMeta.fromAssetNetwork(network);
  }
}
