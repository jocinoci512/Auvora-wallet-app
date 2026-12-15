/**
 * Creates one synthetic local administrator for acceptance.
 * Refuses any database that is not on this machine. Never prints the password.
 */
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const root = path.resolve(
  path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')),
  '../..',
);
const envPath = path.join(root, '.env');
const envText = fs.readFileSync(envPath, 'utf8');
const env = Object.fromEntries(
  envText
    .split(/\r?\n/)
    .filter((line) => line && !line.startsWith('#') && line.includes('='))
    .map((line) => {
      const index = line.indexOf('=');
      return [line.slice(0, index), line.slice(index + 1)];
    }),
);

function hostOf(value) {
  try {
    return new URL(value).hostname.toLowerCase();
  } catch {
    return '';
  }
}

const databaseHost = hostOf(env.DATABASE_URL ?? '');
const databaseName = (() => {
  try {
    return new URL(env.DATABASE_URL ?? '').pathname.replace(/^\//, '').toLowerCase();
  } catch {
    return '';
  }
})();
const publicHost = hostOf(env.APP_PUBLIC_URL ?? 'http://127.0.0.1:3000');
const localHost = databaseHost === 'localhost' || databaseHost === '127.0.0.1';
const productionName = !databaseName || /prod/.test(databaseName);
if (
  process.env.AUVORA_ALLOW_LOCAL_ACCEPTANCE !== '1' ||
  env.NODE_ENV === 'production' ||
  !localHost ||
  productionName ||
  (publicHost && publicHost !== 'localhost' && publicHost !== '127.0.0.1')
) {
  console.log(
    JSON.stringify({
      ok: false,
      reason: 'refusing without explicit local authorization or against a non-local database',
    }),
  );
  process.exit(1);
}

const secretsDir = process.env.AUVORA_LOCAL_SECRETS_DIR ?? 'E:/AuvoraPortable/LocalSecrets';
fs.mkdirSync(secretsDir, { recursive: true });
const secretsFile = path.join(secretsDir, 'acceptance-admin.json');

process.env.DATABASE_URL = env.DATABASE_URL;
const { PrismaClient } = require(path.join(root, 'database/generated/client'));
const argon2 = createRequire(path.join(root, 'services/auth/package.json'))('argon2');
const prisma = new PrismaClient();
const identity = await prisma.$queryRawUnsafe(
  'SELECT inet_server_addr()::text AS addr, current_database() AS name',
);
const row = Array.isArray(identity) ? identity[0] : null;
const serverAddr = String(row?.addr ?? '').replace(/\/\d+$/, '');
const connectedName = String(row?.name ?? '').toLowerCase();
if (
  (serverAddr !== '127.0.0.1' && serverAddr !== '::1') ||
  connectedName !== databaseName ||
  /prod/.test(connectedName)
) {
  console.log(
    JSON.stringify({ ok: false, reason: 'connected database is not the isolated local database' }),
  );
  await prisma.$disconnect();
  process.exit(1);
}

function protectSecret(file) {
  if (process.platform !== 'win32' || !process.env.USERNAME) return;
  spawnSync('icacls', [file, '/inheritance:r', '/grant:r', `${process.env.USERNAME}:(R,W)`], {
    stdio: 'ignore',
  });
}

const seedEmail = (env.SEED_ADMIN_EMAIL ?? '').toLowerCase();
const seed = seedEmail
  ? await prisma.user.findUnique({
      where: { email: seedEmail },
      include: { roles: { include: { role: true } } },
    })
  : null;

let created = false;
if (!fs.existsSync(secretsFile)) {
  const stamp = randomBytes(4).toString('hex');
  const email = `acceptance-admin.${stamp}@auvora-acceptance.test`;
  const username = `accadmin${stamp}`;
  const password = `Aa1!${randomBytes(18).toString('hex')}`;
  const passwordHash = await argon2.hash(password, { type: argon2.argon2id });
  const role = await prisma.role.findUnique({ where: { name: 'super_admin' } });
  if (!role) {
    console.log(JSON.stringify({ ok: false, reason: 'super_admin role is missing' }));
    await prisma.$disconnect();
    process.exit(1);
  }
  const user = await prisma.user.create({
    data: {
      email,
      username,
      passwordHash,
      firstName: 'Acceptance',
      lastName: 'Admin',
      status: 'ACTIVE',
      emailVerified: true,
      roles: { create: { roleId: role.id } },
    },
  });
  fs.writeFileSync(secretsFile, JSON.stringify({ userId: user.id, email, password }), {
    encoding: 'utf8',
  });
  protectSecret(secretsFile);
  created = true;
}

let mfaReset = false;
if (process.env.AUVORA_RESET_ACCEPTANCE_MFA === '1' && fs.existsSync(secretsFile)) {
  const stored = JSON.parse(fs.readFileSync(secretsFile, 'utf8'));
  if (
    typeof stored.email === 'string' &&
    typeof stored.userId === 'string' &&
    stored.email.endsWith('@auvora-acceptance.test')
  ) {
    const account = await prisma.user.findUnique({ where: { email: stored.email } });
    if (account && account.id === stored.userId) {
      await prisma.mfaRecoveryCode.deleteMany({ where: { userId: account.id } });
      await prisma.mfaTotpCredential.deleteMany({ where: { userId: account.id } });
      await prisma.user.update({ where: { id: account.id }, data: { mfaEnabled: false } });
      delete stored.totpSecret;
      fs.writeFileSync(secretsFile, JSON.stringify(stored));
      protectSecret(secretsFile);
      mfaReset = true;
    }
  }
}

console.log(
  JSON.stringify({
    ok: true,
    databaseHost,
    seedExists: Boolean(seed),
    seedDeleted: Boolean(seed?.deletedAt),
    seedStatus: seed?.status ?? null,
    seedRoles: seed?.roles.map((item) => item.role.name) ?? [],
    created,
    mfaReset,
    secretsStored: true,
  }),
);
await prisma.$disconnect();
