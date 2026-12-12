import 'package:convert/convert.dart';
import 'package:web3dart/crypto.dart';

import '../connections/evm_local_signer.dart';
import 'evm_json_rpc.dart';
import 'evm_receipt_confirmer.dart';
import 'evm_testnet_broadcast.dart';
import 'token_transfer.dart';
import 'transfer_intent_store.dart';
import 'verified_token_catalog.dart';

/// Broadcasts an ERC-20 transfer only to the local Anvil chain.
///
/// Official catalog contracts are refused. Mainnet chain ids and public RPC
/// hosts are refused. The signed bytes are sent once and are not returned.
class LocalErc20Broadcast {
  LocalErc20Broadcast({EvmJsonRpcClient? rpc, EvmLocalSigner? signer})
      : _rpc = rpc ?? EvmJsonRpcClient(),
        _signer = signer ?? const EvmLocalSigner();

  final EvmJsonRpcClient _rpc;
  final EvmLocalSigner _signer;

  static void assertIsolated({
    required String rpcUrl,
    required int chainId,
    required String contract,
  }) {
    if (EvmTestnetBroadcast.mainnetChainIds.contains(chainId) || chainId != 31337) {
      throw StateError('Refusing to broadcast a token outside the local test chain.');
    }
    final host = Uri.tryParse(rpcUrl)?.host.toLowerCase() ?? '';
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError('Refusing to broadcast a token outside the local test chain.');
    }
    final normalized = contract.toLowerCase().replaceFirst(RegExp(r'^0x'), '');
    for (final token in VerifiedTokenCatalog.tokens) {
      final official = token.contractOrMint.toLowerCase().replaceFirst(RegExp(r'^0x'), '');
      if (official.isNotEmpty && official == normalized) {
        throw StateError('Refusing an official token contract. Nothing was broadcast.');
      }
    }
  }

  Future<({String hash, BigInt feeWei, TransferIntent intent})> send({
    required TransferIntentStore journal,
    required String intentId,
    required String rpcUrl,
    required int chainId,
    required String contract,
    required String mnemonic,
    required String fromAddress,
    required String to,
    required BigInt amountMinor,
  }) async {
    assertIsolated(rpcUrl: rpcUrl, chainId: chainId, contract: contract);
    final reportedChain = await _rpc.ethChainId(rpcUrl);
    if (reportedChain != chainId) {
      throw StateError('The connected chain did not match this transfer. Nothing was signed.');
    }
    if (amountMinor <= BigInt.zero) {
      throw StateError('Enter an amount greater than zero. Nothing was signed.');
    }
    final existing = await journal.read(intentId);
    if (existing != null && existing.blocksAnotherBroadcast) {
      throw StateError('This transfer is already recorded. It was not submitted again.');
    }
    final nonce = await _rpc.ethGetTransactionCount(rpcUrl, fromAddress);
    final gasPrice = await _rpc.ethGasPrice(rpcUrl);
    const gasLimit = 100000;
    var intent = await journal.save(
      TransferIntent(
        intentId: intentId,
        walletAddress: fromAddress,
        network: 'ethereum',
        asset: 'TEST',
        destination: to,
        amountMinor: amountMinor.toString(),
        feeMinor: (gasPrice * BigInt.from(gasLimit)).toString(),
        feeLive: true,
        state: TransferIntentState.signed,
        networkIdentity: contract,
        updatedAt: DateTime.now(),
      ),
    );
    final calldata = OfficialTokenTransfer.erc20TransferCalldata(
      recipient: to,
      amountMinor: amountMinor,
    );
    final signed = _signer.signLegacyContractTransfer(
      mnemonic: mnemonic,
      fromAddress: fromAddress,
      contract: contract,
      calldataHex: calldata,
      nonce: nonce,
      gasPriceWei: gasPrice,
      chainId: chainId,
      gasLimit: gasLimit,
    );
    final localHash = '0x${hex.encode(keccak256(signed))}';
    intent = await journal.save(
      intent.copyWith(
        state: TransferIntentState.submitting,
        chainReference: localHash,
        updatedAt: DateTime.now(),
      ),
    );
    final String hash;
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
      intent.copyWith(state: TransferIntentState.submitted, updatedAt: DateTime.now()),
    );
    EvmTransactionReceipt? receipt;
    for (var attempt = 0; attempt < 8 && receipt == null; attempt++) {
      final raw = await _rpc.ethGetTransactionReceiptRaw(rpcUrl, hash);
      if (raw != null) {
        final parsed = EvmReceiptConfirmer.parseReceipt(raw, expectedHash: hash);
        if (parsed != null && !parsed.success) {
          await journal.save(
            intent.copyWith(state: TransferIntentState.failed, updatedAt: DateTime.now()),
          );
          throw StateError('The local transfer failed on chain. It was not submitted again.');
        }
        receipt = parsed;
      }
      if (receipt == null) await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    if (receipt == null) {
      await journal.save(
        intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now()),
      );
      throw StateError('The transfer outcome is uncertain. It was not submitted again.');
    }
    intent = await journal.save(
      intent.copyWith(
        state: TransferIntentState.confirmed,
        feeMinor: receipt.feeWei.toString(),
        feeLive: true,
        updatedAt: DateTime.now(),
      ),
    );
    return (hash: hash, feeWei: receipt.feeWei, intent: intent);
  }
}
