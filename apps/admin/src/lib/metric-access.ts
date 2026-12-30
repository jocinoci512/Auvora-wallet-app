/** The SDK and adminRequest both expose HTTP status, using different Error classes. */
export function isRestrictedMetric(error: unknown): boolean {
  return error instanceof Error && 'status' in error && error.status === 403;
}
