import { formatApiError } from './api-client';

describe('formatApiError', () => {
  it('does not expose NEXT_PUBLIC_API_URL to customers on network failure', () => {
    const msg = formatApiError(new Error('Failed to fetch'));
    expect(msg).toBe("We couldn't connect to Auvora. Please try again.");
    expect(msg).not.toMatch(/NEXT_PUBLIC/i);
  });

  it('asks the customer to sign in again instead of saying Unauthorized', () => {
    expect(formatApiError(new Error('Unauthorized'))).toBe('Sign in again to continue.');
  });

  it('does not show a raw gateway status to customers', () => {
    expect(formatApiError(new Error('Request failed with status 504'))).toBe(
      'This part of Auvora is unavailable right now. Try again in a moment.',
    );
  });

  it('keeps rate-limit copy customer-safe', () => {
    expect(formatApiError(new Error('429 Too Many Requests'))).toMatch(/Too many attempts/i);
  });
});
