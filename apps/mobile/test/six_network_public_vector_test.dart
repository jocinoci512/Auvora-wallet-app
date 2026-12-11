import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Public BIP-39 test vector. This is not a customer recovery phrase.
const _vector =
    'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

void main() {
  test('the public vector derives one address on each of the six networks', () {
    final addresses = {
      for (final network in const [
        AssetNetwork.bitcoin,
        AssetNetwork.ethereum,
        AssetNetwork.tron,
        AssetNetwork.bnbSmartChain,
        AssetNetwork.solana,
        AssetNetwork.polygon,
      ])
        network: HdDerivation.deriveAddress(mnemonic: _vector, network: network),
    };

    expect(addresses[AssetNetwork.solana], 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk');
    expect(
      addresses[AssetNetwork.ethereum]!.toLowerCase(),
      '0x9858effd232b4033e47d90003d41ec34ecaeda94',
    );
    expect(addresses[AssetNetwork.bitcoin], startsWith('bc1'));
    expect(addresses[AssetNetwork.ethereum], addresses[AssetNetwork.bnbSmartChain]);
    expect(addresses[AssetNetwork.ethereum], addresses[AssetNetwork.polygon]);
    expect(addresses[AssetNetwork.ethereum], startsWith('0x'));
    expect(addresses[AssetNetwork.ethereum]!.length, 42);
    expect(addresses[AssetNetwork.bitcoin], 'bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu');
    expect(addresses[AssetNetwork.tron], 'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH');
    expect(addresses[AssetNetwork.tron]!.length, 34);
    expect(addresses.values.toSet(), hasLength(4));
  });
}
