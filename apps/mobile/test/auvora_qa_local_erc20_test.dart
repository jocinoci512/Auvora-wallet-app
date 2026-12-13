import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/release/auvora_qa_local_erc20.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('local test USDT stays off unless the QA contract define is set', () {
    expect(AuvoraQaLocalErc20.isActive, isFalse);
    expect(
      AuvoraQaLocalErc20.forAsset(
        const AssetHolding(
          id: 'usdt',
          name: 'Tether',
          ticker: 'USDT',
          network: AssetNetwork.ethereum,
          balance: 0,
          priceUsd: 1,
          change24hPct: 0,
          color: 0xFF26A17B,
        ),
      ),
      isNull,
    );
    expect(AuvoraQaLocalErc20.officialEthereumUsdt, '0xdac17f958d2ee523a2206206994597c13d831ec7');
  });
}
