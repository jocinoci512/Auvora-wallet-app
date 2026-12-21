import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'How cryptocurrency network fees work',
  description:
    'Network fees pay the blockchain that processes a transfer. They are not an Auvora commission, and an estimate can change before you sign.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn/network-fees' },
};

export default function NetworkFeesArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>How network fees work</h1>
        <p className="muted">
          A network fee is paid to the blockchain that records a transfer. It is separate from the
          amount you send to another person.
        </p>
        <h2>The fee is part of the transaction</h2>
        <p>
          On Bitcoin, the fee depends on the size of the transaction and how busy the network is. On
          Ethereum and similar networks, the fee depends on gas, which is the work the network does.
          On Tron, a transfer can spend energy and bandwidth. Auvora shows the fee it can verify
          before you approve. If that fee changes, the earlier approval should not be reused.
        </p>
        <h2>What a fee is not</h2>
        <p>
          A fee estimate is not a promise that the transfer will confirm. A low fee can wait. A
          failed transfer can still cost a fee on some networks. Auvora does not keep that fee.
        </p>
        <p>
          <Link href="/learn/self-custody">Self-custody</Link>
          {' · '}
          <Link href="/learn/erc20-and-trc20">ERC-20 and TRC-20</Link>
        </p>
      </div>
    </article>
  );
}
