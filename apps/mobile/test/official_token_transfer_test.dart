import 'package:auvora_wallet/connections/evm_local_signer.dart';
import 'package:auvora_wallet/connections/tron_local_signer.dart';
import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/wallet_engine/asset_amount.dart';
import 'package:auvora_wallet/wallet_engine/token_transfer.dart';
import 'package:convert/convert.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mnemonic =
      'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
  const evmRecipient = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
  const tronRecipient = 'TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH';

  test('USDT ERC20 uses the official contract, 6 decimals, and transfer calldata', () {
    final prepared = OfficialTokenTransfer.prepare(
      network: AssetNetwork.ethereum,
      symbol: 'USDT',
      recipient: evmRecipient,
      amountText: '1.25',
    );
    expect(prepared.identity.contractOrMint, '0xdAC17F958D2ee523a2206206994597C13D831ec7');
    expect(prepared.identity.decimals, 6);
    expect(prepared.amountMinor, BigInt.from(1250000));
    expect(prepared.mayBroadcast, isFalse);
    expect(prepared.calldata, startsWith('0xa9059cbb'));
    expect(
      prepared.calldata.toLowerCase(),
      contains(evmRecipient.toLowerCase().replaceFirst('0x', '')),
    );
    expect(prepared.calldata, endsWith(BigInt.from(1250000).toRadixString(16).padLeft(64, '0')));
  });

  test('Binance-Peg USDT uses 18 decimals and the BEP20 contract', () {
    final prepared = OfficialTokenTransfer.prepare(
      network: AssetNetwork.bnbSmartChain,
      symbol: 'USDT',
      recipient: evmRecipient,
      amountText: '1',
    );
    expect(prepared.identity.contractOrMint, '0x55d398326f99059fF775485246999027B3197955');
    expect(prepared.identity.decimals, 18);
    expect(prepared.amountMinor, BigInt.from(10).pow(18));
    expect(prepared.mayBroadcast, isFalse);
  });

  test('USDT TRC20 calldata uses the official Tron contract and the recipient', () {
    final prepared = OfficialTokenTransfer.prepare(
      network: AssetNetwork.tron,
      symbol: 'USDT',
      recipient: tronRecipient,
      amountText: '2.5',
    );
    expect(prepared.identity.contractOrMint, 'TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t');
    expect(prepared.amountMinor, BigInt.from(2500000));
    final owner = TronLocalSigner.addressToHex(tronRecipient);
    final raw = TronLocalSigner.serializeRawData(
      TronTransactionData(
        refBlockBytes: '0000',
        refBlockHash: '0000000000000000',
        expirationMs: 1,
        timestampMs: 1,
        ownerAddressHex: owner,
        toAddressHex: owner,
        amountSun: 2500000,
        contractAddressHex: TronLocalSigner.addressToHex(prepared.identity.contractOrMint),
        feeLimitSun: 30000000,
      ),
    );
    final encoded = hex.encode(raw);
    expect(encoded, contains('a9059cbb'));
    expect(encoded, contains(TronLocalSigner.addressToHex(prepared.identity.contractOrMint)));
  });

  test('USDT SPL transfer data is the token program discriminator plus the exact amount', () {
    final prepared = OfficialTokenTransfer.prepare(
      network: AssetNetwork.solana,
      symbol: 'USDT',
      recipient: 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk',
      amountText: '1',
    );
    expect(prepared.identity.contractOrMint, 'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB');
    expect(prepared.calldata, startsWith('03'));
    expect(prepared.amountMinor, BigInt.from(1000000));
  });

  test('a local token signature contains the calldata and refuses mainnet', () {
    final prepared = OfficialTokenTransfer.prepare(
      network: AssetNetwork.ethereum,
      symbol: 'USDC',
      recipient: evmRecipient,
      amountText: '0.5',
    );
    expect(prepared.identity.contractOrMint, '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48');
    expect(prepared.amountMinor, BigInt.from(500000));
    final signed = const EvmLocalSigner().signLegacyContractTransfer(
      mnemonic: mnemonic,
      contract: prepared.identity.contractOrMint,
      calldataHex: prepared.calldata,
      nonce: 0,
      gasPriceWei: BigInt.from(1000000000),
      chainId: 31337,
    );
    expect(hex.encode(signed), contains(prepared.calldata.replaceFirst('0x', '')));
    expect(
      () => const EvmLocalSigner().signLegacyContractTransfer(
        mnemonic: mnemonic,
        contract: prepared.identity.contractOrMint,
        calldataHex: prepared.calldata,
        nonce: 0,
        gasPriceWei: BigInt.one,
        chainId: 1,
      ),
      throwsStateError,
    );
    expect(AssetAmount.parseDecimal('0.5', decimals: 6), BigInt.from(500000));
  });

  test('an unknown token is refused before a transfer is built', () {
    expect(
      OfficialTokenTransfer.identityFor(network: AssetNetwork.ethereum, symbol: 'DOGE'),
      isNull,
    );
    expect(
      () => OfficialTokenTransfer.prepare(
        network: AssetNetwork.ethereum,
        symbol: 'DOGE',
        recipient: evmRecipient,
        amountText: '1',
      ),
      throwsA(isA<TokenTransferException>()),
    );
  });
}
