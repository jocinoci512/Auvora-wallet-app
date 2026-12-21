import { readFileSync } from 'node:fs';
import { join } from 'node:path';

/**
 * Regression: loadMe announced every profile read, and AppChrome re-read the profile on every
 * announcement. That loop sent roughly 25 requests a second and exhausted the gateway rate limit,
 * which then made the account pages show missing data.
 */
describe('profile refresh loop guard', () => {
  const session = readFileSync(join(__dirname, 'session.ts'), 'utf8');
  const nav = readFileSync(join(__dirname, '..', '..', 'components', 'Nav.tsx'), 'utf8');

  it('announces a profile only when it changed', () => {
    const loadMe = session.slice(session.indexOf('export async function loadMe'));
    expect(loadMe).toMatch(/JSON\.stringify\(previous\) !== JSON\.stringify\(user\)/);
    expect(loadMe).not.toMatch(/setCachedUser\(user\);\s*notifyAuthUserUpdated\(\);/);
  });

  it('does not fetch the profile again inside the update listener', () => {
    const start = nav.indexOf('const onAuthRefresh');
    const end = nav.indexOf("addEventListener('auvora-auth-user-updated'", start);
    expect(start).toBeGreaterThan(-1);
    expect(nav.slice(start, end)).not.toContain('loadMe');
  });
});
