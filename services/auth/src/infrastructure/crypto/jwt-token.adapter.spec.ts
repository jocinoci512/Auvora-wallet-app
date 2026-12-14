import { JwtService } from '@nestjs/jwt';
import type { ServiceEnv } from '../../config/env.schema';
import { UnauthorizedError } from '../../domain';
import type { AccessTokenPayload } from '../../application/ports/token-service.port';
import { JwtTokenAdapter } from './jwt-token.adapter';

const payload: AccessTokenPayload = {
  sub: 'user-1',
  email: 'qa@auvora-acceptance.test',
  sessionId: 'session-1',
  roles: ['customer'],
  permissions: [],
  surface: 'consumer',
};

function adapter(ttlSeconds: number) {
  const env = {
    JWT_ACCESS_SECRET: 'isolated-access-secret-for-expiration-test',
    JWT_ACCESS_TTL_SECONDS: ttlSeconds,
    JWT_REFRESH_SECRET: 'isolated-refresh-secret-for-expiration-test',
  } as ServiceEnv;
  return new JwtTokenAdapter(new JwtService(), env);
}

describe('JwtTokenAdapter expiration', () => {
  it('accepts an access token inside an isolated one-hour ttl', async () => {
    const tokens = adapter(3600);
    const token = await tokens.issueAccessToken(payload);
    await expect(tokens.verifyAccessToken(token)).resolves.toMatchObject({
      sub: payload.sub,
      sessionId: payload.sessionId,
    });
  });

  it('rejects an access token whose exp is already in the past', async () => {
    const tokens = adapter(900);
    const jwt = new JwtService();
    const expired = await jwt.signAsync(
      { ...payload, exp: Math.floor(Date.now() / 1000) - 30 },
      { secret: 'isolated-access-secret-for-expiration-test' },
    );
    await expect(tokens.verifyAccessToken(expired)).rejects.toBeInstanceOf(UnauthorizedError);
  });
});
