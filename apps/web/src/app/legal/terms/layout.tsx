import type { Metadata } from 'next';
import type { ReactElement, ReactNode } from 'react';

export const metadata: Metadata = {
  title: 'Terms of use',
  description:
    'The terms for using Auvora Wallet: eligibility, your responsibility for recovery phrases and transactions, and how account-linked features work.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/legal/terms' },
};

export default function TermsLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
