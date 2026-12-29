import { DEMO_HOLDINGS } from '../dashboard-demo';
import { loadLivePortfolio } from './live-portfolio';
import { createApiClient } from '../api-client';
jest.mock('../api-client', () => ({
  createApiClient: jest.fn(),
  getStoredAccessToken: () => 'synthetic',
}));
jest.mock('../vault/wallet-public-session', () => ({
  ensurePublicSessionFromDeviceVault: () => null,
}));
it('never substitutes a ledger default or report generation time for a chain read', async () => {
  const wallet = { assetChain: 'ETHEREUM', assetSymbol: 'ETH', ledgerBalance: '0' };
  const getWalletEnginePortfolio = jest.fn().mockResolvedValue({
    wallets: [wallet, { ...wallet, chainBalance: '0' }],
    generatedAt: new Date().toISOString(),
  });
  (createApiClient as jest.Mock).mockReturnValue({
    listWatchAddresses: async () => [],
    getWalletEnginePortfolio,
  });
  const result = await loadLivePortfolio();
  expect(result.holdings.map((h) => h.balanceState)).toEqual(['unavailable', 'confirmed']);
  expect(result.generatedAt).toBeNull();
});

describe('live portfolio honesty', () => {
  it('demo holdings remain available as labeled fallback shape', () => {
    expect(DEMO_HOLDINGS.length).toBeGreaterThan(0);
    expect(DEMO_HOLDINGS[0]).toHaveProperty('walletLabel');
    expect(DEMO_HOLDINGS[0]).toHaveProperty('balance');
  });
});
