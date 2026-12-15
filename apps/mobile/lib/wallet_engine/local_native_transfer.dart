import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:web3dart/crypto.dart';

import '../connections/evm_local_signer.dart';
import '../transfer/authorized_transfer_plan.dart';
import '../transfer/signing_authorization.dart';
import 'asset_amount.dart';
import 'evm_json_rpc.dart';
import 'evm_live_fee_quote.dart';
import 'evm_receipt_confirmer.dart';
import 'evm_signed_transaction.dart';
import 'evm_testnet_broadcast.dart';
import 'transfer_intent_store.dart';

/// Native-value transfer on the isolated Anvil chain, recorded in the journal.
///
/// The signed bytes are sent once and are not returned. A recorded intent
/// cannot be broadcast again.
class LocalNativeTransfer {
  LocalNativeTransfer({EvmJsonRpcClient? rpc, EvmLocalSigner? signer})
      : _rpc = rpc ?? EvmJsonRpcClient(),
        _signer = signer ?? const EvmLocalSigner();

  final EvmJsonRpcClient _rpc;
  final EvmLocalSigner _signer;

  /// Disposable Anvil identities only. Mainnet ids 1/56/137 stay refused.
  static const Set<int> approvedIsolatedChainIds = {31337, 97, 80002};

  static void assertIsolated({required String rpcUrl, required int chainId}) {
    if (EvmTestnetBroadcast.mainnetChainIds.contains(chainId) ||
        !approvedIsolatedChainIds.contains(chainId)) {
      throw StateError('Refusing to broadcast outside the local test chain.');
    }
    final host = Uri.tryParse(rpcUrl)?.host.toLowerCase() ?? '';
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError('Refusing to broadcast outside the local test chain.');
    }
  }

  Future<({String hash, BigInt feeWei, TransferIntent intent})> send({
    required TransferIntentStore journal,
    required String intentId,
    required String rpcUrl,
    required int chainId,
    required String mnemonic,
    required String fromAddress,
    required String to,
    required BigInt valueWei,
    required AuthorizedTransferPlan authorization,
    int accountIndex = 0,
    String network = 'ethereum',
    String asset = 'ETH',
  }) async {
    const gasLimit = EvmLiveFeeQuote.nativeTransferGasLimit;
    assertIsolated(rpcUrl: rpcUrl, chainId: chainId);
    if (!DateTime.now().isBefore(authorization.expiresAt)) {
      throw StateError('The approved transfer expired. Nothing was signed.');
    }
    final reportedChain = await _rpc.ethChainId(rpcUrl);
    if (reportedChain != chainId) {
      throw StateError('The connected chain did not match this transfer. Nothing was signed.');
    }
    if (valueWei <= BigInt.zero) {
      throw StateError('Enter an amount greater than zero. Nothing was signed.');
    }
    late String hash;
    late TransferIntent intent;
    await journal.exclusive(() async {
    final existing = await journal.read(intentId);
    if (existing != null && existing.blocksAnotherBroadcast) {
      throw StateError('This transfer is already recorded. It was not submitted again.');
    }
    final chainNonce = await _rpc.ethGetTransactionCount(rpcUrl, fromAddress);
    final nonce = TransferIntentStore.reserveNonce(
      chainNonce: chainNonce,
      walletAddress: fromAddress,
      blockchainIdentity: 'chain:$chainId',
      records: await journal.all(),
    );
    final gasPrice = await _rpc.ethGasPrice(rpcUrl);
    final estimated = await _rpc.ethEstimateGas(rpcUrl, {
      'from': fromAddress,
      'to': to,
      'value': '0x${valueWei.toRadixString(16)}',
    });
    if (estimated <= 0 || estimated > gasLimit) {
      throw StateError('The network could not price this transfer. Nothing was signed.');
    }
    final quotedFee = gasPrice * BigInt.from(gasLimit);
    final spendable = await _rpc.ethGetBalance(rpcUrl, fromAddress);
    if (spendable < valueWei + quotedFee) {
      throw StateError('The spendable balance is not enough. Nothing was signed.');
    }
    requireSigningAuthorization(
      authorization: authorization,
      now: DateTime.now(),
      accountAddress: fromAddress,
      recipient: to,
      amountMinor: valueWei,
      amountDecimals: AssetAmount.evmNativeDecimals,
      chainIdentity: 'chain:$chainId',
      asset: asset,
      contract: '',
      feeKey: '$gasPrice:$gasLimit',
      evmAddresses: true,
    );
    intent = await journal.save(
      TransferIntent(
        intentId: intentId,
        walletAddress: fromAddress,
        network: network,
        asset: asset,
        destination: to,
        amountMinor: valueWei.toString(),
        feeMinor: quotedFee.toString(),
        feeLive: true,
        state: TransferIntentState.signed,
        networkIdentity: 'chain:$chainId',
        blockchainIdentity: 'chain:$chainId',
        sequence: nonce,
        updatedAt: DateTime.now(),
      ),
    );
    final freshGas = await _rpc.ethGasPrice(rpcUrl);
    if (freshGas != gasPrice) {
      throw StateError('The approved fee does not match this transfer. Nothing was signed.');
    }
    requireSigningAuthorization(
      authorization: authorization,
      now: DateTime.now(),
      accountAddress: fromAddress,
      recipient: to,
      amountMinor: valueWei,
      amountDecimals: AssetAmount.evmNativeDecimals,
      chainIdentity: 'chain:$chainId',
      asset: asset,
      contract: '',
      feeKey: '$freshGas:$gasLimit',
      evmAddresses: true,
    );
    final signed = _signer.signLegacyNativeTransfer(
      mnemonic: mnemonic,
      fromAddress: fromAddress,
      to: to,
      valueWei: valueWei,
      nonce: nonce,
      gasPriceWei: gasPrice,
      chainId: chainId,
      gasLimit: gasLimit,
      accountIndex: accountIndex,
    );
    requireSignedLegacyTransfer(
      signed: signed,
      chainId: chainId,
      to: to,
      valueWei: valueWei,
      gasPriceWei: gasPrice,
      gasLimit: gasLimit,
      data: Uint8List(0),
    );
    final localHash = '0x${hex.encode(keccak256(signed))}';
    intent = await journal.save(
      intent.copyWith(
        state: TransferIntentState.submitting,
        chainReference: localHash,
        updatedAt: DateTime.now(),
      ),
    );
    try {
      hash = await _rpc.ethSendRawTransaction(rpcUrl, '0x${hex.encode(signed)}');
    } catch (_) {
      await journal.save(
        intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
      );
      throw StateError('The transfer outcome is uncertain. It was not submitted again.');
    }
    if (hash.toLowerCase() != localHash) {
      await journal.save(
        intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
      );
      throw StateError('The network identifier did not match this transfer. It was not submitted again.');
    }
    intent = await journal.save(
      intent.copyWith(
        state: TransferIntentState.submitted,
        chainReference: hash,
        updatedAt: DateTime.now(),
      ),
    );
    });
    final EvmTransactionReceipt receipt;
    try {
      receipt = await _confirmedReceipt(rpcUrl, hash);
    } on StateError catch (error) {
      final failed = error.message.contains('failed on chain');
      await journal.save(
        intent.copyWith(
          state: failed ? TransferIntentState.failed : TransferIntentState.unknown,
          updatedAt: DateTime.now(),
        ),
      );
      rethrow;
    }
    final feeWei = receipt.gasUsed * receipt.effectiveGasPrice;
    intent = await journal.save(
      intent.copyWith(
        state: TransferIntentState.confirmed,
        feeMinor: feeWei.toString(),
        feeLive: true,
        updatedAt: DateTime.now(),
      ),
    );
    return (hash: hash, feeWei: feeWei, intent: intent);
  }

  Future<EvmTransactionReceipt> _confirmedReceipt(String rpcUrl, String hash) async {
    for (var attempt = 0; attempt < 20; attempt++) {
      final raw = await _rpc.ethGetTransactionReceiptRaw(rpcUrl, hash);
      if (raw != null) {
        final receipt = EvmReceiptConfirmer.parseReceipt(raw, expectedHash: hash);
        if (receipt == null) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          continue;
        }
        if (!receipt.success) {
          throw StateError('The local transfer failed on chain. It was not submitted again.');
        }
        final head = await _rpc.ethBlockNumber(rpcUrl);
        if (EvmReceiptConfirmer.hasConfirmationDepth(receiptBlock: receipt.blockNumber, headBlock: head)) {
          return receipt;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    throw StateError('The transfer outcome is uncertain. It was not submitted again.');
  }
}
