describe('production gateway policy', () => {
  const original = process.env;
  afterEach(() => {
    process.env = original;
  });

  function load(url: string, target = 'production'): void {
    process.env = { ...original, VERCEL_ENV: target, NEXT_PUBLIC_API_URL: url };
    jest.isolateModules(() => {
      jest.requireActual('./env');
    });
  }

  it.each([
    'http://gateway.example.invalid',
    'https://localhost.',
    'https://127.0.0.2',
    'https://[::1]',
    'https://user@gateway.example.invalid',
    'https://gateway.example.invalid?debug=1',
    'https://gateway.example.invalid#fragment',
  ])('rejects %s', (url) => {
    expect(() => load(url)).toThrow('Production requires an HTTPS gateway');
  });

  it('accepts HTTPS and preserves local QA', () => {
    expect(() => load('https://gateway.example.invalid')).not.toThrow();
    expect(() => load('http://127.0.0.1:4000', 'development')).not.toThrow();
  });
});

describe('public browser configuration', () => {
  const original = process.env;
  afterEach(() => {
    process.env = original;
  });
  it.each(['API', 'APP', 'ADMIN', 'DOCS', 'STATUS', 'MARKETING', 'CDN_ASSET_BASE'])(
    'rejects invalid %s URLs without printing the value',
    (key) => {
      const name = 'NEXT_PUBLIC_' + key + '_URL';
      process.env = { ...original, VERCEL_ENV: 'development', [name]: 'relative/path' };
      expect(() =>
        jest.isolateModules(() => {
          jest.requireActual('./env');
        }),
      ).toThrow(name + ' must be an absolute URL.');
    },
  );
  it('preserves defaults for empty deployment settings', () => {
    process.env = {
      ...original,
      VERCEL_ENV: 'development',
      NEXT_PUBLIC_API_URL: '',
      NEXT_PUBLIC_DOCS_URL: '',
      NEXT_PUBLIC_APP_NAME: '',
    };
    jest.isolateModules(() => {
      expect(jest.requireActual('./env').env).toMatchObject({
        NEXT_PUBLIC_API_URL: 'http://localhost:4000',
        NEXT_PUBLIC_DOCS_URL: undefined,
        NEXT_PUBLIC_APP_NAME: 'Auvora Wallet',
      });
    });
  });
});
