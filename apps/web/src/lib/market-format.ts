// Preserve the provider's decimal digits, including sub-cent prices.
export function formatQuote(raw: unknown, percent = false): string {
  if (
    typeof raw !== 'string' ||
    !/^-?\d+(?:\.\d+)?(?:e[+-]?\d+)?$/i.test(raw) ||
    !Number.isFinite(Number(raw))
  )
    return '—';
  if (!percent && Number(raw) <= 0) return '—';
  if (/e/i.test(raw)) return percent ? raw + '%' : '$' + raw;
  const [integer = '', fraction = ''] = raw.split('.');
  const digits = fraction.replace(/0+$/, '').padEnd(2, '0');
  const formatted = integer.replace(/\B(?=(\d{3})+(?!\d))/g, ',') + '.' + digits;
  return percent ? formatted + '%' : '$' + formatted;
}
