import 'package:auvora_wallet/wallet_engine/evm_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:auvora_wallet/wallet_engine/rpc_endpoints.dart';
import 'package:auvora_wallet/wallet_engine/solana_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/token_balance.dart';
import 'package:auvora_wallet/wallet_engine/verified_token_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TRC20 balanceOf encodes the owner and decodes a non-zero balance', () {
    final parameter = tronBalanceOfParameter('T9yD14Nj9j7xAB4dbGeiX9h8unkKHxuWwb');
    expect(parameter.length, 64);
    expect(parameter.startsWith('41'), isFalse);
    expect(decodeUint256('0x0'), BigInt.zero);
    expect(decodeUint256('5f5e100'), BigInt.from(100000000));
    expect(formatTokenUnits(BigInt.from(100000000), 6), '100');
  });

  test('SPL balances sum one mint and reject a different mint', () {
    const mint = 'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB';
    final result = {
      'value': [
        _account(mint, '100'),
        _account(mint, '25'),
      ],
    };
    expect(splMintBalance(rpcResult: result, mint: mint), BigInt.from(125));
    expect(splMintBalance(rpcResult: {'value': []}, mint: mint), BigInt.zero);
    expect(
      () => splMintBalance(
        rpcResult: {
          'value': [_account('EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v', '5')],
        },
        mint: mint,
      ),
      throwsFormatException,
    );
  });

  test('a labeled Solana mainnet token read is allowed and a mainnet broadcast is refused', () async {
    const mainnet = 'https://api.mainnet-beta.solana.com';
    expect(RpcEndpoints.looksLikeMainnetUrl(mainnet), isTrue);
    final client = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        expect(url, mainnet);
        expect(method, 'getTokenAccountsByOwner');
        return {'value': <Object?>[]};
      },
    );
    final result = await client.getTokenAccountsByOwner(
      mainnet,
      'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk',
      'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB',
    );
    expect(result, {'value': <Object?>[]});
    final broadcast = SolanaJsonRpcClient(caller: (url, method, params) async => 'sig');
    expect(
      broadcast.sendTransaction(mainnet, 'AQID'),
      throwsA(isA<SolanaRpcException>()),
    );
  });

  test('an EVM token balance uses the checked chain and contract call', () async {
    final usdt = VerifiedTokenCatalog.tokens.singleWhere((token) => token.id == 'usdt-ethereum');
    final bsc = VerifiedTokenCatalog.tokens.singleWhere((token) => token.id == 'usdt-bsc');
    expect(bsc.decimals, 18);
    expect(usdt.decimals, 6);
    final client = EvmJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'eth_chainId') return '0x1';
        if (method == 'eth_call') {
          final call = params.first as Map;
          expect(call['to'], usdt.contractOrMint);
          expect(call['data'], startsWith('0x70a08231'));
          return '0x16e360';
        }
        throw StateError(method);
      },
    );
    final minor = await client.getTokenBalance(
      chain: ChainId.ethereum,
      holder: '0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045',
      contract: usdt.contractOrMint,
    );
    expect(minor, BigInt.from(1500000));
    expect(formatTokenUnits(minor, usdt.decimals), '1.5');

    final wrongChain = EvmJsonRpcClient(
      caller: (url, method, params) async => method == 'eth_chainId' ? '0x89' : '0x0',
    );
    expect(
      wrongChain.getTokenBalance(
        chain: ChainId.ethereum,
        holder: '0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045',
        contract: usdt.contractOrMint,
      ),
      throwsA(isA<RpcBalanceException>()),
    );
  });
}

Map<String, Object?> _account(String mint, String amount) => {
      'account': {
        'owner': splTokenProgramId,
        'data': {
          'parsed': {
            'info': {
              'mint': mint,
              'tokenAmount': {'amount': amount, 'decimals': 6},
            },
          },
        },
      },
    };
