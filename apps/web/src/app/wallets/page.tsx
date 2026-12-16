'use client';

import { AuvoraClientError, type Wallet } from '@auvora/sdk';
import { Alert, Button, EmptyState } from '@auvora/ui';
import Link from 'next/link';
import { useCallback, useEffect, useState, type ReactElement } from 'react';
import { createApiClient, formatApiError } from '../../lib/api-client';

function statusClass(status: Wallet['status']): string {
  return `status-badge status-badge--${status.toLowerCase()}`;
}

export default function WalletsPage(): ReactElement {
  const [wallets, setWallets] = useState<Wallet[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [unauthorized, setUnauthorized] = useState(false);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    setUnauthorized(false);
    try {
      const client = createApiClient();
      const result = await client.listWallets();
      setWallets(result.items);
      setTotal(result.total);
    } catch (err) {
      if (err instanceof AuvoraClientError && err.status === 401) {
        setUnauthorized(true);
        setWallets([]);
        setTotal(0);
      } else {
        setError(formatApiError(err));
      }
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  return (
    <div>
      <div className="page-title">
        <div>
          <h1>Wallets</h1>
          <p>{loading ? 'Loading wallets…' : `${total} wallet${total === 1 ? '' : 's'}`}</p>
        </div>
        <div className="actions">
          <Link className="btn ghost" href="/wallets/onboarding">
            Set up
          </Link>
          <Link className="btn primary" href="/wallets/create">
            New wallet
          </Link>
        </div>
      </div>

      {loading ? <p className="muted">Loading wallets…</p> : null}

      {unauthorized ? (
        <div className="notice warning" role="status">
          Sign in to see wallets for this account. Auvora does not ask for a recovery phrase here.
        </div>
      ) : null}

      {error ? (
        <Alert tone="error" title="Could not load wallets">
          <p>{error}</p>
          <Button
            type="button"
            variant="secondary"
            onClick={() => void load()}
            style={{ marginTop: '0.75rem' }}
          >
            Retry
          </Button>
        </Alert>
      ) : null}

      {!loading && !error && !unauthorized && wallets.length === 0 ? (
        <EmptyState
          title="No wallets yet"
          description="A wallet record stores a public address for this account. It does not create a signing key, and it is not a reason to deposit."
          action={
            <Link href="/wallets/onboarding">
              <Button>Start onboarding</Button>
            </Link>
          }
        />
      ) : null}

      {!loading && wallets.length > 0 ? (
        <div className="card">
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th scope="col">Asset</th>
                  <th scope="col">Label</th>
                  <th scope="col">Status</th>
                </tr>
              </thead>
              <tbody>
                {wallets.map((wallet) => (
                  <tr key={wallet.id}>
                    <td>
                      <Link href={`/wallets/${wallet.id}`}>{wallet.assetCode}</Link>
                    </td>
                    <td>{wallet.label || wallet.alias || '—'}</td>
                    <td>
                      <span className={statusClass(wallet.status)}>{wallet.status}</span>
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
