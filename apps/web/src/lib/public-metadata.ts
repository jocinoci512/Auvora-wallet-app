import type { Metadata } from 'next';

export function publicMetadata(title: string, description: string, canonical: string): Metadata {
  const images = [
    { url: '/brand/Auvora_Primary.png', width: 740, height: 280, alt: 'Auvora Wallet' },
  ];
  return {
    title,
    description,
    robots: { index: false, follow: false },
    alternates: { canonical },
    openGraph: {
      type: 'website',
      siteName: 'Auvora Wallet',
      title,
      description,
      url: canonical,
      images,
    },
    twitter: { card: 'summary_large_image', title, description, images },
  };
}
