import { isTransientHttpError, withGetRetry } from './get-retry';

describe('transient GET failures', () => {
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
