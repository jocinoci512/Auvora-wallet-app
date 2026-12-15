import 'dart:convert';
import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:web3dart/crypto.dart';

import '../connections/evm_local_signer.dart';
import '../transfer/authorized_transfer_plan.dart';
import '../transfer/signing_authorization.dart';
import 'evm_json_rpc.dart';
import 'evm_live_fee_quote.dart';
import 'evm_signed_transaction.dart';
import 'evm_receipt_confirmer.dart';
import 'evm_testnet_broadcast.dart';
import 'local_native_transfer.dart';
import 'token_balance.dart';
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
    if (EvmTestnetBroadcast.mainnetChainIds.contains(chainId) ||
        !LocalNativeTransfer.approvedIsolatedChainIds.contains(chainId)) {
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
    required int decimals,
    required AuthorizedTransferPlan authorization,
    int accountIndex = 0,
    String network = 'ethereum',
    String asset = 'TEST',
  }) async {
    assertIsolated(rpcUrl: rpcUrl, chainId: chainId, contract: contract);
    if (!DateTime.now().isBefore(authorization.expiresAt)) {
      throw StateError('The approved transfer expired. Nothing was signed.');
    }
    final approvedFee = EvmLiveFeeQuote.parseFeeKey(authorization.feeKey);
    final reportedChain = await _rpc.ethChainId(rpcUrl);
    if (reportedChain != chainId) {
      throw StateError('The connected chain did not match this transfer. Nothing was signed.');
    }
    if (amountMinor <= BigInt.zero) {
      throw StateError('Enter an amount greater than zero. Nothing was signed.');
    }
    late String hash;
    late TransferIntent intent;
    await journal.exclusive(() async {
    final existing = await journal.read(intentId);
    if (existing != null && existing.blocksAnotherBroadcast) {
      throw StateError('This transfer is already recorded. It was not submitted again.');
    }
    final calldata = OfficialTokenTransfer.erc20TransferCalldata(
      recipient: to,
      amountMinor: amountMinor,
    );
    final nonce = TransferIntentStore.reserveNonce(
      chainNonce: await _rpc.ethGetTransactionCount(rpcUrl, fromAddress),
      walletAddress: fromAddress,
      blockchainIdentity: 'chain:$chainId',
      records: await journal.all(),
    );
    final gasPrice = await _rpc.ethGasPrice(rpcUrl);
    if (gasPrice != approvedFee.gasPrice) {
      throw StateError('The approved fee does not match this transfer. Nothing was signed.');
    }
    final estimated = await _rpc.ethEstimateGas(rpcUrl, {
      'from': fromAddress,
      'to': contract,
      'data': calldata,
    });
    final gasLimit = approvedFee.gasLimit;
    if (estimated <= 0 || estimated > gasLimit || gasLimit > EvmLiveFeeQuote.tokenTransferGasLimit) {
      throw StateError('The network could not price this token transfer. Nothing was signed.');
    }
    final quotedFee = gasPrice * BigInt.from(gasLimit);
    final spendable = await _rpc.ethGetBalance(rpcUrl, fromAddress);
    if (spendable < quotedFee) {
      throw StateError('The native fee balance is not enough. Nothing was signed.');
    }
    final tokenBalance = decodeUint256(
      await _rpc.ethCall(rpcUrl, {
        'to': contract,
        'data': erc20BalanceOfCalldata(fromAddress),
      }),
    );
    if (tokenBalance < amountMinor) {
      throw StateError('The token balance is not enough. Nothing was signed.');
    }
    var intentDraft = await journal.save(
      TransferIntent(
        intentId: intentId,
        walletAddress: fromAddress,
        network: network,
        asset: asset,
        destination: to,
        amountMinor: amountMinor.toString(),
        feeMinor: quotedFee.toString(),
        feeLive: true,
        state: TransferIntentState.signed,
        networkIdentity: contract,
        blockchainIdentity: 'chain:$chainId',
        sequence: nonce,
        updatedAt: DateTime.now(),
      ),
    );
    intent = intentDraft;
    final freshGas = await _rpc.ethGasPrice(rpcUrl);
    if (freshGas != gasPrice) {
      throw StateError('The approved fee does not match this transfer. Nothing was signed.');
    }
    requireSigningAuthorization(
      authorization: authorization,
      now: DateTime.now(),
      accountAddress: fromAddress,
      recipient: to,
      amountMinor: amountMinor,
      amountDecimals: decimals,
      chainIdentity: 'chain:$chainId',
      asset: asset,
      contract: contract,
      feeKey: '$freshGas:$gasLimit',
      evmAddresses: true,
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
      accountIndex: accountIndex,
    );
    final dataBody = calldata.trim().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
    requireSignedLegacyTransfer(
      signed: signed,
      chainId: chainId,
      to: contract,
      valueWei: BigInt.zero,
      gasPriceWei: gasPrice,
      gasLimit: gasLimit,
      data: Uint8List.fromList(hex.decode(dataBody)),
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
      intent.copyWith(state: TransferIntentState.submitted, updatedAt: DateTime.now()),
    );
    });
    EvmTransactionReceipt? receipt;
    for (var attempt = 0; attempt < 20 && receipt == null; attempt++) {
      final raw = await _rpc.ethGetTransactionReceiptRaw(rpcUrl, hash);
      if (raw != null) {
        final parsed = EvmReceiptConfirmer.parseReceipt(raw, expectedHash: hash);
        if (parsed != null && !parsed.success) {
          await journal.save(
            intent.copyWith(state: TransferIntentState.failed, updatedAt: DateTime.now()),
          );
          throw StateError('The local transfer failed on chain. It was not submitted again.');
        }
        final head = await _rpc.ethBlockNumber(rpcUrl);
        if (parsed != null &&
            EvmReceiptConfirmer.hasConfirmationDepth(receiptBlock: parsed.blockNumber, headBlock: head) &&
            _transferEventMatches(raw, contract: contract, from: fromAddress, to: to, amount: amountMinor)) {
          receipt = parsed;
        }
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

  bool _transferEventMatches(
    Map<String, dynamic> raw, {
    required String contract,
    required String from,
    required String to,
    required BigInt amount,
  }) {
    final logs = raw['logs'];
    if (logs is! List) return false;
    final topic = '0x${hex.encode(keccak256(utf8.encode('Transfer(address,address,uint256)')))}';
    String word(Object? value) {
      final text = value.toString().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
      return text.length < 40 ? '' : text.substring(text.length - 40);
    }
    final contractBody = contract.toLowerCase().replaceFirst(RegExp(r'^0x'), '');
    for (final log in logs) {
      if (log is! Map) continue;
      if (word(log['address']) != contractBody) continue;
      final topics = log['topics'];
      if (topics is! List || topics.length < 3) continue;
      if (topics.first.toString().toLowerCase() != topic) continue;
      if (word(topics[1]) != word(from) || word(topics[2]) != word(to)) continue;
      final data = log['data']?.toString().toLowerCase() ?? '';
      if (!RegExp(r'^0x[0-9a-f]+$').hasMatch(data)) continue;
      if (BigInt.parse(data.substring(2), radix: 16) == amount) return true;
    }
    return false;
  }
}
