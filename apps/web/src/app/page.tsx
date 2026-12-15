import type { Metadata } from 'next';
import type { ReactElement } from 'react';
import { MarketingHome } from '../components/premium/PremiumViews';
import { HOME_META } from '../lib/seo-policy';

export const metadata: Metadata = {
  title: HOME_META.title,
  description: HOME_META.description,
  robots: { index: false, follow: false },
  openGraph: {
    title: HOME_META.title,
    description: HOME_META.description,
  },
};

export default function HomePage(): ReactElement {
  return <MarketingHome />;
}
