'use client';

import Link from 'next/link';
import { useEffect, useState, type ReactElement } from 'react';
import { env } from '../../env';
import { getStoredAccessToken } from '../../lib/api-client';
import {
  interpretActivityPayload,
  sessionStillOwnsRequest,
  type LiveActivityItem,
} from '../../lib/activity/live-activity';

function shown(value: string | null | undefined): string {
  return value && value.trim() ? value : 'Unavailable';
}

export function TransactionDetailExperience({ txId }: { txId: string }): ReactElement {
  const [item, setItem] = useState<LiveActivityItem | null>(null);
  const [message, setMessage] = useState('Loading transaction…');

  useEffect(() => {
    let generation = 0;
    const load = async (): Promise<void> => {
      const current = ++generation;
      const token = getStoredAccessToken();
      setItem(null);
      if (!token) {
        if (current === generation) setMessage('Sign in to view this transaction.');
        return;
      }
      try {
        const response = await fetch(
          `${env.NEXT_PUBLIC_API_URL}/api/v1/blockchain/transactions/${encodeURIComponent(txId)}`,
          {
            headers: {
              accept: 'application/json',
              authorization: `Bearer ${token}`,
            },
            credentials: 'include',
            signal: AbortSignal.timeout(15_000),
          },
        );
        if (current !== generation || !sessionStillOwnsRequest(token, getStoredAccessToken()))
          return;
        if (response.status === 404) {
          setMessage('This transaction is not on the signed-in account.');
          return;
        }
        if (!response.ok) {
          setMessage('Transaction details are unavailable.');
          return;
        }
        const body = (await response.json()) as { data?: unknown };
        if (current !== generation || !sessionStillOwnsRequest(token, getStoredAccessToken()))
          return;
        const interpreted = interpretActivityPayload({ data: { items: [body.data] } });
        const row = interpreted.items[0];
        if (!row) {
          setMessage('Transaction details are unavailable.');
          return;
        }
        if (current !== generation || !sessionStillOwnsRequest(token, getStoredAccessToken()))
          return;
        setItem(row);
        setMessage('');
      } catch {
        if (current === generation) setMessage('Transaction details are unavailable.');
      }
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
  }, [txId]);

  return (
    <article className="card">
      <p className="fine">
        <Link href="/activity">Activity</Link>
      </p>
      <div className="page-title">
        <div>
          <h1>{item ? item.title : 'Transaction'}</h1>
          <p>{message || 'Recorded fields only. Missing values stay unavailable.'}</p>
        </div>
      </div>
      {item ? (
        <dl className="stack">
          <div>
            <dt>Status</dt>
            <dd>{item.statusLabel}</dd>
          </div>
          <div>
            <dt>Network</dt>
            <dd>{shown(item.network)}</dd>
          </div>
          <div>
            <dt>Asset</dt>
            <dd>{shown(item.assetSymbol)}</dd>
          </div>
          <div>
            <dt>Contract</dt>
            <dd>{shown(item.contractAddress)}</dd>
          </div>
          <div>
            <dt>Amount</dt>
            <dd>{shown(item.amount)}</dd>
          </div>
          <div>
            <dt>Fee</dt>
            <dd>{shown(item.fee)}</dd>
          </div>
          <div>
            <dt>Direction</dt>
            <dd>{item.direction === 'unknown' ? 'Unavailable' : item.title}</dd>
          </div>
          <div>
            <dt>From</dt>
            <dd>{shown(item.fromAddress)}</dd>
          </div>
          <div>
            <dt>To</dt>
            <dd>{shown(item.toAddress)}</dd>
          </div>
          <div>
            <dt>Hash</dt>
            <dd>{shown(item.hash)}</dd>
          </div>
          <div>
            <dt>Time</dt>
            <dd>{shown(item.createdAt)}</dd>
          </div>
        </dl>
      ) : null}
    </article>
  );
}
