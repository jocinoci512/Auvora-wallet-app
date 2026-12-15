'use client';

import { useEffect, useMemo, useState, type ReactElement } from 'react';
import { AuvoraClientError } from '@auvora/sdk';
import { isSignedIn } from '../../lib/auth/session';
import { useAccountHealth } from '../../lib/account/account-health';
import { applyQuotes, formatUsd, portfolioTotals, type Holding } from '../../lib/dashboard-demo';
import { classifyHttpStatus, type DashboardIssue } from '../../lib/dashboard/status-copy';
import { fetchPricesWithFailover } from '../../lib/portfolio/price-failover';
import { loadLivePortfolio } from '../../lib/portfolio/live-portfolio';
import { PortfolioDashboard } from '../premium/PremiumViews';
import {
  ensurePublicSessionFromDeviceVault,
  ensurePublicWalletsRegistered,
  hasInitializedWebWallet,
} from '../../lib/vault/wallet-public-session';
import { web3Fetch } from '../../lib/web3/api';
import '../../app/wallet-dashboard.css';

function formatUpdated(iso: string | null): string | null {
  if (!iso) return null;
  const then = new Date(iso).getTime();
  if (!Number.isFinite(then)) return null;
  const mins = Math.max(0, Math.round((Date.now() - then) / 60000));
  if (mins < 1) return 'Updated just now';
  if (mins === 1) return 'Updated 1 minute ago';
  if (mins < 60) return `Updated ${mins} minutes ago`;
  return `Updated ${new Date(iso).toLocaleString()}`;
}

export function DashboardExperience(): ReactElement {
  const health = useAccountHealth();
  const [holdings, setHoldings] = useState<Holding[]>([]);
  const [mode, setMode] = useState<'demo' | 'live' | 'empty'>('empty');
  const [hint, setHint] = useState('');
  const [updatedAt, setUpdatedAt] = useState<string | null>(null);
  const [issues, setIssues] = useState<DashboardIssue[]>([]);
  const [ready, setReady] = useState(false);
  const [hideBalances, setHideBalances] = useState(false);
  const [sessions, setSessions] = useState<{ active: number; pending: number; live: boolean }>({
    active: 0,
    pending: 0,
    live: false,
  });
  const [signedIn, setSignedIn] = useState(false);
  const [walletReady, setWalletReady] = useState(false);

  useEffect(() => {
    try {
      setHideBalances(localStorage.getItem('auvora_hide_balances_v1') === '1');
    } catch {
      /* ignore */
    }
    setSignedIn(isSignedIn());
    try {
      const session = ensurePublicSessionFromDeviceVault();
      setWalletReady(Boolean(session?.ethereumAddress) || hasInitializedWebWallet());
      if (session && !session.registered) {
        void ensurePublicWalletsRegistered(session).then((next) => {
          setWalletReady(Boolean(next?.ethereumAddress) || hasInitializedWebWallet());
        });
      }
    } catch {
      setWalletReady(hasInitializedWebWallet());
    }
  }, []);

  useEffect(() => {
    let cancelled = false;
    void (async () => {
      const nextIssues: DashboardIssue[] = [];
      if (typeof navigator !== 'undefined' && !navigator.onLine) {
        nextIssues.push('offline');
      }

      const preview =
        typeof window !== 'undefined'
          ? new URLSearchParams(window.location.search).get('preview')
          : null;
      if (preview === 'loading') {
        return;
      }
      if (preview === 'empty') {
        if (cancelled) return;
        setHoldings([]);
        setMode('empty');
        setHint('');
        setReady(true);
        return;
      }

      const portfolio = await loadLivePortfolio();
      if (cancelled) return;

      let rows = portfolio.holdings;
      // Chain RPC delay is informational — do not treat empty registration as outage
      // when the local vault is already unlocked on this device.
      if (
        portfolio.state === 'unavailable' &&
        isSignedIn() &&
        !hasInitializedWebWallet() &&
        rows.length === 0
      ) {
        nextIssues.push('rpc');
      }

      setHoldings(isSignedIn() && portfolio.state === 'demo' ? [] : rows);
      setMode(
        isSignedIn() && portfolio.state === 'demo'
          ? 'empty'
          : portfolio.state === 'demo'
            ? 'demo'
            : rows.length
              ? 'live'
              : 'empty',
      );
      setUpdatedAt(portfolio.generatedAt ?? (rows.length ? new Date().toISOString() : null));
      setHint(portfolio.message);
      setIssues([...nextIssues]);
      setWalletReady(hasInitializedWebWallet());
      setReady(true);

      try {
        const prices = await fetchPricesWithFailover(rows.map((h) => h.symbol.toLowerCase()));
        if (cancelled) return;
        if (prices.quotes.length) {
          rows = applyQuotes(rows, prices.quotes);
          setHoldings(rows);
        }
        if (!prices.live && rows.some((h) => h.balance > 0)) {
          nextIssues.push('market');
        }
        setHint(portfolio.message + (prices.sourceLabel ? ` · ${prices.sourceLabel}` : ''));
        setIssues([...nextIssues]);
      } catch {
        if (!cancelled) {
          nextIssues.push('market');
          setIssues([...nextIssues]);
        }
      }

      if (!isSignedIn()) return;
      try {
        const summary = await web3Fetch<{ activeSessions?: number; pendingRequests?: number }>(
          '/api/v1/connections/dapps/sessions/summary',
        );
        if (!cancelled) {
          setSessions({
            active: Number(summary.activeSessions ?? 0),
            pending: Number(summary.pendingRequests ?? 0),
            live: true,
          });
        }
      } catch (err) {
        const status = err instanceof AuvoraClientError ? err.status : undefined;
        const classified = classifyHttpStatus(status);
        if (classified && !nextIssues.includes(classified)) nextIssues.push(classified);
        else if (!nextIssues.includes('backend')) nextIssues.push('backend');
        if (!cancelled) setIssues([...nextIssues]);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, []);

  const totals = useMemo(() => portfolioTotals(holdings), [holdings]);

  function toggleHide(): void {
    setHideBalances((prev) => {
      const next = !prev;
      try {
        localStorage.setItem('auvora_hide_balances_v1', next ? '1' : '0');
      } catch {
        /* ignore */
      }
      return next;
    });
  }

  const showDemo = mode === 'demo' && !signedIn;
  const priced = holdings.some((holding) => holding.valueUsd > 0);
  const hasBalance = holdings.some((holding) => holding.balance > 0);
  const offline = issues.includes('offline');
  const viewMode = !ready
    ? 'loading'
    : showDemo
      ? 'demo'
      : offline
        ? 'unavailable'
        : holdings.length
          ? 'live'
          : 'empty';
  const total =
    viewMode === 'loading' || viewMode === 'unavailable'
      ? null
      : viewMode === 'empty'
        ? '$0.00'
        : hasBalance && !priced && !showDemo
          ? null
          : formatUsd(totals.total);
  const notice = [
    showDemo ? '' : hint,
    issues.includes('market')
      ? 'Market prices are unavailable, so dollar values are not shown.'
      : '',
    offline ? 'This browser appears to be offline.' : '',
    health.level === 'degraded' ? health.message : '',
    sessions.live
      ? `Connected sessions: ${sessions.active}. Pending requests: ${sessions.pending}.`
      : '',
  ]
    .filter(Boolean)
    .join(' ');

  return (
    <PortfolioDashboard
      model={{
        mode: viewMode,
        total,
        updatedLabel: showDemo
          ? 'Illustrative balance'
          : (formatUpdated(updatedAt) ??
            (hasBalance && !priced ? 'Quantity confirmed · price unavailable' : undefined)),
        notice: notice || undefined,
        assets: holdings.map((holding) => ({
          id: holding.id,
          name: holding.name,
          symbol: holding.symbol,
          network: holding.network,
          quantity: `${holding.balance.toLocaleString(undefined, { maximumFractionDigits: 8 })} ${holding.symbol}`,
          value: holding.valueUsd > 0 ? formatUsd(holding.valueUsd) : '—',
          href: `/assets/${encodeURIComponent(holding.id)}`,
        })),
        activity: [],
        history: [],
        walletLabel:
          holdings[0]?.walletLabel ??
          (walletReady ? 'Wallet on this device' : 'No wallet on this browser'),
        walletDescription: signedIn
          ? 'Signing in does not unlock wallet keys.'
          : 'Sign in to load registered public addresses.',
        sendHref: signedIn ? '/send' : undefined,
        receiveHref: signedIn ? '/receive' : undefined,
        manageHref: '/wallets',
        hideBalances,
        hideControl: (
          <button
            type="button"
            className="btn ghost"
            onClick={toggleHide}
            aria-pressed={hideBalances}
          >
            {hideBalances ? 'Show balances' : 'Hide balances'}
          </button>
        ),
      }}
    />
  );
}
