'use client';

import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useState, type FormEvent, type ReactElement } from 'react';
import { humanizeAuthError, isStrongPassword } from '../../lib/auth/error-copy';
import { resendVerification, signIn, signUp } from '../../lib/auth/session';
import { issueCopy, type AppIssue } from '../../lib/dashboard/status-copy';
import { AuthShell } from './AuthShell';

const REASON_ISSUES: Record<string, AppIssue> = {
  expired: 'session',
  session: 'session',
  revoked: 'revoked',
  locked: 'locked',
  suspended: 'suspended',
  offline: 'offline',
  rate_limited: 'rate_limited',
  unavailable: 'backend',
};

function PasswordField({
  value,
  onChange,
  autoComplete,
  label,
  hint,
  disabled,
}: {
  value: string;
  onChange: (v: string) => void;
  autoComplete: string;
  label: string;
  hint?: string;
  disabled: boolean;
}): ReactElement {
  const [show, setShow] = useState(false);
  return (
    <div className="as-field">
      <label htmlFor="auth-password">{label}</label>
      <div className="as-field__password">
        <input
          id="auth-password"
          disabled={disabled}
          aria-describedby={hint ? 'auth-password-hint' : undefined}
          type={show ? 'text' : 'password'}
          required
          minLength={12}
          value={value}
          onChange={(e) => onChange(e.target.value)}
          autoComplete={autoComplete}
        />
        <button
          type="button"
          className="as-field__reveal"
          disabled={disabled}
          aria-controls="auth-password"
          aria-label={show ? 'Hide password' : 'Show password'}
          onClick={() => setShow((v) => !v)}
        >
          {show ? 'Hide' : 'Show'}
        </button>
      </div>
      {hint ? (
        <span id="auth-password-hint" className="as-hint">
          {hint}
        </span>
      ) : null}
    </div>
  );
}

export function AuthExperience({ mode }: { mode: 'login' | 'register' }): ReactElement {
  const router = useRouter();
  const [ready, setReady] = useState(false);
  const [reason, setReason] = useState('');
  const banner = REASON_ISSUES[reason] ? issueCopy(REASON_ISSUES[reason]!) : null;
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);
  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    setReason(params.get('reason') ?? '');
    if (params.get('registered') === '1') {
      setInfo('Account created. Check your email to verify, then sign in.');
    }
    setReady(true);
  }, []);

  async function onSubmit(e: FormEvent): Promise<void> {
    e.preventDefault();
    if (!ready || busy) return;
    setBusy(true);
    setError(null);
    setInfo(null);
    if (!/\S+@\S+\.\S+/.test(email.trim())) {
      setError('Enter a valid email address.');
      setBusy(false);
      return;
    }
    if (mode === 'register' && !isStrongPassword(password)) {
      setError(
        'Use at least 12 characters, including upper and lower case, a number, and a symbol.',
      );
      setBusy(false);
      return;
    }
    try {
      if (mode === 'register') {
        await signUp(email.trim(), password, displayName.trim() || undefined);
        router.push('/auth/login?registered=1');
        return;
      }
      await signIn(email.trim(), password);
      router.push('/dashboard');
    } catch (err) {
      const message = humanizeAuthError(
        err,
        mode === 'register' ? 'Account could not be created.' : 'Sign-in could not be completed.',
      );
      setError(message);
      if (/verify/i.test(message)) {
        setInfo('Need a new verification email? Use Resend verification below.');
      }
    } finally {
      setBusy(false);
    }
  }

  async function onResend(): Promise<void> {
    if (!email.trim()) {
      setError('Enter your email first.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await resendVerification(email.trim());
      setInfo('If that email is registered and unverified, a new message is on its way.');
    } catch (err) {
      setError(humanizeAuthError(err, 'Could not resend verification.'));
    } finally {
      setBusy(false);
    }
  }

  return (
    <AuthShell
      title={mode === 'login' ? 'Sign in' : 'Create account'}
      lede={
        mode === 'login'
          ? 'Sign in for identity, sessions, and preferences across Web and Android. This never unlocks wallet keys.'
          : 'Create an account for identity and preferences. Your wallet stays separate, and keys remain on your devices.'
      }
      footer={
        <div className="as-switch">
          {mode === 'login' ? (
            <>
              <p className="as-switch__primary">
                New here?{' '}
                <Link prefetch={false} href="/auth/register">
                  Create an account
                </Link>
              </p>
              <ul className="as-switch__links">
                <li>
                  <Link prefetch={false} href="/auth/forgot-password">
                    Forgot password?
                  </Link>
                </li>
                <li>
                  <button type="button" disabled={!ready || busy} onClick={() => void onResend()}>
                    Resend verification email
                  </button>
                </li>
              </ul>
            </>
          ) : (
            <p className="as-switch__primary">
              Already have an account?{' '}
              <Link prefetch={false} href="/auth/login">
                Sign in
              </Link>
            </p>
          )}
        </div>
      }
    >
      {banner ? (
        <div className="as-issue as-issue--warn" role="status">
          <strong>{banner.title}</strong>
          <p className="as-hint">{banner.body}</p>
        </div>
      ) : null}
      <noscript>Enable JavaScript to use this account form.</noscript>
      <form onSubmit={(e) => void onSubmit(e)}>
        {mode === 'register' ? (
          <label className="as-field">
            <span>Display name (optional)</span>
            <input
              disabled={!ready}
              value={displayName}
              onChange={(e) => setDisplayName(e.target.value)}
              autoComplete="nickname"
              maxLength={64}
            />
          </label>
        ) : null}
        <label className="as-field">
          <span>Email</span>
          <input
            disabled={!ready}
            type="email"
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            autoComplete="email"
            inputMode="email"
          />
        </label>
        <PasswordField
          disabled={!ready}
          value={password}
          onChange={setPassword}
          autoComplete={mode === 'login' ? 'current-password' : 'new-password'}
          label="Password"
          hint={
            mode === 'register'
              ? 'At least 12 characters with upper, lower, a number, and a symbol.'
              : undefined
          }
        />
        {error ? (
          <p className="as-error" role="alert">
            {error}
          </p>
        ) : null}
        {info ? (
          <p className="as-info" role="status">
            {info}
          </p>
        ) : null}
        <button type="submit" className="as-btn as-btn--primary" disabled={!ready || busy}>
          {busy ? 'Working…' : mode === 'login' ? 'Sign in' : 'Create account'}
        </button>
      </form>
    </AuthShell>
  );
}
