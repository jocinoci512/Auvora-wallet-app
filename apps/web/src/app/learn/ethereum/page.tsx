import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'Ethereum in a self-custody wallet',
  description:
    'An Ethereum address is not a Bitcoin address. Auvora can show a balance for an address you register. A failed reading stays unavailable.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn/ethereum' },
};

export default function EthereumArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>Ethereum stays on Ethereum</h1>
        <p className="muted">
          Ether is the native asset of Ethereum. A token that uses an Ethereum contract is a
          different asset, even when the ticker looks familiar.
        </p>
        <h2>Addresses</h2>
        <p>
          An Ethereum address starts with 0x. It is not a Bitcoin address and it is not a Tron
          address. Sending ether to the wrong network does not create a balance you can spend.
        </p>
        <h2>Balances</h2>
        <p>
          When Auvora can read an address you registered, it shows that reading. When the provider
          does not answer, the balance stays unavailable. That is not the same as holding zero
          ether.
        </p>
        <h2>Fees</h2>
        <p>
          An Ethereum transfer pays a network fee in gas. The fee you approve is the one that may be
          signed. If the fee changes, the earlier approval should not be reused. Auvora does not
          keep that fee.
        </p>
        <p>
          <Link href="/learn/erc20-and-trc20">ERC-20 and TRC-20</Link>
          {' · '}
          <Link href="/learn/network-fees">Network fees</Link>
          {' · '}
          <Link href="/learn/bitcoin">Bitcoin</Link>
        </p>
      </div>
    </article>
  );
}
