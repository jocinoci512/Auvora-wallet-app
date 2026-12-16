import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import Link from 'next/link';

export const metadata: Metadata = {
  title: 'Company',
  description:
    'Auvora Wallet LLC builds a self-custody wallet. The website is the account companion. Signing keys stay on the device application.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/company' },
};

export default function CompanyPage(): ReactElement {
  const structured = {
    '@context': 'https://schema.org',
    '@type': 'Organization',
    name: 'Auvora Wallet LLC',
    url: 'https://auvorawallet.com',
    description:
      'Auvora Wallet LLC builds a self-custody cryptocurrency wallet. The public website explains the product and manages the account. Spending keys are created on the device application.',
  };
  return (
    <article className="wrap legal">
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(structured) }}
      />
      <div>
        <p className="eyebrow">Company</p>
        <h1>Auvora Wallet LLC</h1>
        <p className="muted">
          Auvora Wallet LLC builds software for people who hold their own cryptocurrency keys. The
          company does not take custody of customer assets.
        </p>
        <h2>What the website does</h2>
        <p>
          The website is the account companion. It handles registration, email verification,
          sign-in, preferences, and wallet records such as a name and a network. A wallet record is
          not a signing key and it is not a reason to send funds.
        </p>
        <h2>What the device application does</h2>
        <p>
          The Android application is where a recovery phrase and signing keys are created and kept.
          A transfer is approved on that device. The website does not ask for the phrase, and
          support will not ask for it either.
        </p>
        <h2>What is not offered yet</h2>
        <p>
          Solana transfers are not available. The website does not advertise a network it cannot
          use. Mainnet broadcast stays off until the release gates for that network are accepted.
        </p>
        <p>
          <Link href="/help">Help</Link>
          {' · '}
          <Link href="/learn/self-custody">Self-custody</Link>
          {' · '}
          <Link href="/trust">Trust center</Link>
        </p>
      </div>
    </article>
  );
}
