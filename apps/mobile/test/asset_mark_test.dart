import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/ui/home/home_shared.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('supported assets keep distinct marks and stablecoins are not unknown', () {
    expect(
      assetMarkKind(id: 'btc', ticker: 'BTC', network: AssetNetwork.bitcoin),
      'btc',
    );
    expect(
      assetMarkKind(id: 'usdt-tron', ticker: 'USDT', network: AssetNetwork.tron),
      'usdt',
    );
    expect(
      assetMarkKind(id: 'usdt-ethereum', ticker: 'USDT', network: AssetNetwork.ethereum),
      'usdt',
    );
    expect(
      assetMarkKind(id: 'usdc-polygon-bridged', ticker: 'USDC.e', network: AssetNetwork.polygon),
      'usdc',
    );
    expect(
      assetMarkKind(id: 'usdc-solana', ticker: 'USDC', network: AssetNetwork.solana),
      'usdc',
    );
    expect(
      assetMarkKind(id: 'mystery', ticker: 'XYZ', network: AssetNetwork.ethereum),
      'unknown',
    );
  });

  test('unavailable networks are named and a local test chain is not called a confirmed balance', () {
    expect(
      unavailableNetworksMessage(['tron', 'polygon']),
      'Tron and Polygon could not update. Last known balances stay visible, and an unconfirmed balance is not shown as zero.',
    );
    expect(
      unavailableNetworksMessage(['solana'], localTestSolana: true),
      'Local test Solana is not connected. It has no real monetary value.',
    );
    expect(
      unavailableNetworksMessage(['bitcoin', 'solana'], localTestSolana: true),
      contains('Bitcoin could not update'),
    );
  });
}
