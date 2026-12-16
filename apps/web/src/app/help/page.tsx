import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'Help',
  description:
    'Help for an Auvora account: verification email, password reset, wallet records, and what support will never ask you to share.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/help' },
};

export default function HelpPage(): ReactElement {
  return (
    <article className="wrap legal">
      <div>
        <p className="eyebrow">Help</p>
        <h1>Account help</h1>
        <p className="muted">
          These answers cover the website account. They do not move cryptocurrency and they do not
          replace the device wallet.
        </p>
        <h2>Verification email</h2>
        <p>
          After registration, open the message from Auvora and use the link once. If it does not
          arrive, request another from the sign-in page. The link expires and should not be
          forwarded.
        </p>
        <h2>Password reset</h2>
        <p>
          A reset link changes the account password. It does not restore a recovery phrase and it
          does not move a balance. If you did not request the message, ignore it.
        </p>
        <h2>Wallet records</h2>
        <p>
          Saving a wallet record stores a name and a network on the account. It does not create a
          key. Do not send funds until the device wallet shows the address you intend to use.
        </p>
        <h2>What support will not ask for</h2>
        <p>
          Support will not ask for a recovery phrase, a private key, or a code from an authenticator
          that you should type into a chat. Account deletion asks for the account password and the
          word DELETE. It does not delete a wallet that exists only on a device.
        </p>
        <p>
          <Link href="/company">Company</Link>
          {' · '}
          <Link href="/learn/recovery-phrase">Recovery phrases</Link>
          {' · '}
          <Link href="/account-deletion">Account deletion</Link>
        </p>
      </div>
    </article>
  );
}
