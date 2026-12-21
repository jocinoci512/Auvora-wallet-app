import type { Metadata, Viewport } from 'next';
import type { ReactElement, ReactNode } from 'react';
import { AppChrome } from '../components/Nav';
import { Providers } from '../components/Providers';
import { env } from '../env';
// Self-hosted fonts (deterministic build — no Google Fonts fetch at build time).
import '@fontsource-variable/syne';
import '@fontsource-variable/manrope';
import '@fontsource-variable/source-serif-4';
import '@fontsource/ibm-plex-mono/400.css';
import '@fontsource/ibm-plex-mono/500.css';
import '@auvora/ui/styles.css';
import './globals.css';
import './premium-interiors.css';

const appName = env.NEXT_PUBLIC_APP_NAME;
const appUrl = env.NEXT_PUBLIC_APP_URL;

export const metadata: Metadata = {
  metadataBase: new URL(appUrl ?? 'https://auvorawallet.com'),
  title: {
    default: `${appName} — Secure, non-custodial multi-chain wallet`,
    template: `%s · ${appName}`,
  },
  description:
    'Auvora is a self-custody wallet for Bitcoin, Ethereum, and other supported networks. Your keys stay on your device.',
  applicationName: appName,
  icons: {
    icon: [
      { url: '/brand/favicon.ico' },
      { url: '/brand/Auvora_Icon_32.png', sizes: '32x32', type: 'image/png' },
      { url: '/brand/Auvora_Icon_64.png', sizes: '64x64', type: 'image/png' },
      { url: '/brand/Auvora_Icon_192.png', sizes: '192x192', type: 'image/png' },
      { url: '/brand/Auvora_Icon_512.png', sizes: '512x512', type: 'image/png' },
    ],
    apple: [{ url: '/brand/Auvora_Icon_180.png', sizes: '180x180', type: 'image/png' }],
  },
  manifest: '/brand/site.webmanifest',
  keywords: [
    'Auvora',
    'crypto wallet',
    'self-custody',
    'multi-chain',
    'Ethereum',
    'Bitcoin',
    'Web3 wallet',
  ],
  authors: [{ name: 'Auvora' }],
  openGraph: {
    type: 'website',
    locale: 'en_US',
    siteName: appName,
    title: `${appName} — Secure, non-custodial multi-chain wallet`,
    description:
      'A self-custody wallet for Bitcoin, Ethereum, and other supported networks. Your keys stay on your device.',
    ...(appUrl ? { url: appUrl } : {}),
    images: [
      {
        url: '/brand/Auvora_Primary.png',
        width: 740,
        height: 280,
        alt: 'Auvora Wallet',
      },
    ],
  },
  twitter: {
    card: 'summary_large_image',
    title: `${appName} — Secure, non-custodial multi-chain wallet`,
    description:
      'A self-custody wallet for Bitcoin, Ethereum, and other supported networks. Your keys stay on your device.',
    images: ['/brand/Auvora_Primary.png'],
  },
  robots: {
    index: false,
    follow: false,
  },
};

export const viewport: Viewport = {
  width: 'device-width',
  initialScale: 1,
  viewportFit: 'cover',
  themeColor: [
    { media: '(prefers-color-scheme: light)', color: '#F2F6F3' },
    { media: '(prefers-color-scheme: dark)', color: '#102D32' },
  ],
};

export default function RootLayout({ children }: { children: ReactNode }): ReactElement {
  return (
    <html lang="en" suppressHydrationWarning>
      <head>
        <script
          dangerouslySetInnerHTML={{
            __html: `(function(){try{var t=localStorage.getItem('auvora-theme')||'system';var d=t==='system'?(window.matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light'):t;var r=document.documentElement;r.setAttribute('data-theme',d);r.classList.toggle('auvora-theme-dark',d==='dark');r.classList.toggle('auvora-theme-light',d==='light');r.style.colorScheme=d;}catch(e){}})();`,
          }}
        />
      </head>
      <body className="auvora-surface">
        <Providers>
          <a className="auvora-skip-link" href="#main-content">
            Skip to content
          </a>
          <AppChrome>{children}</AppChrome>
        </Providers>
      </body>
    </html>
  );
}
