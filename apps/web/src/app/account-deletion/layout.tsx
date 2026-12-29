import { publicMetadata } from '../../lib/public-metadata';
import type { ReactElement, ReactNode } from 'react';

export const metadata = publicMetadata(
  'Delete your account',
  'How to delete your Auvora account and what happens to associated data. Public blockchain history is not controlled by Auvora and is not erased.',
  'https://auvorawallet.com/account-deletion',
);

export default function AccountDeletionLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
