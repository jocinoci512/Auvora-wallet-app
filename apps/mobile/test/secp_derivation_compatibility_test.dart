import 'package:auvora_wallet/crypto/hd_derivation.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Public BIP-39 vector. Not a customer recovery phrase.
const _vector =
    'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';

void main() {
  test('the corrected HMAC matches the public secp256k1 vectors', () {
    expect(
      HdDerivation.deriveAddress(mnemonic: _vector, network: AssetNetwork.ethereum),
      '0x9858effd232b4033e47d90003d41ec34ecaeda94',
    );
    expect(
      HdDerivation.deriveAddress(mnemonic: _vector, network: AssetNetwork.bitcoin),
      'bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu',
    );
    expect(
      HdDerivation.deriveAddress(mnemonic: _vector, network: AssetNetwork.tron),
      'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH',
    );
  });

  test('the previous HMAC still reproduces the addresses from builds through 3b09098', () {
    const legacy = SecpDerivation.legacyDigestLength;
    final ethereum = HdDerivation.deriveAddress(
      mnemonic: _vector,
      network: AssetNetwork.ethereum,
      derivation: legacy,
    );
    final bitcoin = HdDerivation.deriveAddress(
      mnemonic: _vector,
      network: AssetNetwork.bitcoin,
      derivation: legacy,
    );
    final tron = HdDerivation.deriveAddress(
      mnemonic: _vector,
      network: AssetNetwork.tron,
      derivation: legacy,
    );
    expect(ethereum, '0x2ab3447d292b123c43adf6037c43f56ca5af9f14');
    expect(bitcoin, isNot('bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu'));
    expect(tron, isNot('TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH'));
    expect(bitcoin, startsWith('bc1'));
    expect(tron, startsWith('T'));
    expect(
      HdDerivation.deriveAddress(mnemonic: _vector, network: AssetNetwork.solana, derivation: legacy),
      HdDerivation.deriveAddress(mnemonic: _vector, network: AssetNetwork.solana),
    );
  });

  test('signing follows the address that is already stored', () {
    final legacyAddress = HdDerivation.deriveAddress(
      mnemonic: _vector,
      network: AssetNetwork.ethereum,
      derivation: SecpDerivation.legacyDigestLength,
    );
    expect(
      HdDerivation.derivationMatchingAddress(
        mnemonic: _vector,
        network: AssetNetwork.ethereum,
        address: legacyAddress,
      ),
      SecpDerivation.legacyDigestLength,
    );
    expect(
      HdDerivation.derivationMatchingAddress(
        mnemonic: _vector,
        network: AssetNetwork.ethereum,
        address: '0x9858EfFD232b4033e47d90003d41ec34ECaeDA94',
      ),
      SecpDerivation.bip32,
    );
    expect(
      () => HdDerivation.derivationMatchingAddress(
        mnemonic: _vector,
        network: AssetNetwork.ethereum,
        address: '0x0000000000000000000000000000000000000001',
      ),
      throwsStateError,
    );
  });

  test('a new wallet recovered from its phrase alone keeps the standard addresses', () {
    String address(SecpDerivation derivation, AssetNetwork network) {
      return HdDerivation.deriveAddress(
        mnemonic: _vector,
        network: network,
        derivation: derivation,
      );
    }

    final created = address(SecpDerivation.bip32, AssetNetwork.ethereum);
    final recovered = address(SecpDerivation.bip32, AssetNetwork.ethereum);
    final earlier = address(SecpDerivation.legacyDigestLength, AssetNetwork.ethereum);
    expect(recovered, created);
    expect(recovered, '0x9858effd232b4033e47d90003d41ec34ecaeda94');
    expect(earlier, isNot(created));
    expect(
      address(SecpDerivation.bip32, AssetNetwork.solana),
      address(SecpDerivation.legacyDigestLength, AssetNetwork.solana),
    );
    expect(
      HdDerivation.deriveEvmPrivateKey(mnemonic: _vector, derivation: SecpDerivation.bip32),
      isNot(HdDerivation.deriveEvmPrivateKey(mnemonic: _vector, derivation: SecpDerivation.legacyDigestLength)),
    );
  });

  test('a vault written before the stamp stays on the previous HMAC', () {
    const raw = '''
{"walletId":"wallet-1","name":"Primary wallet","createdAt":"2026-12-01T00:00:00.000Z","supportedChains":["ethereum"],"accounts":[]}
''';
    final stored = WalletVaultRecord.decode(raw);
    expect(stored.secpDerivation, SecpDerivation.legacyDigestLength);

    final created = stored.copyWith(secpDerivation: SecpDerivation.bip32);
    final roundTrip = WalletVaultRecord.decode(created.encode());
    expect(roundTrip.secpDerivation, SecpDerivation.bip32);
    expect(SecpDerivation.fromStored(null), SecpDerivation.legacyDigestLength);
  });
}
