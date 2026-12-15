'use client';

import { useEffect, useMemo, useState, type ReactElement } from 'react';
import { AuvoraClientError } from '@auvora/sdk';
import { isSignedIn } from '../../lib/auth/session';
import { getStoredAccessToken } from '../../lib/api-client';
import { useAccountHealth } from '../../lib/account/account-health';
import { loadLiveActivity, type LiveActivityItem } from '../../lib/activity/live-activity';
import { applyQuotes, formatUsd, portfolioTotals, type Holding } from '../../lib/dashboard-demo';
import {
  classifyHttpStatus,
  issueCopy,
  type DashboardIssue,
} from '../../lib/dashboard/status-copy';
import { dashboardWalletEmptyCopy } from '../../lib/dashboard/wallet-empty-copy';
import {
  mergePricedHoldings,
  publishPortfolio,
  type PublishedPortfolio,
} from '../../lib/dashboard/publish-portfolio';
import { fetchPricesWithFailover } from '../../lib/portfolio/price-failover';
import { loadLivePortfolio } from '../../lib/portfolio/live-portfolio';
import { PortfolioDashboard } from '../premium/PremiumViews';
import {
  ensurePublicSessionFromDeviceVault,
  ensurePublicWalletsRegistered,
  hasInitializedWebWallet,
} from '../../lib/vault/wallet-public-session';
import { getUserPrefs } from '../../lib/wallet-experience/user-prefs';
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
  const [published, setPublished] = useState<PublishedPortfolio | null>(null);
  const [hint, setHint] = useState('');
  const [activity, setActivity] = useState<LiveActivityItem[]>([]);
  const [activityNote, setActivityNote] = useState('');
  const [issues, setIssues] = useState<DashboardIssue[]>([]);
  const [ready, setReady] = useState(false);
  const [hideBalances, setHideBalances] = useState(false);
  const [currency, setCurrency] = useState('USD');
  const [sessionEpoch, setSessionEpoch] = useState(0);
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
    setCurrency(getUserPrefs().currency);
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
    const onAuth = () => {
      setHoldings([]);
      setPublished(null);
      setActivity([]);
      setReady(false);
      setSignedIn(isSignedIn());
      setSessionEpoch((value) => value + 1);
    };
    window.addEventListener('auvora-auth-user-updated', onAuth);
    return () => window.removeEventListener('auvora-auth-user-updated', onAuth);
  }, []);

  useEffect(() => {
    let cancelled = false;
    const requestToken = getStoredAccessToken() ?? '';
    const stillCurrent = () => !cancelled && (getStoredAccessToken() ?? '') === requestToken;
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
        if (!stillCurrent()) return;
        setHoldings([]);
        setPublished(
          publishPortfolio({
            signedIn: isSignedIn(),
            portfolioState: 'live',
            holdings: [],
            generatedAt: null,
          }),
        );
        setHint('');
        setReady(true);
        return;
      }

      const portfolio = await loadLivePortfolio();
      if (!stillCurrent()) return;

      const signedInNow = isSignedIn();
      const snapshot = publishPortfolio({
        signedIn: signedInNow,
        portfolioState: portfolio.state,
        holdings: portfolio.holdings,
        generatedAt: portfolio.generatedAt,
      });
      if (
        portfolio.state === 'unavailable' &&
        signedInNow &&
        !hasInitializedWebWallet() &&
        snapshot.holdings.length === 0
      ) {
        nextIssues.push('rpc');
      }

      setHoldings(snapshot.holdings);
      setPublished(snapshot);
      setHint(portfolio.message);
      setIssues([...nextIssues]);
      setWalletReady(hasInitializedWebWallet());
      setReady(true);

      const activityResult = await loadLiveActivity();
      if (stillCurrent() && signedInNow && activityResult.state !== 'demo') {
        setActivity(activityResult.items);
        setActivityNote(activityResult.message);
      }

      if (snapshot.holdings.length === 0 || snapshot.state === 'demo') {
        /* A signed-in demo snapshot has no rows. Do not price the discarded sample. */
      } else {
        try {
          const prices = await fetchPricesWithFailover(
            snapshot.holdings.map((holding) => holding.symbol.toLowerCase()),
          );
          if (!stillCurrent()) return;
          const quoted = prices.quotes.length
            ? applyQuotes(snapshot.holdings, prices.quotes)
            : snapshot.holdings;
          const merged = mergePricedHoldings({
            signedIn: signedInNow,
            base: snapshot.holdings,
            priced: quoted,
            requestToken,
            currentToken: getStoredAccessToken() ?? '',
          });
          if (merged) {
            setHoldings(merged);
            setPublished(
              publishPortfolio({
                signedIn: signedInNow,
                portfolioState: portfolio.state === 'demo' ? 'unavailable' : portfolio.state,
                holdings: merged,
                generatedAt: snapshot.generatedAt,
              }),
            );
          }
          if (!prices.live && merged?.some((holding) => holding.balance > 0)) {
            nextIssues.push('market');
          }
          setHint(portfolio.message + (prices.sourceLabel ? ` · ${prices.sourceLabel}` : ''));
          setIssues([...nextIssues]);
        } catch {
          if (stillCurrent()) {
            nextIssues.push('market');
            setIssues([...nextIssues]);
          }
        }
      }

      if (!signedInNow) return;
      try {
        const summary = await web3Fetch<{ activeSessions?: number; pendingRequests?: number }>(
          '/api/v1/connections/dapps/sessions/summary',
        );
        if (stillCurrent()) {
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
        if (stillCurrent()) setIssues([...nextIssues]);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [sessionEpoch]);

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

  const view = published;
  const showDemo = view?.state === 'demo' && !signedIn;
  const viewMode = !ready || !view ? 'loading' : showDemo ? 'demo' : view.state;
  const total = viewMode === 'loading' || !view?.showCompleteTotal ? null : formatUsd(totals.total);
  const emptyGuide = dashboardWalletEmptyCopy({ signedIn, walletReady });
  const currencyNote =
    currency === 'USD' ? '' : `Your preference is ${currency}. Values shown here stay in USD.`;
  const notice = [
    showDemo ? '' : hint,
    view?.valuation === 'partial'
      ? 'Portfolio value is incomplete because some assets have no price.'
      : '',
    view?.valuation === 'none' && view.state === 'live'
      ? 'Quantities are shown. A complete dollar total is not available.'
      : '',
    currencyNote,
    activityNote,
    issues.map((issue) => issueCopy(issue).body).join(' '),
    health.level === 'degraded' ? health.message : '',
    sessions.live
      ? `Connected sessions: ${sessions.active}. Pending requests: ${sessions.pending}.`
      : '',
    viewMode === 'empty' || viewMode === 'unavailable' ? emptyGuide.body : '',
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
          : (formatUpdated(view?.generatedAt ?? null) ?? undefined),
        notice: notice || undefined,
        assets: (showDemo ? holdings : (view?.holdings ?? [])).map((holding) => ({
          id: holding.id,
          name: holding.name,
          symbol: holding.symbol,
          network: holding.network,
          quantity: `${holding.balanceText ?? formatQuantity(holding.balance)} ${holding.symbol}`,
          value: holding.valueUsd > 0 ? formatUsd(holding.valueUsd) : '—',
          href: `/assets/${encodeURIComponent(holding.id)}`,
        })),
        activity: activity.map((item) => ({
          id: item.id,
          title: item.title,
          subtitle: [item.network, item.status, item.createdAt].filter(Boolean).join(' · '),
          amount: item.amount,
          incoming: item.incoming,
          href: `/activity/${encodeURIComponent(item.id)}`,
        })),
        history: [],
        walletLabel:
          holdings[0]?.walletLabel ?? (walletReady ? 'Wallet on this device' : emptyGuide.title),
        walletDescription: signedIn ? 'Signing in does not unlock wallet keys.' : emptyGuide.body,
        sendHref: signedIn ? '/send' : undefined,
        receiveHref: signedIn ? '/receive' : undefined,
        manageHref: emptyGuide.actionHref,
        hideBalances,
        hideControl: (
          <>
            <button
              type="button"
              className="btn ghost"
              onClick={toggleHide}
              aria-pressed={hideBalances}
            >
              {hideBalances ? 'Show balances' : 'Hide balances'}
            </button>
            {signedIn ? (
              <button
                type="button"
                className="btn ghost"
                onClick={() => {
                  setReady(false);
                  setSessionEpoch((value) => value + 1);
                  health.refresh();
                }}
              >
                Retry
              </button>
            ) : null}
          </>
        ),
      }}
    />
  );
}

function formatQuantity(balance: number): string {
  if (!Number.isFinite(balance)) return '—';
  return new Intl.NumberFormat('en-US', {
    maximumFractionDigits: 18,
    useGrouping: false,
  }).format(balance);
}
