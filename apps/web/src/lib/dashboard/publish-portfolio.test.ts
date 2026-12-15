import type { Holding } from '../dashboard-demo';
import { mergePricedHoldings, publishPortfolio } from './publish-portfolio';

function holding(partial: Partial<Holding> & Pick<Holding, 'id' | 'symbol'>): Holding {
  return {
    name: partial.symbol,
    network: 'Ethereum',
    balance: 0,
    priceUsd: 0,
    valueUsd: 0,
    change24hPct: 0,
    allocationPct: 0,
    walletId: partial.id,
    walletLabel: partial.symbol,
    ...partial,
  };
}

const demoBtc = holding({
  id: 'demo-btc',
  symbol: 'BTC',
  balance: 0.15,
  priceUsd: 80000,
  valueUsd: 12000,
});

describe('publishPortfolio', () => {
  it('drops demonstration holdings for a signed-in customer', () => {
    const published = publishPortfolio({
      signedIn: true,
      portfolioState: 'demo',
      holdings: [demoBtc],
      generatedAt: '2026-12-14T00:00:00.000Z',
    });
    expect(published.holdings).toEqual([]);
    expect(published.state).toBe('unavailable');
    expect(published.generatedAt).toBeNull();
    expect(published.showCompleteTotal).toBe(false);
  });

  it('keeps an unavailable portfolio distinct from a confirmed empty one', () => {
    const published = publishPortfolio({
      signedIn: true,
      portfolioState: 'unavailable',
      holdings: [],
      generatedAt: null,
    });
    expect(published.state).toBe('unavailable');
    expect(published.showCompleteTotal).toBe(false);
  });

  it('shows a complete total only after every positive balance has a price', () => {
    const partial = publishPortfolio({
      signedIn: true,
      portfolioState: 'live',
      holdings: [
        holding({ id: 'eth', symbol: 'ETH', balance: 1, priceUsd: 2000, valueUsd: 2000 }),
        holding({ id: 'trx', symbol: 'TRX', balance: 10, priceUsd: 0, valueUsd: 0 }),
      ],
      generatedAt: '2026-12-14T12:00:00.000Z',
    });
    expect(partial.valuation).toBe('partial');
    expect(partial.showCompleteTotal).toBe(false);
    expect(partial.generatedAt).toBe('2026-12-14T12:00:00.000Z');

    const zeros = publishPortfolio({
      signedIn: true,
      portfolioState: 'live',
      holdings: [holding({ id: 'eth', symbol: 'ETH', balance: 0 })],
      generatedAt: '2026-12-14T12:00:00.000Z',
    });
    expect(zeros.showCompleteTotal).toBe(true);
  });
});

describe('mergePricedHoldings', () => {
  it('does not republish demonstration rows after a signed-in price refresh', () => {
    const priced = mergePricedHoldings({
      signedIn: true,
      base: [],
      priced: [demoBtc],
      requestToken: 'session-a',
      currentToken: 'session-a',
    });
    expect(priced).toEqual([]);
  });

  it('drops a price response that belongs to a previous session', async () => {
    let release: () => void = () => undefined;
    const delayed = new Promise<Holding[]>((resolve) => {
      release = () => resolve([demoBtc]);
    });
    const currentToken = 'session-b';
    const requestToken = 'session-a';
    const pending = delayed.then((rows) =>
      mergePricedHoldings({
        signedIn: true,
        base: [holding({ id: 'eth', symbol: 'ETH', balance: 1 })],
        priced: rows,
        requestToken,
        currentToken,
      }),
    );
    release();
    await expect(pending).resolves.toBeNull();
  });
});
