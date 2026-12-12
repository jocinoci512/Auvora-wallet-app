import { METADATA_IDS } from './coingecko.provider';

describe('CoinGecko metadata ids', () => {
  it('includes tether and does not treat it as a native price symbol', () => {
    expect(METADATA_IDS.USDT).toBe('tether');
    expect(METADATA_IDS.USDC).toBe('usd-coin');
    expect(METADATA_IDS.POL).toBe('polygon-ecosystem-token');
    expect(METADATA_IDS.BTC).toBe('bitcoin');
    expect(METADATA_IDS.DOGE).toBeUndefined();
  });
});
