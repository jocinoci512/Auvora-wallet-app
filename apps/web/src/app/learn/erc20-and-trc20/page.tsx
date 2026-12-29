import { publicMetadata } from '../../../lib/public-metadata';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata = publicMetadata(
  'ERC-20 and TRC-20 tokens',
  'ERC-20 and TRC-20 are token standards on different networks. The same ticker can be a different asset, and the contract identifies which one you hold.',
  'https://auvorawallet.com/learn/erc20-and-trc20',
);

export default function TokenStandardsArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>How to distinguish USDT on Ethereum and Tron</h1>
        <p className="muted">
          A ticker such as USDT can exist on more than one network. The network and the contract
          tell you which asset you actually hold.
        </p>
        <h2>ERC-20</h2>
        <p>
          ERC-20 is a token format used on Ethereum and on other EVM networks such as BNB Smart
          Chain and Polygon. Sending an ERC-20 token still requires the network’s native coin for
          the fee. The token itself is identified by a contract address, not only by the letters in
          its ticker.
        </p>
        <h2>TRC-20</h2>
        <p>
          TRC-20 is a token format on Tron. A TRC-20 transfer is not an Ethereum transaction. You
          cannot send a Tron token to an Ethereum address and expect it to arrive. Auvora keeps
          those networks separate.
        </p>
        <h2>Check the network before the address</h2>
        <p>
          For USDT or USDC, compare the receiving service’s network name with the sending wallet. A
          matching ticker or an address starting with 0x is insufficient. Check the issuer and
          contract on that network. A bridged token can have a different contract from the native
          version.
        </p>
        <section lang="fr">
          <h2>USDT et USDC : vérifier le réseau</h2>
          <p>
            Le symbole du jeton ne suffit pas. Vérifiez le réseau accepté par le destinataire, puis
            l’émetteur et l’adresse du contrat sur ce réseau. Un jeton transféré par un pont peut
            avoir un autre contrat. Ne communiquez jamais votre phrase de récupération pour
            débloquer un transfert.
          </p>
        </section>
        <p>
          <Link href="/learn/network-fees">Network fees</Link>
          {' · '}
          <Link href="/learn/self-custody">Self-custody</Link>
        </p>
      </div>
    </article>
  );
}
