import 'package:auvora_wallet/release/auvora_qa_local_solana.dart';
import 'package:auvora_wallet/wallet_engine/solana_json_rpc.dart';
import 'package:auvora_wallet/wallet_engine/solana_rpc_adapter.dart';
import 'package:auvora_wallet/wallet_engine/solana_testnet_broadcast.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a quoted Solana fee is live only when the validator returns one', () async {
    final rpc = SolanaJsonRpcClient(
      caller: (url, method, params) async {
        if (method == 'getLatestBlockhash') {
          return {
            'value': {
              'blockhash': '11111111111111111111111111111111',
              'lastValidBlockHeight': 9,
            },
          };
        }
        if (method == 'getFeeForMessage') return {'value': 5000};
        fail('Unexpected $method');
      },
    );
    final adapter = SolanaRpcBlockchainAdapter(
      providerCode: 'quote',
      explorerBaseUrl: 'http://127.0.0.1:8898/tx/',
      rpcClient: rpc,
    );
    final missing = await adapter.quoteLiveLocalFee(
      fromAddress: 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk',
      toAddress: '',
      amount: 0.001,
      amountText: '0.001',
    );
    expect(missing.isLive, isFalse);

    final quote = await adapter.quoteLiveLocalFee(
      fromAddress: 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk',
      toAddress: '5P2eQoLncuFMjAmNNF4PspnAXYNaDSE2t1gb5os76Svw',
      amount: 0.001,
      amountText: '0.001',
    );
    const qaBuild = bool.fromEnvironment('AUVORA_QA_APP');
    final liveLane = SolanaTestnetBroadcast.enabledNow && AuvoraQaLocalSolana.isActive;
    if (qaBuild) expect(liveLane, isTrue);
    expect(quote.isLive, liveLane);
    if (liveLane) {
      expect(quote.feeMinorUnits, '5000');
      expect(quote.networkFee, 0.000005);
    }
  });
}
