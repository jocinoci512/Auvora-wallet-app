/** Example launch policy for Next metadata, robots and sitemap. Deliberately disabled by default.
 * Wire to an approved deployment configuration; no automatic launch/indexing. */
export const PUBLIC_ROUTES = [
  '/',
  '/learn',
  '/learn/self-custody',
  '/learn/network-fees',
  '/learn/erc20-and-trc20',
  '/learn/bitcoin',
  '/learn/recovery-phrase',
  '/learn/wallet-security',
  '/learn/ethereum',
  '/company',
  '/help',
  '/trust',
  '/legal/privacy',
  '/legal/terms',
  '/account-deletion',
] as const;
export const SITE_ORIGIN = 'https://auvorawallet.com';
export function publicPageMayIndex(pathname: string, approvedPublicLaunch: boolean): boolean {
  return approvedPublicLaunch && (PUBLIC_ROUTES as readonly string[]).includes(pathname);
}
export function sitemapEntries(approvedPublicLaunch: boolean) {
  return approvedPublicLaunch
    ? PUBLIC_ROUTES.map((path) => ({ url: new URL(path, SITE_ORIGIN).toString() }))
    : [];
}
export function robotsPolicy(approvedPublicLaunch: boolean) {
  return approvedPublicLaunch
    ? {
        rules: {
          userAgent: '*',
          allow: '/',
          disallow: [
            '/auth/',
            '/dashboard',
            '/portfolio',
            '/activity',
            '/settings/',
            '/wallets/',
            '/api/',
            '/send',
            '/receive',
            '/connections',
            '/market',
            '/admin/',
          ],
        },
        sitemap: `${SITE_ORIGIN}/sitemap.xml`,
      }
    : { rules: { userAgent: '*', disallow: '/' } };
}
export const HOME_META = {
  title: 'Auvora Wallet — Self-custody crypto wallet',
  description:
    'Explore Auvora Wallet, a self-custody digital asset experience designed around clarity, control and informed transaction decisions.',
  canonical: SITE_ORIGIN,
};
