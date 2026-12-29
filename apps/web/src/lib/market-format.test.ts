import { formatQuote } from './market-format';
import { displayFiat } from './portfolio/balance-reading';
it('keeps small prices, precision and genuine zero change', () => {
  expect(formatQuote('0.00000001500')).toBe('$0.000000015');
  expect(formatQuote('12345.600')).toBe('$12,345.60');
  expect(formatQuote('0', true)).toBe('0.00%');
  for (const raw of [null, '', '0', '-1', 'NaN', 'Infinity']) expect(formatQuote(raw)).toBe('—');
});
it('distinguishes a confirmed zero from unpriced and unavailable balances', () => {
  const base = { balance: 0, valueUsd: 0, format: String, balanceState: 'confirmed' };
  expect(displayFiat(base)).toBe('0');
  expect(displayFiat({ ...base, balance: 1 })).toBe('—');
  expect(displayFiat({ ...base, balanceState: 'unavailable' })).toBe('—');
});
