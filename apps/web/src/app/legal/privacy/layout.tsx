import { publicMetadata } from '../../../lib/public-metadata';
import type { ReactElement, ReactNode } from 'react';

export const metadata = publicMetadata(
  'Privacy policy',
  'What data Auvora collects and processes, how identity verification and data security work, and how account deletion and retention are handled.',
  'https://auvorawallet.com/legal/privacy',
);

export default function PrivacyLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
