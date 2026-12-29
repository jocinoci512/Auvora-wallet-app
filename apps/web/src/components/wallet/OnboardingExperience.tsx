'use client';

import Link from 'next/link';
import { useEffect, useState, type ReactElement } from 'react';
import '../../app/onboarding.css';
import { isSignedIn } from '../../lib/auth/session';

function OrbitIllustration(): ReactElement {
  return (
    <div className="ob-orbit" aria-hidden>
      <svg viewBox="0 0 200 200" fill="none">
        <circle
          cx="100"
          cy="100"
          r="78"
          stroke="currentColor"
          strokeOpacity="0.15"
          strokeWidth="1.5"
        />
        <circle
          cx="100"
          cy="100"
          r="54"
          stroke="currentColor"
          strokeOpacity="0.25"
          strokeWidth="1.5"
        />
        <circle cx="100" cy="100" r="28" fill="currentColor" fillOpacity="0.12" />
        <path
          d="M100 46c-8 18-8 36 0 54 8 18 8 36 0 54"
          stroke="currentColor"
          strokeOpacity="0.55"
          strokeWidth="2"
          strokeLinecap="round"
        />
        <path
          d="M46 100c18-8 36-8 54 0s36 8 54 0"
          stroke="currentColor"
          strokeOpacity="0.55"
          strokeWidth="2"
          strokeLinecap="round"
        />
        <circle cx="100" cy="100" r="6" fill="currentColor" />
        <circle cx="154" cy="72" r="5" fill="currentColor" fillOpacity="0.7" />
        <circle cx="58" cy="140" r="4" fill="currentColor" fillOpacity="0.5" />
      </svg>
    </div>
  );
}

export function OnboardingExperience(): ReactElement {
  const [phase, setPhase] = useState<'welcome' | 'wallet'>('welcome');

  useEffect(() => {
    if (isSignedIn()) setPhase('wallet');
  }, []);

  if (phase === 'welcome') {
    return (
      <div className="ob ob--wide" role="main">
        <div className="ob-atmosphere" aria-hidden />
        <section className="ob-welcome" aria-labelledby="ob-welcome-title">
          <OrbitIllustration />
          <p className="ob-brand">Auvora</p>
          <h1 id="ob-welcome-title">Welcome to Auvora</h1>
          <p className="ob-welcome__lede">
            Use one account for Android and the web companion. Wallet keys stay on Android.
          </p>
          <div className="ob-welcome__cta">
            <Link href="/auth/register" className="ob-btn ob-btn--primary ob-btn--lg">
              Create Account
            </Link>
            <Link href="/auth/login" className="ob-btn ob-btn--ghost ob-btn--lg">
              Sign In
            </Link>
          </div>
          <p className="ob__reassure" style={{ marginTop: '1.25rem' }}>
            Never enter recovery words or private keys here. Resetting your password only restores
            account access.
          </p>
        </section>
      </div>
    );
  }

  return (
    <div className="ob ob--wide" role="main">
      <div className="ob-atmosphere" aria-hidden />
      <header className="ob__header">
        <p className="ob__eyebrow">
          <button type="button" className="ob-back" onClick={() => setPhase('welcome')}>
            Back
          </button>
        </p>
        <h1 className="ob__title">Your web companion</h1>
        <p className="ob__sub">
          Follow public addresses here. Deposits and live transfers are disabled.
        </p>
        <p className="ob__reassure">
          Keep your recovery phrase offline. Never type it into this website.
        </p>
      </header>

      <div className="ob-paths">
        <Link href="/dashboard" className="ob-path ob-path--primary">
          <strong>View dashboard</strong>
          <span>Review balances and activity.</span>
        </Link>
        <Link href="/wallets/create" className="ob-path">
          <strong>Add a wallet record</strong>
          <span>Save a record without creating keys.</span>
        </Link>
        <Link href="/learn/recovery-phrase" className="ob-path">
          <strong>Recovery safety</strong>
          <span>Learn how to protect your backup.</span>
        </Link>
      </div>

      <details className="ob-advanced">
        <summary>More options</summary>
        <div className="ob-advanced__links">
          <Link href="/wallets/hardware">Hardware wallet</Link>
          <Link href="/wallets/watch">Watch-only</Link>
          <Link href="/compliance">Identity verification (KYC)</Link>
        </div>
      </details>
    </div>
  );
}
