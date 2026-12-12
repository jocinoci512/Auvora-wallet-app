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
}
