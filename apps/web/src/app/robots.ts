import type { MetadataRoute } from 'next';
import { robotsPolicy } from '../lib/seo-policy';

/** Closed beta: disallow indexing until public launch is approved. */
export default function robots(): MetadataRoute.Robots {
  return robotsPolicy(false);
}
