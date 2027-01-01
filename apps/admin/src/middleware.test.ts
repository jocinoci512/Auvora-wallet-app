import { NextRequest } from 'next/server';
import { middleware } from './middleware';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const PUBLIC_PATHS = [
  '/login',
  '/mfa',
  '/mfa/enroll',
  '/recovery',
  '/locked',
  '/forbidden',
  '/session-expired',
  '/suspended',
];

describe('Admin frontend route protection', () => {
  it('37. middleware redirects unauthenticated visitors to /login', () => {
    const source = readFileSync(join(__dirname, './middleware.ts'), 'utf8');
    expect(source).toContain("url.pathname = '/login'");
    expect(source).toContain('auvora_admin_ui');
    for (const path of PUBLIC_PATHS) {
      expect(source).toContain(`'${path}'`);
    }
  });

  it('treats production Admin pages as protected except auth screens', () => {
    const client = readFileSync(join(__dirname, './lib/api-client.ts'), 'utf8');
    expect(client).toContain('export function isAdminPublicPath');
    for (const path of PUBLIC_PATHS) {
      expect(client).toContain(`'${path}'`);
    }
    expect(client).not.toContain("'/users'");
  });

  it('requires a live Admin session before step-up (refresh access JWT)', () => {
    const middleware = readFileSync(join(__dirname, './middleware.ts'), 'utf8');
    const client = readFileSync(join(__dirname, './lib/api-client.ts'), 'utf8');
    const session = readFileSync(join(__dirname, './lib/admin-session.ts'), 'utf8');
    expect(middleware).not.toMatch(/['"]\/step-up['"]/);
    expect(client).not.toMatch(/ADMIN_PUBLIC_PATHS[\s\S]*['"]\/step-up['"]/);
    expect(session).toContain('adminEnsureFreshSession');
    expect(session).toContain('isCsrfFailure');
    expect(session).toContain("'/api/v1/auth/admin/step-up'");
  });

  it('AuthGate requires SUPER_ADMIN after a valid session', () => {
    const source = readFileSync(join(__dirname, './components/AuthGate.tsx'), 'utf8');
    expect(source).toContain('canEnterAdminControlPlane');
    expect(source).toContain("router.replace('/forbidden')");
  });
});

it.each(['Primary', 'Reverse'])('serves the %s logo without a UI session', (variant) => {
  const response = middleware(
    new NextRequest('https://admin.example/brand/Auvora_' + variant + '.svg'),
  );
  expect(response.headers.get('x-middleware-next')).toBe('1');
});
it.each(['/users', '/brand/private', '/brand/Auvora_Primary.svg/private'])(
  'protects %s without a UI session',
  (path) => {
    const response = middleware(new NextRequest('https://admin.example' + path));
    expect(new URL(response.headers.get('location')!).pathname).toBe('/login');
  },
);
