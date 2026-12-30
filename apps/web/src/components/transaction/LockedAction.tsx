import Link from 'next/link';
import type { ReactElement } from 'react';
import { TransactionShell } from './TransactionShell';
import '../../app/core-experience.css';

export function LockedAction({ action }: { action: 'Send' | 'Sign' }): ReactElement {
  return (
    <TransactionShell title={action} subtitle="Version 1.0 Alpha" backHref="/dashboard">
      <section className="cx-panel">
        <h2>{action === 'Send' ? 'Transfers are disabled' : 'Signing is disabled'}</h2>
        <p>
          {action === 'Send'
            ? 'This companion cannot send funds or provide a transaction fee quote.'
            : 'This companion cannot authorize messages, token permissions or transactions.'}
        </p>
        <p>Never enter your recovery phrase or private key on a website.</p>
        <Link href="/dashboard" className="cx-btn cx-btn--primary">
          Back to wallet
        </Link>
      </section>
    </TransactionShell>
  );
}
