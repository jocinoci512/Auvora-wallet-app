import { displayQuantity, interpretBalance } from './balance-reading';
import { interpretActivityPayload } from '../activity/live-activity';
import { publishPortfolio } from '../dashboard/publish-portfolio';
import type { Holding } from '../dashboard-demo';

describe('interpretBalance', () => {
  it('keeps an exact decimal and does not treat a failed read as zero', () => {
    expect(interpretBalance('1.250000')).toEqual({
      state: 'confirmed',
      text: '1.250000',
      amount: 1.25,
    });
    expect(interpretBalance(null).state).toBe('unavailable');
    expect(interpretBalance('not-a-number').state).toBe('unavailable');
    expect(interpretBalance({}).state).toBe('unavailable');
  });

  it('does not show a missing balance text as numeric zero', () => {
    expect(
      displayQuantity({
        balance: 0,
        balanceState: 'unavailable',
        balanceText: null,
        symbol: 'ETH',
      }),
    ).toBe('Unavailable');
    expect(
      displayQuantity({
        balance: 0,
        balanceState: 'confirmed',
        balanceText: '0',
        symbol: 'ETH',
      }),
    ).toBe('0 ETH');
  });
});

describe('interpretActivityPayload', () => {
  it('treats a missing list as unavailable and an empty list as empty', () => {
    expect(interpretActivityPayload({ success: true }).state).toBe('unavailable');
    expect(interpretActivityPayload({ data: { items: [] } }).state).toBe('empty');
    const live = interpretActivityPayload({
      data: {
        items: [
          {
            id: 'tx-1',
            type: 'receive',
            amount: '1.5',
            status: 'confirmed',
            createdAt: '2026-12-14T00:00:00.000Z',
            chain: 'ethereum',
          },
        ],
      },
    });
    expect(live.state).toBe('live');
    expect(live.items[0]).toMatchObject({
      amount: '1.5',
      incoming: true,
      createdAt: '2026-12-14T00:00:00.000Z',
    });
  });
});

describe('unread balances', () => {
  it('does not treat an unread asset as a confirmed zero', () => {
    const unread: Holding = {
      id: 'eth',
      symbol: 'ETH',
      name: 'Ether',
      network: 'Ethereum',
      balance: 0,
      balanceState: 'unavailable',
      priceUsd: 0,
      valueUsd: 0,
      change24hPct: 0,
      allocationPct: 0,
      walletId: 'eth',
      walletLabel: 'Ethereum',
    };
    const published = publishPortfolio({
      signedIn: true,
      portfolioState: 'live',
      holdings: [unread],
      generatedAt: null,
    });
    expect(published.showCompleteTotal).toBe(false);
    expect(published.valuation).not.toBe('complete');
  });
});
