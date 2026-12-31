import { createApiClient, getStoredAccessToken, setStoredAccessToken } from '../api-client';
import { getCachedUser, loadMe, setCachedUser, signIn, signOut } from './session';

jest.mock('../api-client', () => ({
  createApiClient: jest.fn(),
  getStoredAccessToken: () => sessionStorage.getItem('access'),
  setStoredAccessToken: (token: string | null) =>
    token ? sessionStorage.setItem('access', token) : sessionStorage.removeItem('access'),
}));

function storage() {
  const items = new Map<string, string>();
  return {
    getItem: (key: string) => items.get(key) ?? null,
    setItem: (key: string, value: string) => items.set(key, value),
    removeItem: (key: string) => items.delete(key),
  };
}
const a = { id: 'a', email: 'a@example.invalid' };
const b = { id: 'b', email: 'b@example.invalid' };
const rejected = { status: 401 };
const getMe = jest.fn(),
  refresh = jest.fn(),
  logout = jest.fn(),
  login = jest.fn(),
  dispatchEvent = jest.fn();
beforeEach(() => {
  jest.resetAllMocks();
  Object.defineProperties(globalThis, {
    window: { value: { dispatchEvent }, configurable: true },
    sessionStorage: { value: storage(), configurable: true },
    localStorage: { value: storage(), configurable: true },
  });
  (createApiClient as jest.Mock).mockReturnValue({
    getMe,
    refresh,
    logout,
    login,
    setCsrfToken: jest.fn(),
  });
  setStoredAccessToken('first');
  setCachedUser(a);
});
it('discards a late profile and clears private snapshots on switch', async () => {
  let finish!: (profile: typeof a) => void;
  getMe
    .mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          finish = resolve;
        }),
    )
    .mockResolvedValueOnce(b);
  sessionStorage.setItem('auvora_portfolio_snapshot', 'old');
  localStorage.setItem('auvora.offline.v1:me-profile:profile', 'old');
  const old = loadMe();
  login.mockResolvedValue({ accessToken: 'second' });
  await signIn(b.email, 'synthetic');
  finish(a);
  expect(await old).toBeNull();
  expect(getCachedUser()?.id).toBe('b');
  expect(sessionStorage.getItem('auvora_portfolio_snapshot')).toBeNull();
  expect(localStorage.getItem('auvora.offline.v1:me-profile:profile')).toBeNull();
});
it('cannot resurrect credentials after logout during refresh', async () => {
  let finish!: (value: unknown) => void;
  getMe.mockRejectedValueOnce(rejected);
  refresh.mockImplementation(
    () =>
      new Promise((resolve) => {
        finish = resolve;
      }),
  );
  const old = loadMe();
  await Promise.resolve();
  await signOut();
  finish({ accessToken: 'late' });
  expect(await old).toBeNull();
  expect(getStoredAccessToken()).toBeNull();
  expect(getCachedUser()).toBeNull();
});
it('shares one refresh and rejects a different cookie identity', async () => {
  getMe.mockRejectedValueOnce(rejected).mockResolvedValueOnce(b);
  refresh.mockResolvedValue({ accessToken: 'second' });
  expect(await Promise.all([loadMe(), loadMe()])).toEqual([null, null]);
  expect(getMe).toHaveBeenCalledTimes(2);
  expect(refresh).toHaveBeenCalledTimes(1);
  expect(getStoredAccessToken()).toBeNull();
});
it('rotates once for the same account and suppresses unchanged updates', async () => {
  getMe.mockRejectedValueOnce(rejected).mockResolvedValue(a);
  refresh.mockResolvedValue({ accessToken: 'rotated' });
  await Promise.all([loadMe(), loadMe()]);
  expect(getStoredAccessToken()).toBe('rotated');
  await loadMe();
  expect(dispatchEvent).toHaveBeenCalledTimes(1);
});
it('does not refresh or return a cached profile on an outage', async () => {
  getMe.mockRejectedValue({ status: 503 });
  expect(await loadMe()).toBeNull();
  expect(refresh).not.toHaveBeenCalled();
});

it('scopes new logins to one session, then clears the selector on sign-out', async () => {
  login.mockResolvedValue({ accessToken: 'fresh', sessionId: 'tab-one' });
  getMe.mockResolvedValue(a);
  await signIn(a.email, 'synthetic');
  expect(login).toHaveBeenCalledWith(expect.objectContaining({ scopedRefresh: true }));
  getMe.mockRejectedValueOnce(rejected);
  refresh.mockResolvedValue({ accessToken: 'next', sessionId: 'tab-one' });
  await loadMe();
  expect(refresh).toHaveBeenCalledWith('tab-one');
  expect(getStoredAccessToken()).toBe('next');
  await signOut();
  expect(sessionStorage.getItem('auvora_web_session_v1')).toBeNull();
});

it('refuses a refresh for another session even with the same profile', async () => {
  sessionStorage.setItem('auvora_web_session_v1', 'first');
  getMe.mockRejectedValueOnce(rejected);
  refresh.mockResolvedValue({ sessionId: 'other', accessToken: 'different' });
  expect(await loadMe()).toBeNull();
  expect(getMe).toHaveBeenCalledTimes(1);
  expect(getStoredAccessToken()).toBeNull();
});
