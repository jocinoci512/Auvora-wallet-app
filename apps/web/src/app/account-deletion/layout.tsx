import type { Metadata } from 'next';
import type { ReactElement, ReactNode } from 'react';

export const metadata: Metadata = {
  title: 'Delete your account',
  description:
    'How to delete your Auvora account and what happens to associated data. Public blockchain history is not controlled by Auvora and is not erased.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/account-deletion' },
};

export default function AccountDeletionLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
