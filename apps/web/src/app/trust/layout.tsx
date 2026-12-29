import { publicMetadata } from '../../lib/public-metadata';
import type { ReactElement, ReactNode } from 'react';

export const metadata = publicMetadata(
  'Trust and transparency',
  'How Auvora describes risk, security and incidents, including honest labels for preview flows and where to find public status.',
  'https://auvorawallet.com/trust',
);

export default function TrustLayout({ children }: { children: ReactNode }): ReactElement {
  return <>{children}</>;
}
