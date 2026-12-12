import 'dart:convert';
import 'dart:io';

import 'package:auvora_wallet/connections/solana_local_signer.dart';
import 'package:auvora_wallet/wallet_engine/solana_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/solana_receipt_confirmer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Live Local Solana QA transfer using abandon…about only (never the user key).
void main() {
  final rpc = Platform.environment['AUVORA_SOLANA_RPC'] ?? 'http://127.0.0.1:8899';
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

  test('deterministic sign + broadcast + confirm on local validator', () async {
    final client = HttpClient();
    bool validatorReachable = false;
    try {
      final healthReq = await client.getUrl(Uri.parse('$rpc/health'));
      final healthRes = await healthReq.close().timeout(const Duration(seconds: 3));
      if (healthRes.statusCode == 200) {
        validatorReachable = true;
      }
    } catch (_) {
      // not reachable
    } finally {
      client.close(force: true);
    }

    if (!validatorReachable) {
      if (Platform.environment['AUVORA_REQUIRE_SOLANA'] == 'true') {
        fail('The isolated Solana validator was required and was not reachable at $rpc');
      }
      markTestSkipped('Local Solana validator is not reachable at $rpc');
      return;
    }

    final rpcClient = SolanaJsonRpcClient();
    const signer = SolanaLocalSigner();
    const preservedRecipient = 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk';
    const preservedSender = 'AVnGybWvqoQXuqYMTNo2s6y25miLnDMpmRh4a1msEFC';
    final from = signer.addressFromMnemonic(mnemonic, accountIndex: 4);
    final to = signer.addressFromMnemonic(mnemonic, accountIndex: 5);
    if (from == preservedRecipient ||
        from == preservedSender ||
        to == preservedRecipient ||
        to == preservedSender) {
      fail('The disposable Solana accounts overlap the preserved QA wallets. Nothing was sent.');
    }
    const preservedGenesis = 'Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn';
    final genesis = await rpcClient.getGenesisHash(rpc);
    if (genesis == preservedGenesis) {
      fail('Refusing to broadcast on the preserved QA ledger. Nothing was sent.');
    }
    final preservedBefore = await rpcClient.getBalance(rpc, preservedRecipient);
    final senderBefore = await rpcClient.getBalance(rpc, preservedSender);

    Future<void> fund(String address, int lamports) async {
      if (await rpcClient.getBalance(rpc, address) > 0) return;
      await rpcClient.requestAirdrop(rpc, address, lamports);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (await rpcClient.getBalance(rpc, address) > 0) return;
      }
      fail('The isolated faucet did not fund a disposable account. Nothing was sent.');
    }

    await fund(from, 2000000000);
    await fund(to, 1000000000);

    final latest = await rpcClient.getLatestBlockhash(rpc);
    expect(latest.blockhash.length, greaterThan(30));

    const lamports = 100000; // 0.0001 SOL — recipient already rent-funded above
    final message = SolanaLocalSigner.buildTransferMessage(
      fromAddress: from,
      toAddress: to,
      recentBlockhash: latest.blockhash,
      lamports: lamports,
    );
    final fee = await rpcClient.getFeeForMessage(rpc, base64Encode(message));
    expect(fee, isNotNull);
    expect(fee!, greaterThan(0));

    final signed = signer.signSystemTransfer(
      mnemonic: mnemonic,
      expectedFromAddress: from,
      toAddress: to,
      lamports: lamports,
      recentBlockhash: latest.blockhash,
      accountIndex: 4,
    );
    final signature = await rpcClient.sendTransaction(rpc, signed);
    expect(SolanaReceiptConfirmer.isLiveSolanaSignature(signature), isTrue);

    SolanaTransactionReceipt? receipt;
    for (var i = 0; i < 45; i++) {
      final statuses = await rpcClient.getSignatureStatuses(rpc, [signature]);
      final status = statuses.isEmpty ? null : statuses.first;
      if (status != null && status['err'] != null) {
        fail('transaction failed on-chain: ${status['err']}');
      }
      final conf = status?['confirmationStatus'];
      final confNum = (status?['confirmations'] as num?)?.toInt() ?? 0;
      final slot = (status?['slot'] as num?)?.toInt() ?? 0;
      if (conf == 'processed' || conf == 'confirmed' || conf == 'finalized' || confNum > 0 || slot > 0) {
        receipt = SolanaTransactionReceipt(
          success: true,
          slot: slot,
          feeLamports: fee,
          feeNative: fee / 1000000000,
        );
        break;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (receipt == null) {
      fail('The signature was submitted but the validator did not confirm it. It was not submitted again.');
    }
    expect(receipt, isNotNull);
    expect(receipt.success, isTrue);
    expect(receipt.slot, greaterThan(0));
    expect(await rpcClient.getBalance(rpc, preservedRecipient), preservedBefore);
    expect(await rpcClient.getBalance(rpc, preservedSender), senderBefore);
    // ignore: avoid_print
    print('SOLANA_QA_SIG=$signature feeLamports=${receipt.feeLamports} slot=${receipt.slot}');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
