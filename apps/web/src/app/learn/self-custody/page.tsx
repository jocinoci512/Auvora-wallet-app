import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'What self-custody means',
  description:
    'A plain explanation of self-custody: you hold the keys, Auvora does not take custody of your assets, and a recovery phrase is not an account password.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn/self-custody' },
};

export default function SelfCustodyArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>What self-custody means</h1>
        <p className="muted">
          Self-custody means the keys that can move a cryptocurrency stay with you. Auvora is built
          so an account sign-in is not the same thing as permission to spend.
        </p>
        <h2>Keys and accounts are separate</h2>
        <p>
          An Auvora account can store preferences, sessions, and support history. It does not hold
          your recovery phrase. The phrase, when you create a wallet, belongs on your device. Anyone
          who learns that phrase can move the assets. Auvora support will not ask you to type it
          into a website form.
        </p>
        <h2>What Auvora can and cannot see</h2>
        <p>
          Public addresses and transactions on a blockchain are visible to the network. Auvora can
          show balances for addresses you choose to register. That display is not custody. Auvora
          cannot reverse a confirmed transfer, and it does not insure the assets.
        </p>
        <p>
          <Link href="/learn/network-fees">Network fees</Link>
          {' · '}
          <Link href="/learn/erc20-and-trc20">ERC-20 and TRC-20</Link>
          {' · '}
          <Link href="/trust">Trust center</Link>
        </p>
      </div>
    </article>
  );
}
