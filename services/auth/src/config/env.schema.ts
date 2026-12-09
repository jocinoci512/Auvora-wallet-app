import { z } from 'zod';
import {
  isLocalDevOrigin,
  normalizeCorsOriginEntry,
  resolveCredentialedCorsOrigins,
} from '@auvora/security';

export const envSchema = z
  .object({
    NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
    /** Optional bind host. Leave unset on Railway so the process keeps the platform bind. */
    HOST: z.preprocess(
      (value) => (typeof value === 'string' && value.trim() === '' ? undefined : value),
      z.string().min(1).optional(),
    ),
    PORT: z.coerce.number().int().positive().default(4001),
    SERVICE_NAME: z.string().default('auth'),
    SERVICE_VERSION: z.string().default('0.1.0'),
    LOG_LEVEL: z
      .enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'])
      .default('info'),
    DATABASE_URL: z.string().min(1),
    REDIS_URL: z.string().min(1),
    JWT_ACCESS_SECRET: z.string().min(32),
    JWT_REFRESH_SECRET: z.string().min(32),
    JWT_ACCESS_TTL_SECONDS: z.coerce.number().int().positive().default(900),
    JWT_REFRESH_TTL_SECONDS: z.coerce.number().int().positive().default(604800),
    COOKIE_SECURE: z
      .enum(['true', 'false'])
      .default('false')
      .transform((value) => value === 'true'),
    /**
     * Prefer empty (host-only cookies on the API host).
     * Set only when auth cookies must be shared across subdomains (e.g. `.auvorawallet.com`).
     * Never set to `localhost` — browsers drop Domain=localhost.
     */
    COOKIE_DOMAIN: z.string().optional(),
    CSRF_SECRET: z.string().min(32),
    AUTH_FIELD_ENCRYPTION_KEY: z.string().min(32).optional(),
    LOCKOUT_MAX_ATTEMPTS: z.coerce.number().int().positive().default(5),
    LOCKOUT_DURATION_SECONDS: z.coerce.number().int().positive().default(900),
    RATE_LIMIT_WINDOW_SECONDS: z.coerce.number().int().positive().default(60),
    RATE_LIMIT_MAX: z.coerce.number().int().positive().default(100),
    /** Stricter Redis limits for register/resend/forgot/reset mail flows. */
    MAIL_RATE_LIMIT_WINDOW_SECONDS: z.coerce.number().int().positive().default(900),
    MAIL_RATE_LIMIT_MAX: z.coerce.number().int().positive().default(5),
    /** Step-up recent-auth window for high-risk Admin actions. */
    STEP_UP_WINDOW_SECONDS: z.coerce.number().int().positive().default(600),
    /** Stricter Redis limits for Admin MFA / recovery / step-up challenges. */
    MFA_RATE_LIMIT_WINDOW_SECONDS: z.coerce.number().int().positive().default(900),
    MFA_RATE_LIMIT_MAX: z.coerce.number().int().positive().default(5),
    /**
     * console — local/dev only (never production).
     * smtp — nodemailer SMTP (Resend SMTP / SES SMTP / SendGrid SMTP, etc.).
     * notifications — route via notifications service internal API.
     *
     * Production QA: prefer MAIL_DRIVER=notifications so transactional mail
     * (verify link, password reset link) is durable via the notifications queue.
     * Domain events (emitNotificationEvent) still fire for all drivers so IN_APP
     * (and mapped EMAIL templates) are enqueued regardless of MAIL_DRIVER.
     */
    MAIL_DRIVER: z.enum(['console', 'smtp', 'notifications']).default('console'),
    SMTP_HOST: z.string().optional(),
    SMTP_PORT: z.coerce.number().int().positive().optional(),
    SMTP_USER: z.string().optional(),
    SMTP_PASS: z.string().optional(),
    SMTP_FROM: z.string().email().optional(),
    /** Display name for From header, e.g. "Auvora Wallet". */
    SMTP_FROM_NAME: z.string().min(1).default('Auvora Wallet'),
    /** Canonical browser web origin for verify/reset links (not the API gateway). */
    APP_PUBLIC_URL: z.string().url(),
    /**
     * Optional extra browser origins for credentialed CORS (comma-separated).
     * Always merged with APP_PUBLIC_URL. Never `*`.
     * Prod extras: https://www.auvorawallet.com,https://admin.auvorawallet.com
     * (apex is APP_PUBLIC_URL).
     */
    CORS_ORIGINS: z.string().optional(),
    NOTIFICATIONS_SERVICE_URL: z.string().url().optional(),
    ANALYTICS_SERVICE_URL: z.string().url().optional(),
    OBSERVABILITY_SERVICE_URL: z.string().url().optional(),
    /**
     * Private gateway-prod base for Admin mesh health (not a public URL).
     * Example: http://${{gateway-prod.RAILWAY_PRIVATE_DOMAIN}}:4000
     */
    GATEWAY_INTERNAL_URL: z.preprocess(
      (value) => (typeof value === 'string' && value.trim() === '' ? undefined : value),
      z.string().url().optional(),
    ),
    INTERNAL_API_KEY: z.string().min(32).optional(),
    OTEL_ENABLED: z
      .enum(['true', 'false'])
      .default('false')
      .transform((value) => value === 'true'),
    OTEL_EXPORTER_OTLP_ENDPOINT: z.string().url().default('http://localhost:4318'),
    /** Non-production only: allow login before email verification (local Alpha). */
    AUTH_ALLOW_UNVERIFIED_LOGIN: z
      .enum(['true', 'false'])
      .default('false')
      .transform((value) => value === 'true'),
    /** Admin realtime (SSE) hub tuning. Safe defaults; browser never touches Redis. */
    ADMIN_REALTIME_ENABLED: z
      .enum(['true', 'false'])
      .default('true')
      .transform((value) => value === 'true'),
    /** Max concurrent SSE connections a single admin identity may hold. */
    ADMIN_REALTIME_MAX_PER_ADMIN: z.coerce.number().int().positive().max(100).default(5),
    /** Global cap on concurrent SSE connections for this process. */
    ADMIN_REALTIME_MAX_GLOBAL: z.coerce.number().int().positive().max(100000).default(500),
    /** Heartbeat/keep-alive interval (ms) written to every open SSE stream. */
    ADMIN_REALTIME_HEARTBEAT_MS: z.coerce.number().int().positive().default(15000),
    /** Per-client bounded outbound buffer (events) before slow clients are dropped. */
    ADMIN_REALTIME_CLIENT_BUFFER: z.coerce.number().int().positive().max(10000).default(200),
    /** Staging only: allow unverified login if external email delivery is in staging mode. */
    STAGING_ALLOW_UNVERIFIED_LOGIN: z
      .enum(['true', 'false'])
      .default('false')
      .transform((value) => value === 'true'),
    /** Staging only: fail open on transactional mail if external SMTP credentials are not yet configured. */
    STAGING_ALLOW_MAIL_FAILOPEN: z
      .enum(['true', 'false'])
      .default('false')
      .transform((value) => value === 'true'),
    /**
     * Mobile client version policy (public). Numbers only — never used to host APK/IPA binaries.
     * minimum defaults to 1 so existing production installs are not force-blocked until raised.
     */
    MOBILE_MIN_VERSION_CODE: z.coerce.number().int().positive().default(1),
    MOBILE_LATEST_VERSION_CODE: z.coerce.number().int().positive().default(32),
    MOBILE_STORE_URL: z
      .string()
      .url()
      .default('https://play.google.com/store/apps/details?id=com.auvora.auvora_wallet'),
    MOBILE_REQUIRED_UPDATE_MESSAGE: z.string().optional(),
  })
  .superRefine((data, ctx) => {
    if (data.NODE_ENV === 'production' && !data.COOKIE_SECURE) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['COOKIE_SECURE'],
        message: 'COOKIE_SECURE must be true in production',
      });
    }
    if (data.NODE_ENV === 'production' && !data.AUTH_FIELD_ENCRYPTION_KEY) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['AUTH_FIELD_ENCRYPTION_KEY'],
        message: 'AUTH_FIELD_ENCRYPTION_KEY is required in production',
      });
    }
    if (
      data.NODE_ENV === 'production' &&
      data.AUTH_FIELD_ENCRYPTION_KEY &&
      data.AUTH_FIELD_ENCRYPTION_KEY === data.JWT_ACCESS_SECRET
    ) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['AUTH_FIELD_ENCRYPTION_KEY'],
        message: 'AUTH_FIELD_ENCRYPTION_KEY must not equal JWT_ACCESS_SECRET in production',
      });
    }
    if (data.NODE_ENV === 'production' && data.AUTH_ALLOW_UNVERIFIED_LOGIN) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['AUTH_ALLOW_UNVERIFIED_LOGIN'],
        message: 'AUTH_ALLOW_UNVERIFIED_LOGIN must be false in production',
      });
    }
    if (data.NODE_ENV === 'production' && data.STAGING_ALLOW_UNVERIFIED_LOGIN) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['STAGING_ALLOW_UNVERIFIED_LOGIN'],
        message: 'STAGING_ALLOW_UNVERIFIED_LOGIN is forbidden in production',
      });
    }
    if (data.NODE_ENV === 'production' && data.STAGING_ALLOW_MAIL_FAILOPEN) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['STAGING_ALLOW_MAIL_FAILOPEN'],
        message: 'STAGING_ALLOW_MAIL_FAILOPEN is forbidden in production',
      });
    }
    if (data.NODE_ENV === 'production' && data.MAIL_DRIVER === 'console') {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['MAIL_DRIVER'],
        message: 'MAIL_DRIVER=console is forbidden in production — configure smtp or notifications',
      });
    }
    if (data.MAIL_DRIVER === 'smtp') {
      if (!data.SMTP_HOST) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['SMTP_HOST'],
          message: 'SMTP_HOST is required when MAIL_DRIVER=smtp',
        });
      }
      if (!data.SMTP_PORT) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['SMTP_PORT'],
          message: 'SMTP_PORT is required when MAIL_DRIVER=smtp',
        });
      }
      if (!data.SMTP_FROM) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['SMTP_FROM'],
          message: 'SMTP_FROM is required when MAIL_DRIVER=smtp',
        });
      }
    }
    if (data.MAIL_DRIVER === 'notifications') {
      if (!data.NOTIFICATIONS_SERVICE_URL) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['NOTIFICATIONS_SERVICE_URL'],
          message: 'NOTIFICATIONS_SERVICE_URL is required when MAIL_DRIVER=notifications',
        });
      }
      if (!data.INTERNAL_API_KEY) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['INTERNAL_API_KEY'],
          message: 'INTERNAL_API_KEY is required when MAIL_DRIVER=notifications',
        });
      }
    }
    if (data.NODE_ENV === 'production') {
      try {
        const publicOrigin = normalizeCorsOriginEntry(data.APP_PUBLIC_URL);
        if (isLocalDevOrigin(publicOrigin)) {
          ctx.addIssue({
            code: z.ZodIssueCode.custom,
            path: ['APP_PUBLIC_URL'],
            message: 'APP_PUBLIC_URL must not be a localhost origin in production',
          });
        }
        if (!publicOrigin.startsWith('https://')) {
          ctx.addIssue({
            code: z.ZodIssueCode.custom,
            path: ['APP_PUBLIC_URL'],
            message: 'APP_PUBLIC_URL must be https in production',
          });
        }
      } catch {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['APP_PUBLIC_URL'],
          message: 'APP_PUBLIC_URL must be a valid absolute URL',
        });
      }
    }
    try {
      resolveCredentialedCorsOrigins({
        appPublicUrl: data.APP_PUBLIC_URL,
        corsOriginsCsv: data.CORS_ORIGINS,
        nodeEnv: data.NODE_ENV,
      });
    } catch (error) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['CORS_ORIGINS'],
        message: error instanceof Error ? error.message : 'Invalid CORS_ORIGINS',
      });
    }
  })
  .transform((data) => {
    const corsOrigins = resolveCredentialedCorsOrigins({
      appPublicUrl: data.APP_PUBLIC_URL,
      corsOriginsCsv: data.CORS_ORIGINS,
      nodeEnv: data.NODE_ENV,
    });
    return {
      ...data,
      corsOrigins,
      AUTH_FIELD_ENCRYPTION_KEY: data.AUTH_FIELD_ENCRYPTION_KEY ?? data.JWT_ACCESS_SECRET,
    };
  });

export type ServiceEnv = z.infer<typeof envSchema>;

export function loadEnv(source: NodeJS.ProcessEnv = process.env): ServiceEnv {
  // Monorepo root `.env` often sets PORT=4000 for the gateway. Prefer AUTH_PORT when present.
  const withDefaults: NodeJS.ProcessEnv = {
    ...source,
    PORT: source.AUTH_PORT ?? source.PORT ?? '4001',
    COOKIE_SECURE: source.COOKIE_SECURE ?? (source.NODE_ENV === 'production' ? 'true' : 'false'),
  };
  const parsed = envSchema.safeParse(withDefaults);
  if (!parsed.success) {
    const details = parsed.error.issues
      .map((issue) => `${issue.path.join('.')}: ${issue.message}`)
      .join('; ');
    throw new Error(`Invalid environment configuration: ${details}`);
  }
  return parsed.data;
}

export const ENV = Symbol('ENV');
