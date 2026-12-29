'use client';

import { AuvoraClientError } from '@auvora/sdk';
import Link from 'next/link';
import { Coin } from '../../components/premium/PremiumViews';
import { useCallback, useEffect, useState, type ReactElement } from 'react';
import { formatApiError } from '../../lib/api-client';
import { formatQuote } from '../../lib/market-format';
import { env } from '../../env';

type Overview = {
  generatedAt: string;
  provider: string;
  assets: Array<{
    symbol: string;
    network: string;
    source?: string;
    asOf?: string;
    priceUsd: string;
    change24hPct: string | null;
    marketCapUsd: string | null;
  }>;
  trending: Array<{ symbol: string; change24hPct: string; priceUsd: string }>;
};

export default function MarketDataPage(): ReactElement {
  const [overview, setOverview] = useState<Overview | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const response = await fetch(`${env.NEXT_PUBLIC_API_URL}/api/v1/market-data/overview`, {
        headers: { accept: 'application/json' },
      });
      if (!response.ok) {
        throw new AuvoraClientError('Failed to load market overview', response.status);
      }
      const body = (await response.json()) as { data: Overview };
      setOverview(body.data);
      setError(null);
    } catch (err) {
      setError(
        err instanceof AuvoraClientError && err.status === 401
          ? 'Sign in to load market prices for this account.'
          : err instanceof AuvoraClientError && err.status === 503
            ? 'Market prices are unavailable right now.'
            : formatApiError(err),
      );
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  return (
    <div>
      <div className="page-title">
        <div>
          <h1>Markets</h1>
          <p>Market data only. Listings do not indicate holdings or supported transfers.</p>
        </div>
        <div className="actions">
          <Link className="btn ghost" href="/market/watchlist">
            Watchlist
          </Link>
          <Link className="btn ghost" href="/portfolio">
            Portfolio
          </Link>
        </div>
      </div>
      {error ? (
        <div className="card" role="status">
          <h2>Prices unavailable</h2>
          <p>{error}</p>
          <button type="button" className="btn" onClick={() => void load()}>
            Retry
          </button>
        </div>
      ) : null}
      {!overview && !error ? <p className="muted">Loading prices…</p> : null}
      {overview ? (
        <div className="card">
          <div className="card-head">
            <h2>Prices</h2>
            <span className="fine muted">
              {/simulat|demo|mock/i.test(overview.provider) ? 'Illustrative prices · ' : ''}
              {overview.provider}{' '}
              {Number.isFinite(Date.parse(overview.generatedAt)) && (
                <time dateTime={overview.generatedAt}>
                  {new Date(overview.generatedAt).toLocaleString()}
                </time>
              )}
            </span>
          </div>
          <div className="table-wrap" role="region" aria-label="Market prices" tabIndex={0}>
            <table>
              <thead>
                <tr>
                  <th scope="col">Asset</th>
                  <th scope="col">Network</th>
                  <th scope="col">Price</th>
                  <th scope="col">24h</th>
                  <th scope="col">Source and time</th>
                </tr>
              </thead>
              <tbody>
                {overview.assets.map((asset) => (
                  <tr key={`${asset.network}-${asset.symbol}`}>
                    <td>
                      <span className="network">
                        <Coin symbol={asset.symbol} />
                        {asset.symbol}
                      </span>
                    </td>
                    <td>{asset.network}</td>
                    <td>{formatQuote(asset.priceUsd)}</td>
                    <td>{formatQuote(asset.change24hPct, true)}</td>
                    <td>
                      {asset.source || overview.provider}{' '}
                      {asset.asOf && Number.isFinite(Date.parse(asset.asOf)) ? (
                        <time dateTime={asset.asOf}>{new Date(asset.asOf).toLocaleString()}</time>
                      ) : (
                        '· Time unavailable'
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      ) : null}
    </div>
  );
}
