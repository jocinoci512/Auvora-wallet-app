'use client';

import {
  AuvoraClientError,
  type NotificationItem,
  type NotificationPreferences,
} from '@auvora/sdk';
import Link from 'next/link';
import { useCallback, useEffect, useMemo, useState, type ReactElement } from 'react';
import { createApiClient, formatApiError } from '../../lib/api-client';
import { DEMO_SMART_ALERTS } from '../../lib/insights/demo';
import { getNotifPrefs, type NotificationPrefsLocal } from '../../lib/settings/prefs';
import { PlatformShell } from '../platform/PlatformShell';

type CategoryFilter = 'all' | 'tx' | 'price' | 'security' | 'staking' | 'system';

const CATEGORIES: { id: CategoryFilter; label: string }[] = [
  { id: 'all', label: 'All' },
  { id: 'tx', label: 'Transactions' },
  { id: 'price', label: 'Price' },
  { id: 'security', label: 'Security' },
  { id: 'staking', label: 'Staking' },
  { id: 'system', label: 'System' },
];

function normalizeCategory(raw: string): CategoryFilter {
  const c = raw.toLowerCase();
  if (c.includes('tx') || c.includes('transaction') || c.includes('transfer')) return 'tx';
  if (c.includes('price') || c.includes('market')) return 'price';
  if (c.includes('security') || c.includes('device') || c.includes('session')) return 'security';
  if (c.includes('stak') || c.includes('reward')) return 'staking';
  if (c.includes('system') || c.includes('product') || c.includes('maintenance')) return 'system';
  return 'system';
}

export function NotificationCenterExperience(): ReactElement {
  const [items, setItems] = useState<NotificationItem[]>([]);
  const [prefs, setPrefs] = useState<NotificationPreferences | null>(null);
  const [localPrefs, setLocalPrefs] = useState<NotificationPrefsLocal>(() => getNotifPrefs());
  const [error, setError] = useState<string | null>(null);
  const [category, setCategory] = useState<CategoryFilter>('all');
  const [apiAvailable, setApiAvailable] = useState(false);

  const load = useCallback(async () => {
    setError(null);
    setLocalPrefs(getNotifPrefs());
    try {
      const client = createApiClient();
      const [list, preferences] = await Promise.all([
        client.listNotifications(),
        client.getNotificationPreferences(),
      ]);
      setItems(list.items);
      setPrefs(preferences);
      setApiAvailable(true);
    } catch (err) {
      setItems([]);
      setPrefs(null);
      setApiAvailable(false);
      setError(
        err instanceof AuvoraClientError && err.status === 401
          ? 'Sign in again to load notifications.'
          : formatApiError(err),
      );
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  const filtered = useMemo(() => {
    if (category === 'all') return items;
    return items.filter((n) => normalizeCategory(n.category) === category);
  }, [items, category]);

  const smartAlerts = useMemo(() => {
    return DEMO_SMART_ALERTS.filter((a) => {
      const key = a.category as keyof NotificationPrefsLocal;
      return localPrefs[key] !== false;
    });
  }, [localPrefs]);

  async function markRead(id: string): Promise<void> {
    if (!apiAvailable) return;
    try {
      const client = createApiClient();
      await client.markNotificationRead(id);
      await load();
    } catch (err) {
      setError(formatApiError(err));
    }
  }

  return (
    <PlatformShell
      title="Notification center"
      subtitle="Inbox for transactions, smart alerts, prices, security, staking, and system updates."
      reassure="Unread alerts stay here until you mark them read — nothing moves funds. Tune every category in preferences."
      backHref="/settings"
      backLabel="Settings"
      actions={
        <>
          <Link href="/settings/notifications" className="cx-btn cx-btn--ghost">
            Alert settings
          </Link>
          <Link href="/insights" className="cx-btn cx-btn--ghost">
            Insights
          </Link>
          <Link href="/notifications/preferences" className="cx-btn cx-btn--primary">
            Delivery settings
          </Link>
        </>
      }
    >
      {error ? (
        <div className="cx-alert cx-alert--error" role="alert">
          {error}
        </div>
      ) : null}

      {prefs ? (
        <p className="cx-meta">
          Language {prefs.language} · TZ {prefs.timeZone}
          {prefs.quietHoursStart != null
            ? ` · Quiet ${prefs.quietHoursStart}:00–${prefs.quietHoursEnd ?? '?'}:00`
            : ''}
        </p>
      ) : null}

      <div className="cx-chips" role="group" aria-label="Filter by category">
        {CATEGORIES.map((c) => (
          <button
            key={c.id}
            type="button"
            aria-pressed={category === c.id}
            className={`cx-chip${category === c.id ? ' is-on' : ''}`}
            onClick={() => setCategory(c.id)}
          >
            {c.label}
          </button>
        ))}
      </div>

      <section className="cx-panel" aria-label="Notification inbox">
        <h2>Inbox</h2>
        {filtered.length === 0 ? (
          <div className="cx-empty">
            <h2>No notifications</h2>
            <p>Nothing in this category right now.</p>
          </div>
        ) : (
          <ul className="cx-list">
            {filtered.map((n) => {
              const cat = normalizeCategory(n.category);
              const unread = n.status !== 'DELIVERED' && n.status !== 'READ';
              return (
                <li key={n.id}>
                  <div>
                    <strong>{n.subject ?? n.category}</strong>
                    <p className="cx-meta">
                      {CATEGORIES.find((c) => c.id === cat)?.label ?? cat}
                      {n.createdAt ? ` · ${new Date(n.createdAt).toLocaleString()}` : ''}
                      {unread ? ' · Unread' : ' · Read'}
                    </p>
                    <p className="cx-meta">{n.body}</p>
                  </div>
                  {unread && apiAvailable ? (
                    <button
                      type="button"
                      className="cx-btn cx-btn--ghost"
                      onClick={() => void markRead(n.id)}
                    >
                      Mark read
                    </button>
                  ) : null}
                </li>
              );
            })}
          </ul>
        )}
      </section>

      <section className="cx-panel" aria-label="Example alerts">
        <h2>Examples</h2>
        <p className="cx-meta">
          These samples are not your inbox. They do not mean a transfer, price, or sign-in happened.
        </p>
        {smartAlerts.length > 0 ? (
          <ul className="cx-list">
            {smartAlerts.map((a) => (
              <li key={a.id}>
                <div>
                  <strong>{a.title}</strong>
                  <p className="cx-meta">{a.detail}</p>
                  <span className="cx-badge cx-badge--pending">Example</span>
                </div>
              </li>
            ))}
          </ul>
        ) : (
          <p className="cx-meta">
            Example categories are off.{' '}
            <Link href="/settings/notifications">Turn categories on</Link> if you want samples.
          </p>
        )}
      </section>

      <div className="cx-platform__actions">
        <Link href="/settings/notifications" className="cx-link">
          Notification preferences
        </Link>
      </div>
    </PlatformShell>
  );
}
