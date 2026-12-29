'use client';

import Link from 'next/link';
import { useParams } from 'next/navigation';
import { useEffect, useState, type ReactElement } from 'react';
import { applyQuotes, formatUsd, type Holding } from '../../lib/dashboard-demo';
import { loadLivePortfolio } from '../../lib/portfolio/live-portfolio';
import { displayFiat, displayQuantity } from '../../lib/portfolio/balance-reading';
import { getStoredAccessToken } from '../../lib/api-client';
import { formatQuote } from '../../lib/market-format';
import { networkLabel, resolveNetwork } from '../../lib/product/networks';
import { fetchPricesWithFailover } from '../../lib/portfolio/price-failover';
import '../../app/core-experience.css';
import '../../app/wallet-dashboard.css';
import '../../app/wallet-flow.css';

function NetworkMark({ network }: { network: string }): ReactElement {
  const resolved = resolveNetwork(network);
  return (
    <span className="wd-netmark" aria-hidden>
      {resolved?.mark ?? network.slice(0, 1).toUpperCase()}
    </span>
  );
}

export function AssetDetailExperience(): ReactElement {
  const params = useParams<{ assetId: string }>();
  const [holding, setHolding] = useState<Holding | null>(null);
  const [source, setSource] = useState('');
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    let sequence = 0;
    const load = async () => {
      const request = ++sequence;
      const token = getStoredAccessToken();
      const current = () => request === sequence && token === getStoredAccessToken();
      setHolding(null);
      setSource('');
      setLoading(true);
      try {
        const snapshot = await loadLivePortfolio();
        if (!current()) return;
        const row = snapshot.holdings.find((item) => item.id === params.assetId);
        if (!row || (token && snapshot.state === 'demo')) return;
        setHolding(row);
        if (snapshot.state === 'demo') {
          setSource('Demo · fictional holding and price');
          return;
        }
        setLoading(false);
        const prices = await fetchPricesWithFailover([row.symbol.toLowerCase()]);
        if (!current()) return;
        setHolding(applyQuotes([row], prices.quotes)[0] ?? row);
        setSource(prices.sourceLabel);
      } catch {
        if (current()) setSource('Market data unavailable');
      } finally {
        if (current()) setLoading(false);
      }
    };
    void load();
    window.addEventListener('auvora-auth-user-updated', load);
    return () => {
      sequence++;
      window.removeEventListener('auvora-auth-user-updated', load);
    };
  }, [params.assetId]);
  if (loading) return <p role="status">Loading asset…</p>;
  if (!holding || holding.id !== params.assetId) {
    return (
      <div className="cx wf">
        <div className="wf-empty">
          <h2>Asset not found</h2>
          <p>That holding is not in this wallet view.</p>
          <Link className="cx-btn cx-btn--primary" href="/dashboard">
            Back to wallet
          </Link>
        </div>
      </div>
    );
  }

  const asset = holding;

  return (
    <div className="cx wf">
      <p className="cx__eyebrow">
        <Link href="/dashboard">Wallet</Link>
      </p>
      <section className="wf-hero" aria-labelledby="wf-asset-name">
        <p className="wf-kicker">{source || 'Asset'}</p>
        <div className="wf-idrow">
          <NetworkMark network={asset.network} />
          <span>
            <strong id="wf-asset-name">{asset.name}</strong>
            <small>
              {asset.symbol} · {networkLabel(asset.network)}
            </small>
          </span>
        </div>
        <p className="wf-hero__value">{displayQuantity(asset)}</p>
        <p className="wf-hero__fiat">{displayFiat({ ...asset, format: formatUsd })}</p>
        <dl className="wf-stats">
          <div className="wf-stat">
            <dt>Price</dt>
            <dd>{formatQuote(String(asset.priceUsd))}</dd>
          </div>
        </dl>
        <p className="wf-quiet">
          {asset.walletLabel}. Historical market data is not available — no estimated chart is
          shown.
        </p>
      </section>

      <section className="cx-panel" style={{ marginTop: '1rem' }}>
        <h2>Network</h2>
        <p>
          {networkLabel(asset.network)} addresses use this network’s format. Sending the wrong asset
          here can be unrecoverable.
        </p>
        <p className="wf-quiet">Deposits and live transfers are disabled in this alpha.</p>
        <Link href="/activity">View account activity</Link>
      </section>
    </div>
  );
}
