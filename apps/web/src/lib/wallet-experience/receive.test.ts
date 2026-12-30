import { receiveNetworks, receiveSelection } from './receive';

describe('companion network preview', () => {
  it.each([null, 'sol', 'unknown'])(
    'keeps deferred and unknown selections unavailable (%s)',
    (asset) => {
      expect(receiveSelection(asset)).toEqual({ asset: 'ETH', network: 'ethereum' });
      expect(receiveNetworks.map((n) => n.id)).not.toContain('solana');
    },
  );
  it('resolves Polygon aliases and supported tokens', () => {
    expect(receiveSelection('pol')).toEqual({ asset: 'MATIC', network: 'polygon' });
    expect(receiveSelection('MATIC')).toEqual(receiveSelection('POL'));
    expect(receiveSelection('usdt')).toEqual({ asset: 'USDT', network: 'ethereum' });
  });
});
