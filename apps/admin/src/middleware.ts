import { NextResponse, type NextRequest } from 'next/server';

// Only these static assets are needed before an administrator signs in.
const PUBLIC_BRAND_FILES = new Set([
  '/brand/Auvora_Primary.svg',
  '/brand/Auvora_Reverse.svg',
  '/brand/favicon.ico',
  '/brand/site.webmanifest',
  ...[32, 64, 180, 192, 512].map((size) => '/brand/Auvora_Icon_' + size + '.png'),
]);

const PUBLIC_PATHS = [
  '/login',
  '/mfa',
  '/mfa/enroll',
  '/recovery',
  '/locked',
  '/forbidden',
  '/session-expired',
  '/suspended',
  // /step-up is intentionally protected: AuthGate must refresh the Admin access
  // JWT before password+TOTP confirmation, or step-up POSTs return 401.
];

const DEFERRED_MESH_PREFIXES = [
  '/payments',
  '/compliance',
  '/custody',
  '/notifications',
  '/analytics',
  '/infrastructure',
  '/ai',
];

function isPublic(pathname: string): boolean {
  return PUBLIC_PATHS.some((path) => pathname === path || pathname.startsWith(`${path}/`));
}

function isDeferredMeshPath(pathname: string): boolean {
  if (pathname === '/observability' || pathname.startsWith('/observability/')) {
    return !pathname.startsWith('/observability/health');
  }
  return DEFERRED_MESH_PREFIXES.some(
    (path) => pathname === path || pathname.startsWith(`${path}/`),
  );
}

export function middleware(request: NextRequest): NextResponse {
  const { pathname } = request.nextUrl;
  if (
    pathname.startsWith('/_next') ||
    pathname.startsWith('/api/health') ||
    pathname === '/favicon.ico' ||
    PUBLIC_BRAND_FILES.has(pathname) ||
    isPublic(pathname)
  ) {
    return NextResponse.next();
  }
  if (process.env.VERCEL_ENV === 'production' && isDeferredMeshPath(pathname)) {
    const url = request.nextUrl.clone();
    url.pathname = '/unavailable';
    url.searchParams.set('feature', pathname);
    return NextResponse.redirect(url);
  }
  // UX-only marker cookie on the Admin origin. Production credentials are HttpOnly
  // cookies on the API host; the backend remains authoritative.
  if (!request.cookies.get('auvora_admin_ui')) {
    const url = request.nextUrl.clone();
    url.pathname = '/login';
    url.searchParams.set('next', pathname);
    return NextResponse.redirect(url);
  }
  return NextResponse.next();
}

export const config = {
  matcher: ['/((?!_next/static|_next/image|favicon.ico).*)'],
};
