'use client';

import {
  AuvoraClientError,
  type NotificationDashboardMetrics,
  type NotificationProvider,
} from '@auvora/sdk';
import Link from 'next/link';
import { useCallback, useEffect, useState, type ReactElement } from 'react';
import { createApiClient, formatApiError } from '../../lib/api-client';

export default function AdminNotificationsPage(): ReactElement {
  const [metrics, setMetrics] = useState<NotificationDashboardMetrics | null>(null);
  const [providers, setProviders] = useState<NotificationProvider[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    try {
      const client = createApiClient();
      const [m, p] = await Promise.all([
        client.adminNotificationDashboard(),
        client.adminListNotificationProviders(),
      ]);
      setMetrics(m);
      setProviders(p);
      setError(null);
    } catch (err) {
      setMetrics(null);
      setProviders(null);
      setError(
        err instanceof AuvoraClientError && err.status === 401
          ? 'Your Admin session expired. Sign in again.'
          : err instanceof AuvoraClientError && err.status === 403
            ? 'This role cannot administer notifications.'
            : formatApiError(err),
      );
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  return (
    <main className="page">
      <header className="page__header">
        <h1>Notification dashboard</h1>
        <nav className="page__subnav">
          <Link href="/notifications">Dashboard</Link>
          <Link href="/notifications/templates">Templates</Link>
          <Link href="/notifications/queue">Queue</Link>
          <Link href="/notifications/failed">Failed</Link>
          <Link href="/notifications/broadcast">Broadcast</Link>
          <Link href="/notifications/webhooks">Webhooks</Link>
        </nav>
      </header>
      {error ? <div className="alert alert--error">{error}</div> : null}
      <section className="admin-kpi-grid" aria-label="Notification status">
        {(
          [
            ['Queue', metrics ? metrics.queueLength : null],
            ['Sent', metrics ? metrics.sent : null],
            ['Delivered', metrics ? metrics.delivered : null],
            ['Failed', metrics ? metrics.failed : null],
            ['Dead letter', metrics ? metrics.deadLetter : null],
            ['Success', metrics ? `${Math.round(metrics.successRate * 100)}%` : null],
          ] as const
        ).map(([label, value]) => (
          <article key={label} className="admin-kpi">
            <span className="admin-kpi__label">{label}</span>
            <span className="admin-kpi__value">{value == null ? '—' : value}</span>
          </article>
        ))}
      </section>
      <section className="panel" style={{ marginTop: '1.25rem' }}>
        <h2>Providers</h2>
        {providers == null ? (
          <p>{error ? 'Provider status is unavailable.' : 'Loading providers…'}</p>
        ) : providers.length === 0 ? (
          <p>No notification providers are configured.</p>
        ) : (
          <div
            className="table-scroll"
            role="region"
            aria-label="Scrollable data table"
            tabIndex={0}
          >
            <table className="data-table">
              <caption className="auvora-sr-only">Notification providers</caption>
              <thead>
                <tr>
                  <th scope="col">Provider</th>
                  <th scope="col">Channel</th>
                  <th scope="col">Status</th>
                  <th scope="col">Enabled</th>
                </tr>
              </thead>
              <tbody>
                {providers.map((provider) => (
                  <tr key={provider.id}>
                    <td>{provider.code}</td>
                    <td>{provider.channel}</td>
                    <td>{provider.healthStatus}</td>
                    <td>{provider.isEnabled ? 'On' : 'Off'}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </main>
  );
}
