// The shell needs only reachability. Never retain response bodies or credentials.
async function reachable(url: string, init: RequestInit): Promise<boolean> {
  try {
    const response = await fetch(url, { ...init, cache: 'no-store' });
    void response.body?.cancel().catch(() => undefined);
    // An expired session still shows the service is reachable.
    return response.status < 500;
  } catch {
    return false;
  }
}

export async function readAccountHealth(
  api: string,
  token: string | null,
  online: boolean,
  signal: AbortSignal,
) {
  const unavailable = { gatewayOk: false, accountApiOk: false, connectionsOk: false };
  if (!online || signal.aborted) return unavailable;
  const base = api.replace(/\/$/, '');
  const pending = new AbortController();
  const stop = () => pending.abort();
  signal.addEventListener('abort', stop, { once: true });
  const timeout = setTimeout(stop, 8000);
  try {
    const gatewayOk = await reachable(base + '/health', { signal: pending.signal });
    if (!gatewayOk || pending.signal.aborted) return unavailable;
    if (!token) return { gatewayOk, accountApiOk: null, connectionsOk: null };
    const options: RequestInit = {
      headers: { Accept: 'application/json', Authorization: 'Bearer ' + token },
      credentials: 'include',
      signal: pending.signal,
    };
    const [accountApiOk, connectionsOk] = await Promise.all([
      reachable(base + '/api/v1/me', options),
      reachable(base + '/api/v1/connections/dapps/permissions', options),
    ]);
    return { gatewayOk, accountApiOk, connectionsOk };
  } finally {
    clearTimeout(timeout);
    signal.removeEventListener('abort', stop);
  }
}
