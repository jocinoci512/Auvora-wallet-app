'use client';

import { createApiClient, getStoredAccessToken, setStoredAccessToken } from '../api-client';
import type { UserProfile } from '@auvora/sdk';
import { getOrCreateDeviceId, guessDeviceName } from './device';

export type AuthUser = {
  id: string;
  email: string;
  username?: string | null;
  displayName?: string | null;
  emailVerified?: boolean;
};

const WEB_SESSION = 'auvora_web_session_v1';
let generation = 0;
let pending: { token: string; generation: number; result: Promise<AuthUser | null> } | undefined;

function clearSession(): void {
  generation++;
  setStoredAccessToken(null);
  setStoredCsrfToken(null);
  setCachedUser(null);
  for (const key of [
    WEB_SESSION,
    'auvora_device_vault_v1',
    'auvora_wallet_public_session_v1',
    'auvora_account_prefs_v1',
    'auvora_portfolio_snapshot',
  ])
    sessionStorage.removeItem(key);
  // Retire legacy, unscoped snapshots without touching unrelated storage.
  for (const key of [
    'auvora.offline.v1:me-profile:profile',
    'auvora.offline.v1:portfolio:holdings',
    'auvora_account_prefs_v1',
  ])
    localStorage.removeItem(key);
  notifyAuthUserUpdated();
}

const USER_CACHE_KEY = 'auvora_auth_user_v1';
const CSRF_KEY = 'auvora_csrf_token_v1';

export function getCachedUser(): AuthUser | null {
  if (typeof window === 'undefined') return null;
  try {
    const raw = sessionStorage.getItem(USER_CACHE_KEY);
    if (!raw) return null;
    return JSON.parse(raw) as AuthUser;
  } catch {
    return null;
  }
}

export function setCachedUser(user: AuthUser | null): void {
  if (typeof window === 'undefined') return;
  if (!user) {
    sessionStorage.removeItem(USER_CACHE_KEY);
    return;
  }
  sessionStorage.setItem(USER_CACHE_KEY, JSON.stringify(user));
}

export function getStoredCsrfToken(): string | null {
  if (typeof window === 'undefined') return null;
  return sessionStorage.getItem(CSRF_KEY);
}

export function setStoredCsrfToken(token: string | null): void {
  if (typeof window === 'undefined') return;
  if (!token) sessionStorage.removeItem(CSRF_KEY);
  else sessionStorage.setItem(CSRF_KEY, token);
}

export function notifyAuthUserUpdated(): void {
  if (typeof window === 'undefined') return;
  window.dispatchEvent(new Event('auvora-auth-user-updated'));
}

export function isSignedIn(): boolean {
  return Boolean(getStoredAccessToken());
}

function toAuthUser(me: UserProfile): AuthUser {
  const name = [me.firstName, me.lastName].filter(Boolean).join(' ').trim();
  return {
    id: me.id,
    email: me.email,
    username: me.username?.trim() || null,
    displayName: name || null,
    emailVerified: me.emailVerified,
  };
}

function usernameFromEmail(email: string): string {
  const base =
    email
      .split('@')[0]
      ?.toLowerCase()
      .replace(/[^a-z0-9_]/g, '_')
      .replace(/_+/g, '_')
      .replace(/^_|_$/g, '') || 'auvora';
  const suffix = Date.now().toString(36).slice(-6);
  const combined = `${base.slice(0, 18)}_${suffix}`;
  return combined.slice(0, 28);
}

function applyClientTokens(client: ReturnType<typeof createApiClient>, csrf?: string | null): void {
  if (csrf) {
    setStoredCsrfToken(csrf);
    client.setCsrfToken(csrf);
  } else {
    const stored = getStoredCsrfToken();
    if (stored) client.setCsrfToken(stored);
  }
}

export async function signIn(email: string, password: string): Promise<AuthUser> {
  const client = createApiClient({ timeoutMs: 15_000 });
  const attempt = ++generation;
  const tokens = await client.login({
    email,
    password,
    deviceFingerprint: getOrCreateDeviceId(),
    deviceName: guessDeviceName(),
    devicePlatform: 'web',
    scopedRefresh: true,
    appVersion: 'web-alpha',
  });
  if (attempt !== generation) throw new Error('Sign-in superseded');
  clearSession();
  const current = generation;
  const user = toAuthUser(await client.getMe());
  if (current !== generation) throw new Error('Sign-in superseded');
  if (tokens.sessionId) sessionStorage.setItem(WEB_SESSION, tokens.sessionId);
  setStoredAccessToken(tokens.accessToken);
  applyClientTokens(client, tokens.csrfToken);
  setCachedUser(user);
  notifyAuthUserUpdated();
  return user;
}

export async function signUp(
  email: string,
  password: string,
  displayName?: string,
): Promise<{ userId: string; message: string }> {
  const client = createApiClient({ timeoutMs: 15_000 });
  const parts = (displayName || '').trim().split(/\s+/).filter(Boolean);
  return client.register({
    email,
    password,
    username: usernameFromEmail(email),
    ...(parts[0] ? { firstName: parts[0] } : {}),
    ...(parts[1] ? { lastName: parts.slice(1).join(' ') } : {}),
  });
}

export async function signOut(): Promise<void> {
  const client = createApiClient({ timeoutMs: 8_000 });
  applyClientTokens(client);
  clearSession();
  try {
    await client.logout();
  } catch {
    // Local sign-out already completed.
  }
}

export async function loadMe(): Promise<AuthUser | null> {
  const token = getStoredAccessToken();
  if (!token) {
    setCachedUser(null);
    return null;
  }
  const epoch = generation;
  if (pending?.token === token && pending.generation === epoch) return pending.result;
  const current = () => epoch === generation && token === getStoredAccessToken();
  const previous = getCachedUser();
  const result = (async () => {
    const client = createApiClient({ timeoutMs: 10_000 });
    applyClientTokens(client);
    try {
      let profile: UserProfile;
      try {
        profile = await client.getMe();
      } catch (error) {
        if (!current()) return null;
        if ((error as { status?: number })?.status !== 401) throw error;
        // Refresh cookies are shared between tabs. Never adopt a different profile.
        if (!previous?.id) {
          clearSession();
          return null;
        }
        const sessionId = sessionStorage.getItem(WEB_SESSION);
        // Duplicated tabs share the same cookie. Serialize rotation within that session only.
        const rotate = async () => {
          if (!current()) return null;
          return sessionId ? client.refresh(sessionId) : client.refresh();
        };
        const tokens =
          sessionId && window.navigator?.locks
            ? await window.navigator.locks.request('auvora-refresh-' + sessionId, rotate)
            : await rotate();
        if (!tokens || !current()) return null;
        if (sessionId && tokens.sessionId !== sessionId) {
          clearSession();
          return null;
        }
        profile = await client.getMe();
        if (!current()) return null;
        if (profile.id !== previous.id) {
          clearSession();
          return null;
        }
        setStoredAccessToken(tokens.accessToken);
        applyClientTokens(client, tokens.csrfToken);
        setCachedUser(toAuthUser(profile));
        notifyAuthUserUpdated();
        return getCachedUser();
      }
      if (!current()) return null;
      const user = toAuthUser(profile);
      if (previous && previous.id !== user.id) {
        clearSession();
        return null;
      }
      setCachedUser(user);
      if (JSON.stringify(previous) !== JSON.stringify(user)) notifyAuthUserUpdated();
      return user;
    } catch (error) {
      const status = (error as { status?: number })?.status;
      if (current() && (status === 401 || status === 403)) clearSession();
      return null;
    }
  })();
  pending = { token, generation: epoch, result };
  try {
    return await result;
  } finally {
    if (pending?.result === result) pending = undefined;
  }
}

export async function forgotPassword(email: string): Promise<string> {
  const client = createApiClient({ timeoutMs: 12_000 });
  const res = await client.forgotPassword(email);
  return res.message;
}

export async function resetPassword(token: string, newPassword: string): Promise<string> {
  const client = createApiClient({ timeoutMs: 12_000 });
  const res = await client.resetPassword(token, newPassword);
  return res.message;
}

export async function verifyEmail(token: string): Promise<string> {
  const client = createApiClient({ timeoutMs: 12_000 });
  const res = await client.verifyEmail(token);
  return res.message;
}

export async function resendVerification(email: string): Promise<string> {
  const client = createApiClient({ timeoutMs: 12_000 });
  const res = await client.resendVerification(email);
  return res.message;
}
