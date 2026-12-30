'use client';

import { AuvoraClientError } from '@auvora/sdk';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useEffect, useMemo, useState, type ReactElement } from 'react';
import { createApiClient, formatApiError } from '../../lib/api-client';
import { isSignedIn } from '../../lib/auth/session';
import { NETWORKS } from '../../lib/wallet-experience/types';
import { ObActions, OnboardingShell } from '../onboarding/OnboardingShell';
import '../../app/onboarding.css';

/** Solana is not offered until that network is available. */
const CREATE_NETWORKS = NETWORKS.filter((network) => network.id !== 'solana');

const STEPS = [
  { id: 'auth', label: 'Account' },
  { id: 'setup', label: 'Record' },
  { id: 'creating', label: 'Save' },
  { id: 'success', label: 'Done' },
] as const;

type StepId = (typeof STEPS)[number]['id'];

/**
 * The website saves a wallet record. It does not generate a recovery phrase or
 * signing keys. Those stay on the device wallet.
 */
export function CreateWalletExperience(): ReactElement {
  const router = useRouter();
  const [step, setStep] = useState<StepId>('auth');
  useEffect(() => {
    if (isSignedIn()) setStep('setup');
  }, []);
  const [name, setName] = useState('');
  const [networkId, setNetworkId] = useState<(typeof NETWORKS)[number]['id']>('ethereum');
  const [alias, setAlias] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [createdId, setCreatedId] = useState<string | null>(null);

  const network = useMemo(() => NETWORKS.find((n) => n.id === networkId)!, [networkId]);
  const nameOk = name.trim().length >= 2;

  async function createWallet(): Promise<void> {
    if (!isSignedIn()) {
      setError('Sign in before saving a wallet record.');
      setStep('auth');
      return;
    }
    setStep('creating');
    setSubmitting(true);
    setError(null);
    setCreatedId(null);
    try {
      const client = createApiClient();
      const wallet = await client.createWallet({
        assetCode: network.asset,
        alias: alias.trim() || undefined,
        label: name.trim(),
      });
      setCreatedId(wallet.id);
      setStep('success');
    } catch (err) {
      setCreatedId(null);
      setError(
        err instanceof AuvoraClientError && err.status === 401
          ? 'Sign in before saving a wallet record.'
          : formatApiError(err),
      );
      setStep('setup');
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <OnboardingShell
      title="Wallet record"
      subtitle="Save a named wallet on your account. This website does not create signing keys."
      reassure="A recovery phrase is created only in the device wallet. Auvora never asks you to type one here."
      steps={[...STEPS]}
      currentStepId={step}
    >
      {step === 'auth' ? (
        <section className="ob-panel" aria-labelledby="ob-auth">
          <h2 id="ob-auth">Sign in to save a wallet record</h2>
          <p>
            An account can store the name and network of a wallet. It cannot create or store the
            keys that spend it.
          </p>
          <div className="ob-paths">
            <Link href="/auth/login" className="ob-path">
              <strong>Sign in</strong>
              <span>Return here after you sign in.</span>
            </Link>
            <Link href="/auth/register" className="ob-path">
              <strong>Create account</strong>
              <span>Email and password only.</span>
            </Link>
          </div>
          <ObActions onBack={() => router.push('/wallets')} />
        </section>
      ) : null}

      {step === 'setup' || step === 'creating' ? (
        <section className="ob-panel" aria-labelledby="ob-setup">
          <h2 id="ob-setup">Name the wallet record</h2>
          <p>
            This name is for your account. It is not a signing wallet and it has no recovery phrase.
          </p>
          <label className="ob-field">
            <span>Display name</span>
            <input
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="Personal"
              autoComplete="off"
              maxLength={48}
            />
          </label>
          <label className="ob-field">
            <span>Alias (optional)</span>
            <input
              value={alias}
              onChange={(e) => setAlias(e.target.value)}
              placeholder="personal-eth"
              autoComplete="off"
            />
          </label>
          <h2 style={{ marginTop: '1.25rem' }}>Network</h2>
          <p>Choose the network this record describes. You cannot send from this page.</p>
          <div className="ob-choice-grid" role="radiogroup" aria-label="Network">
            {CREATE_NETWORKS.map((n) => (
              <button
                key={n.id}
                type="button"
                className={`ob-choice ${networkId === n.id ? 'ob-choice--on' : ''}`}
                aria-pressed={networkId === n.id}
                onClick={() => setNetworkId(n.id)}
              >
                <strong>{n.label}</strong>
                <span>{n.asset}</span>
              </button>
            ))}
          </div>
          {error ? <div className="ob-alert ob-alert--error">{error}</div> : null}
          <div className="ob-alert ob-alert--info">
            Do not send funds to an address until your device wallet shows that same address.
          </div>
          <ObActions
            onBack={() => router.push('/wallets')}
            onNext={() => void createWallet()}
            nextDisabled={!nameOk || submitting || step === 'creating'}
            nextLoading={submitting || step === 'creating'}
            nextLabel="Save wallet record"
          />
        </section>
      ) : null}

      {step === 'success' && createdId ? (
        <section className="ob-panel" aria-labelledby="ob-saved">
          <h2 id="ob-saved">Wallet record saved</h2>
          <p>
            {name.trim() || 'This record'} is stored on your account for {network.label}. It does
            not contain a recovery phrase or a key that can sign a transfer.
          </p>
          <div className="ob-alert ob-alert--info">
            Create or restore the signing wallet on your device. Do not deposit funds based on this
            record alone.
          </div>
          <div className="ob-success__cta">
            <Link href={`/wallets/${createdId}`} className="ob-btn ob-btn--primary ob-btn--lg">
              View record
            </Link>
            <Link href="/wallets" className="ob-btn ob-btn--ghost ob-btn--lg">
              Back to wallets
            </Link>
          </div>
        </section>
      ) : null}
    </OnboardingShell>
  );
}
