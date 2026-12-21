import type { Metadata } from 'next';
import type { ReactElement, ReactNode } from 'react';

export const metadata: Metadata = {
  title: 'Privacy policy',
  description:
    'What data Auvora collects and processes, how identity verification and data security work, and how account deletion and retention are handled.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/legal/privacy' },
};

export default function PrivacyLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
