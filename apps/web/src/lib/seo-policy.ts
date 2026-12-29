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
  title: 'Auvora Wallet | Android self-custody and web companion',
  description:
    'Explore the Auvora Android self-custody wallet and its web companion for tracking public addresses and markets. Private alpha. Deposits and transfers are disabled.',
  canonical: SITE_ORIGIN,
};
