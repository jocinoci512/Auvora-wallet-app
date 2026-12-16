'use client';

import { Download } from 'lucide-react';
import Link from 'next/link';
import { useDeferredValue, useEffect, useMemo, useState, type ReactElement } from 'react';
import { getStoredAccessToken } from '../../lib/api-client';
import {
  loadLiveActivity,
  type ActivityDataState,
  type LiveActivityItem,
} from '../../lib/activity/live-activity';
import { DEMO_ACTIVITY } from '../../lib/wallet-experience/demo-activity';
import type { ActivityTx, TxDirection, TxStatus } from '../../lib/wallet-experience/types';
import { TransactionShell } from '../transaction/TransactionShell';
import '../../app/core-experience.css';

function slugId(value: string): string {
  return (
    value
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-|-$/g, '') || 'item'
  );
}

function shown(value: string | null | undefined): string {
  return value && value.trim() ? value : 'Unavailable';
}

function formatWhen(value: string): string {
  if (!value) return 'Unavailable';
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? 'Unavailable' : date.toLocaleString();
}

type HistoryRow = {
  id: string;
  title: string;
  asset: string;
  network: string;
  direction: string;
  directionKey: string;
  status: string;
  statusKey: string;
  networkKey: string | null;
  amount: string;
  prefix: string;
  fee: string;
  hash: string;
  from: string;
  to: string;
  timestamp: string;
  href: string | null;
  contract: string | null;
};

function fromLive(item: LiveActivityItem): HistoryRow {
  const direction =
    item.direction === 'receive'
      ? 'Receive'
      : item.direction === 'send'
        ? 'Send'
        : item.direction === 'internal'
          ? 'Internal'
          : 'Unavailable';
  return {
    id: item.id,
    title: item.title,
    asset: shown(item.assetSymbol),
    network: shown(item.network),
    direction,
    directionKey: item.direction,
    status: item.statusLabel,
    statusKey:
      item.status === 'cancelled' ? 'dropped' : item.status === 'unknown' ? 'unknown' : item.status,
    networkKey:
      item.network === 'Bitcoin'
        ? 'bitcoin'
        : item.network === 'Ethereum'
          ? 'ethereum'
          : item.network === 'Solana'
            ? 'solana'
            : item.network === 'Polygon'
              ? 'polygon'
              : item.network === 'BNB Smart Chain'
                ? 'bnb'
                : item.network === 'Tron'
                  ? 'tron'
                  : null,
    amount: shown(item.amount),
    prefix: item.direction === 'receive' ? '+' : item.direction === 'send' ? '−' : '',
    fee: shown(item.fee),
    hash: shown(item.hash),
    from: shown(item.fromAddress),
    to: shown(item.toAddress),
    timestamp: item.createdAt,
    href: item.id.startsWith('row-') ? null : `/activity/${encodeURIComponent(item.id)}`,
    contract: item.contractAddress,
  };
}

function fromDemo(tx: ActivityTx): HistoryRow {
  return {
    id: tx.id,
    title: 'Sample',
    asset: tx.asset,
    network: tx.network,
    direction: tx.direction,
    directionKey: tx.direction,
    status: tx.status,
    statusKey: tx.status,
    networkKey: tx.network,
    amount: tx.amount,
    prefix: tx.direction === 'receive' ? '+' : '',
    fee: tx.fee ?? 'Unavailable',
    hash: tx.hash,
    from: tx.from,
    to: tx.to,
    timestamp: tx.timestamp,
    href: null,
    contract: null,
  };
}

export function TransactionHistoryExperience({
  initial,
}: {
  initial?: ActivityTx[];
}): ReactElement {
  const [query, setQuery] = useState('');
  const deferredQuery = useDeferredValue(query);
  const [status, setStatus] = useState<'all' | TxStatus>('all');
  const [direction, setDirection] = useState<'all' | TxDirection>('all');
  const [network, setNetwork] = useState<'all' | ActivityTx['network']>('all');
  const [selected, setSelected] = useState<HistoryRow | null>(null);
  const [liveRows, setLiveRows] = useState<LiveActivityItem[]>([]);
  const [dataState, setDataState] = useState<ActivityDataState>('unavailable');
  const [dataMessage, setDataMessage] = useState('Loading activity…');
  const [session, setSession] = useState<'pending' | 'in' | 'out'>('pending');

  useEffect(() => {
    let generation = 0;
    const load = async (): Promise<void> => {
      const current = ++generation;
      const token = getStoredAccessToken();
      setSession(token ? 'in' : 'out');
      setLiveRows([]);
      setSelected(null);
      if (!token) {
        if (current === generation) {
          setDataState('demo');
          setDataMessage('Sample activity is shown until you sign in.');
        }
        return;
      }
      const live = await loadLiveActivity(token);
      if (current !== generation || (getStoredAccessToken() ?? '') !== token) return;
      setDataState(live.state);
      setDataMessage(live.message);
      setLiveRows(live.state === 'live' ? live.items : []);
    };
    void load();
    const onAuth = (): void => {
      void load();
    };
    window.addEventListener('auvora-auth-user-updated', onAuth);
    return () => {
      generation += 1;
      window.removeEventListener('auvora-auth-user-updated', onAuth);
    };
  }, []);

  const source = useMemo(() => {
    if (session === 'pending' || session === 'in') {
      return liveRows.map(fromLive);
    }
    const sample = (initial?.length ? initial : DEMO_ACTIVITY).map(fromDemo);
    return sample;
  }, [initial, liveRows, session]);

  const filtered = useMemo(() => {
    const q = deferredQuery.trim().toLowerCase();
    return source.filter((tx) => {
      if (status !== 'all' && tx.statusKey !== status) return false;
      if (direction !== 'all' && tx.directionKey !== direction) return false;
      if (network !== 'all' && tx.networkKey !== network) return false;
      if (!q) return true;
      return (
        tx.hash.toLowerCase().includes(q) ||
        tx.asset.toLowerCase().includes(q) ||
        tx.from.toLowerCase().includes(q) ||
        tx.to.toLowerCase().includes(q) ||
        (tx.contract ?? '').toLowerCase().includes(q) ||
        tx.network.toLowerCase().includes(q) ||
        tx.direction.toLowerCase().includes(q)
      );
    });
  }, [source, deferredQuery, status, direction, network]);

  const groups = useMemo(() => {
    const map = new Map<string, HistoryRow[]>();
    for (const tx of filtered) {
      const label = tx.timestamp
        ? formatWhen(tx.timestamp).split(',')[0] || 'Date unavailable'
        : 'Date unavailable';
      const bucket = map.get(label) ?? [];
      bucket.push(tx);
      map.set(label, bucket);
    }
    return Array.from(map.entries()).map(([label, items]) => ({ label, items }));
  }, [filtered]);

  function downloadCsv(): void {
    const header = [
      'direction',
      'status',
      'network',
      'asset',
      'amount',
      'fee',
      'hash',
      'from',
      'to',
      'timestamp',
    ];
    const csv = [
      header.join(','),
      ...filtered.map((tx) =>
        [
          tx.direction,
          tx.status,
          tx.network,
          tx.asset,
          tx.amount,
          tx.fee,
          tx.hash,
          tx.from,
          tx.to,
          tx.timestamp,
        ]
          .map((value) => `"${value.replace(/"/g, '""')}"`)
          .join(','),
      ),
    ].join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `auvora-activity-${new Date().toISOString().slice(0, 10)}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  }

  return (
    <TransactionShell
      title="Activity"
      subtitle="Grouped history with status, fees, hashes, and explorer links."
      reassure={
        dataState === 'live'
          ? 'Live activity from registered addresses / account-linked chain records. Broadcast remains off.'
          : dataState === 'empty'
            ? 'No on-chain activity recorded for this account yet.'
            : dataState === 'unavailable'
              ? 'Activity API unavailable — no manufactured history is shown.'
              : 'Sample and local preview activity until you sign in. Pending transfers stay visible when live.'
      }
      backHref="/dashboard"
      backLabel="Wallet"
    >
      <div className="cx-alert cx-alert--info" role="status">
        {session === 'pending' ? 'Loading activity…' : dataMessage}
        {session === 'out' ? ' Sample history is not your account ledger.' : ''}
      </div>
      <div className="cx-wide">
        <div className="cx-toolbar" role="search">
          <label className="cx-field cx-field--grow">
            <span>Search</span>
            <input
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Hash, asset, address, note…"
            />
          </label>
          <label className="cx-field">
            <span>Status</span>
            <select value={status} onChange={(e) => setStatus(e.target.value as typeof status)}>
              <option value="all">All statuses</option>
              <option value="pending">Pending</option>
              <option value="confirmed">Confirmed</option>
              <option value="failed">Failed</option>
              <option value="dropped">Dropped</option>
            </select>
          </label>
          <label className="cx-field">
            <span>Type</span>
            <select
              value={direction}
              onChange={(e) => setDirection(e.target.value as typeof direction)}
            >
              <option value="all">All types</option>
              <option value="send">Send</option>
              <option value="receive">Receive</option>
              <option value="swap">Swap</option>
              <option value="stake">Stake</option>
              <option value="bridge">Bridge</option>
              <option value="contract">Contract</option>
            </select>
          </label>
          <label className="cx-field">
            <span>Network</span>
            <select value={network} onChange={(e) => setNetwork(e.target.value as typeof network)}>
              <option value="all">All networks</option>
              <option value="ethereum">Ethereum</option>
              <option value="polygon">Polygon</option>
              <option value="bnb">BNB</option>
              <option value="bitcoin">Bitcoin</option>
              <option value="tron">Tron</option>
            </select>
          </label>
          <button type="button" className="cx-btn cx-btn--ghost" onClick={downloadCsv}>
            <Download size={16} aria-hidden /> Export CSV
          </button>
        </div>

        {!filtered.length ? (
          dataState === 'unavailable' ? (
            <div className="cx-empty">
              <h2>Activity unavailable</h2>
              <p>History could not be loaded. This page does not fill in sample transactions.</p>
            </div>
          ) : (
            <div className="cx-empty">
              <h2>No transactions</h2>
              <p>
                {dataState === 'empty'
                  ? 'No on-chain activity is recorded for this account yet.'
                  : 'Try clearing filters.'}
              </p>
              {dataState === 'empty' ? (
                <Link className="cx-btn cx-btn--primary" href="/send">
                  Send
                </Link>
              ) : null}
            </div>
          )
        ) : (
          groups.map((g) => (
            <section key={g.label} className="cx-panel" aria-labelledby={`day-${slugId(g.label)}`}>
              <h2 id={`day-${slugId(g.label)}`}>{g.label}</h2>
              <ul className="cx-tx-list">
                {g.items.map((tx) => (
                  <li key={tx.id}>
                    <button type="button" className="cx-tx-row" onClick={() => setSelected(tx)}>
                      <div>
                        <strong>
                          {tx.direction} · {tx.asset}
                        </strong>
                        <p className="cx-meta">
                          {tx.network} · {formatWhen(tx.timestamp)}
                        </p>
                      </div>
                      <div className="cx-tx-right">
                        <span>
                          {tx.prefix}
                          {tx.amount} {tx.asset}
                        </span>
                        <span>{tx.status}</span>
                      </div>
                    </button>
                  </li>
                ))}
              </ul>
            </section>
          ))
        )}

        {selected ? (
          <section className="cx-panel cx-tx-detail" aria-label="Transaction detail">
            <header className="cx-tx-detail__head">
              <h2>Transaction detail</h2>
              <button
                type="button"
                className="cx-btn cx-btn--ghost"
                onClick={() => setSelected(null)}
              >
                Close
              </button>
            </header>
            <dl className="cx-confirm">
              <div>
                <dt>Status</dt>
                <dd>{selected.status}</dd>
              </div>
              <div>
                <dt>Hash</dt>
                <dd>
                  <code>{selected.hash}</code>
                </dd>
              </div>
              <div>
                <dt>Amount</dt>
                <dd>
                  {selected.prefix}
                  {selected.amount} {selected.asset}
                </dd>
              </div>
              <div>
                <dt>Fee</dt>
                <dd>{selected.fee}</dd>
              </div>
              <div>
                <dt>Network</dt>
                <dd>{selected.network}</dd>
              </div>
              <div>
                <dt>From</dt>
                <dd>
                  <code>{selected.from}</code>
                </dd>
              </div>
              <div>
                <dt>To</dt>
                <dd>
                  <code>{selected.to}</code>
                </dd>
              </div>
            </dl>
            {selected.href ? (
              <Link className="cx-link" href={selected.href}>
                Open this transaction
              </Link>
            ) : null}
            {selected.contract ? <p className="cx-meta">Contract {selected.contract}</p> : null}
          </section>
        ) : null}
      </div>
    </TransactionShell>
  );
}
