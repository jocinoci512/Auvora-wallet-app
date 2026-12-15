import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'Wallet security habits',
  description:
    'Practical habits for a self-custody wallet: verify the address, keep the phrase offline, and treat an account sign-in as separate from permission to spend.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn/wallet-security' },
};

export default function WalletSecurityArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>Habits that keep a wallet yours</h1>
        <p className="muted">
          Security here means reducing the chance that someone else can sign a transfer. It is not a
          promise that a transfer can be undone.
        </p>
        <h2>Check the destination</h2>
        <p>
          Compare the full address and the network before you approve. A familiar ticker is not
          enough. USDT on Ethereum and USDT on Tron are different assets on different networks.
        </p>
        <h2>Keep signing on your device</h2>
        <p>
          Auvora is built so the account session does not become the wallet key. Approving a fee and
          a recipient is a separate step from signing in. If the fee or recipient changes, the
          earlier approval should not be reused.
        </p>
        <p>
          <Link href="/learn/recovery-phrase">Recovery phrases</Link>
          {' · '}
          <Link href="/learn/erc20-and-trc20">ERC-20 and TRC-20</Link>
        </p>
      </div>
    </article>
  );
}
