import { isTransientHttpError, withGetRetry } from './get-retry';

describe('transient GET failures', () => {
  it.each([429, 502, 503, 504])('retries HTTP %i even without a code in the message', (status) => {
    const error = Object.assign(new Error('Upstream unavailable'), { status });
    expect(isTransientHttpError(error)).toBe(true);
  });

  it.each([400, 401, 403, 404])('does not retry HTTP %i based on message text', (status) => {
    const error = Object.assign(new Error('Could not fetch network data'), { status });
    expect(isTransientHttpError(error)).toBe(false);
  });

  it('retries the WebKit fetch error once and recovers', async () => {
    const read = jest.fn().mockRejectedValueOnce(new TypeError('Load failed')).mockResolvedValue(7);
    await expect(
      withGetRetry(read, { retryIf: isTransientHttpError, maxAttempts: 2, initialDelayMs: 0 }),
    ).resolves.toBe(7);
    expect(read).toHaveBeenCalledTimes(2);
  });

  it('does not classify unrelated application errors as WebKit fetch failures', () => {
    expect(isTransientHttpError(new Error('Load failed'))).toBe(false);
    expect(isTransientHttpError(new TypeError('Load failed validation'))).toBe(false);
  });
});

describe('withGetRetry', () => {
  it('caps attempts', async () => {
    let calls = 0;
    await expect(
      withGetRetry(
        async () => {
          calls += 1;
          throw new Error('boom');
        },
        { maxAttempts: 3, initialDelayMs: 0, maxDelayMs: 0 },
      ),
    ).rejects.toThrow('boom');
    expect(calls).toBe(3);
  });

  it('returns after transient failure', async () => {
    let calls = 0;
    const value = await withGetRetry(
      async () => {
        calls += 1;
        if (calls < 2) throw new Error('transient');
        return 7;
      },
      { maxAttempts: 3, initialDelayMs: 0, maxDelayMs: 0 },
    );
    expect(value).toBe(7);
    expect(calls).toBe(2);
  });
});
