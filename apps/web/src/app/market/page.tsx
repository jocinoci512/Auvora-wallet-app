'use client';

import { AuvoraClientError } from '@auvora/sdk';
import Link from 'next/link';
import { Coin } from '../../components/premium/PremiumViews';
import { useCallback, useEffect, useState, type ReactElement } from 'react';
import { formatApiError, getStoredAccessToken } from '../../lib/api-client';

type Overview = {
  generatedAt: string;
  provider: string;
  assets: Array<{
    symbol: string;
    network: string;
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
      const token = getStoredAccessToken();
      const response = await fetch(
        `${process.env.NEXT_PUBLIC_API_URL}/api/v1/market-data/overview`,
        {
          headers: {
            ...(token ? { authorization: `Bearer ${token}` } : {}),
            accept: 'application/json',
          },
          credentials: 'include',
        },
      );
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
          <p>Prices are market data. They are not your balances.</p>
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
            <span className="fine muted">{overview.provider}</span>
          </div>
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th scope="col">Asset</th>
                  <th scope="col">Network</th>
                  <th scope="col">Price</th>
                  <th scope="col">24h</th>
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
                    <td>${asset.priceUsd}</td>
                    <td>{asset.change24hPct != null ? `${asset.change24hPct}%` : '—'}</td>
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
