import { publicMetadata } from '../../../lib/public-metadata';
import type { ReactElement, ReactNode } from 'react';

export const metadata = publicMetadata(
  'Terms of use',
  'The terms for using Auvora Wallet: eligibility, your responsibility for recovery phrases and transactions, and how account-linked features work.',
  'https://auvorawallet.com/legal/terms',
);

export default function TermsLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
