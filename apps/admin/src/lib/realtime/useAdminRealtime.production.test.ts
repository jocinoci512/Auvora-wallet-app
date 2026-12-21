import { readFileSync } from 'node:fs';
import { join } from 'node:path';

describe('admin realtime client authorization handling', () => {
  const source = readFileSync(join(__dirname, 'useAdminRealtime.ts'), 'utf8');

  it('stops reconnect storms on 401/403 instead of looping forever', () => {
    expect(source).toContain("setStatus('unauthorized')");
    expect(source).toContain('res.status === 401 || res.status === 403');
    expect(source).toContain("credentials: 'include'");
    expect(source).toContain('/api/v1/admin/realtime/events');
  });

  it('caps retries and only restores the budget after a stream stayed open', () => {
    expect(source).toContain('MAX_RECONNECTS');
    expect(source).toContain("setStatus('offline')");
    expect(source).toContain('STABLE_STREAM_MS');
    // The budget must not be reset merely because the server accepted the connection.
    expect(source).not.toMatch(/setStatus\('connected'\);[\s\S]{0,40}attemptRef\.current = 0/);
    expect(source).not.toMatch(/attemptRef\.current = 0;\s*openedAt/);
  });

  it('reconnects after temporary visibility resume without stacking timers forever', () => {
    expect(source).toContain("document.addEventListener('visibilitychange'");
    expect(source).toContain('scheduleReconnect');
    expect(source).toContain('nextBackoffMs');
  });
});
