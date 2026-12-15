import { displayQuantity, interpretBalance } from './balance-reading';
import { interpretActivityPayload, sessionStillOwnsRequest } from '../activity/live-activity';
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
      direction: 'receive',
      status: 'confirmed',
      network: 'Ethereum',
      createdAt: '2026-12-14T00:00:00.000Z',
      assetSymbol: null,
    });
  });

  it('does not invent status, network, asset, or send direction', () => {
    const live = interpretActivityPayload({
      data: {
        items: [
          {
            id: 'tx-2',
            title: 'Sent USDT on Ethereum',
            amount: '4',
            createdAt: '2026-12-14T00:00:00.000Z',
          },
        ],
      },
    });
    expect(live.items[0]).toMatchObject({
      status: 'unknown',
      statusLabel: 'Unavailable',
      network: null,
      assetSymbol: null,
      direction: 'unknown',
      incoming: null,
    });
  });

  it('keeps an explicit token contract separate from the chain name', () => {
    const live = interpretActivityPayload({
      data: {
        items: [
          {
            id: 'tx-3',
            direction: 'OUTGOING',
            status: 'MEMPOOL',
            chain: 'TRON',
            amount: '10',
            feeAmount: '1',
            metadata: { assetSymbol: 'USDT', contractAddress: 'TContract' },
          },
        ],
      },
    });
    expect(live.items[0]).toMatchObject({
      direction: 'send',
      incoming: false,
      status: 'pending',
      network: 'Tron',
      assetSymbol: 'USDT',
      contractAddress: 'TContract',
      fee: '1',
    });
  });
});

describe('sessionStillOwnsRequest', () => {
  it('drops a parsed transaction after logout or an account switch', () => {
    expect(sessionStillOwnsRequest('account-a', 'account-a')).toBe(true);
    expect(sessionStillOwnsRequest('account-a', 'account-b')).toBe(false);
    expect(sessionStillOwnsRequest('account-a', null)).toBe(false);
    expect(sessionStillOwnsRequest('', 'account-a')).toBe(false);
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
