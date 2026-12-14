/**
 * Local account lifecycle against 127.0.0.1 only.
 * Prints status codes and error codes. Never prints passwords, tokens, or emails.
 */
import fs from 'node:fs';
import http from 'node:http';
import crypto from 'node:crypto';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const gateway = process.env.AUVORA_LOCAL_GATEWAY ?? 'http://127.0.0.1:4000';
const auth = process.env.AUVORA_LOCAL_AUTH ?? 'http://127.0.0.1:4001';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const runnerKey = fs.readFileSync(path.join(root, '.local-data', 'runner-key'), 'utf8').trim();

const stamp = crypto.randomBytes(4).toString('hex');
const email = `phase3.${stamp}@auvora-acceptance.test`;
const username = `p3${stamp}`;
const password = `Aa1!${crypto.randomBytes(12).toString('hex')}`;
const nextPassword = `Bb2!${crypto.randomBytes(12).toString('hex')}`;
const fingerprint = `phase3-${stamp}-device`;

const report = [];

function record(name, result) {
  report.push({
    name,
    status: result.status ?? null,
    code: result.code ?? null,
    ok: result.ok === true,
    error: result.error ?? null,
  });
}

function request(base, method, pathname, { body, headers } = {}) {
  const payload = body ? JSON.stringify(body) : null;
  const url = new URL(pathname, base);
  return new Promise((resolve) => {
    const req = http.request(
      {
        hostname: url.hostname,
        port: url.port,
        path: `${url.pathname}${url.search}`,
        method,
        headers: {
          ...(payload
            ? {
                'content-type': 'application/json',
                'content-length': Buffer.byteLength(payload),
              }
            : {}),
          ...headers,
        },
      },
      (res) => {
        const chunks = [];
        res.on('data', (chunk) => chunks.push(chunk));
        res.on('end', () => {
          const text = Buffer.concat(chunks).toString('utf8');
          let json = null;
          try {
            json = JSON.parse(text);
          } catch {
            json = null;
          }
          resolve({
            status: res.statusCode ?? 0,
            code: json?.error?.code ?? null,
            data: json?.data ?? null,
            success: json?.success === true,
          });
        });
      },
    );
    req.on('error', (error) => {
      resolve({
        status: 0,
        code: null,
        data: null,
        success: false,
        error: error.code ?? 'REQUEST_FAILED',
      });
    });
    if (payload) req.write(payload);
    req.end();
  });
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

const net = await request('http://127.0.0.1:3999', 'GET', '/health');
record('failed_network', {
  status: net.status,
  ok: net.status === 0 && net.error === 'ECONNREFUSED',
  error: net.error,
});

const invalid = await request(gateway, 'POST', '/api/v1/auth/register', {
  body: { email: 'not-an-email', username: 'x', password: 'short' },
});
record('input_validation', {
  status: invalid.status,
  code: invalid.code,
  ok: invalid.status === 400,
});

const registered = await request(gateway, 'POST', '/api/v1/auth/register', {
  body: { email, username, password, firstName: 'Phase', lastName: 'Three' },
});
const userId = registered.data?.userId;
record('register', {
  status: registered.status,
  code: registered.code,
  ok: registered.status === 201 && typeof userId === 'string',
});

const duplicate = await request(gateway, 'POST', '/api/v1/auth/register', {
  body: { email, username, password, firstName: 'Phase', lastName: 'Three' },
});
record('duplicate_register', {
  status: duplicate.status,
  code: duplicate.code,
  ok: duplicate.status === 409,
});

const unverified = await request(gateway, 'POST', '/api/v1/auth/login', {
  body: {
    email,
    password,
    deviceFingerprint: fingerprint,
    devicePlatform: 'android',
    deviceName: 'phase3',
  },
});
record('login_before_verification', {
  status: unverified.status,
  code: unverified.code,
  ok: unverified.status === 403,
});

const badVerify = await request(gateway, 'POST', '/api/v1/auth/verify-email', {
  body: { token: 'not-a-real-verification-token' },
});
record('verify_email_invalid_token', {
  status: badVerify.status,
  code: badVerify.code,
  ok: badVerify.status === 400 || badVerify.status === 422,
});

let access = null;
let refresh = null;

if (userId) {
  const boot = await request(
    auth,
    'POST',
    `/api/v1/internal/acceptance/users/${userId}/bootstrap`,
    {
      headers: { 'x-acceptance-runner-key': runnerKey },
    },
  );
  record('email_verification_bootstrap', {
    status: boot.status,
    code: boot.code,
    ok: boot.status === 201 || (boot.success && boot.data?.emailVerified === true),
  });
}

const wrong = await request(gateway, 'POST', '/api/v1/auth/login', {
  body: {
    email,
    password: `${password}no`,
    deviceFingerprint: fingerprint,
    devicePlatform: 'android',
  },
});
record('invalid_credentials', { status: wrong.status, code: wrong.code, ok: wrong.status === 401 });

const login = await request(gateway, 'POST', '/api/v1/auth/login', {
  body: {
    email,
    password,
    deviceFingerprint: fingerprint,
    devicePlatform: 'android',
    deviceName: 'phase3',
  },
});
access = login.data?.accessToken ?? null;
refresh = login.data?.refreshToken ?? null;
record('login', {
  status: login.status,
  code: login.code,
  ok: login.status === 200 && typeof access === 'string' && typeof refresh === 'string',
});

const me = await request(gateway, 'GET', '/api/v1/me', {
  headers: access ? { authorization: `Bearer ${access}` } : {},
});
record('session_me', { status: me.status, code: me.code, ok: me.status === 200 });

const noAuth = await request(gateway, 'GET', '/api/v1/me');
record('authorization_missing', {
  status: noAuth.status,
  code: noAuth.code,
  ok: noAuth.status === 401,
});

const badAuth = await request(gateway, 'GET', '/api/v1/me', {
  headers: { authorization: 'Bearer not-a-token' },
});
record('authorization_invalid', {
  status: badAuth.status,
  code: badAuth.code,
  ok: badAuth.status === 401,
});

await sleep(9000);
const stillValid = await request(gateway, 'GET', '/api/v1/me', {
  headers: access ? { authorization: `Bearer ${access}` } : {},
});
record('access_token_inside_ttl', {
  status: stillValid.status,
  code: stillValid.code,
  ok: stillValid.status === 200,
});

const refreshed = await request(gateway, 'POST', '/api/v1/auth/refresh', {
  body: { refreshToken: refresh },
});
access = refreshed.data?.accessToken ?? access;
refresh = refreshed.data?.refreshToken ?? refresh;
record('access_token_refresh', {
  status: refreshed.status,
  code: refreshed.code,
  ok: refreshed.status === 200 && typeof refreshed.data?.accessToken === 'string',
});

const loggedOut = await request(gateway, 'POST', '/api/v1/auth/logout', {
  headers: access ? { authorization: `Bearer ${access}` } : {},
});
record('logout', {
  status: loggedOut.status,
  code: loggedOut.code,
  ok: loggedOut.status === 200 || loggedOut.status === 201,
});

const refreshAfterLogout = await request(gateway, 'POST', '/api/v1/auth/refresh', {
  body: { refreshToken: refresh },
});
record('refresh_after_logout', {
  status: refreshAfterLogout.status,
  code: refreshAfterLogout.code,
  ok: refreshAfterLogout.status === 401,
});

const forgot = await request(gateway, 'POST', '/api/v1/auth/forgot-password', { body: { email } });
record('password_recovery_request', {
  status: forgot.status,
  code: forgot.code,
  ok: forgot.status === 200,
});

if (userId) {
  const minted = await request(
    auth,
    'POST',
    `/api/v1/internal/acceptance/users/${userId}/mint-password-reset-token`,
    {
      headers: { 'x-acceptance-runner-key': runnerKey },
    },
  );
  const resetToken = minted.data?.resetToken;
  record('password_reset_token_minted', {
    status: minted.status,
    code: minted.code,
    ok: minted.success === true && typeof resetToken === 'string' && resetToken.length > 0,
  });
  if (resetToken) {
    const reset = await request(gateway, 'POST', '/api/v1/auth/reset-password', {
      body: { token: resetToken, newPassword: nextPassword },
    });
    record('password_reset', {
      status: reset.status,
      code: reset.code,
      ok: reset.success === true,
    });
  } else {
    record('password_reset', { status: null, ok: false, error: 'NO_TOKEN' });
  }
}

const oldPassword = await request(gateway, 'POST', '/api/v1/auth/login', {
  body: { email, password, deviceFingerprint: fingerprint, devicePlatform: 'android' },
});
record('login_old_password', {
  status: oldPassword.status,
  code: oldPassword.code,
  ok: oldPassword.status === 401,
});

const relogin = await request(gateway, 'POST', '/api/v1/auth/login', {
  body: {
    email,
    password: nextPassword,
    deviceFingerprint: fingerprint,
    devicePlatform: 'android',
  },
});
access = relogin.data?.accessToken ?? null;
record('login_after_reset', {
  status: relogin.status,
  code: relogin.code,
  ok: relogin.status === 200 && typeof access === 'string',
});

let saw429 = false;
let rateStatus = null;
let rateCode = null;
// MAIL_RATE_LIMIT_MAX defaults to 5 per 15 minutes. The sixth request must be rejected.
for (let i = 0; i < 6; i += 1) {
  const burst = await request(gateway, 'POST', '/api/v1/auth/resend-verification', {
    body: { email },
  });
  rateStatus = burst.status;
  rateCode = burst.code;
  if (burst.status === 429) {
    saw429 = true;
    break;
  }
}
record('rate_limit', { status: rateStatus, code: rateCode, ok: saw429 });

const deleted = await request(gateway, 'DELETE', '/api/v1/me', {
  headers: access ? { authorization: `Bearer ${access}` } : {},
  body: { currentPassword: nextPassword, confirmation: 'DELETE' },
});
record('account_deletion', {
  status: deleted.status,
  code: deleted.code,
  ok: deleted.success === true,
});

const afterDelete = await request(gateway, 'POST', '/api/v1/auth/login', {
  body: {
    email,
    password: nextPassword,
    deviceFingerprint: fingerprint,
    devicePlatform: 'android',
  },
});
record('login_after_deletion', {
  status: afterDelete.status,
  code: afterDelete.code,
  ok: afterDelete.status === 401 || afterDelete.status === 403 || afterDelete.status === 404,
});

const internal = await request(
  gateway,
  'POST',
  '/api/v1/internal/acceptance/users/00000000-0000-4000-8000-000000000001/bootstrap',
);
record('gateway_blocks_internal', {
  status: internal.status,
  code: internal.code,
  ok: internal.status === 403,
});

const failed = report.filter((step) => !step.ok);
process.stdout.write(
  `${JSON.stringify({ steps: report.length, failed: failed.length, results: report }, null, 2)}\n`,
);
process.exit(failed.length === 0 ? 0 : 1);
