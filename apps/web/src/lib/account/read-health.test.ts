import { readAccountHealth } from './read-health';

const original = globalThis.fetch;
const request = jest.fn();
const api = 'https://qa.example.invalid/';
let scope: AbortController;
beforeEach(() => {
  scope = new AbortController();
  request.mockReset();
  globalThis.fetch = request;
});
afterEach(() => {
  scope.abort();
  globalThis.fetch = original;
  jest.useRealTimers();
});

it('sends nothing offline or when the screen has already closed', async () => {
  await readAccountHealth(api, 'fixture', false, scope.signal);
  scope.abort();
  await readAccountHealth(api, 'fixture', true, scope.signal);
  expect(request).not.toHaveBeenCalled();
});
it('probes only the gateway for signed-out visitors', async () => {
  request.mockResolvedValue({ status: 200 });
  expect(await readAccountHealth(api, null, true, scope.signal)).toEqual({
    gatewayOk: true,
    accountApiOk: null,
    connectionsOk: null,
  });
  expect(request).toHaveBeenCalledTimes(1);
  expect(request.mock.calls[0]?.[1].headers).toBeUndefined();
});
it('skips protected reads on gateway failure', async () => {
  request.mockResolvedValue({ status: 503 });
  expect((await readAccountHealth(api, 'fixture', true, scope.signal)).gatewayOk).toBe(false);
  expect(request).toHaveBeenCalledTimes(1);
});
it('runs both protected reads concurrently and distinguishes a sign-in challenge from downtime', async () => {
  let complete!: (value: { status: number }) => void;
  request
    .mockResolvedValueOnce({ status: 200 })
    .mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          complete = resolve;
        }),
    )
    .mockResolvedValueOnce({ status: 503 });
  const response = readAccountHealth(api, 'fixture', true, scope.signal);
  await new Promise((resolve) => setTimeout(resolve, 0));
  expect(request).toHaveBeenCalledTimes(3);
  complete({ status: 401 });
  await expect(response).resolves.toEqual({
    gatewayOk: true,
    accountApiOk: true,
    connectionsOk: false,
  });
});
it.each(['navigation', 'timeout'])('cancels a slow gateway read on %s', async (mode) => {
  jest.useFakeTimers();
  request.mockImplementation(
    (_url: string, init: RequestInit) =>
      new Promise((_resolve, reject) => {
        init.signal?.addEventListener('abort', () => reject(new Error('cancelled')));
      }),
  );
  const response = readAccountHealth(api, 'fixture', true, scope.signal);
  if (mode === 'navigation') scope.abort();
  else jest.advanceTimersByTime(8000);
  expect((await response).gatewayOk).toBe(false);
  expect(request).toHaveBeenCalledTimes(1);
  expect(jest.getTimerCount()).toBe(0);
});
