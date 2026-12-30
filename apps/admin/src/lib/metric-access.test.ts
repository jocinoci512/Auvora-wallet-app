import { AuvoraClientError } from '@auvora/sdk';
import { isRestrictedMetric } from './metric-access';

describe('dashboard access messages', () => {
  it('recognizes forbidden responses from both clients', () => {
    expect(isRestrictedMetric(new AuvoraClientError('Forbidden', 403))).toBe(true);
    expect(isRestrictedMetric(Object.assign(new Error('Forbidden'), { status: 403 }))).toBe(true);
  });

  it.each([401, 404, 500, 503, 504])('does not label HTTP %d as restricted', (status) => {
    expect(isRestrictedMetric(new AuvoraClientError('Failure', status))).toBe(false);
  });

  it('ignores untrusted error text', () => {
    expect(isRestrictedMetric(new Error('403 Forbidden'))).toBe(false);
    expect(isRestrictedMetric(null)).toBe(false);
  });
});
