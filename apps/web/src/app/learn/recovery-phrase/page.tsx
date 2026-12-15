import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'Recovery phrases',
  description:
    'A recovery phrase can recreate a wallet. Auvora support will not ask you to type it into a website, and the account password is not a substitute for it.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/learn/recovery-phrase' },
};

export default function RecoveryPhraseArticle(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Learn</p>
        <h1>A recovery phrase is not a password</h1>
        <p className="muted">
          The phrase created with a wallet can spend the assets that wallet controls. An Auvora
          account password only signs you into the account.
        </p>
        <h2>Where it belongs</h2>
        <p>
          Write the phrase down and keep it offline. Do not send it in email, chat, or a support
          form. Anyone who has the phrase can move the assets. Auvora cannot reverse that transfer.
        </p>
        <h2>What support can do</h2>
        <p>
          Support can help with account sign-in, email verification, and product questions. Support
          cannot restore a phrase you did not save, and it will not ask you to reveal one.
        </p>
        <p>
          <Link href="/learn/wallet-security">Wallet security</Link>
          {' · '}
          <Link href="/learn/self-custody">Self-custody</Link>
        </p>
      </div>
    </article>
  );
}
