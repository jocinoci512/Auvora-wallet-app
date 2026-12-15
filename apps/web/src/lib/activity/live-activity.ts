'use client';

import { env } from '../../env';
import { getStoredAccessToken } from '../api-client';

export type ActivityDataState = 'live' | 'demo' | 'unavailable' | 'empty';

export type ActivityDirection = 'receive' | 'send' | 'internal' | 'unknown';

export type ActivityStatus =
  'pending' | 'confirmed' | 'failed' | 'cancelled' | 'reorged' | 'unknown';

export type LiveActivityItem = {
  id: string;
  title: string;
  subtitle: string;
  status: ActivityStatus;
  statusLabel: string;
  createdAt: string;
  amount: string;
  fee: string | null;
  direction: ActivityDirection;
  /** True only for an explicit receive. False only for an explicit send. */
  incoming: boolean | null;
  network: string | null;
  assetSymbol: string | null;
  contractAddress: string | null;
  hash: string | null;
  fromAddress: string | null;
  toAddress: string | null;
};

export type LiveActivityResult = {
  state: ActivityDataState;
  items: LiveActivityItem[];
  message: string;
};

const NETWORK_LABELS: Record<string, string> = {
  BITCOIN: 'Bitcoin',
  bitcoin: 'Bitcoin',
  ETHEREUM: 'Ethereum',
  ethereum: 'Ethereum',
  POLYGON: 'Polygon',
  polygon: 'Polygon',
  SOLANA: 'Solana',
  solana: 'Solana',
  BNB_SMART_CHAIN: 'BNB Smart Chain',
  bnb_smart_chain: 'BNB Smart Chain',
  TRON: 'Tron',
  tron: 'Tron',
  LITECOIN: 'Litecoin',
  litecoin: 'Litecoin',
};

const STATUS_LABELS: Record<ActivityStatus, string> = {
  pending: 'Pending',
  confirmed: 'Confirmed',
  failed: 'Failed',
  cancelled: 'Cancelled',
  reorged: 'Reorged',
  unknown: 'Unavailable',
};

function text(value: unknown): string | null {
  if (typeof value === 'string' && value.trim()) return value.trim();
  if (typeof value === 'number' && Number.isFinite(value)) return String(value);
  return null;
}

function metaText(metadata: unknown, keys: readonly string[]): string | null {
  if (!metadata || typeof metadata !== 'object' || Array.isArray(metadata)) return null;
  const record = metadata as Record<string, unknown>;
  for (const key of keys) {
    const value = text(record[key]);
    if (value) return value;
  }
  return null;
}

function mapStatus(value: unknown): ActivityStatus {
  const raw = text(value)?.toUpperCase();
  if (raw === 'MEMPOOL' || raw === 'PENDING') return 'pending';
  if (raw === 'CONFIRMED') return 'confirmed';
  if (raw === 'FAILED' || raw === 'REJECTED') return 'failed';
  if (raw === 'CANCELLED' || raw === 'CANCELED') return 'cancelled';
  if (raw === 'REORGED') return 'reorged';
  return 'unknown';
}

function mapDirection(value: unknown): ActivityDirection {
  const raw = text(value)?.toUpperCase();
  if (raw === 'INCOMING' || raw === 'RECEIVE' || raw === 'IN') return 'receive';
  if (raw === 'OUTGOING' || raw === 'SEND' || raw === 'OUT') return 'send';
  if (raw === 'INTERNAL') return 'internal';
  return 'unknown';
}

function mapNetwork(value: unknown): string | null {
  const raw = text(value);
  if (!raw) return null;
  return NETWORK_LABELS[raw] ?? NETWORK_LABELS[raw.toUpperCase()] ?? null;
}

function directionTitle(direction: ActivityDirection): string {
  if (direction === 'receive') return 'Receive';
  if (direction === 'send') return 'Send';
  if (direction === 'internal') return 'Internal transfer';
  return 'Transaction';
}

function readItem(source: Record<string, unknown>, index: number): LiveActivityItem {
  const metadata = source.metadata;
  const direction = mapDirection(source.direction ?? source.type);
  const status = mapStatus(source.status);
  const hash = text(source.txHash) ?? text(source.hash);
  const id = text(source.id) ?? hash ?? `row-${index}`;
  const assetSymbol =
    text(source.assetSymbol) ??
    text(source.assetCode) ??
    text(source.tokenSymbol) ??
    metaText(metadata, ['assetSymbol', 'assetCode', 'tokenSymbol', 'symbol']);
  const contractAddress =
    text(source.contractAddress) ??
    metaText(metadata, ['contractAddress', 'contract', 'tokenContract']);
  const network = mapNetwork(source.chain ?? source.network);
  const amount = text(source.amount) ?? '';
  const fee = text(source.feeAmount) ?? text(source.fee);
  const createdAt = text(source.createdAt) ?? text(source.confirmedAt) ?? '';
  return {
    id,
    title: directionTitle(direction),
    subtitle: hash ?? '',
    status,
    statusLabel: STATUS_LABELS[status],
    createdAt,
    amount,
    fee,
    direction,
    incoming: direction === 'receive' ? true : direction === 'send' ? false : null,
    network,
    assetSymbol,
    contractAddress,
    hash,
    fromAddress: text(source.fromAddress) ?? text(source.from),
    toAddress: text(source.toAddress) ?? text(source.to),
  };
}

/**
 * Activity for the signed-in account from backend chain records.
 * Missing status, network, asset, and direction stay unknown. They are not filled in.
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
  const items = rows.map((row, index) => readItem((row ?? {}) as Record<string, unknown>, index));
  return {
    state: 'live',
    items,
    message: 'Live activity from registered addresses.',
  };
}

/** True only while the request still belongs to the session that started it. */
export function sessionStillOwnsRequest(
  requestToken: string,
  currentToken: string | null | undefined,
): boolean {
  return requestToken.length > 0 && currentToken === requestToken;
}

export async function loadLiveActivity(expectedToken?: string | null): Promise<LiveActivityResult> {
  const token = expectedToken === undefined ? getStoredAccessToken() : expectedToken || null;
  if (!token) {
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
          authorization: `Bearer ${token}`,
        },
        credentials: 'include',
        signal: AbortSignal.timeout(15_000),
      },
    );
    if (!sessionStillOwnsRequest(token, getStoredAccessToken())) {
      return {
        state: 'unavailable',
        items: [],
        message: 'This activity request no longer matches the signed-in account.',
      };
    }
    if (!response.ok) {
      return {
        state: 'unavailable',
        items: [],
        message: 'Activity API unavailable.',
      };
    }
    const body = (await response.json()) as unknown;
    if (!sessionStillOwnsRequest(token, getStoredAccessToken())) {
      return {
        state: 'unavailable',
        items: [],
        message: 'This activity request no longer matches the signed-in account.',
      };
    }
    const interpreted = interpretActivityPayload(body);
    if (interpreted.state !== 'live' && interpreted.state !== 'empty') {
      return interpreted;
    }
    if (!interpreted.items.length) {
      return {
        state: 'empty',
        items: [],
        message: 'No on-chain activity recorded for this account yet.',
      };
    }
    return {
      state: 'live',
      items: interpreted.items,
      message: 'Live activity from registered addresses.',
    };
  } catch {
    return {
      state: 'unavailable',
      items: [],
      message: 'Could not load activity. No manufactured history is shown.',
    };
  }
}
