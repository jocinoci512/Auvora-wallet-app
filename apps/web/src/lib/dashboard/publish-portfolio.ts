import type { Holding } from '../dashboard-demo';
import type { PortfolioDataState } from '../portfolio/live-portfolio';

export type PublishedState = 'demo' | 'live' | 'empty' | 'unavailable';
export type Valuation = 'none' | 'partial' | 'complete';

export type PublishedPortfolio = {
  state: PublishedState;
  holdings: Holding[];
  /** Null when the source did not provide a successful read time. */
  generatedAt: string | null;
  valuation: Valuation;
  /** True only for a complete price, or for balances that were read as zero. */
  showCompleteTotal: boolean;
};

function confirmed(holding: Holding): boolean {
  return holding.balanceState !== 'unavailable';
}

export function classifyValuation(holdings: Holding[]): Valuation {
  if (holdings.some((holding) => !confirmed(holding))) {
    const priced = holdings.filter(
      (holding) =>
        confirmed(holding) && holding.balance > 0 && (holding.priceUsd > 0 || holding.valueUsd > 0),
    );
    return priced.length ? 'partial' : 'none';
  }
  const positive = holdings.filter((holding) => holding.balance > 0);
  if (!positive.length) return holdings.length ? 'complete' : 'none';
  const priced = positive.filter((holding) => holding.priceUsd > 0 || holding.valueUsd > 0);
  if (!priced.length) return 'none';
  if (priced.length < positive.length) return 'partial';
  return 'complete';
}

/**
 * Signed-in customers never receive demonstration holdings.
 * Unavailable stays unavailable. An empty list is not treated as a confirmed zero.
 */
export function publishPortfolio(input: {
  signedIn: boolean;
  portfolioState: PortfolioDataState;
  holdings: Holding[];
  generatedAt: string | null;
}): PublishedPortfolio {
  if (input.signedIn && input.portfolioState === 'demo') {
    return {
      state: 'unavailable',
      holdings: [],
      generatedAt: null,
      valuation: 'none',
      showCompleteTotal: false,
    };
  }
  if (input.portfolioState === 'demo') {
    return {
      state: 'demo',
      holdings: input.holdings,
      generatedAt: null,
      valuation: 'none',
      showCompleteTotal: false,
    };
  }
  if (input.portfolioState === 'unavailable') {
    return {
      state: 'unavailable',
      holdings: [],
      generatedAt: input.generatedAt,
      valuation: 'none',
      showCompleteTotal: false,
    };
  }
  const establishedZero =
    input.holdings.length > 0 &&
    input.holdings.every((holding) => confirmed(holding) && holding.balance === 0);
  const valuation = classifyValuation(input.holdings);
  return {
    state: input.holdings.length === 0 ? 'empty' : 'live',
    holdings: input.holdings,
    generatedAt: input.generatedAt,
    valuation,
    showCompleteTotal: establishedZero || valuation === 'complete',
  };
}

/**
 * A price refresh may update only the holdings already accepted for this session.
 * A changed access token, or a signed-in base that was cleared, drops the response.
 */
export function mergePricedHoldings(input: {
  signedIn: boolean;
  base: Holding[];
  priced: Holding[];
  requestToken: string;
  currentToken: string;
}): Holding[] | null {
  if (input.requestToken !== input.currentToken) return null;
  if (input.signedIn && input.base.length === 0) return [];
  if (input.signedIn && input.priced.length > 0 && input.base.length === 0) return [];
  return input.priced;
}
