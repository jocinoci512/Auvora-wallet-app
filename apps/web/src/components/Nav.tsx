'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { Suspense, useEffect, useState, type ReactElement, type ReactNode } from 'react';
import { BrandLogo, ThemeToggle } from '@auvora/ui';
import {
  AuthFrame,
  CUSTOMER_NAV,
  MarketingFooter,
  MarketingNav as PremiumMarketingNav,
  WorkspaceShell,
} from './premium/PremiumViews';
import './premium/premium.css';
import { isMarketingPath } from '../lib/product/app-nav';
import { getCachedUser, isSignedIn, loadMe, signOut, type AuthUser } from '../lib/auth/session';
import { profileLoadingLabel } from '../lib/auth/profile-display';
import { AccessTokenPanel } from './AccessTokenPanel';
import '../app/wallet-shell.css';
import '../app/consumer.css';
import Loading from '../app/loading';

function MarketingNav(): ReactElement {
  return (
    <header className="mh-nav">
      <Link href="/" className="mh-nav__brand" aria-label="Auvora Wallet home">
        <BrandLogo variant="primary" height={28} className="mh-nav__logo mh-nav__logo--light" />
        <BrandLogo variant="reverse" height={28} className="mh-nav__logo mh-nav__logo--dark" />
      </Link>
      <nav className="mh-nav__links" aria-label="Primary">
        <Link href="/#security" className="mh-nav__link">
          Security
        </Link>
        <Link href="/#networks" className="mh-nav__link">
          Networks
        </Link>
        <Link href="/#features" className="mh-nav__link">
          Features
        </Link>
        <Link href="/trust" className="mh-nav__link">
          Trust
        </Link>
      </nav>
      <details className="mh-nav__menu">
        <summary>Menu</summary>
        <nav aria-label="Mobile">
          <Link href="/#security">Security</Link>
          <Link href="/#networks">Networks</Link>
          <Link href="/#features">Features</Link>
          <Link href="/trust">Trust</Link>
          <Link href="/auth/login">Sign in</Link>
        </nav>
      </details>
      <div className="mh-nav__actions">
        <Link href="/auth/login" className="mh-nav__link mh-nav__link--signin">
          Sign in
        </Link>
        <ThemeToggle />
        <Link href="/wallets/onboarding" className="mh-btn mh-btn--primary mh-btn--sm">
          Open Wallet
        </Link>
      </div>
    </header>
  );
}

function PremiumLogo(): ReactElement {
  return (
    <>
      <BrandLogo variant="primary" height={52} className="logo-light" alt="Auvora Wallet" />
      <BrandLogo variant="reverse" height={52} className="logo-dark" alt="" />
    </>
  );
}

/** @deprecated Prefer AppChrome — kept for import compatibility. */
export function Nav(): ReactElement {
  return <MarketingNav />;
}

export function AppChrome({ children }: { children: ReactNode }): ReactElement {
  const pathname = usePathname() || '/';
  const router = useRouter();
  const [user, setUser] = useState<AuthUser | null>(null);
  const [profileLoading, setProfileLoading] = useState(false);

  useEffect(() => {
    if (isMarketingPath(pathname)) return;
    setUser(getCachedUser());
    if (isSignedIn()) {
      setProfileLoading(true);
      void loadMe()
        .then(() => setUser(isSignedIn() ? getCachedUser() : null))
        .finally(() => setProfileLoading(false));
    }
    const onAuthRefresh = () => {
      // The event means the cached profile changed. Read it back; do not fetch it again.
      setUser(isSignedIn() ? getCachedUser() : null);
    };
    window.addEventListener('auvora-auth-user-updated', onAuthRefresh);
    return () => window.removeEventListener('auvora-auth-user-updated', onAuthRefresh);
  }, [pathname]);

  // Keep the page's async router subtree inside its own boundary while the shell hydrates.
  const page = <Suspense fallback={<Loading />}>{children}</Suspense>;

  if (pathname.startsWith('/auth')) {
    const title = pathname.includes('register')
      ? 'Create account'
      : pathname.includes('forgot')
        ? 'Reset password'
        : pathname.includes('reset')
          ? 'Choose a new password'
          : 'Sign in';
    return (
      <div className="avp">
        <AuthFrame
          title={title}
          description="Your account manages identity and preferences. Wallet keys stay on your devices."
          logo={<PremiumLogo />}
          themeControl={<ThemeToggle />}
        >
          {page}
        </AuthFrame>
      </div>
    );
  }

  if (isMarketingPath(pathname)) {
    return (
      <div className="avp">
        <PremiumMarketingNav logo={<PremiumLogo />} themeControl={<ThemeToggle />} />
        <main id="main-content" tabIndex={-1}>
          {page}
        </main>
        <MarketingFooter logo={<PremiumLogo />} />
      </div>
    );
  }

  return (
    <div className="avp">
      <WorkspaceShell
        nav={CUSTOMER_NAV}
        current={pathname}
        logo={<PremiumLogo />}
        account={<strong>{profileLoadingLabel(user, profileLoading)}</strong>}
        tools={
          <>
            <ThemeToggle />
            {user ? (
              <button
                type="button"
                className="btn ghost"
                onClick={() => {
                  void signOut().then(() => {
                    setUser(null);
                    router.push('/auth/login');
                  });
                }}
              >
                Sign out
              </button>
            ) : (
              <Link className="btn primary" href="/auth/login">
                Sign in
              </Link>
            )}
          </>
        }
        sideFooter={
          process.env.NODE_ENV !== 'production' ? (
            <AccessTokenPanel />
          ) : (
            <p className="fine muted">Self-custody workspace</p>
          )
        }
      >
        {page}
      </WorkspaceShell>
    </div>
  );
}
