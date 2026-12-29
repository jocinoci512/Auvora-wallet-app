'use client';

import Link from 'next/link';
import { useCallback, useEffect, useMemo, useRef, useState, type ReactElement } from 'react';
import { DonutChart } from '../charts/Charts';
import { CountUp } from '../charts/CountUp';
import {
  DEMO_HOLDINGS,
  applyQuotes,
  formatPct,
  formatUsd,
  portfolioTotals,
  type Holding,
  type PerformancePoint,
} from '../../lib/dashboard-demo';
import { buildPortfolioInsights, computePortfolioHealthScore } from '../../lib/insights/demo';
import { getStoredAccessToken } from '../../lib/api-client';
import { getCachedUser } from '../../lib/auth/session';
import { useOnlineStatus } from '../../lib/offline/online-status';
import { formatQuote } from '../../lib/market-format';
import { displayFiat, displayQuantity } from '../../lib/portfolio/balance-reading';
import { loadLivePortfolio, type PortfolioDataState } from '../../lib/portfolio/live-portfolio';
import { fetchPricesWithFailover } from '../../lib/portfolio/price-failover';
import { PlatformShell } from '../platform/PlatformShell';
import '../../app/dashboard.css';

const COLORS = [
  'var(--cx-lagoon, var(--auvora-color-primary))',
  '#3d4f5f',
  '#84caff',
  '#f5b942',
  '#9db0c0',
];

type SortKey = 'value' | 'change' | 'symbol' | 'allocation';
type PortfolioCachePayload = {
  holdings: Holding[];
  performance: PerformancePoint[];
};

export function PortfolioExperience(): ReactElement {
  const { online } = useOnlineStatus();
  const [query, setQuery] = useState('');
  const [network, setNetwork] = useState('all');
  const [sort, setSort] = useState<SortKey>('value');
  const [openId, setOpenId] = useState<string | null>(null);
  const [holdings, setHoldings] = useState<Holding[]>([]);
  const [fromCache, setFromCache] = useState(false);
  const [cacheAgeLabel, setCacheAgeLabel] = useState<string | null>(null);
  const [dataState, setDataState] = useState<PortfolioDataState>('unavailable');
  const [pricesKnown, setPricesKnown] = useState(false);
  const [dataMessage, setDataMessage] = useState<string>('Loading portfolio…');
  const [loading, setLoading] = useState(true);
  const [score, setScore] = useState(0);
  const [factors, setFactors] = useState(() => computePortfolioHealthScore([]).factors);
  const [insights, setInsights] = useState(() => buildPortfolioInsights([]).slice(0, 3));

  const sequence = useRef(0);
  const invalidate = useCallback(() => {
    sequence.current += 1;
  }, []);
  const hydrate = useCallback(
    async (preferLive: boolean) => {
      setLoading(true);
      const token = getStoredAccessToken();
      const owner = token && getCachedUser()?.id;
      const request = ++sequence.current;
      const current = () => request === sequence.current && token === getStoredAccessToken();
      let cached: { savedAt: number; data: PortfolioCachePayload } | null = null;
      try {
        const snapshot = JSON.parse(sessionStorage.getItem('auvora_portfolio_snapshot') || 'null');
        if (owner && snapshot?.owner === owner && Date.now() - snapshot.savedAt < 43200000)
          cached = snapshot;
      } catch {
        /* Storage may be unavailable. */
      }
      if (!preferLive && cached?.data?.holdings?.length) {
        setHoldings(cached.data.holdings);
        setPricesKnown(
          cached.data.holdings.every(
            (holding) =>
              holding.balanceState !== 'unavailable' &&
              (holding.balance === 0 || holding.priceUsd > 0),
          ),
        );
        setFromCache(true);
        setDataState('cached');
        const ageMin = Math.max(0, Math.round((Date.now() - cached.savedAt) / 60_000));
        setCacheAgeLabel(ageMin < 1 ? 'Cached just now' : `Cached ${ageMin}m ago`);
        setDataMessage('Showing cached holdings while refreshing.');
        setLoading(false);
      }
      if (!online) {
        if (cached?.data?.holdings?.length) {
          setHoldings(cached.data.holdings);
          setPricesKnown(
            cached.data.holdings.every(
              (holding) =>
                holding.balanceState !== 'unavailable' &&
                (holding.balance === 0 || holding.priceUsd > 0),
            ),
          );
          setFromCache(true);
          setDataState('cached');
          setDataMessage('Offline — showing cached holdings.');
        } else {
          setDataState('unavailable');
          setHoldings([]);
          setDataMessage('Offline and no cache available.');
        }
        setLoading(false);
        return;
      }

      const live = await loadLivePortfolio();
      if (!current()) return;
      let rows = live.holdings.length ? live.holdings : live.state === 'demo' ? DEMO_HOLDINGS : [];
      let provenance = '';
      let priced = live.state === 'demo';
      if (
        live.state === 'live' &&
        rows.length &&
        rows.every((h) => h.balanceState === 'confirmed' && h.balance === 0)
      ) {
        priced = true;
      } else if (rows.length && live.state !== 'demo') {
        try {
          const prices = await fetchPricesWithFailover(
            rows.map((holding) => holding.symbol.toLowerCase()),
          );
          provenance = prices.sourceLabel;
          if (prices.quotes.length) {
            rows = applyQuotes(rows, prices.quotes);
            priced = rows.every(
              (holding) =>
                holding.balanceState !== 'unavailable' &&
                (holding.balance === 0 || holding.priceUsd > 0),
            );
          }
        } catch {
          priced = false;
        }
      } else if (!rows.length) {
        priced = false;
      }
      if (!current()) return;
      setDataState(live.state);
      setDataMessage(
        live.state === 'live' && !priced
          ? 'Balances loaded, but a dollar value is unavailable. The total is not shown as zero.'
          : [live.message, provenance].filter(Boolean).join(' · '),
      );
      setPricesKnown(priced);
      setHoldings(rows);
      setFromCache(false);
      setCacheAgeLabel(null);
      if (owner && live.state === 'live' && !priced)
        sessionStorage.removeItem('auvora_portfolio_snapshot');
      if (owner && live.state === 'live' && priced) {
        try {
          sessionStorage.setItem(
            'auvora_portfolio_snapshot',
            JSON.stringify({
              owner,
              savedAt: Date.now(),
              data: { holdings: rows, performance: [] },
            }),
          );
        } catch {
          /* Keep the live view when storage is disabled. */
        }
      }
      if (live.holdings[0]?.id) setOpenId(live.holdings[0].id);
      setLoading(false);
    },
    [online],
  );

  useEffect(() => {
    const reload = () => {
      setHoldings([]);
      setPricesKnown(false);
      setFromCache(false);
      setOpenId(null);
      void hydrate(true);
    };
    void hydrate(false);
    window.addEventListener('auvora-auth-user-updated', reload);
    return () => {
      invalidate();
      window.removeEventListener('auvora-auth-user-updated', reload);
    };
  }, [hydrate, invalidate]);

  useEffect(() => {
    const health = computePortfolioHealthScore(holdings);
    setScore(health.score);
    setFactors(health.factors);
    setInsights(buildPortfolioInsights(holdings).slice(0, 3));
  }, [holdings]);

  const networks = useMemo(
    () => Array.from(new Set(holdings.map((h) => h.network))).sort(),
    [holdings],
  );

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    let rows = holdings.filter((h) => {
      if (network !== 'all' && h.network !== network) return false;
      if (!q) return true;
      return (
        h.symbol.toLowerCase().includes(q) ||
        h.name.toLowerCase().includes(q) ||
        h.network.toLowerCase().includes(q) ||
        h.walletLabel.toLowerCase().includes(q)
      );
    });
    rows = [...rows].sort((a, b) => {
      if (sort === 'symbol') return a.symbol.localeCompare(b.symbol);
      if (sort === 'change') return b.change24hPct - a.change24hPct;
      if (sort === 'allocation') return b.allocationPct - a.allocationPct;
      return b.valueUsd - a.valueUsd;
    });
    return rows;
  }, [holdings, query, network, sort]);

  const figuresKnown =
    holdings.length > 0 &&
    !loading &&
    pricesKnown &&
    (dataState === 'live' || dataState === 'cached' || dataState === 'demo');
  const source = holdings;
  const demo = dataState === 'demo';
  const basisKnown = figuresKnown && holdings.every((h) => (h.costBasisUsd ?? 0) > 0);
  const totals = portfolioTotals(source);
  const slices = source.map((h, i) => ({
    label: h.symbol + ' · ' + h.network,
    value: h.valueUsd,
    color: COLORS[i % COLORS.length]!,
  }));
  const best = [...holdings].sort((a, b) => b.change24hPct - a.change24hPct)[0];
  const worst = [...holdings].sort((a, b) => a.change24hPct - b.change24hPct)[0];
  const networkAlloc = useMemo(() => {
    const map = new Map<string, number>();
    for (const h of holdings) map.set(h.network, (map.get(h.network) ?? 0) + h.valueUsd);
    return [...map.entries()].map(([label, value]) => ({ label, value }));
  }, [holdings]);

  return (
    <PlatformShell
      title="Smart Portfolio"
      subtitle="Balances and allocations by network."
      reassure="Prices are estimates. A wallet record does not enable deposits."
      backHref="/dashboard"
      backLabel="Wallet"
      actions={
        <>
          <Link href="/insights" className="cx-btn cx-btn--ghost">
            Insights
          </Link>
          <Link href="/assistant" className="cx-btn cx-btn--primary">
            Ask Assistant
          </Link>
        </>
      }
    >
      <div
        className={`cx-alert ${dataState === 'live' ? 'cx-alert--success' : dataState === 'unavailable' ? 'cx-alert--warn' : 'cx-alert--info'}`}
        role="status"
      >
        <strong>
          {dataState === 'live'
            ? 'Live'
            : dataState === 'cached'
              ? 'Cached'
              : dataState === 'unavailable'
                ? 'Unavailable'
                : 'Demo'}
        </strong>
        {' — '}
        {loading ? 'Loading…' : dataMessage}
      </div>
      {!online || fromCache ? (
        <div className="cx-alert cx-alert--warn" role="status" style={{ marginTop: '0.75rem' }}>
          {!online
            ? `Offline — ${cacheAgeLabel ?? 'showing last saved portfolio on this device'}.`
            : `${cacheAgeLabel ?? 'Cached snapshot'} — refreshing when the network allows.`}
        </div>
      ) : null}

      <section className="cx-panel" aria-label="Portfolio totals">
        <h2>Total value</h2>
        <p className="cx-amount-display" style={{ textAlign: 'left', fontSize: '2rem' }}>
          {figuresKnown ? (
            <CountUp value={totals.total} format={(n) => formatUsd(n)} />
          ) : (
            <span>Unavailable</span>
          )}
        </p>
        <p className="cx-meta">
          {basisKnown ? (
            <>
              Unrealized P/L (estimate){' '}
              <strong>
                {formatUsd(totals.unrealized)} ({formatPct(totals.unrealizedPct)})
              </strong>
              {' · '}
              Realized gains are not calculated on this page.
            </>
          ) : (
            'Performance requires confirmed valuations and cost basis.'
          )}
        </p>
        <div className="cx-kpi">
          <div className="cx-kpi__card">
            <span>Wallets</span>
            <strong>{figuresKnown ? totals.wallets : '—'}</strong>
          </div>
          <div className="cx-kpi__card">
            <span>Networks</span>
            <strong>{figuresKnown ? totals.networks : '—'}</strong>
          </div>
          {demo && (
            <>
              <div className="cx-kpi__card">
                <span>24h</span>
                <strong>{figuresKnown ? formatPct(totals.dayPct) : '—'}</strong>
              </div>
              <div className="cx-kpi__card">
                <span>Best 24h</span>
                <strong>
                  {best?.symbol} {best ? formatPct(best.change24hPct) : '—'}
                </strong>
              </div>
              <div className="cx-kpi__card">
                <span>Worst 24h</span>
                <strong>
                  {worst?.symbol} {worst ? formatPct(worst.change24hPct) : '—'}
                </strong>
              </div>
            </>
          )}
        </div>
      </section>

      {demo && (
        <>
          <section className="cx-panel">
            <h2>Illustrative portfolio health</h2>
            <div className="cx-score-row">
              <div
                className="cx-score-ring"
                style={{ ['--cx-score' as string]: score }}
                aria-label={
                  figuresKnown
                    ? `Portfolio health ${score} percent`
                    : 'Portfolio health unavailable'
                }
              >
                <strong>{figuresKnown ? score : '—'}</strong>
              </div>
              <div className="cx-score-copy">
                <p className="cx-meta">
                  Diversification, security, recovery, and permissions — recommendations encourage,
                  never shame.
                </p>
                <ul className="cx-list">
                  {factors
                    .filter((f) => !f.ok)
                    .slice(0, 3)
                    .map((f) => (
                      <li key={f.id}>
                        <div>
                          <strong>{f.label}</strong>
                          <p className="cx-meta">{f.why}</p>
                        </div>
                        <Link href={f.href} className="cx-btn cx-btn--ghost">
                          {f.action}
                        </Link>
                      </li>
                    ))}
                </ul>
                {!factors.some((f) => !f.ok) ? (
                  <p className="cx-meta">Looking healthy — keep reviewing permissions over time.</p>
                ) : null}
              </div>
            </div>
          </section>

          <section className="cx-panel">
            <h2>Insight highlights</h2>
            {insights.length ? (
              <ul className="cx-list">
                {insights.map((i) => (
                  <li key={i.id}>
                    <div>
                      <strong>{i.title}</strong>
                      <p className="cx-meta">{i.detail}</p>
                    </div>
                    {i.href ? (
                      <Link href={i.href} className="cx-btn cx-btn--ghost">
                        Open
                      </Link>
                    ) : null}
                  </li>
                ))}
              </ul>
            ) : (
              <p className="cx-meta">
                No observations yet. Highlights appear only from holdings loaded for this account.
              </p>
            )}
            <Link href="/insights" className="cx-link">
              All insights
            </Link>
          </section>
        </>
      )}

      <div className="dash-grid" style={{ marginBottom: '1rem' }}>
        <section className="dash-card dash-span-8" aria-labelledby="pf-perf">
          <div className="dash-card__head">
            <h2 className="dash-card__title" id="pf-perf">
              Historical performance
            </h2>
          </div>
          <p className="cx-meta">
            Portfolio history is not available. Market prices are not used as a performance chart.
          </p>
        </section>
        <section className="dash-card dash-span-4" aria-labelledby="pf-alloc">
          <div className="dash-card__head">
            <h2 className="dash-card__title" id="pf-alloc">
              Token allocation
            </h2>
          </div>
          {figuresKnown && totals.total > 0 ? (
            <div className="dash-alloc">
              <DonutChart slices={slices} size={140} centerLabel="Mix" centerSub="By value" />
              <ul className="dash-legend">
                {slices.map((s, i) => (
                  <li key={source[i]?.id}>
                    <span className="dash-dot" style={{ background: s.color }} aria-hidden />
                    {s.label}
                  </li>
                ))}
              </ul>
            </div>
          ) : (
            <p>Allocation unavailable.</p>
          )}
        </section>
      </div>

      <section className="cx-panel">
        <h2>Network allocation</h2>
        <ul className="cx-list">
          {networkAlloc.map((n) => (
            <li key={n.label}>
              <strong style={{ textTransform: 'capitalize' }}>{n.label}</strong>
              <span>{figuresKnown ? formatUsd(n.value) : '—'}</span>
            </li>
          ))}
        </ul>
      </section>

      <div className="cx-toolbar" role="search">
        <label className="cx-field cx-field--grow">
          <span>Search</span>
          <input
            type="search"
            placeholder="Symbol, network, or wallet"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
        </label>
        <label className="cx-field">
          <span>Network</span>
          <select value={network} onChange={(e) => setNetwork(e.target.value)}>
            <option value="all">All networks</option>
            {networks.map((n) => (
              <option key={n} value={n}>
                {n}
              </option>
            ))}
          </select>
        </label>
        <label className="cx-field">
          <span>Sort</span>
          <select value={sort} onChange={(e) => setSort(e.target.value as SortKey)}>
            <option value="value">Value</option>
            {demo && <option value="change">24h change</option>}
            <option value="allocation">Allocation</option>
            <option value="symbol">Symbol</option>
          </select>
        </label>
      </div>

      <section className="cx-panel">
        <h2>Holdings</h2>
        <div className="pf-cards">
          {filtered.length === 0 ? (
            <div className="cx-empty">
              <h2>No assets</h2>
              <p>
                {holdings.length === 0
                  ? 'No holdings are available for this account.'
                  : 'No assets match your filters.'}
              </p>
            </div>
          ) : (
            filtered.map((h) => (
              <AssetCard
                key={h.id}
                holding={h}
                open={openId === h.id}
                onToggle={() => setOpenId((cur) => (cur === h.id ? null : h.id))}
              />
            ))
          )}
        </div>
      </section>

      <div className="cx-platform__actions">
        <Link href="/activity" className="cx-btn cx-btn--ghost">
          Activity
        </Link>
        <Link href="/receive" className="cx-btn cx-btn--ghost">
          Receive
        </Link>
      </div>
    </PlatformShell>
  );
}

function AssetCard({
  holding,
  open,
  onToggle,
}: {
  holding: Holding;
  open: boolean;
  onToggle: () => void;
}): ReactElement {
  const hasBasis = holding.costBasisUsd != null && holding.costBasisUsd > 0;
  const pnl = hasBasis ? holding.valueUsd - holding.costBasisUsd! : null;
  const pnlPct = hasBasis && holding.costBasisUsd ? (pnl! / holding.costBasisUsd) * 100 : null;

  return (
    <article className="pf-card">
      <button type="button" className="pf-card__toggle" aria-expanded={open} onClick={onToggle}>
        <span className="pf-card__avatar" aria-hidden>
          {holding.symbol.slice(0, 3)}
        </span>
        <span>
          <div className="pf-card__name">
            {holding.name} ({holding.symbol})
          </div>
          <div className="pf-card__sub">
            {holding.network} · {holding.walletLabel} · {holding.allocationPct.toFixed(1)}%
          </div>
        </span>
        <span className="pf-card__value">
          {displayFiat({ ...holding, format: formatUsd })}
          <div className="pf-card__sub">{holding.network}</div>
        </span>
        <span className="pf-card__sub" aria-hidden>
          {open ? '▾' : '▸'}
        </span>
      </button>
      <div className="pf-card__body" hidden={!open}>
        <p className="cx-meta">
          {holding.balanceState === 'unavailable'
            ? 'This balance was not read. It is not zero.'
            : holding.balanceState === 'cached'
              ? 'Cached balance from the last successful read.'
              : 'Keys stay on your device. This page does not ask for a recovery phrase.'}
        </p>
        <p className="cx-meta">No verified price history is available for this asset.</p>
        <div className="dash-summary-grid">
          <div className="dash-stat">
            <span className="dash-stat__k">Balance</span>
            <span className="dash-stat__v">{displayQuantity(holding)}</span>
          </div>
          <div className="dash-stat">
            <span className="dash-stat__k">Price</span>
            <span className="dash-stat__v">
              {holding.balanceState === 'unavailable' || !(holding.priceUsd > 0)
                ? '—'
                : formatQuote(String(holding.priceUsd))}
            </span>
          </div>
          <div className="dash-stat">
            <span className="dash-stat__k">Unrealized P/L</span>
            <span
              className={`dash-stat__v ${pnl != null && pnl >= 0 ? 'dash-pos' : pnl != null ? 'dash-neg' : ''}`}
            >
              {pnl != null && pnlPct != null
                ? `${formatUsd(pnl)} (${formatPct(pnlPct)}) · estimate`
                : 'Unavailable — no cost basis'}
            </span>
          </div>
        </div>
      </div>
    </article>
  );
}
