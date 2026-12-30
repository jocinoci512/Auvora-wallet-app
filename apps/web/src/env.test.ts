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
