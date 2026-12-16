import { networkLabel, resolveNetwork, SUPPORTED_NETWORKS } from './networks';

describe('supported networks', () => {
  it('offers every live chain except Solana', () => {
    expect(SUPPORTED_NETWORKS.filter((n) => n.offered).map((n) => n.label)).toEqual([
      'Bitcoin',
      'Ethereum',
      'BNB Smart Chain',
      'Polygon',
      'Tron',
    ]);
    expect(SUPPORTED_NETWORKS.find((n) => n.id === 'solana')?.offered).toBe(false);
  });

  it('resolves common aliases without inventing chains', () => {
    expect(resolveNetwork('ETH')?.id).toBe('ethereum');
    expect(resolveNetwork('BNB_SMART_CHAIN')?.id).toBe('bnb');
    expect(resolveNetwork('matic')?.label).toBe('Polygon');
    expect(networkLabel('solana')).toBe('Solana');
    expect(resolveNetwork('avalanche')).toBeNull();
  });
});
