'use client';

import {
  AuvoraClientError,
  type AnalyticsInsightsSummary,
  type OpsDashboardOverview,
} from '@auvora/sdk';
import { Alert, Button, EmptyState, LoadingBlock, PageHeader, StatusBadge } from '@auvora/ui';
import Link from 'next/link';
import { Suspense, useCallback, useEffect, useRef, useState, type ReactElement } from 'react';
import { RealtimeActivityFeed } from '../components/RealtimeActivityFeed';
import { MfaEnabledNotice } from '../components/MfaEnabledNotice';
import { adminListSimulationAccounts, adminReviewSummary } from '../lib/admin-control-plane';
import { createApiClient, formatAdminError } from '../lib/api-client';
import { useAdminRealtimeContext, useRealtimeRefetch } from '../lib/admin-realtime-context';
import { formatWhen, healthLabel, healthTone } from '../lib/admin-format';
import { env } from '../env';
import type { AdminEvent } from '../lib/realtime/admin-event';

type OverviewState = {
  users: number | null;
  activeUsers: number | null;
  suspended: number | null;
  wallets: number | null;
  auditEvents: number | null;
  connectionSessions: number | null;
  pendingReviews: number | null;
  testAccounts: number | null;
  queuedNotifications: number | null;
  enabledFlags: number | null;
  openAlertCount: number | null;
  ops: OpsDashboardOverview | null;
  analytics: AnalyticsInsightsSummary | null;
  errors: string[];
  restricted: string[];
};

function shouldRefreshDashboard(event: AdminEvent): boolean {
  return (
    event.type === 'USER_CREATED' ||
    event.type === 'ACCOUNT_STATUS_CHANGED' ||
    event.type === 'SESSION_CREATED' ||
    event.type === 'SESSION_REVOKED' ||
    event.type === 'CONNECTION_CREATED' ||
    event.type === 'CONNECTION_DISCONNECTED' ||
    event.type === 'SECURITY_EVENT' ||
    event.type === 'SERVICE_HEALTH_CHANGED' ||
    event.type === 'FEATURE_FLAG_CHANGED' ||
    event.type === 'ANNOUNCEMENT' ||
    event.type === 'MAINTENANCE_CHANGED' ||
    event.type === 'COMPLIANCE_STATUS_CHANGED' ||
    event.type === 'TRANSACTION_REVIEW_CREATED' ||
    event.type === 'TRANSACTION_REVIEW_APPROVED' ||
    event.type === 'TRANSACTION_REVIEW_REJECTED' ||
    event.type === 'SIMULATION_BALANCE_CHANGED'
  );
}

export default function HomePage(): ReactElement {
  const requestVersion = useRef(0);
  const [loading, setLoading] = useState(true);
  const [state, setState] = useState<OverviewState>({
    users: null,
    activeUsers: null,
    suspended: null,
    wallets: null,
    auditEvents: null,
    connectionSessions: null,
    pendingReviews: null,
    testAccounts: null,
    queuedNotifications: null,
    enabledFlags: null,
    openAlertCount: null,
    ops: null,
    analytics: null,
    errors: [],
    restricted: [],
  });
  const { status: realtimeStatus, events: realtimeEvents, reconnect } = useAdminRealtimeContext();

  const load = useCallback(async () => {
    const version = ++requestVersion.current;
    setLoading(true);
    const client = createApiClient();
    const next: OverviewState = {
      users: null,
      activeUsers: null,
      suspended: null,
      wallets: null,
      auditEvents: null,
      connectionSessions: null,
      pendingReviews: null,
      testAccounts: null,
      queuedNotifications: null,
      enabledFlags: null,
      openAlertCount: null,
      ops: null,
      analytics: null,
      errors: [],
      restricted: [],
    };
    const settled = new Set<keyof OverviewState>();
    const publish = (): void => {
      if (version !== requestVersion.current) return;
      setState((current) => {
        const merged = { ...current, errors: [...next.errors], restricted: [...next.restricted] };
        for (const key of settled) {
          if (key === 'errors') continue;
          (merged as Record<string, unknown>)[key] = (next as Record<string, unknown>)[key];
        }
        return merged;
      });
    };
    const tasks: Array<Promise<void>> = [
      client
        .adminSearchUsers({ take: 1 })
        .then((result) => {
          next.users = result.total;
          settled.add('users');
        })
        .catch((err) => {
          next.users = null;
          settled.add('users');
          next.errors.push(formatAdminError(err));
        }),
      client
        .adminSearchUsers({ status: 'ACTIVE', take: 1 })
        .then((result) => {
          next.activeUsers = result.total;
          settled.add('activeUsers');
        })
        .catch(() => {
          next.activeUsers = null;
          settled.add('activeUsers');
        }),
      client
        .adminSearchUsers({ status: 'SUSPENDED', take: 1 })
        .then((result) => {
          next.suspended = result.total;
          settled.add('suspended');
        })
        .catch(() => {
          next.suspended = null;
          settled.add('suspended');
        }),
      client
        .adminListWallets({ take: 1 })
        .then((result) => {
          next.wallets = result.total;
          settled.add('wallets');
        })
        .catch(() => {
          next.wallets = null;
          settled.add('wallets');
        }),
      client
        .adminListAudit({ take: 1 })
        .then((result) => {
          next.auditEvents = result.total;
          settled.add('auditEvents');
        })
        .catch(() => {
          next.auditEvents = null;
          settled.add('auditEvents');
        }),
      client
        .adminProductionSystemHealth()
        .then((mesh) => {
          next.ops = {
            generatedAt: mesh.generatedAt,
            openAlertCount: 0,
            openIncidentCount: 0,
            unhealthyServiceCount: mesh.services.filter(
              (row) => row.status === 'offline' || row.status === 'degraded',
            ).length,
            openAlerts: [],
            openIncidents: [],
            services: mesh.services.map((row) => ({
              serviceName: row.id,
              status: row.status,
            })),
            maintenanceNotices: [],
            slos: [],
          };
          settled.add('ops');
        })
        .catch(() => {
          next.ops = null;
          settled.add('ops');
        }),
      client
        .adminObservabilityDashboard()
        .then((obs) => {
          next.openAlertCount = obs.openAlertCount;
          settled.add('openAlertCount');
        })
        .catch((error: unknown) => {
          if (error instanceof AuvoraClientError && error.status === 403)
            next.restricted.push('openAlertCount');
          next.openAlertCount = null;
          settled.add('openAlertCount');
        }),
      client
        .adminAnalyticsInsights()
        .then((analytics) => {
          next.analytics = analytics;
          settled.add('analytics');
        })
        .catch((error: unknown) => {
          if (error instanceof AuvoraClientError && error.status === 403)
            next.restricted.push('analytics');
          next.analytics = null;
          settled.add('analytics');
        }),
      fetch(`${env.NEXT_PUBLIC_API_URL}/api/v1/admin/connections/sessions`, {
        credentials: 'include',
      })
        .then(async (res) => {
          if (!res.ok) {
            next.connectionSessions = null;
            settled.add('connectionSessions');
            return;
          }
          const payload = (await res.json()) as { data?: { active?: number } };
          next.connectionSessions = payload.data?.active ?? null;
          settled.add('connectionSessions');
        })
        .catch(() => {
          next.connectionSessions = null;
          settled.add('connectionSessions');
        }),
      adminReviewSummary()
        .then((summary) => {
          next.pendingReviews = summary.pending;
          settled.add('pendingReviews');
        })
        .catch((error: unknown) => {
          if (error instanceof AuvoraClientError && error.status === 403)
            next.restricted.push('pendingReviews');
          next.pendingReviews = null;
          settled.add('pendingReviews');
        }),
      adminListSimulationAccounts()
        .then((items) => {
          next.testAccounts = items.length;
          settled.add('testAccounts');
        })
        .catch((error: unknown) => {
          if (error instanceof AuvoraClientError && error.status === 403)
            next.restricted.push('testAccounts');
          next.testAccounts = null;
          settled.add('testAccounts');
        }),
      client
        .adminNotificationDashboard()
        .then((metrics) => {
          next.queuedNotifications = metrics.queueLength ?? null;
          settled.add('queuedNotifications');
        })
        .catch((error: unknown) => {
          if (error instanceof AuvoraClientError && error.status === 403)
            next.restricted.push('queuedNotifications');
          next.queuedNotifications = null;
          settled.add('queuedNotifications');
        }),
      client
        .adminInfrastructureDashboard()
        .then((infra) => {
          next.enabledFlags = infra.enabledFeatureFlagCount ?? null;
          settled.add('enabledFlags');
        })
        .catch((error: unknown) => {
          if (error instanceof AuvoraClientError && error.status === 403)
            next.restricted.push('enabledFlags');
          next.enabledFlags = null;
          settled.add('enabledFlags');
        }),
    ];
    await Promise.allSettled(
      tasks.map((task) =>
        task.finally(() => {
          publish();
        }),
      ),
    );
    if (version === requestVersion.current) setLoading(false);
  }, []);

  useEffect(() => {
    void load();
    return () => {
      requestVersion.current += 1;
    };
  }, [load]);
  useRealtimeRefetch(shouldRefreshDashboard, () => void load(), 2000);

  const activeMaintenance = state.ops?.maintenanceNotices ?? [];

  return (
    <div className="page">
      <PageHeader
        title="Operations dashboard"
        subtitle="Live control-plane posture. Counts come from Admin APIs; missing services show as unavailable."
        actions={
          <div className="action-row">
            <Button type="button" variant="secondary" onClick={() => void load()}>
              Refresh
            </Button>
            <Link href="/observability/health">
              <Button variant="ghost">System health</Button>
            </Link>
          </div>
        }
      />

      <Suspense fallback={null}>
        <MfaEnabledNotice />
      </Suspense>

      {activeMaintenance.length > 0 ? (
        <Alert tone="warn" title="Maintenance notices">
          {activeMaintenance.map((notice) => (
            <div key={notice.id}>
              <strong>{notice.title}</strong> — {notice.message}
            </div>
          ))}
        </Alert>
      ) : null}

      <section className="admin-posture" aria-label="Control-plane guarantees">
        <article className="admin-posture__item">
          <strong>Self-custody preserved</strong>
          <p>Administrators never receive user keys and never sign transfers on a user’s behalf.</p>
        </article>
        <article className="admin-posture__item">
          <strong>Transaction review</strong>
          <p>
            Review flagged requests under the configured policy. Live transfers remain disabled.
          </p>
        </article>
        <article className="admin-posture__item">
          <strong>TEST funds isolated</strong>
          <p>Simulation balances never mix with live on-chain holdings and cannot be broadcast.</p>
        </article>
      </section>

      {state.errors.length > 0 ? (
        <Alert tone="error" title="Some metrics could not be loaded">
          {state.errors[0]}
        </Alert>
      ) : null}

      <div className="ops-dashboard-title">
        <h2>Operations overview</h2>
        <p>Account and service metrics</p>
      </div>
      {loading ? (
        <LoadingBlock message="Refreshing metrics. Available results appear as they arrive." />
      ) : null}
      <section className="admin-kpi-grid" aria-label="Operational metrics" aria-busy={loading}>
        <Metric label="Total users" value={state.users} href="/users" />
        <Metric label="Active users" value={state.activeUsers} href="/users" />
        <Metric label="Suspended accounts" value={state.suspended} href="/users" />
        <Metric label="Connected wallets" value={state.wallets} href="/wallets" />
        <Metric
          label="Active connections"
          value={state.connectionSessions}
          href="/connections"
          hint="WalletConnect sessions currently active"
        />
        <Metric label="Security events" value={state.auditEvents} href="/security/audit" />
        <Metric
          label="Pending reviews"
          value={state.pendingReviews}
          unavailable={
            state.restricted.includes('pendingReviews') ? 'Access restricted' : 'Unavailable'
          }
          href="/transaction-reviews"
        />
        <Metric
          label="TEST accounts"
          value={state.testAccounts}
          unavailable={
            state.restricted.includes('testAccounts') ? 'Access restricted' : 'Unavailable'
          }
          href="/simulation"
        />
        <Metric
          label="Queued notifications"
          value={state.queuedNotifications}
          unavailable={
            state.restricted.includes('queuedNotifications') ? 'Access restricted' : 'Unavailable'
          }
        />
        <Metric
          label="Enabled flags"
          value={state.enabledFlags}
          unavailable={
            state.restricted.includes('enabledFlags') ? 'Access restricted' : 'Unavailable'
          }
        />
        <Metric
          label="Open alerts"
          value={state.openAlertCount}
          href="/observability/health"
          unavailable={
            state.restricted.includes('openAlertCount') ? 'Access restricted' : 'Unavailable'
          }
        />
        <Metric
          label="Unhealthy services"
          value={reportedUnhealthy(state.ops)}
          href="/observability/health"
          unavailable="Unavailable"
        />
      </section>

      <div className="ops-dashboard-grid">
        <section className="admin-section panel" aria-label="Service health">
          <h2>Service health</h2>
          {!state.ops || state.ops.services.length === 0 ? (
            <EmptyState
              title="Health unavailable"
              description="Production mesh health has not reported yet."
            />
          ) : (
            <ul className="stack">
              {state.ops.services.map((service) => (
                <li key={service.serviceName}>
                  <span className={`health-pill health-pill--${healthTone(service.status)}`}>
                    {healthLabel(service.status)}
                  </span>{' '}
                  {service.serviceName}
                  {state.ops?.generatedAt ? (
                    <span className="page-subtitle">
                      {' '}
                      · last checked {formatWhen(state.ops.generatedAt)}
                    </span>
                  ) : null}
                </li>
              ))}
            </ul>
          )}
        </section>

        <section className="admin-section">
          <RealtimeActivityFeed
            status={realtimeStatus}
            events={realtimeEvents}
            onReconnect={reconnect}
            limit={12}
          />
        </section>
      </div>

      {state.restricted.includes('analytics') ? (
        <p className="page-subtitle">Analytics access is restricted for this session.</p>
      ) : null}
      {state.analytics ? (
        <section className="admin-section panel" aria-label="Product signals">
          <h2>Product signals</h2>
          <p className="page-subtitle">Event volume {state.analytics.eventVolume}</p>
          {state.analytics.insights.length === 0 ? (
            <EmptyState
              title="No insights"
              description="Aggregation has not produced insights yet."
            />
          ) : (
            <ul className="stack">
              {state.analytics.insights.slice(0, 5).map((item, index) => (
                <li key={`${item.title}-${index}`}>
                  <StatusBadge status={item.severity} /> {item.title} — {item.description}
                </li>
              ))}
            </ul>
          )}
        </section>
      ) : null}
    </div>
  );
}

function reportedUnhealthy(ops: OpsDashboardOverview | null): number | null {
  if (!ops || ops.services.length === 0) return null;
  const known = new Set(['healthy', 'online', 'ok', 'offline', 'degraded', 'unhealthy']);
  if (ops.services.some((row) => !known.has(row.status.toLowerCase()))) return null;
  return ops.services.filter((row) => {
    const status = row.status.toLowerCase();
    return status === 'offline' || status === 'degraded' || status === 'unhealthy';
  }).length;
}

function Metric({
  label,
  value,
  href,
  hint,
  unavailable = 'Unavailable',
}: {
  label: string;
  value: number | null;
  href?: string;
  hint?: string;
  unavailable?: string;
}): ReactElement {
  const body = (
    <>
      <span className="admin-kpi__label">{label}</span>
      <span className="admin-kpi__value">{value == null ? '—' : value.toLocaleString()}</span>
      {hint ? <p className="admin-kpi__hint">{hint}</p> : null}
      {value == null ? <p className="admin-kpi__hint">{unavailable}</p> : null}
    </>
  );
  if (!href) {
    return <div className="admin-kpi">{body}</div>;
  }
  return (
    <Link href={href} className="admin-kpi" style={{ textDecoration: 'none', color: 'inherit' }}>
      {body}
    </Link>
  );
}
