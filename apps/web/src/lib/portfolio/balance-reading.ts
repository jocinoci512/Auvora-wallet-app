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
