import { METADATA_IDS, metadataPresentation, quoteIdentity } from './coingecko.provider';

describe('CoinGecko metadata ids', () => {
  it('includes tether and does not treat it as a native price symbol', () => {
    expect(METADATA_IDS.USDT).toBe('tether');
    expect(METADATA_IDS.USDC).toBe('usd-coin');
    expect(METADATA_IDS.POL).toBe('polygon-ecosystem-token');
    expect(METADATA_IDS.BTC).toBe('bitcoin');
    expect(METADATA_IDS.DOGE).toBeUndefined();
  });

  it('records stablecoin decimals instead of the native 8-decimal snapshot', () => {
    expect(metadataPresentation('USDT')).toEqual({ tokenType: 'TOKEN', decimals: 6 });
    expect(metadataPresentation('USDC')).toEqual({ tokenType: 'TOKEN', decimals: 6 });
    expect(metadataPresentation('POL')).toEqual({ tokenType: 'NATIVE', decimals: 18 });
    expect(metadataPresentation('BTC')).toEqual({ tokenType: 'NATIVE', decimals: 8 });
  });

  it('keeps native POL separate from the Ethereum POL token', () => {
    expect(quoteIdentity('POL', 'POLYGON')).toEqual({
      id: 'polygon-ecosystem-token',
      contractAddress: null,
    });
    expect(quoteIdentity('POL', 'ETHEREUM')?.contractAddress).toBe(
      '0x455e53cbb86018ac2b8092fdcd39d8444affc3f6',
    );
    expect(quoteIdentity('USDT', 'ETHEREUM')?.contractAddress).toBe(
      '0xdac17f958d2ee523a2206206994597c13d831ec7',
    );
    expect(quoteIdentity('USDC', 'ETHEREUM')?.id).toBe('usd-coin');
    expect(quoteIdentity('USDT', 'BITCOIN')).toBeNull();
    expect(quoteIdentity('ETH', 'BITCOIN')).toBeNull();
  });
});
