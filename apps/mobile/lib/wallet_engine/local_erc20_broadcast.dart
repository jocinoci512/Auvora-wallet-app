import 'package:convert/convert.dart';

import '../connections/evm_local_signer.dart';
import 'evm_json_rpc.dart';
import 'evm_testnet_broadcast.dart';
import 'token_transfer.dart';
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

  Future<String> send({
    required String rpcUrl,
    required int chainId,
    required String contract,
    required String mnemonic,
    required String fromAddress,
    required String to,
    required BigInt amountMinor,
  }) async {
    assertIsolated(rpcUrl: rpcUrl, chainId: chainId, contract: contract);
    final nonce = await _rpc.ethGetTransactionCount(rpcUrl, fromAddress);
    final gasPrice = await _rpc.ethGasPrice(rpcUrl);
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
    );
    return _rpc.ethSendRawTransaction(rpcUrl, '0x${hex.encode(signed)}');
  }
}
