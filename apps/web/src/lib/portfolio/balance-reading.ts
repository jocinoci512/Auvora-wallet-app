export type BalanceReading =
  { state: 'confirmed'; text: string; amount: number } | { state: 'unavailable' };

const DECIMAL = /^-?\d+(\.\d+)?$/;

/**
 * A missing or malformed balance is unavailable.
 * It is not a confirmed zero.
 */
export function interpretBalance(raw: unknown): BalanceReading {
  if (typeof raw === 'number') {
    if (!Number.isFinite(raw)) return { state: 'unavailable' };
    return { state: 'confirmed', text: String(raw), amount: raw };
  }
  if (typeof raw === 'string') {
    const text = raw.trim();
    if (!DECIMAL.test(text)) return { state: 'unavailable' };
    const amount = Number(text);
    if (!Number.isFinite(amount)) return { state: 'unavailable' };
    return { state: 'confirmed', text, amount };
  }
  if (raw && typeof raw === 'object') {
    const row = raw as { balance?: unknown; confirmed?: unknown; amount?: unknown };
    if (row.balance == null && row.confirmed == null && row.amount == null) {
      return { state: 'unavailable' };
    }
    return interpretBalance(row.balance ?? row.confirmed ?? row.amount);
  }
  return { state: 'unavailable' };
}

export function isConfirmedHolding(holding: { balanceState?: string }): boolean {
  return holding.balanceState !== 'unavailable';
}

function formatConfirmedQuantity(balance: number): string {
  if (!Number.isFinite(balance)) return 'Unavailable';
  return new Intl.NumberFormat('en-US', {
    maximumFractionDigits: 18,
    useGrouping: false,
  }).format(balance);
}

/**
 * A null balance text is not a zero. Only an explicit confirmed or cached
 * decimal is shown as a quantity.
 */
export function displayQuantity(holding: {
  balance: number;
  balanceState?: 'confirmed' | 'unavailable' | 'cached' | string;
  balanceText?: string | null;
  symbol: string;
}): string {
  if (holding.balanceState === 'unavailable') return 'Unavailable';
  const text = holding.balanceText;
  if (text == null || text.trim() === '') {
    if (holding.balanceState === 'confirmed' || holding.balanceState === 'cached') {
      return 'Unavailable';
    }
    return `${formatConfirmedQuantity(holding.balance)} ${holding.symbol}`;
  }
  const suffix = holding.balanceState === 'cached' ? ' · cached' : '';
  return `${text} ${holding.symbol}${suffix}`;
}

export function displayFiat(holding: {
  balance?: number;
  balanceState?: string;
  valueUsd: number;
  format: (amount: number) => string;
}): string {
  if (holding.balanceState === 'unavailable') return '—';
  if (holding.balanceState === 'confirmed' && holding.balance === 0) return holding.format(0);
  if (!(holding.valueUsd > 0)) return '—';
  return holding.format(holding.valueUsd);
}
