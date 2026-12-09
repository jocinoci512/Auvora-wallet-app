/**
 * Writes a gitignored local env file for the Phase 3 account test.
 * Prints no secrets.
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const dir = path.join(root, '.local-data');
fs.mkdirSync(dir, { recursive: true });

const hex = () => crypto.randomBytes(32).toString('hex');
const runner = hex();
const lines = [
  'NODE_ENV=development',
  'HOST=127.0.0.1',
  'PORT=4000',
  'AUTH_PORT=4001',
  'LOG_LEVEL=warn',
  'OTEL_ENABLED=false',
  'COOKIE_SECURE=false',
  'MAIL_DRIVER=console',
  'AUTH_ALLOW_UNVERIFIED_LOGIN=false',
  'STAGING_ALLOW_UNVERIFIED_LOGIN=false',
  'APP_PUBLIC_URL=http://127.0.0.1:3000',
  'DATABASE_URL=postgresql://auvora:auvora@127.0.0.1:5432/auvora_phase3_local?schema=public',
  'REDIS_URL=redis://127.0.0.1:6379',
  'AUTH_SERVICE_URL=http://127.0.0.1:4001',
  `JWT_ACCESS_SECRET=${hex()}`,
  `JWT_REFRESH_SECRET=${hex()}`,
  `CSRF_SECRET=${hex()}`,
  `AUTH_FIELD_ENCRYPTION_KEY=${hex()}`,
  `INTERNAL_API_KEY=${hex()}`,
  'JWT_ACCESS_TTL_SECONDS=8',
  'JWT_REFRESH_TTL_SECONDS=3600',
  'MAIL_RATE_LIMIT_MAX=3',
  'MAIL_RATE_LIMIT_WINDOW_SECONDS=900',
  'RATE_LIMIT_MAX=100',
  'RATE_LIMIT_WINDOW_SECONDS=60',
];

fs.writeFileSync(path.join(dir, 'phase3.env'), `${lines.join('\n')}\n`, { mode: 0o600 });
fs.writeFileSync(path.join(dir, 'runner-key'), runner, { mode: 0o600 });
process.stdout.write('local phase3 env ready\n');
