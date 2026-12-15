'use client';

import { env } from '../../env';
import { getStoredAccessToken } from '../api-client';

export type ActivityDataState = 'live' | 'demo' | 'unavailable' | 'empty';

export type LiveActivityItem = {
  id: string;
  title: string;
  subtitle: string;
  status: string;
  createdAt: string;
  amount: string;
  incoming: boolean;
  network?: string;
};

export type LiveActivityResult = {
  state: ActivityDataState;
  items: LiveActivityItem[];
  message: string;
};

/**
 * Activity for the signed-in account from backend chain/tx records.
 * Does not manufacture history when APIs fail.
 */
export function interpretActivityPayload(body: unknown): LiveActivityResult {
  if (!body || typeof body !== 'object') {
    return { state: 'unavailable', items: [], message: 'Activity response was malformed.' };
  }
  const record = body as { success?: boolean; data?: unknown };
  if (record.success === false) {
    return { state: 'unavailable', items: [], message: 'Activity request was rejected.' };
  }
  const data = record.data;
  const rows = Array.isArray(data)
    ? data
    : data && typeof data === 'object' && Array.isArray((data as { items?: unknown }).items)
      ? (data as { items: unknown[] }).items
      : null;
  if (!rows) {
    return {
      state: 'unavailable',
      items: [],
      message: 'Activity response did not include a transaction list.',
    };
  }
  if (!rows.length) {
    return {
      state: 'empty',
      items: [],
      message: 'No on-chain activity recorded for this account yet.',
    };
  }
  const items: LiveActivityItem[] = rows.map((row, i) => {
    const source = (row ?? {}) as Record<string, unknown>;
    const type = String(source.type ?? source.direction ?? '').toLowerCase();
    const amount =
      typeof source.amount === 'string' || typeof source.amount === 'number'
        ? String(source.amount)
        : '';
    return {
      id: String(source.id ?? source.hash ?? `tx-${i}`),
      title: String(source.type ?? source.status ?? 'Transaction'),
      subtitle: String(source.hash ?? source.reference ?? source.toAddress ?? 'On-chain activity'),
      status: String(source.status ?? 'UNKNOWN'),
      createdAt:
        typeof source.createdAt === 'string'
          ? source.createdAt
          : typeof source.confirmedAt === 'string'
            ? source.confirmedAt
            : '',
      amount,
      incoming: type === 'receive' || type === 'incoming' || type === 'in',
      network: source.chain ? String(source.chain) : undefined,
    };
  });
  return {
    state: 'live',
    items,
    message: 'Live activity from registered addresses.',
  };
}

export async function loadLiveActivity(): Promise<LiveActivityResult> {
  if (!getStoredAccessToken()) {
    return {
      state: 'demo',
      items: [],
      message: 'Sign in to load activity for registered public addresses.',
    };
  }

  try {
    const response = await fetch(
      `${env.NEXT_PUBLIC_API_URL}/api/v1/blockchain/transactions?take=50`,
      {
        headers: {
          accept: 'application/json',
          authorization: `Bearer ${getStoredAccessToken()}`,
        },
        credentials: 'include',
        signal: AbortSignal.timeout(15_000),
      },
    );
    if (!response.ok) {
      return {
        state: 'unavailable',
        items: [],
        message: 'Activity API unavailable.',
      };
    }
    const body = (await response.json()) as unknown;
    const interpreted = interpretActivityPayload(body);
    if (interpreted.state !== 'live' && interpreted.state !== 'empty') {
      return interpreted;
    }
    const items = interpreted.items;

    if (!items.length) {
      return {
        state: 'empty',
        items: [],
        message: 'No on-chain activity recorded for this account yet.',
      };
    }

    return {
      state: 'live',
      items,
      message: 'Live activity from registered addresses / account-linked chain records.',
    };
  } catch {
    return {
      state: 'unavailable',
      items: [],
      message: 'Could not load activity. No manufactured history is shown.',
    };
  }
}
