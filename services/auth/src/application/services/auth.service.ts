import { Inject, Injectable, Logger } from '@nestjs/common';
import { UserStatus, type AuthTokens } from '@auvora/types';
import { generateOpaqueToken, hashToken } from '@auvora/security';
import { ENV, type ServiceEnv } from '../../config/env.schema';
import {
  ConflictError,
  ForbiddenError,
  LockedError,
  NotFoundError,
  RateLimitError,
  UnauthorizedError,
  ValidationError,
  assertPasswordPolicy,
  computeLockedUntil,
  isCurrentlyLocked,
  shouldLock,
} from '../../domain';
import { AUDIT_REPOSITORY, type AuditRepositoryPort } from '../ports/audit-repository.port';
import { CLOCK, ID_GENERATOR, type ClockPort, type IdGeneratorPort } from '../ports/clock.port';
import { DEVICE_REPOSITORY, type DeviceRepositoryPort } from '../ports/device-repository.port';
import {
  LOGIN_HISTORY_REPOSITORY,
  type LoginHistoryRepositoryPort,
} from '../ports/login-history-repository.port';
import { MAIL_PORT, type MailPort } from '../ports/mail.port';
import {
  buildEmailVerifiedNotice,
  buildNewLoginNotice,
  buildPasswordChangedNotice,
  buildPasswordResetEmail,
  buildSessionRevokedNotice,
  buildVerifyEmail,
  type AuthEmailContent,
} from '../../infrastructure/mail/auth-email.templates';
import { PASSWORD_HASHER, type PasswordHasherPort } from '../ports/password-hasher.port';
import { RATE_LIMITER, type RateLimiterPort } from '../ports/rate-limiter.port';
import {
  REFRESH_TOKEN_REPOSITORY,
  type RefreshTokenRepositoryPort,
} from '../ports/refresh-token-repository.port';
import { SESSION_REPOSITORY, type SessionRepositoryPort } from '../ports/session-repository.port';
import { TOKEN_SERVICE, type TokenServicePort } from '../ports/token-service.port';
import {
  USER_REPOSITORY,
  type AuthUser,
  type UpdateProfileInput,
  type UserRepositoryPort,
} from '../ports/user-repository.port';
import {
  ANALYTICS_PUBLISHER,
  type AnalyticsPublisherPort,
} from '../../infrastructure/analytics/analytics-publisher.adapter';
import {
  ADMIN_EVENT_PUBLISHER,
  type AdminEventPublisherPort,
} from '../ports/admin-event-publisher.port';
import {
  NOTIFICATIONS_PUBLISHER,
  type NotificationsPublisherPort,
} from '../../infrastructure/notifications/notifications-publisher.adapter';
import type { AdminEventInput } from '../../domain';
import { AccountDeletionService } from './account-deletion.service';

export interface RequestContext {
  ipAddress?: string;
  userAgent?: string;
}

export interface RegisterInput {
  email: string;
  username: string;
  password: string;
  firstName?: string;
  lastName?: string;
}

export interface LoginInput {
  email: string;
  password: string;
  deviceFingerprint: string;
  deviceName?: string;
  devicePlatform?: string;
  appVersion?: string;
}

export interface AuthResult extends Omit<AuthTokens, 'refreshToken'> {
  refreshToken: string;
  csrfToken: string;
  sessionId: string;
}

export interface UserProfileDto {
  id: string;
  email: string;
  username: string;
  firstName: string | null;
  lastName: string | null;
  phoneNumber: string | null;
  avatarUrl: string | null;
  preferredLanguage: string;
  timeZone: string;
  country: string | null;
  status: UserStatus;
  emailVerified: boolean;
  mfaEnabled: boolean;
  roles: string[];
  permissions: string[];
  lastLoginAt: string | null;
  createdAt: string;
  updatedAt: string;
}

/** Admin user-detail view: profile plus safe operational attribution (no secrets). */
export interface AdminUserAccountDto extends UserProfileDto {
  /** Distinct coarse platforms this user has signed in from (web/android/ios). */
  platforms: string[];
  deviceCount: number;
  activeSessionCount: number;
}

@Injectable()
export class AuthService {
  constructor(
    @Inject(ENV) private readonly env: ServiceEnv,
    @Inject(USER_REPOSITORY) private readonly users: UserRepositoryPort,
    @Inject(SESSION_REPOSITORY) private readonly sessions: SessionRepositoryPort,
    @Inject(DEVICE_REPOSITORY) private readonly devices: DeviceRepositoryPort,
    @Inject(REFRESH_TOKEN_REPOSITORY) private readonly refreshTokens: RefreshTokenRepositoryPort,
    @Inject(LOGIN_HISTORY_REPOSITORY) private readonly loginHistory: LoginHistoryRepositoryPort,
    @Inject(AUDIT_REPOSITORY) private readonly audit: AuditRepositoryPort,
    @Inject(PASSWORD_HASHER) private readonly passwordHasher: PasswordHasherPort,
    @Inject(TOKEN_SERVICE) private readonly tokenService: TokenServicePort,
    @Inject(MAIL_PORT) private readonly mail: MailPort,
    @Inject(RATE_LIMITER) private readonly rateLimiter: RateLimiterPort,
    @Inject(CLOCK) private readonly clock: ClockPort,
    @Inject(ID_GENERATOR) private readonly ids: IdGeneratorPort,
    @Inject(ANALYTICS_PUBLISHER) private readonly analytics: AnalyticsPublisherPort,
    @Inject(NOTIFICATIONS_PUBLISHER) private readonly notifications: NotificationsPublisherPort,
    @Inject(ADMIN_EVENT_PUBLISHER) private readonly adminEvents: AdminEventPublisherPort,
    @Inject(AccountDeletionService) private readonly accountDeletion: AccountDeletionService,
  ) {}

  /** Fire-and-forget domain notification event — never blocks auth flows. */
  private emitNotificationEvent(input: {
    eventType: string;
    aggregateId?: string;
    payload: Record<string, unknown>;
  }): void {
    void this.notifications.publishEvent(input).catch(() => undefined);
  }

  /** Fire-and-forget safe admin realtime emit; never throws into a domain flow. */
  private emitAdminEvent(input: AdminEventInput): void {
    void this.adminEvents.publish(input).catch(() => undefined);
  }

  private readonly logger = new Logger(AuthService.name);

  async register(
    input: RegisterInput,
    ctx: RequestContext,
  ): Promise<{ userId: string; message: string }> {
    await this.enforceMailRateLimit(`register:${ctx.ipAddress ?? 'unknown'}`);

    assertPasswordPolicy(input.password);

    const email = input.email.trim().toLowerCase();
    const username = input.username.trim().toLowerCase();

    // Anti-enumeration: identical conflict message for email or username collisions.
    // Dummy hash keeps timing closer to the create path.
    const emailTaken = Boolean(await this.users.findByEmail(email));
    const usernameTaken = Boolean(await this.users.findByUsername(username));
    if (emailTaken || usernameTaken) {
      await this.passwordHasher.hash(input.password);
      throw new ConflictError('Unable to complete registration with the provided details');
    }

    const passwordHash = await this.passwordHasher.hash(input.password);
    const user = await this.users.create({
      email,
      username,
      passwordHash,
      firstName: input.firstName,
      lastName: input.lastName,
    });

    const rawToken = generateOpaqueToken();
    const tokenHash = hashToken(rawToken);
    const expiresAt = new Date(this.clock.now().getTime() + 24 * 60 * 60 * 1000);
    await this.users.createEmailVerificationToken(user.id, tokenHash, expiresAt);

    const verifyUrl = `${this.env.APP_PUBLIC_URL}/auth/verify-email?token=${rawToken}`;
    const content = buildVerifyEmail(verifyUrl);
    // Critical path: deliver verification immediately, but never leave a created
    // account stranded behind a 500 if the mail provider rejects/transiently fails.
    // Customer can use resend-verification; IN_APP event still fires below.
    try {
      await this.mail.send({
        to: email,
        subject: content.subject,
        text: content.text,
        html: content.html,
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : 'unknown error';
      this.logger.error(`Verification mail failed after register userId=${user.id}: ${message}`);
    }

    await this.audit.create({
      action: 'REGISTER',
      actorUserId: user.id,
      targetUserId: user.id,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
    });

    await this.analytics.publishEvent({
      eventType: 'auth.account.created',
      domain: 'AUTH',
      aggregateId: user.id,
      ownerUserId: user.id,
      payload: { username, emailVerified: false },
    });
    this.emitNotificationEvent({
      eventType: 'auth.account.created',
      aggregateId: user.id,
      payload: { ownerUserId: user.id, username },
    });
    // Durable IN_APP (and mapped templates) even when MAIL_DRIVER=smtp.
    this.emitNotificationEvent({
      eventType: 'auth.email.verification_sent',
      aggregateId: user.id,
      payload: { ownerUserId: user.id },
    });

    this.emitAdminEvent({
      type: 'USER_CREATED',
      service: 'auth',
      userId: user.id,
      metadata: { username },
    });

    return { userId: user.id, message: 'Registration successful. Please verify your email.' };
  }

  async login(input: LoginInput, ctx: RequestContext): Promise<AuthResult> {
    await this.enforceRateLimit(`login:${ctx.ipAddress ?? 'unknown'}`);

    const email = input.email.trim().toLowerCase();
    const user = await this.users.findByEmail(email);

    if (!user || user.deletedAt) {
      await this.recordLoginFailure(undefined, email, ctx, 'invalid_credentials');
      throw new UnauthorizedError('Invalid email or password');
    }

    if (
      user.status === UserStatus.Suspended ||
      user.status === UserStatus.Deactivated ||
      user.status === UserStatus.Deleted
    ) {
      throw new ForbiddenError('Account is not permitted to sign in');
    }

    if (isCurrentlyLocked(user.lockedUntil, this.clock.now())) {
      throw new LockedError('Account is temporarily locked due to failed login attempts');
    }

    const valid = await this.passwordHasher.verify(input.password, user.passwordHash);
    if (!valid) {
      const failedCount = user.failedLoginCount + 1;
      let lockedUntil: Date | null = null;
      if (shouldLock(failedCount, this.env.LOCKOUT_MAX_ATTEMPTS)) {
        lockedUntil = computeLockedUntil(this.clock.now(), this.env.LOCKOUT_DURATION_SECONDS);
        await this.audit.create({
          action: 'ACCOUNT_LOCKED',
          actorUserId: user.id,
          targetUserId: user.id,
          ipAddress: ctx.ipAddress,
          userAgent: ctx.userAgent,
          metadata: { failedCount },
        });
      }
      await this.users.recordFailedLogin(user.id, failedCount, lockedUntil);
      await this.recordLoginFailure(user.id, email, ctx, 'invalid_credentials');
      if (lockedUntil) {
        throw new LockedError('Account is temporarily locked due to failed login attempts');
      }
      throw new UnauthorizedError('Invalid email or password');
    }

    if (!user.emailVerified) {
      const allowUnverified =
        (this.env.NODE_ENV !== 'production' && this.env.AUTH_ALLOW_UNVERIFIED_LOGIN) ||
        this.env.STAGING_ALLOW_UNVERIFIED_LOGIN;
      if (!allowUnverified) {
        throw new ForbiddenError('Email address must be verified before signing in');
      }
    }

    await this.users.resetFailedLogin(user.id);
    await this.users.updateLastLogin(user.id, this.clock.now());

    const existingDevice = await this.devices.findByFingerprint(user.id, input.deviceFingerprint);
    const isNewDevice = !existingDevice || Boolean(existingDevice.revokedAt);

    const device = await this.devices.upsert({
      userId: user.id,
      fingerprint: input.deviceFingerprint,
      name: input.deviceName,
      platform: input.devicePlatform ?? 'web',
      appVersion: input.appVersion,
      userAgent: ctx.userAgent,
    });

    const sessionExpiresAt = new Date(
      this.clock.now().getTime() + this.env.JWT_REFRESH_TTL_SECONDS * 1000,
    );
    const session = await this.sessions.create({
      userId: user.id,
      deviceId: device.id,
      ipAddress: ctx.ipAddress ?? null,
      userAgent: ctx.userAgent ?? null,
      expiresAt: sessionExpiresAt,
    });

    const familyId = this.ids.uuid();
    const refreshToken = this.tokenService.generateRefreshToken();
    const refreshHash = this.tokenService.hashRefreshToken(refreshToken);
    const refreshExpiresAt = sessionExpiresAt;

    await this.refreshTokens.create({
      userId: user.id,
      sessionId: session.id,
      deviceId: device.id,
      tokenHash: refreshHash,
      familyId,
      expiresAt: refreshExpiresAt,
    });

    const accessToken = await this.tokenService.issueAccessToken({
      sub: user.id,
      email: user.email,
      sessionId: session.id,
      roles: user.roles,
      permissions: user.permissions,
      surface: 'consumer',
    });

    const csrfToken = generateOpaqueToken(32);

    await this.loginHistory.record({
      userId: user.id,
      email,
      outcome: 'SUCCESS',
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
    });

    await this.audit.create({
      action: 'LOGIN_SUCCESS',
      actorUserId: user.id,
      targetUserId: user.id,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { sessionId: session.id, deviceId: device.id },
    });

    await this.analytics.publishEvent({
      eventType: 'auth.login.completed',
      domain: 'AUTH',
      aggregateId: user.id,
      ownerUserId: user.id,
      metrics: { dau: 1 },
      payload: { sessionId: session.id, deviceId: device.id },
    });

    const loginPlatform = (input.devicePlatform ?? 'web').trim().toLowerCase();
    this.emitAdminEvent({
      type: 'USER_LOGIN',
      service: 'auth',
      userId: user.id,
      platform: loginPlatform,
      metadata: { sessionId: session.id, deviceId: device.id, newDevice: isNewDevice },
    });
    this.emitAdminEvent({
      type: 'SESSION_CREATED',
      service: 'auth',
      userId: user.id,
      targetId: session.id,
      platform: loginPlatform,
    });
    if (isNewDevice) {
      this.emitAdminEvent({
        type: 'DEVICE_REGISTERED',
        service: 'auth',
        userId: user.id,
        targetId: device.id,
        platform: loginPlatform,
      });
    }

    // Owner requirement: customers are informed on successful account access.
    // One email/IN_APP per successful auth session (dedupe on sessionId).
    await this.sendSecurityMail(
      user.email,
      buildNewLoginNotice({
        deviceName: input.deviceName,
        platform: input.devicePlatform ?? 'web',
        ipAddress: ctx.ipAddress,
      }),
    );
    this.emitNotificationEvent({
      eventType: 'auth.login.completed',
      aggregateId: session.id,
      payload: {
        ownerUserId: user.id,
        deviceName: input.deviceName ?? 'Unknown device',
        platform: input.devicePlatform ?? 'web',
        newDevice: isNewDevice,
      },
    });
    if (isNewDevice) {
      this.emitNotificationEvent({
        eventType: 'auth.login.new_device',
        aggregateId: device.id,
        payload: {
          ownerUserId: user.id,
          deviceName: input.deviceName ?? 'Unknown device',
          platform: input.devicePlatform ?? 'web',
        },
      });
    }

    return {
      accessToken,
      refreshToken,
      expiresIn: this.env.JWT_ACCESS_TTL_SECONDS,
      tokenType: 'Bearer',
      csrfToken,
      sessionId: session.id,
    };
  }

  async refresh(
    refreshToken: string,
    ctx: RequestContext,
    expectedSessionId?: string,
  ): Promise<AuthResult> {
    await this.enforceRateLimit(`refresh:${ctx.ipAddress ?? 'unknown'}`);

    const tokenHash = this.tokenService.hashRefreshToken(refreshToken);
    const stored = await this.refreshTokens.findByHash(tokenHash);

    if (!stored || (expectedSessionId !== undefined && stored.sessionId !== expectedSessionId)) {
      throw new UnauthorizedError('Invalid refresh token');
    }

    if (stored.revokedAt) {
      await this.refreshTokens.revokeFamily(stored.familyId);
      await this.sessions.revoke(stored.sessionId);
      await this.audit.create({
        action: 'REFRESH_REUSE_DETECTED',
        actorUserId: stored.userId,
        targetUserId: stored.userId,
        ipAddress: ctx.ipAddress,
        userAgent: ctx.userAgent,
        metadata: { familyId: stored.familyId, tokenId: stored.id },
      });
      throw new UnauthorizedError('Refresh token reuse detected; session family revoked');
    }

    if (stored.expiresAt.getTime() <= this.clock.now().getTime()) {
      throw new UnauthorizedError('Refresh token expired');
    }

    const session = await this.sessions.findById(stored.sessionId);
    if (!session || session.revokedAt) {
      throw new UnauthorizedError('Session is no longer valid');
    }
    if (session.surface === 'admin') {
      throw new UnauthorizedError('Invalid refresh token');
    }

    const user = await this.users.findById(stored.userId);
    if (!user || user.deletedAt || user.status !== UserStatus.Active) {
      throw new UnauthorizedError('User account is not active');
    }

    const newRefreshToken = this.tokenService.generateRefreshToken();
    const newHash = this.tokenService.hashRefreshToken(newRefreshToken);
    const newRecord = await this.refreshTokens.create({
      userId: user.id,
      sessionId: session.id,
      deviceId: stored.deviceId,
      tokenHash: newHash,
      familyId: stored.familyId,
      expiresAt: stored.expiresAt,
    });

    await this.refreshTokens.revoke(stored.id, newRecord.id);

    const accessToken = await this.tokenService.issueAccessToken({
      sub: user.id,
      email: user.email,
      sessionId: session.id,
      roles: user.roles,
      permissions: user.permissions,
      surface: 'consumer',
    });

    await this.audit.create({
      action: 'TOKEN_REFRESH',
      actorUserId: user.id,
      targetUserId: user.id,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { sessionId: session.id },
    });

    return {
      accessToken,
      refreshToken: newRefreshToken,
      expiresIn: this.env.JWT_ACCESS_TTL_SECONDS,
      tokenType: 'Bearer',
      csrfToken: generateOpaqueToken(32),
      sessionId: session.id,
    };
  }

  async logout(
    userId: string,
    sessionId: string,
    ctx: RequestContext,
  ): Promise<{ message: string }> {
    await this.sessions.revoke(sessionId);
    await this.refreshTokens.revokeAllForSession(sessionId);

    await this.audit.create({
      action: 'LOGOUT',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { sessionId },
    });

    this.emitAdminEvent({
      type: 'USER_LOGOUT',
      service: 'auth',
      userId,
      targetId: sessionId,
    });
    this.emitAdminEvent({
      type: 'SESSION_REVOKED',
      service: 'auth',
      userId,
      targetId: sessionId,
      metadata: { reason: 'logout' },
    });

    return { message: 'Logged out successfully' };
  }

  async verifyEmail(token: string, ctx: RequestContext): Promise<{ message: string }> {
    const tokenHash = hashToken(token);
    const userId = await this.users.consumeEmailVerificationToken(tokenHash);
    if (!userId) {
      throw new ValidationError('Invalid or expired verification token');
    }

    await this.users.markEmailVerified(userId);
    await this.users.updateStatus(userId, UserStatus.Active);

    await this.audit.create({
      action: 'EMAIL_VERIFIED',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
    });

    const verifiedUser = await this.users.findById(userId);
    if (verifiedUser) {
      await this.sendSecurityMail(verifiedUser.email, buildEmailVerifiedNotice());
      this.emitNotificationEvent({
        eventType: 'auth.email.verified',
        aggregateId: userId,
        payload: { ownerUserId: userId },
      });
    }

    return { message: 'Email verified successfully' };
  }

  async resendVerification(email: string, _ctx: RequestContext): Promise<{ message: string }> {
    await this.enforceMailRateLimit(`resend:${email.trim().toLowerCase()}`);

    const user = await this.users.findByEmail(email.trim().toLowerCase());
    if (!user || user.emailVerified) {
      return {
        message: 'If the account exists and is unverified, a verification email has been sent.',
      };
    }

    const rawToken = generateOpaqueToken();
    const tokenHash = hashToken(rawToken);
    const expiresAt = new Date(this.clock.now().getTime() + 24 * 60 * 60 * 1000);
    await this.users.createEmailVerificationToken(user.id, tokenHash, expiresAt);

    const verifyUrl = `${this.env.APP_PUBLIC_URL}/auth/verify-email?token=${rawToken}`;
    const content = buildVerifyEmail(verifyUrl);
    // Critical path: token link via MAIL_PORT; also enqueue durable IN_APP.
    // Enumeration-safe: never surface mail provider failures as HTTP 500.
    try {
      await this.mail.send({
        to: user.email,
        subject: content.subject,
        text: content.text,
        html: content.html,
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : 'unknown error';
      this.logger.error(`Resend-verification mail failed userId=${user.id}: ${message}`);
    }
    this.emitNotificationEvent({
      eventType: 'auth.email.verification_sent',
      aggregateId: user.id,
      payload: { ownerUserId: user.id },
    });

    return {
      message: 'If the account exists and is unverified, a verification email has been sent.',
    };
  }

  async forgotPassword(email: string, ctx: RequestContext): Promise<{ message: string }> {
    await this.enforceMailRateLimit(`forgot:${email.trim().toLowerCase()}`);

    const user = await this.users.findByEmail(email.trim().toLowerCase());
    if (user && !user.deletedAt) {
      const rawToken = generateOpaqueToken();
      const tokenHash = hashToken(rawToken);
      const expiresAt = new Date(this.clock.now().getTime() + 60 * 60 * 1000);
      await this.users.createPasswordResetToken(user.id, tokenHash, expiresAt);

      const resetUrl = `${this.env.APP_PUBLIC_URL}/auth/reset-password?token=${rawToken}`;
      const content = buildPasswordResetEmail(resetUrl);
      // Critical path: one-time reset link via MAIL_PORT.
      // Enumeration-safe: mail failures must not change the HTTP response.
      try {
        await this.mail.send({
          to: user.email,
          subject: content.subject,
          text: content.text,
          html: content.html,
        });
      } catch (error) {
        const message = error instanceof Error ? error.message : 'unknown error';
        this.logger.error(`Password-reset mail failed userId=${user.id}: ${message}`);
      }
      this.emitNotificationEvent({
        eventType: 'auth.password_reset.requested',
        aggregateId: user.id,
        payload: { ownerUserId: user.id },
      });

      await this.audit.create({
        action: 'PASSWORD_RESET_REQUESTED',
        actorUserId: user.id,
        targetUserId: user.id,
        ipAddress: ctx.ipAddress,
        userAgent: ctx.userAgent,
      });
    }

    return { message: 'If the account exists, a password reset email has been sent.' };
  }

  async resetPassword(
    token: string,
    newPassword: string,
    ctx: RequestContext,
  ): Promise<{ message: string }> {
    await this.enforceMailRateLimit(`reset:${ctx.ipAddress ?? 'unknown'}`);
    assertPasswordPolicy(newPassword);

    const tokenHash = hashToken(token);
    const userId = await this.users.consumePasswordResetToken(tokenHash);
    if (!userId) {
      throw new ValidationError('Invalid or expired reset token');
    }

    const passwordHash = await this.passwordHasher.hash(newPassword);
    await this.users.updatePassword(userId, passwordHash);
    await this.sessions.revokeAllForUser(userId);
    await this.refreshTokens.revokeAllForUser(userId);

    await this.audit.create({
      action: 'PASSWORD_RESET_COMPLETED',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
    });

    const resetUser = await this.users.findById(userId);
    if (resetUser) {
      await this.sendSecurityMail(resetUser.email, buildPasswordChangedNotice());
      this.emitNotificationEvent({
        eventType: 'auth.password.changed',
        aggregateId: userId,
        payload: { ownerUserId: userId, via: 'reset' },
      });
    }

    return { message: 'Password reset successfully' };
  }

  async changePassword(
    userId: string,
    currentPassword: string,
    newPassword: string,
    ctx: RequestContext,
  ): Promise<{ message: string }> {
    assertPasswordPolicy(newPassword);

    const user = await this.requireActiveUser(userId);
    const valid = await this.passwordHasher.verify(currentPassword, user.passwordHash);
    if (!valid) {
      throw new UnauthorizedError('Current password is incorrect');
    }

    const passwordHash = await this.passwordHasher.hash(newPassword);
    await this.users.updatePassword(userId, passwordHash);
    // Match resetPassword: revoke sessions + refresh so stolen access JWTs cannot linger.
    await this.sessions.revokeAllForUser(userId);
    await this.refreshTokens.revokeAllForUser(userId);

    await this.audit.create({
      action: 'PASSWORD_CHANGED',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
    });

    await this.sendSecurityMail(user.email, buildPasswordChangedNotice());
    this.emitNotificationEvent({
      eventType: 'auth.password.changed',
      aggregateId: userId,
      payload: { ownerUserId: userId, via: 'change' },
    });

    return { message: 'Password changed successfully' };
  }

  async getProfile(userId: string): Promise<UserProfileDto> {
    const user = await this.requireActiveUser(userId);
    return this.toProfile(user);
  }

  async updateProfile(userId: string, input: UpdateProfileInput): Promise<UserProfileDto> {
    const user = await this.users.updateProfile(userId, input);
    return this.toProfile(user);
  }

  async listSessions(userId: string) {
    const sessions = await this.sessions.listByUserId(userId);
    return sessions.map((s) => ({
      id: s.id,
      deviceId: s.deviceId,
      ipAddress: s.ipAddress,
      userAgent: s.userAgent,
      expiresAt: s.expiresAt.toISOString(),
      revokedAt: s.revokedAt?.toISOString() ?? null,
      createdAt: s.createdAt.toISOString(),
      active: !s.revokedAt && s.expiresAt.getTime() > this.clock.now().getTime(),
    }));
  }

  async revokeSession(
    userId: string,
    sessionId: string,
    ctx: RequestContext,
  ): Promise<{ message: string }> {
    const session = await this.sessions.findById(sessionId);
    if (!session || session.userId !== userId) {
      throw new NotFoundError('Session not found');
    }
    await this.sessions.revoke(sessionId);
    await this.refreshTokens.revokeAllForSession(sessionId);

    await this.audit.create({
      action: 'SESSION_REVOKED',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { sessionId },
    });

    this.emitAdminEvent({
      type: 'SESSION_REVOKED',
      service: 'auth',
      userId,
      targetId: sessionId,
      severity: 'warning',
      metadata: { reason: 'revoked' },
    });

    const sessionUser = await this.users.findById(userId);
    if (sessionUser) {
      await this.sendSecurityMail(sessionUser.email, buildSessionRevokedNotice());
    }

    return { message: 'Session revoked' };
  }

  async listDevices(userId: string) {
    const devices = await this.devices.listByUserId(userId);
    return devices.map((d) => ({
      id: d.id,
      fingerprint: d.fingerprint,
      name: d.name,
      platform: d.platform,
      appVersion: d.appVersion,
      userAgent: d.userAgent,
      trusted: d.trusted,
      lastSeenAt: d.lastSeenAt.toISOString(),
      revokedAt: d.revokedAt?.toISOString() ?? null,
      createdAt: d.createdAt.toISOString(),
    }));
  }

  async revokeDevice(
    userId: string,
    deviceId: string,
    ctx: RequestContext,
  ): Promise<{ message: string }> {
    const devices = await this.devices.listByUserId(userId);
    const device = devices.find((d) => d.id === deviceId);
    if (!device) {
      throw new NotFoundError('Device not found');
    }
    await this.devices.revoke(deviceId);

    await this.audit.create({
      action: 'DEVICE_REVOKED',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { deviceId },
    });

    this.emitAdminEvent({
      type: 'DEVICE_REVOKED',
      service: 'auth',
      userId,
      targetId: deviceId,
      severity: 'warning',
    });

    this.emitNotificationEvent({
      eventType: 'auth.device.revoked',
      aggregateId: deviceId,
      payload: {
        ownerUserId: userId,
        deviceName: device.name ?? device.platform ?? 'Device',
      },
    });

    return { message: 'Device revoked' };
  }

  async getLoginHistory(userId: string, skip = 0, take = 50) {
    const records = await this.loginHistory.listByUserId(userId, skip, take);
    return records.map((r) => ({
      id: r.id,
      outcome: r.outcome,
      ipAddress: r.ipAddress,
      userAgent: r.userAgent,
      reason: r.reason,
      createdAt: r.createdAt.toISOString(),
    }));
  }

  async adminSearchUsers(filters: Parameters<UserRepositoryPort['search']>[0]) {
    const result = await this.users.search(filters);
    return {
      total: result.total,
      users: result.users.map((u) => this.toProfile(u)),
    };
  }

  async adminGetUser(userId: string): Promise<AdminUserAccountDto> {
    const user = await this.users.findById(userId);
    if (!user) {
      throw new NotFoundError('User not found');
    }
    const [devices, sessions] = await Promise.all([
      this.devices.listByUserId(userId),
      this.sessions.listByUserId(userId),
    ]);
    const platforms = [
      ...new Set(
        devices.map((d) => (d.platform ?? '').trim().toLowerCase()).filter((p) => p.length > 0),
      ),
    ].sort();
    const now = this.clock.now().getTime();
    const activeSessionCount = sessions.filter(
      (s) => !s.revokedAt && s.expiresAt.getTime() > now,
    ).length;
    return {
      ...this.toProfile(user),
      platforms,
      deviceCount: devices.length,
      activeSessionCount,
    };
  }

  /** Admin read-only view of a user's sign-in devices (platform attribution). */
  async adminListDevices(userId: string) {
    const user = await this.users.findById(userId);
    if (!user) throw new NotFoundError('User not found');
    return this.listDevices(userId);
  }

  /** Admin read-only view of a user's sessions. */
  async adminListSessions(userId: string) {
    const user = await this.users.findById(userId);
    if (!user) throw new NotFoundError('User not found');
    return this.listSessions(userId);
  }

  async adminUpdateStatus(
    actorId: string,
    userId: string,
    status: UserStatus,
    reason: string,
    ctx: RequestContext,
  ): Promise<UserProfileDto> {
    const user = await this.users.updateStatus(userId, status);
    if (
      status === UserStatus.Suspended ||
      status === UserStatus.Locked ||
      status === UserStatus.Deactivated ||
      status === UserStatus.Deleted
    ) {
      await this.sessions.revokeAllForUser(userId);
      await this.refreshTokens.revokeAllForUser(userId);
    }
    await this.audit.create({
      action: 'USER_STATUS_CHANGED',
      actorUserId: actorId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { status, reason },
    });
    this.emitAdminEvent({
      type: 'ACCOUNT_STATUS_CHANGED',
      service: 'auth',
      userId,
      severity: status === UserStatus.Active ? 'info' : 'warning',
      metadata: { status: String(status), reason },
    });
    return this.toProfile(user);
  }

  async adminSoftDelete(
    actorId: string,
    userId: string,
    ctx: RequestContext,
  ): Promise<UserProfileDto> {
    const user = await this.users.softDelete(userId);
    await this.sessions.revokeAllForUser(userId);
    await this.refreshTokens.revokeAllForUser(userId);
    await this.audit.create({
      action: 'USER_SOFT_DELETED',
      actorUserId: actorId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
    });
    return this.toProfile(user);
  }

  /**
   * Customer self-service account deletion (Play / privacy).
   * Requires current password + typed confirmation. Does not remove on-device wallets.
   */
  async deleteMyAccount(
    userId: string,
    currentPassword: string,
    confirmation: string,
    ctx: RequestContext,
  ): Promise<{
    message: string;
    deletedAt: string;
    dataSummary: Awaited<ReturnType<AccountDeletionService['purgeEligibleCloudData']>>;
  }> {
    if (confirmation.trim().toUpperCase() !== 'DELETE') {
      throw new ValidationError('Type DELETE to confirm account deletion');
    }

    const user = await this.requireActiveUser(userId);
    if (user.status === UserStatus.Deleted || user.deletedAt) {
      throw new NotFoundError('User not found');
    }

    const valid = await this.passwordHasher.verify(currentPassword, user.passwordHash);
    if (!valid) {
      throw new UnauthorizedError('Current password is incorrect');
    }

    await this.sessions.revokeAllForUser(userId);
    await this.refreshTokens.revokeAllForUser(userId);
    await this.devices.revokeAllForUser(userId);

    const dataSummary = await this.accountDeletion.purgeEligibleCloudData(userId);

    const tombstonePassword = await this.passwordHasher.hash(generateOpaqueToken());
    const deleted = await this.users.anonymizeAndSoftDelete(userId, tombstonePassword);

    await this.audit.create({
      action: 'USER_SOFT_DELETED',
      actorUserId: userId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: {
        selfService: true,
        anonymized: true,
        vaultPurged: dataSummary.vaultPurged,
        kycAction: dataSummary.kycAction,
      },
    });

    this.emitAdminEvent({
      type: 'ACCOUNT_STATUS_CHANGED',
      service: 'auth',
      userId,
      severity: 'warning',
      metadata: { status: 'DELETED', selfService: true },
    });
    this.emitNotificationEvent({
      eventType: 'auth.account.deleted',
      aggregateId: userId,
      payload: { ownerUserId: userId, selfService: true },
    });

    return {
      message:
        'Your Auvora account has been deleted. Eligible cloud data was removed or anonymized. Public blockchain history is unchanged.',
      deletedAt: (deleted.deletedAt ?? this.clock.now()).toISOString(),
      dataSummary,
    };
  }

  async adminRestore(
    actorId: string,
    userId: string,
    reason: string,
    ctx: RequestContext,
  ): Promise<UserProfileDto> {
    const user = await this.users.restore(userId);
    await this.audit.create({
      action: 'USER_RESTORED',
      actorUserId: actorId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { reason },
    });
    return this.toProfile(user);
  }

  async adminAssignRoles(
    actorId: string,
    userId: string,
    roleNames: string[],
    reason: string,
    ctx: RequestContext,
  ): Promise<UserProfileDto> {
    const user = await this.users.assignRoles(userId, roleNames);
    await this.audit.create({
      action: 'ROLES_UPDATED',
      actorUserId: actorId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { roles: roleNames, reason },
    });
    this.emitAdminEvent({
      type: 'SECURITY_EVENT',
      service: 'auth',
      userId,
      severity: 'warning',
      metadata: { action: 'roles_updated', roles: roleNames, reason },
    });
    return this.toProfile(user);
  }

  async adminForceLogout(
    actorId: string,
    userId: string,
    reason: string,
    ctx: RequestContext,
  ): Promise<{ revoked: number }> {
    const revoked = await this.sessions.revokeAllForUser(userId);
    await this.refreshTokens.revokeAllForUser(userId);
    await this.audit.create({
      action: 'SESSION_REVOKED',
      actorUserId: actorId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { forced: true, revoked, reason },
    });
    this.emitAdminEvent({
      type: 'SESSION_REVOKED',
      service: 'auth',
      userId,
      severity: 'warning',
      metadata: { forced: true, revoked, reason },
    });
    return { revoked };
  }

  async adminListAudit(filters: Parameters<AuditRepositoryPort['search']>[0]) {
    const result = await this.audit.search(filters);
    return {
      total: result.total,
      logs: result.logs.map((log) => ({
        id: log.id,
        action: log.action,
        actorUserId: log.actorUserId,
        targetUserId: log.targetUserId,
        ipAddress: log.ipAddress,
        userAgent: log.userAgent,
        metadata: log.metadata,
        createdAt: log.createdAt.toISOString(),
      })),
    };
  }

  async adminToggleMfa(
    actorId: string,
    userId: string,
    enabled: boolean,
    reason: string,
    ctx: RequestContext,
  ): Promise<UserProfileDto> {
    const user = await this.users.toggleMfa(userId, enabled);
    await this.audit.create({
      action: 'MFA_TOGGLED',
      actorUserId: actorId,
      targetUserId: userId,
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      metadata: { enabled, reason },
    });
    this.emitAdminEvent({
      type: 'SECURITY_EVENT',
      service: 'auth',
      userId,
      severity: 'warning',
      metadata: { action: 'mfa_toggled', enabled, reason },
    });
    return this.toProfile(user);
  }

  private async requireActiveUser(userId: string): Promise<AuthUser> {
    const user = await this.users.findById(userId);
    if (!user || user.deletedAt) {
      throw new NotFoundError('User not found');
    }
    return user;
  }

  private toProfile(user: AuthUser): UserProfileDto {
    return {
      id: user.id,
      email: user.email,
      username: user.username,
      firstName: user.firstName,
      lastName: user.lastName,
      phoneNumber: user.phoneNumber,
      avatarUrl: user.avatarUrl,
      preferredLanguage: user.preferredLanguage,
      timeZone: user.timeZone,
      country: user.country,
      status: user.status,
      emailVerified: user.emailVerified,
      mfaEnabled: user.mfaEnabled,
      roles: user.roles,
      permissions: user.permissions,
      lastLoginAt: user.lastLoginAt ? user.lastLoginAt.toISOString() : null,
      createdAt: user.createdAt.toISOString(),
      updatedAt: user.updatedAt.toISOString(),
    };
  }

  private async enforceMailRateLimit(key: string): Promise<void> {
    const result = await this.rateLimiter.consume(
      key,
      this.env.MAIL_RATE_LIMIT_MAX,
      this.env.MAIL_RATE_LIMIT_WINDOW_SECONDS,
    );
    if (!result.allowed) {
      throw new RateLimitError('Too many requests');
    }
  }

  private async enforceRateLimit(key: string): Promise<void> {
    const result = await this.rateLimiter.consume(
      key,
      this.env.RATE_LIMIT_MAX,
      this.env.RATE_LIMIT_WINDOW_SECONDS,
    );
    if (!result.allowed) {
      throw new RateLimitError('Too many requests');
    }
  }

  /** Best-effort security notices — never fail the primary auth action. */
  private async sendSecurityMail(to: string, content: AuthEmailContent): Promise<void> {
    try {
      await this.mail.send({
        to,
        subject: content.subject,
        text: content.text,
        html: content.html,
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : 'unknown error';
      this.logger.warn(`Security mail failed to=${to} subject="${content.subject}": ${message}`);
    }
  }

  private async recordLoginFailure(
    userId: string | undefined,
    email: string,
    ctx: RequestContext,
    reason: string,
  ): Promise<void> {
    await this.loginHistory.record({
      userId,
      email,
      outcome: 'FAILURE',
      ipAddress: ctx.ipAddress,
      userAgent: ctx.userAgent,
      reason,
    });
    if (userId) {
      await this.audit.create({
        action: 'LOGIN_FAILURE',
        actorUserId: userId,
        targetUserId: userId,
        ipAddress: ctx.ipAddress,
        userAgent: ctx.userAgent,
        metadata: { reason },
      });
    }
    this.emitAdminEvent({
      type: 'SECURITY_EVENT',
      service: 'auth',
      userId,
      severity: 'warning',
      metadata: { action: 'login_failure', reason },
    });
  }
}
