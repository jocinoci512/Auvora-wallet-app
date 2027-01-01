'use client';

/**
 * Canonical Auvora connectivity / account-health for Web shell.
 * Header Online/Degraded/Offline must match page banners — not navigator.onLine alone.
 */

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactElement,
  type ReactNode,
} from 'react';
import { env } from '../../env';
import { getStoredAccessToken } from '../api-client';
import { readAccountHealth } from './read-health';

export type AccountHealthLevel = 'online' | 'degraded' | 'offline';

export type AccountHealthSnapshot = {
  level: AccountHealthLevel;
  gatewayOk: boolean;
  accountApiOk: boolean | null;
  connectionsOk: boolean | null;
  message: string;
  checkedAt: string | null;
  refresh: () => void;
};

const AccountHealthContext = createContext<AccountHealthSnapshot>({
  level: 'online',
  gatewayOk: true,
  accountApiOk: null,
  connectionsOk: null,
  message: 'Checking…',
  checkedAt: null,
  refresh: () => undefined,
});

export function useAccountHealth(): AccountHealthSnapshot {
  return useContext(AccountHealthContext);
}

export function AccountHealthProvider({ children }: { children: ReactNode }): ReactElement {
  const [gatewayOk, setGatewayOk] = useState(true);
  const [accountApiOk, setAccountApiOk] = useState<boolean | null>(null);
  const [connectionsOk, setConnectionsOk] = useState<boolean | null>(null);
  const [checkedAt, setCheckedAt] = useState<string | null>(null);
  const [tick, setTick] = useState(0);

  const refresh = useCallback(() => setTick((n) => n + 1), []);

  useEffect(() => {
    const controller = new AbortController();
    const cancel = () => controller.abort();
    const token = getStoredAccessToken();
    window.addEventListener('pagehide', cancel);
    void readAccountHealth(
      env.NEXT_PUBLIC_API_URL,
      token,
      navigator.onLine,
      controller.signal,
    ).then((health) => {
      if (controller.signal.aborted || token !== getStoredAccessToken()) return;
      setGatewayOk(health.gatewayOk);
      setAccountApiOk(health.accountApiOk);
      setConnectionsOk(health.connectionsOk);
      setCheckedAt(new Date().toISOString());
    });
    return () => {
      window.removeEventListener('pagehide', cancel);
      cancel();
    };
  }, [tick]);

  useEffect(() => {
    const onShow = (event: PageTransitionEvent) => {
      if (event.persisted) refresh();
    };
    const id = window.setInterval(() => {
      if (!document.hidden && navigator.onLine) refresh();
    }, 45_000);
    window.addEventListener('pageshow', onShow);
    window.addEventListener('online', refresh);
    window.addEventListener('offline', refresh);
    window.addEventListener('auvora-auth-user-updated', refresh);
    return () => {
      window.clearInterval(id);
      window.removeEventListener('pageshow', onShow);
      window.removeEventListener('online', refresh);
      window.removeEventListener('offline', refresh);
      window.removeEventListener('auvora-auth-user-updated', refresh);
    };
  }, [refresh]);

  const value = useMemo<AccountHealthSnapshot>(() => {
    const deviceOnline = typeof navigator === 'undefined' ? true : navigator.onLine;
    let level: AccountHealthLevel = 'online';
    let message = 'Connected to Auvora';
    if (!deviceOnline || !gatewayOk) {
      level = 'offline';
      message = !deviceOnline ? 'This device is offline' : 'Cannot reach Auvora';
    } else if (accountApiOk === false || connectionsOk === false) {
      level = 'degraded';
      message = 'Some Auvora services are temporarily unavailable';
    }
    return {
      level,
      gatewayOk,
      accountApiOk,
      connectionsOk,
      message,
      checkedAt,
      refresh,
    };
  }, [gatewayOk, accountApiOk, connectionsOk, checkedAt, refresh]);

  return <AccountHealthContext.Provider value={value}>{children}</AccountHealthContext.Provider>;
}
