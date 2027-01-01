/** Vercel / CI often inject empty strings for unset UI fields — treat as omitted. */
function emptyToUndefined(value: string | undefined): string | undefined {
  return value === '' ? undefined : value;
}

function assertPublicProductionApiUrl(url: string): string {
  if (process.env['VERCEL_ENV'] !== 'production') return url;
  const api = new URL(url);
  const host = api.hostname.toLowerCase().replace(/\.$/, '');
  if (
    api.protocol !== 'https:' ||
    api.username ||
    api.password ||
    api.search ||
    api.hash ||
    host === 'localhost' ||
    host.endsWith('.localhost') ||
    host.startsWith('127.') ||
    host === '[::1]' ||
    host === '0.0.0.0'
  ) {
    throw new Error('Production requires an HTTPS gateway without credentials, query or fragment.');
  }
  return url;
}

// Keep public configuration validation small enough for the initial browser bundle.
function optionalUrl(value: string | undefined, name: string): string | undefined {
  if (!value) return undefined;
  try {
    new URL(value);
  } catch {
    throw new Error(name + ' must be an absolute URL.');
  }
  return value;
}

export const env = {
  NEXT_PUBLIC_API_URL:
    optionalUrl(process.env['NEXT_PUBLIC_API_URL'], 'NEXT_PUBLIC_API_URL') ??
    'http://localhost:4000',
  NEXT_PUBLIC_APP_NAME: emptyToUndefined(process.env['NEXT_PUBLIC_APP_NAME']) ?? 'Auvora Wallet',
  NEXT_PUBLIC_APP_URL: optionalUrl(process.env['NEXT_PUBLIC_APP_URL'], 'NEXT_PUBLIC_APP_URL'),
  NEXT_PUBLIC_ADMIN_URL: optionalUrl(process.env['NEXT_PUBLIC_ADMIN_URL'], 'NEXT_PUBLIC_ADMIN_URL'),
  NEXT_PUBLIC_DOCS_URL: optionalUrl(process.env['NEXT_PUBLIC_DOCS_URL'], 'NEXT_PUBLIC_DOCS_URL'),
  NEXT_PUBLIC_STATUS_URL: optionalUrl(
    process.env['NEXT_PUBLIC_STATUS_URL'],
    'NEXT_PUBLIC_STATUS_URL',
  ),
  NEXT_PUBLIC_MARKETING_URL: optionalUrl(
    process.env['NEXT_PUBLIC_MARKETING_URL'],
    'NEXT_PUBLIC_MARKETING_URL',
  ),
  NEXT_PUBLIC_CDN_ASSET_BASE_URL: optionalUrl(
    process.env['NEXT_PUBLIC_CDN_ASSET_BASE_URL'],
    'NEXT_PUBLIC_CDN_ASSET_BASE_URL',
  ),
  NEXT_PUBLIC_WC_PROJECT_ID: emptyToUndefined(process.env['NEXT_PUBLIC_WC_PROJECT_ID']),
};

export type AppEnv = typeof env;

assertPublicProductionApiUrl(env.NEXT_PUBLIC_API_URL);
