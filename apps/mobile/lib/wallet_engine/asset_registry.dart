import 'models.dart';
import '../release/network_env.dart';
import 'verified_token_catalog.dart';

class AssetRegistry {
  AssetRegistry() : _assets = {
    for (final asset in _defaultAssets) asset.id: asset,
  };

  final Map<String, AssetDefinition> _assets;

  static final _defaultAssets = [
    const AssetDefinition(
      id: 'btc',
      symbol: 'BTC',
      displayName: 'Bitcoin',
      decimals: 8,
      networks: [ChainId.bitcoin],
      iconKey: 'btc',
    ),
    const AssetDefinition(
      id: 'eth',
      symbol: 'ETH',
      displayName: 'Ethereum',
      decimals: 18,
      networks: [ChainId.ethereum],
      iconKey: 'eth',
    ),
    const AssetDefinition(
      id: 'sol',
      symbol: 'SOL',
      displayName: 'Solana',
      decimals: 9,
      networks: [ChainId.solana],
      iconKey: 'sol',
    ),
    const AssetDefinition(
      id: 'bnb',
      symbol: 'BNB',
      displayName: 'BNB',
      decimals: 18,
      networks: [ChainId.bnbSmartChain],
      iconKey: 'bnb',
    ),
    const AssetDefinition(
      id: 'trx',
      symbol: 'TRX',
      displayName: 'Tron',
      decimals: 6,
      networks: [ChainId.tron],
      iconKey: 'trx',
    ),
    const AssetDefinition(
      id: 'pol',
      symbol: 'POL',
      displayName: 'Polygon',
      decimals: 18,
      networks: [ChainId.polygon],
      iconKey: 'pol',
    ),
    const AssetDefinition(
      id: 'avax',
      symbol: 'AVAX',
      displayName: 'Avalanche',
      decimals: 18,
      networks: [ChainId.ethereum],
      contractAddress: 'preview-avax',
      iconKey: 'avax',
      previewOnly: true,
    ),
    for (final token in VerifiedTokenCatalog.tokens)
      if (_chainFor(token.network) != null)
        AssetDefinition(
          id: token.id,
          symbol: token.symbol,
          displayName: '${token.name} (${token.standard})',
          decimals: token.decimals,
          networks: [_chainFor(token.network)!],
          contractAddress: token.contractOrMint,
          iconKey: token.symbol.toLowerCase(),
          isStable: true,
        ),
  ];

  List<AssetDefinition> get all => _assets.values.toList(growable: false);

  AssetDefinition? byId(String id) => _assets[id];

  String holdingId(AssetDefinition asset, ChainId chain) =>
      '${asset.id}:${chain.key}:${AuvoraNetworkEnv.current.name}';

  List<AssetDefinition> forChain(ChainId chain) => all
      .where((asset) => !asset.previewOnly && asset.networks.contains(chain))
      .toList(growable: false);

  static ChainId? _chainFor(String network) => switch (network) {
        'ethereum' => ChainId.ethereum,
        'solana' => ChainId.solana,
        'bnbSmartChain' => ChainId.bnbSmartChain,
        'tron' => ChainId.tron,
        'polygon' => ChainId.polygon,
        _ => null,
      };

  AssetDefinition? bySymbolOnChain(String symbol, ChainId chain) {
    final upper = symbol.toUpperCase();
    for (final asset in all) {
      if (asset.symbol == upper && asset.networks.contains(chain)) return asset;
    }
    return null;
  }
}
