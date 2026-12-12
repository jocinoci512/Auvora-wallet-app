import { Inject, Injectable, Logger } from '@nestjs/common';
import { ENV, type ServiceEnv } from '../../config/env.schema';
import { ProviderUnavailableError } from '../../domain/errors';
import {
  sanitizeNonNegativeString,
  sanitizePercentString,
  sanitizeQuote,
} from '../../domain/market-data.validation';
import type {
  MarketDataProviderPort,
  MarketQuote,
  OhlcBar,
  SupportedMarketNetwork,
  TokenMetadataSnapshot,
  TrendingAsset,
} from '../../domain/market-provider.port';

type CoinGeckoPriceRow = {
  usd?: number;
  usd_24h_change?: number;
  usd_market_cap?: number;
  usd_24h_vol?: number;
};

const NETWORK_TO_PLATFORM: Partial<Record<SupportedMarketNetwork, string>> = {
  ETHEREUM: 'ethereum',
  BNB_SMART_CHAIN: 'binance-smart-chain',
  SOLANA: 'solana',
  TRON: 'tron',
};

const SYMBOL_TO_ID: Record<string, string> = {
  BTC: 'bitcoin',
  ETH: 'ethereum',
  BNB: 'binancecoin',
  SOL: 'solana',
  TRX: 'tron',
};

const ETHEREUM_POL = '0x455e53cbb86018ac2b8092fdcd39d8444affc3f6';
const ETHEREUM_USDT = '0xdac17f958d2ee523a2206206994597c13d831ec7';
const ETHEREUM_USDC = '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48';

/** Coin id and contract for one symbol on one network. A mismatched pair is absent. */
export function quoteIdentity(
  symbol: string,
  network: SupportedMarketNetwork,
): { id: string; contractAddress: string | null } | null {
  switch (`${symbol.toUpperCase()}:${network}`) {
    case 'BTC:BITCOIN':
      return { id: 'bitcoin', contractAddress: null };
    case 'ETH:ETHEREUM':
      return { id: 'ethereum', contractAddress: null };
    case 'BNB:BNB_SMART_CHAIN':
      return { id: 'binancecoin', contractAddress: null };
    case 'SOL:SOLANA':
      return { id: 'solana', contractAddress: null };
    case 'TRX:TRON':
      return { id: 'tron', contractAddress: null };
    case 'POL:POLYGON':
      return { id: 'polygon-ecosystem-token', contractAddress: null };
    case 'POL:ETHEREUM':
      return { id: 'polygon-ecosystem-token', contractAddress: ETHEREUM_POL };
    case 'USDT:ETHEREUM':
      return { id: 'tether', contractAddress: ETHEREUM_USDT };
    case 'USDC:ETHEREUM':
      return { id: 'usd-coin', contractAddress: ETHEREUM_USDC };
    default:
      return null;
  }
}

/** Metadata-only CoinGecko ids. These are not native-price symbols. */
export const METADATA_IDS: Record<string, string> = {
  ...SYMBOL_TO_ID,
  USDT: 'tether',
  USDC: 'usd-coin',
  POL: 'polygon-ecosystem-token',
};

/** Decimals and asset kind for metadata. Native coins stay on the existing 8-decimal snapshot. */
export function metadataPresentation(symbol: string): {
  tokenType: 'NATIVE' | 'TOKEN';
  decimals: number;
} {
  switch (symbol.toUpperCase()) {
    case 'USDT':
    case 'USDC':
      return { tokenType: 'TOKEN', decimals: 6 };
    case 'POL':
      return { tokenType: 'NATIVE', decimals: 18 };
    default:
      return { tokenType: 'NATIVE', decimals: 8 };
  }
}

export function redactUrl(url: string): string {
  return url
    .replace(/([?&]x_cg_pro_api_key=)[^&]+/i, '$1***')
    .replace(/(\/api\/v3\/)[^/]+/g, '$1***');
}

@Injectable()
export class CoinGeckoMarketProvider implements MarketDataProviderPort {
  readonly code = 'coingecko';
  readonly name = 'CoinGecko';
  private readonly logger = new Logger(CoinGeckoMarketProvider.name);
  private readonly baseUrl: string;
  private readonly apiKey?: string;

  constructor(@Inject(ENV) env: ServiceEnv) {
    this.baseUrl = env.COINGECKO_BASE_URL.replace(/\/$/, '');
    this.apiKey = env.COINGECKO_API_KEY;
  }

  private mapPriceRow(
    symbol: string,
    network: SupportedMarketNetwork,
    row: CoinGeckoPriceRow | undefined,
    contractAddress: string | null = null,
  ): MarketQuote | null {
    if (!row) return null;
    // Validate the provider payload before it can enter cache / DB / API output.
    return sanitizeQuote({
      symbol: symbol.toUpperCase(),
      network,
      contractAddress,
      priceUsd: row.usd,
      change24hPct: row.usd_24h_change,
      change7dPct: null,
      marketCapUsd: row.usd_market_cap,
      volume24hUsd: row.usd_24h_vol,
      circulatingSupply: null,
      fullyDilutedValuationUsd: null,
      source: this.code,
      asOf: new Date().toISOString(),
    });
  }

  async getNativePrice(
    symbol: string,
    network: SupportedMarketNetwork,
  ): Promise<MarketQuote | null> {
    const identity = quoteIdentity(symbol, network);
    if (!identity) return null;
    const data = await this.getJson<Record<string, CoinGeckoPriceRow>>(
      `/simple/price?ids=${encodeURIComponent(identity.id)}&vs_currencies=usd&include_24hr_change=true&include_market_cap=true&include_24hr_vol=true`,
    );
    return this.mapPriceRow(symbol, network, data?.[identity.id], identity.contractAddress);
  }

  /**
   * Batched native price fetch — a single CoinGecko `/simple/price` call for all
   * requested assets (CoinGecko supports comma-separated ids). This replaces N
   * per-asset requests with one, sharply reducing provider request volume.
   */
  async getNativePrices(
    assets: Array<{ symbol: string; network: SupportedMarketNetwork }>,
  ): Promise<MarketQuote[]> {
    const known = assets
      .map((a) => ({ ...a, identity: quoteIdentity(a.symbol, a.network) }))
      .filter((a): a is typeof a & { identity: { id: string; contractAddress: string | null } } =>
        Boolean(a.identity),
      );
    if (known.length === 0) return [];
    const ids = [...new Set(known.map((a) => a.identity.id))].join(',');
    const data = await this.getJson<Record<string, CoinGeckoPriceRow>>(
      `/simple/price?ids=${encodeURIComponent(ids)}&vs_currencies=usd&include_24hr_change=true&include_market_cap=true&include_24hr_vol=true`,
    );
    const out: MarketQuote[] = [];
    for (const asset of known) {
      const quote = this.mapPriceRow(
        asset.symbol,
        asset.network,
        data?.[asset.identity.id],
        asset.identity.contractAddress,
      );
      if (quote) out.push(quote);
    }
    return out;
  }

  async getTokenPrice(
    contractAddress: string,
    network: SupportedMarketNetwork,
  ): Promise<MarketQuote | null> {
    const platform = NETWORK_TO_PLATFORM[network];
    if (!platform) return null;
    const data = await this.getJson<Record<string, { usd?: number; usd_24h_change?: number }>>(
      `/simple/token_price/${platform}?contract_addresses=${encodeURIComponent(contractAddress)}&vs_currencies=usd&include_24hr_change=true`,
    );
    const row = data?.[contractAddress.toLowerCase()];
    if (!row?.usd) return null;
    return sanitizeQuote({
      symbol: contractAddress.slice(0, 6).toUpperCase(),
      network,
      contractAddress,
      priceUsd: row.usd,
      change24hPct: row.usd_24h_change,
      change7dPct: null,
      marketCapUsd: null,
      volume24hUsd: null,
      circulatingSupply: null,
      fullyDilutedValuationUsd: null,
      source: this.code,
      asOf: new Date().toISOString(),
    });
  }

  async getHistoricalPrices(
    symbol: string,
    _network: SupportedMarketNetwork,
    from: Date,
    to: Date,
  ): Promise<Array<{ asOf: string; priceUsd: string }>> {
    const id = quoteIdentity(symbol, _network)?.id;
    if (!id) return [];
    const data = await this.getJson<{ prices?: Array<[number, number]> }>(
      `/coins/${id}/market_chart/range?vs_currency=usd&from=${Math.floor(from.getTime() / 1000)}&to=${Math.floor(to.getTime() / 1000)}`,
    );
    return (data?.prices ?? []).map(([ms, price]) => ({
      asOf: new Date(ms).toISOString(),
      priceUsd: String(price),
    }));
  }

  async getOhlc(
    symbol: string,
    _network: SupportedMarketNetwork,
    _interval: 'MINUTE' | 'HOUR' | 'DAY',
    from: Date,
    to: Date,
  ): Promise<OhlcBar[]> {
    const id = quoteIdentity(symbol, _network)?.id;
    if (!id) return [];
    const days = Math.max(1, Math.ceil((to.getTime() - from.getTime()) / 86_400_000));
    const data = await this.getJson<Array<[number, number, number, number, number]>>(
      `/coins/${id}/ohlc?vs_currency=usd&days=${Math.min(days, 365)}`,
    );
    if (!Array.isArray(data)) {
      throw new ProviderUnavailableError('CoinGecko OHLC was unavailable');
    }
    return data.map(([ms, open, high, low, close]) => ({
      bucketStart: new Date(ms).toISOString(),
      open: String(open),
      high: String(high),
      low: String(low),
      close: String(close),
      volume: null,
    }));
  }

  async getMarketStats(
    symbol: string,
    network: SupportedMarketNetwork,
  ): Promise<MarketQuote | null> {
    return this.getNativePrice(symbol, network);
  }

  async getTrending(): Promise<TrendingAsset[]> {
    const data = await this.getJson<{
      coins?: Array<{
        item?: {
          symbol?: string;
          score?: number;
          data?: { price?: number; price_change_percentage_24h?: { usd?: number } };
        };
      }>;
    }>('/search/trending');
    const out: TrendingAsset[] = [];
    for (const [index, c] of (data?.coins ?? []).entries()) {
      const item = c.item;
      if (!item?.symbol) continue;
      out.push({
        symbol: item.symbol.toUpperCase(),
        network: 'ETHEREUM',
        priceUsd: sanitizeNonNegativeString(item.data?.price) ?? '0',
        change24hPct: sanitizePercentString(item.data?.price_change_percentage_24h?.usd) ?? '0',
        volume24hUsd: null,
        rank: (item.score ?? index) + 1,
      });
    }
    return out.slice(0, 10);
  }

  async getTokenMetadata(
    symbol: string,
    network: SupportedMarketNetwork,
  ): Promise<TokenMetadataSnapshot | null> {
    const id = METADATA_IDS[symbol.toUpperCase()];
    if (!id) return null;
    const data = await this.getJson<{
      name?: string;
      symbol?: string;
      image?: { large?: string };
      detail_platforms?: Record<string, { decimal_place?: number; contract_address?: string }>;
      market_data?: {
        circulating_supply?: number;
        total_supply?: number;
        max_supply?: number;
      };
    }>(`/coins/${id}`);
    if (!data?.symbol) return null;
    const presentation = metadataPresentation(symbol);
    const platform = NETWORK_TO_PLATFORM[network];
    const platformRow = platform ? data.detail_platforms?.[platform] : undefined;
    const contractAddress = platformRow?.contract_address?.trim() || null;
    const reportedDecimals = platformRow?.decimal_place;
    return {
      symbol: data.symbol.toUpperCase(),
      name: data.name ?? symbol,
      network,
      logoUrl: data.image?.large ?? null,
      decimals:
        typeof reportedDecimals === 'number' && reportedDecimals >= 0
          ? reportedDecimals
          : presentation.decimals,
      contractAddress,
      tokenType: contractAddress ? 'TOKEN' : presentation.tokenType,
      verificationStatus: 'VERIFIED',
      circulatingSupply:
        data.market_data?.circulating_supply != null
          ? String(data.market_data.circulating_supply)
          : null,
      totalSupply:
        data.market_data?.total_supply != null ? String(data.market_data.total_supply) : null,
      maxSupply: data.market_data?.max_supply != null ? String(data.market_data.max_supply) : null,
      externalIds: { coingeckoId: id },
    };
  }

  private async getJson<T>(path: string): Promise<T | null> {
    const url = new URL(`${this.baseUrl}${path.startsWith('/') ? path : `/${path}`}`);
    if (this.apiKey) {
      url.searchParams.set('x_cg_pro_api_key', this.apiKey);
    }
    try {
      const response = await fetch(url.toString(), {
        headers: { accept: 'application/json' },
        signal: AbortSignal.timeout(10_000),
      });
      if (!response.ok) {
        this.logger.warn(`CoinGecko HTTP ${response.status} for ${redactUrl(url.toString())}`);
        if (response.status === 429 || response.status >= 500) {
          throw new ProviderUnavailableError(`CoinGecko unavailable (${response.status})`);
        }
        return null;
      }
      return (await response.json()) as T;
    } catch (error) {
      if (error instanceof ProviderUnavailableError) throw error;
      this.logger.warn(
        `CoinGecko request failed: ${error instanceof Error ? error.message : String(error)}`,
      );
      throw new ProviderUnavailableError('CoinGecko request failed');
    }
  }
}
