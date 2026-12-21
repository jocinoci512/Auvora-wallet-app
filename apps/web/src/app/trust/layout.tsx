import type { Metadata } from 'next';
import type { ReactElement, ReactNode } from 'react';

export const metadata: Metadata = {
  title: 'Trust and transparency',
  description:
    'How Auvora describes risk, security and incidents, including honest labels for preview flows and where to find public status.',
  robots: { index: false, follow: false },
  alternates: { canonical: 'https://auvorawallet.com/trust' },
};

export default function TrustLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
