'use client';

import { createApiClient, getStoredAccessToken } from '../api-client';
import {
  DEMO_HOLDINGS,
  DEMO_PERFORMANCE,
  type Holding,
  type PerformancePoint,
} from '../dashboard-demo';
import { interpretBalance } from './balance-reading';

export type PortfolioDataState = 'live' | 'cached' | 'demo' | 'unavailable';

export type LivePortfolioResult = {
  state: PortfolioDataState;
  holdings: Holding[];
  performance: PerformancePoint[];
  message: string;
  generatedAt: string | null;
};

type WatchRow = {
  id?: string;
  network?: string;
  address?: string;
  label?: string | null;
  linkMode?: string | null;
  ownershipVerifiedAt?: string | null;
};

const NETWORK_LABEL: Record<string, { network: string; symbol: string; name: string }> = {
  BITCOIN: { network: 'Bitcoin', symbol: 'BTC', name: 'Bitcoin' },
  ETHEREUM: { network: 'Ethereum', symbol: 'ETH', name: 'Ether' },
  SOLANA: { network: 'Solana', symbol: 'SOL', name: 'Solana' },
  BNB_SMART_CHAIN: { network: 'BNB Smart Chain', symbol: 'BNB', name: 'BNB' },
  TRON: { network: 'TRON', symbol: 'TRX', name: 'TRON' },
  POLYGON: { network: 'Polygon', symbol: 'POL', name: 'Polygon' },
};

function unreadHolding(watch: WatchRow, i: number): Holding {
  const base = toHolding(watch, 0, i);
  return { ...base, balanceState: 'unavailable', balanceText: null };
}

function toHolding(watch: WatchRow, amount: number, i: number): Holding {
  const meta = NETWORK_LABEL[String(watch.network ?? '')] ?? {
    network: String(watch.network ?? 'Unknown'),
    symbol: 'ASSET',
    name: 'Asset',
  };
  const short = (watch.address ?? '').slice(0, 6);
  const id = String(watch.id ?? `live-${i}`);
  return {
    id,
    symbol: meta.symbol,
    name: meta.name,
    network: meta.network,
    balance: amount,
    balanceState: 'confirmed',
    balanceText: String(amount),
    assetKind: 'native',
    priceUsd: 0,
    valueUsd: 0,
    change24hPct: 0,
    allocationPct: 0,
    walletId: id,
    walletLabel: watch.label || `${meta.network} · ${short}…`,
  };
}

/**
 * Authenticated live portfolio from registered public addresses.
 * Alchemy privileged keys stay server-side (blockchain service).
 * Unsigned visitors may see labeled demo; signed-in screens never silently fall back to demo balances.
 */
export async function loadLivePortfolio(options?: {
  preferDemoWhenEmpty?: boolean;
}): Promise<LivePortfolioResult> {
  const token = getStoredAccessToken();
  // Authenticated: never prefer demo. Unsigned: demo allowed unless caller opts out.
  const preferDemoWhenEmpty = options?.preferDemoWhenEmpty ?? (token ? false : true);
  if (!token) {
    return {
      state: 'demo',
      holdings: DEMO_HOLDINGS,
      performance: DEMO_PERFORMANCE,
      message: 'Sample holdings — sign in and register public addresses for live balances.',
      generatedAt: null,
    };
  }

  const client = createApiClient({ timeoutMs: 20_000 });
  try {
    // Prefer registered watches / engine; fall back to session public addresses after vault unlock.
    const { ensurePublicSessionFromDeviceVault } = await import('../vault/wallet-public-session');
    const publicSession = ensurePublicSessionFromDeviceVault();

    let watches: WatchRow[] = [];
    try {
      const watchRaw = (await client.listWatchAddresses()) as WatchRow[];
      watches = Array.isArray(watchRaw) ? watchRaw : [];
    } catch {
      watches = [];
    }

    if (!watches.length) {
      // Also try wallet-engine portfolio for imported public wallets.
      try {
        const engine = (await client.getWalletEnginePortfolio()) as {
          wallets?: Array<{
            walletId: string;
            assetSymbol: string;
            assetChain: string;
            alias?: string | null;
            label?: string | null;
            chainBalance?: string | null;
            lastSyncedAt?: string | null;
          }>;
          generatedAt?: string;
        };
        const wallets = engine.wallets ?? [];
        if (wallets.length) {
          const holdings = wallets.map((w, i) => {
            // Ledger totals can default to zero when no on-chain read exists.
            const reading = interpretBalance(w.chainBalance);
            const native = NETWORK_LABEL[String(w.assetChain)];
            const symbol = w.assetSymbol || native?.symbol || 'ASSET';
            const sameAsNative = native?.symbol === symbol;
            const id = w.walletId || `eng-${i}`;
            return {
              id,
              symbol,
              name: sameAsNative ? native.name : symbol,
              network: native?.network ?? String(w.assetChain),
              balance: reading.state === 'confirmed' ? reading.amount : 0,
              balanceState: reading.state,
              balanceText: reading.state === 'confirmed' ? reading.text : null,
              assetKind: sameAsNative ? 'native' : 'token',
              priceUsd: 0,
              valueUsd: 0,
              change24hPct: 0,
              allocationPct: 0,
              walletId: id,
              walletLabel: w.label || w.alias || (native?.network ?? symbol),
            } satisfies Holding;
          });
          const anyConfirmed = holdings.some((holding) => holding.balanceState === 'confirmed');
          return {
            state: anyConfirmed ? 'live' : 'unavailable',
            holdings,
            performance: [],
            message: anyConfirmed
              ? 'Last reported chain balances for registered wallets.'
              : 'Registered wallets were found, but their balances were not read.',
            generatedAt:
              anyConfirmed &&
              wallets.every((w) => w.lastSyncedAt && Number.isFinite(Date.parse(w.lastSyncedAt)))
                ? new Date(
                    Math.min(...wallets.map((w) => Date.parse(w.lastSyncedAt!))),
                  ).toISOString()
                : null,
          };
        }
      } catch {
        /* fall through */
      }

      if (publicSession?.accounts?.length) {
        return {
          state: 'unavailable',
          holdings: publicSession.accounts.map((a, i) =>
            unreadHolding(
              {
                id: `session-${a.assetCode}`,
                network: a.network,
                address: a.address,
                label: `${a.network} · ${a.address.slice(0, 6)}…`,
              },
              i,
            ),
          ),
          performance: [],
          message:
            'A wallet is initialized on this device. That is not a balance reading, and no synchronization time is shown.',
          generatedAt: null,
        };
      }

      if (preferDemoWhenEmpty) {
        return {
          state: 'demo',
          holdings: DEMO_HOLDINGS,
          performance: DEMO_PERFORMANCE,
          message:
            'No public addresses registered yet. Showing sample holdings — add a watch/linked address to go live.',
          generatedAt: null,
        };
      }
      return {
        state: 'unavailable',
        holdings: [],
        performance: [],
        message:
          'No registered public addresses. Add a watch or ownership-linked address for live balances.',
        generatedAt: null,
      };
    }

    const holdings: Holding[] = [];
    let liveHits = 0;
    let failures = 0;
    await Promise.all(
      watches.map(async (w, i) => {
        const network = String(w.network ?? '');
        const address = String(w.address ?? '');
        if (!network || !address) return;
        try {
          const bal = await client.getPublicChainBalance(network, address);
          const reading = interpretBalance(bal);
          if (reading.state === 'confirmed') {
            liveHits += 1;
            const holding = toHolding(w, reading.amount, i);
            holding.balanceText = reading.text;
            holdings.push(holding);
          } else {
            failures += 1;
            holdings.push(unreadHolding(w, i));
          }
        } catch {
          failures += 1;
          holdings.push(unreadHolding(w, i));
        }
      }),
    );

    if (!holdings.length) {
      return {
        state: 'unavailable',
        holdings: [],
        performance: [],
        message: 'Could not load balances for registered addresses.',
        generatedAt: null,
      };
    }

    const state: PortfolioDataState = liveHits > 0 ? 'live' : 'unavailable';

    return {
      state,
      holdings,
      performance: [],
      message:
        failures > 0
          ? 'Some registered addresses did not return a balance. Those assets are unavailable, not zero.'
          : 'Live balances from registered public addresses. The provider did not include a synchronization time.',
      generatedAt: null,
    };
  } catch {
    try {
      const { ensurePublicSessionFromDeviceVault } = await import('../vault/wallet-public-session');
      const publicSession = ensurePublicSessionFromDeviceVault();
      if (publicSession?.accounts?.length) {
        return {
          state: 'unavailable',
          holdings: publicSession.accounts.map((a, i) =>
            unreadHolding(
              {
                id: `session-${a.assetCode}`,
                network: a.network,
                address: a.address,
                label: `${a.network} · ${a.address.slice(0, 6)}…`,
              },
              i,
            ),
          ),
          performance: [],
          message:
            'Live network data is temporarily unavailable. Local addresses are not shown as zero.',
          generatedAt: null,
        };
      }
    } catch {
      /* ignore */
    }
    return {
      state: 'unavailable',
      holdings: [],
      performance: [],
      message: 'Portfolio API unavailable. Try again — demo data is not shown as live.',
      generatedAt: null,
    };
  }
}
