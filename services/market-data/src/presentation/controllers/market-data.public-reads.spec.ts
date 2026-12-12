import 'reflect-metadata';
import { IS_PUBLIC_KEY, PERMISSIONS_KEY } from '@auvora/nest-common';
import { MarketDataController } from './market-data.controller';

const publicReads = ['prices', 'trending', 'overview', 'metadataFor', 'charts', 'byPath'] as const;

const authenticatedReads = [
  'observability',
  'marketOverviewDashboard',
  'topMovers',
  'trendingDashboard',
  'portfolioOverview',
  'assetAllocation',
  'performance',
  'networkBreakdown',
] as const;

describe('market-data public reads', () => {
  it('lets wallet-only customers read quotes, charts, and metadata without an account', () => {
    for (const method of publicReads) {
      const handler = MarketDataController.prototype[method];
      expect(Reflect.getMetadata(IS_PUBLIC_KEY, handler)).toBe(true);
      expect(Reflect.getMetadata(PERMISSIONS_KEY, handler)).toBeUndefined();
    }
  });

  it('keeps dashboards, portfolio valuation, and observability authenticated', () => {
    for (const method of authenticatedReads) {
      const handler = MarketDataController.prototype[method];
      expect(Reflect.getMetadata(IS_PUBLIC_KEY, handler)).not.toBe(true);
      expect(Reflect.getMetadata(PERMISSIONS_KEY, handler)).toEqual(
        expect.arrayContaining(['market-data:read']),
      );
    }
  });
});
