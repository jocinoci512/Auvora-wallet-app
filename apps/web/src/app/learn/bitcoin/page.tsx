import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'Bitcoin in a self-custody wallet',
  description:
    'Bitcoin transfers are recorded on the Bitcoin network. Auvora can show a Bitcoin address you register. It does not hold the coins.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn/bitcoin' },
};

export default function BitcoinArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>Bitcoin stays on the Bitcoin network</h1>
        <p className="muted">
          A Bitcoin address is not an Ethereum address. Sending bitcoin to the wrong network does
          not create a balance you can spend.
        </p>
        <h2>What Auvora shows</h2>
        <p>
          When you register a Bitcoin address, Auvora can request a balance and list transactions
          the network reports. If that request fails, the balance stays unavailable. A missing
          reading is not the same as zero bitcoin.
        </p>
        <h2>Fees</h2>
        <p>
          A Bitcoin fee pays the Bitcoin network. It is not an Auvora charge. The fee you approve is
          the fee that may be signed. A later, higher fee is a different approval.
        </p>
        <p>
          <Link href="/learn/network-fees">Network fees</Link>
          {' · '}
          <Link href="/learn/self-custody">Self-custody</Link>
        </p>
      </div>
    </article>
  );
}
