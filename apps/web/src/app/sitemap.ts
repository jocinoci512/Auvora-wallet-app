import type { MetadataRoute } from 'next';
import { sitemapEntries } from '../lib/seo-policy';

/** Closed beta: the launch list stays empty until public launch is approved. */
export default function sitemap(): MetadataRoute.Sitemap {
  return sitemapEntries(false);
}
