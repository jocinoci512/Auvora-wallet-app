import { METADATA_IDS, metadataPresentation } from './coingecko.provider';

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
});
