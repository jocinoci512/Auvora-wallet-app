/// Documented stablecoin identities. None of these are sendable yet.
///
/// Contract and mint values are the commonly published issuer or peg
/// identifiers. They are recorded here so later balance work does not invent
/// a contract from a ticker. `transferReady` stays false until a network
/// acceptance test passes. A bridged or pegged token is not described as
/// issuer-native.
class VerifiedTokenIdentity {
  const VerifiedTokenIdentity({
    required this.id,
    required this.symbol,
    required this.name,
    required this.network,
    required this.standard,
    required this.contractOrMint,
    required this.decimals,
    required this.feeAsset,
    required this.issuer,
    required this.issuerNative,
    required this.peggedOrBridged,
  });

  final String id;
  final String symbol;
  final String name;
  final String network;
  final String standard;
  final String contractOrMint;
  final int decimals;
  final String feeAsset;
  final String issuer;
  final bool issuerNative;
  final bool peggedOrBridged;

  /// No token transfer path is enabled in this milestone.
  bool get transferReady => false;
}

abstract final class VerifiedTokenCatalog {
  static const tokens = <VerifiedTokenIdentity>[
    VerifiedTokenIdentity(
      id: 'usdt-ethereum',
      symbol: 'USDT',
      name: 'Tether',
      network: 'ethereum',
      standard: 'ERC20',
      contractOrMint: '0xdAC17F958D2ee523a2206206994597C13D831ec7',
      decimals: 6,
      feeAsset: 'ETH',
      issuer: 'Tether',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdt-tron',
      symbol: 'USDT',
      name: 'Tether',
      network: 'tron',
      standard: 'TRC20',
      contractOrMint: 'TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t',
      decimals: 6,
      feeAsset: 'TRX',
      issuer: 'Tether',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdt-bsc',
      symbol: 'USDT',
      name: 'Binance-Peg Tether',
      network: 'bnbSmartChain',
      standard: 'BEP20',
      contractOrMint: '0x55d398326f99059fF775485246999027B3197955',
      decimals: 18,
      feeAsset: 'BNB',
      issuer: 'Binance',
      issuerNative: false,
      peggedOrBridged: true,
    ),
    VerifiedTokenIdentity(
      id: 'usdt-solana',
      symbol: 'USDT',
      name: 'Tether',
      network: 'solana',
      standard: 'SPL',
      contractOrMint: 'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB',
      decimals: 6,
      feeAsset: 'SOL',
      issuer: 'Tether',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdt-polygon',
      symbol: 'USDT',
      name: 'Tether',
      network: 'polygon',
      standard: 'ERC20',
      contractOrMint: '0xc2132D05D31c914a87C6611C10748AEb04B58e8F',
      decimals: 6,
      feeAsset: 'POL',
      issuer: 'Tether',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdc-ethereum',
      symbol: 'USDC',
      name: 'USD Coin',
      network: 'ethereum',
      standard: 'ERC20',
      contractOrMint: '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48',
      decimals: 6,
      feeAsset: 'ETH',
      issuer: 'Circle',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdc-solana',
      symbol: 'USDC',
      name: 'USD Coin',
      network: 'solana',
      standard: 'SPL',
      contractOrMint: 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v',
      decimals: 6,
      feeAsset: 'SOL',
      issuer: 'Circle',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdc-polygon',
      symbol: 'USDC',
      name: 'USD Coin',
      network: 'polygon',
      standard: 'ERC20',
      contractOrMint: '0x3c499c542cEF5E3811e1192ce70d8cC03d5c3359',
      decimals: 6,
      feeAsset: 'POL',
      issuer: 'Circle',
      issuerNative: true,
      peggedOrBridged: false,
    ),
    VerifiedTokenIdentity(
      id: 'usdc-polygon-bridged',
      symbol: 'USDC.e',
      name: 'Bridged USDC',
      network: 'polygon',
      standard: 'ERC20',
      contractOrMint: '0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174',
      decimals: 6,
      feeAsset: 'POL',
      issuer: 'Polygon bridge',
      issuerNative: false,
      peggedOrBridged: true,
    ),
  ];
}
