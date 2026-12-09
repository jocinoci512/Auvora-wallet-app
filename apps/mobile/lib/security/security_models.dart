import 'package:flutter/foundation.dart';

enum SecurityStatus { excellent, good, fair, needsAttention }

enum AuthRequirementScope { unlockApp, sendFunds, changeSettings, viewRecoveryPhrase }

@immutable
class TrustedDevice {
  const TrustedDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.appVersion,
    required this.lastActiveAt,
    required this.current,
    required this.trusted,
  });

  final String id;
  final String name;
  final String platform;
  final String appVersion;
  final DateTime lastActiveAt;
  final bool current;
  final bool trusted;

  TrustedDevice copyWith({String? name, DateTime? lastActiveAt, bool? current, bool? trusted}) {
    return TrustedDevice(
      id: id,
      name: name ?? this.name,
      platform: platform,
      appVersion: appVersion,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      current: current ?? this.current,
      trusted: trusted ?? this.trusted,
    );
  }
}

@immutable
class ActiveSession {
  const ActiveSession({
    required this.id,
    required this.deviceName,
    required this.platform,
    required this.location,
    required this.loginAt,
    required this.lastActiveAt,
    required this.authMethod,
    required this.current,
  });

  final String id;
  final String deviceName;
  final String platform;
  final String location;
  final DateTime loginAt;
  final DateTime lastActiveAt;
  final String authMethod;
  final bool current;
}

@immutable
class ConnectedDapp {
  const ConnectedDapp({
    required this.id,
    required this.name,
    required this.website,
    required this.connectedAt,
    required this.permissions,
    this.warning,
  });

  final String id;
  final String name;
  final String website;
  final DateTime connectedAt;
  final List<String> permissions;
  final String? warning;
}

@immutable
class SecurityAlertItem {
  const SecurityAlertItem({
    required this.id,
    required this.title,
    required this.description,
    required this.recommendedAction,
    required this.severity,
    required this.timestamp,
  });

  final String id;
  final String title;
  final String description;
  final String recommendedAction;
  final SecurityStatus severity;
  final DateTime timestamp;
}

@immutable
class SecurityCheckStep {
  const SecurityCheckStep({
    required this.id,
    required this.title,
    required this.description,
    required this.done,
    required this.actionLabel,
  });

  final String id;
  final String title;
  final String description;
  final bool done;
  final String actionLabel;
}

@immutable
class SecurityPreferences {
  const SecurityPreferences({
    this.requireBiometricForUnlock = false,
    this.requireAuthForSend = true,
    this.requireAuthForSettings = true,
    this.requireAuthForRecoveryPhrase = true,
    this.hideSensitiveInfo = false,
    this.analyticsEnabled = false,
    this.crashReportingEnabled = false,
    this.notificationPrivacy = true,
    this.notificationPrivacyChosen = false,
    this.clipboardTimeoutSeconds = 30,
    this.screenshotProtection = false,
    this.lastReviewAt,
    this.appUpdated = false,
    this.reviewedTrustedDevices = false,
    this.reviewedConnectedDapps = false,
    this.reviewedSessions = false,
    this.emergencyNotificationsMuted = false,
    this.dataExportRequestedAt,
    this.dataDeletionRequestedAt,
  });

  final bool requireBiometricForUnlock;
  final bool requireAuthForSend;
  final bool requireAuthForSettings;
  final bool requireAuthForRecoveryPhrase;
  final bool hideSensitiveInfo;
  final bool analyticsEnabled;
  final bool crashReportingEnabled;
  final bool notificationPrivacy;

  /// True only when the owner saved this choice. The default must not raise the score.
  final bool notificationPrivacyChosen;
  final int clipboardTimeoutSeconds;
  final bool screenshotProtection;
  final DateTime? lastReviewAt;
  final bool appUpdated;
  final bool reviewedTrustedDevices;
  final bool reviewedConnectedDapps;
  final bool reviewedSessions;
  final bool emergencyNotificationsMuted;
  final DateTime? dataExportRequestedAt;
  final DateTime? dataDeletionRequestedAt;

  SecurityPreferences copyWith({
    bool? requireBiometricForUnlock,
    bool? requireAuthForSend,
    bool? requireAuthForSettings,
    bool? requireAuthForRecoveryPhrase,
    bool? hideSensitiveInfo,
    bool? analyticsEnabled,
    bool? crashReportingEnabled,
    bool? notificationPrivacy,
    bool? notificationPrivacyChosen,
    int? clipboardTimeoutSeconds,
    bool? screenshotProtection,
    DateTime? lastReviewAt,
    bool? appUpdated,
    bool? reviewedTrustedDevices,
    bool? reviewedConnectedDapps,
    bool? reviewedSessions,
    bool? emergencyNotificationsMuted,
    DateTime? dataExportRequestedAt,
    DateTime? dataDeletionRequestedAt,
  }) {
    return SecurityPreferences(
      requireBiometricForUnlock: requireBiometricForUnlock ?? this.requireBiometricForUnlock,
      requireAuthForSend: requireAuthForSend ?? this.requireAuthForSend,
      requireAuthForSettings: requireAuthForSettings ?? this.requireAuthForSettings,
      requireAuthForRecoveryPhrase: requireAuthForRecoveryPhrase ?? this.requireAuthForRecoveryPhrase,
      hideSensitiveInfo: hideSensitiveInfo ?? this.hideSensitiveInfo,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      crashReportingEnabled: crashReportingEnabled ?? this.crashReportingEnabled,
      notificationPrivacy: notificationPrivacy ?? this.notificationPrivacy,
      notificationPrivacyChosen: notificationPrivacyChosen ?? this.notificationPrivacyChosen,
      clipboardTimeoutSeconds: clipboardTimeoutSeconds ?? this.clipboardTimeoutSeconds,
      screenshotProtection: screenshotProtection ?? this.screenshotProtection,
      lastReviewAt: lastReviewAt ?? this.lastReviewAt,
      appUpdated: appUpdated ?? this.appUpdated,
      reviewedTrustedDevices: reviewedTrustedDevices ?? this.reviewedTrustedDevices,
      reviewedConnectedDapps: reviewedConnectedDapps ?? this.reviewedConnectedDapps,
      reviewedSessions: reviewedSessions ?? this.reviewedSessions,
      emergencyNotificationsMuted: emergencyNotificationsMuted ?? this.emergencyNotificationsMuted,
      dataExportRequestedAt: dataExportRequestedAt ?? this.dataExportRequestedAt,
      dataDeletionRequestedAt: dataDeletionRequestedAt ?? this.dataDeletionRequestedAt,
    );
  }
}

@immutable
class SecuritySnapshot {
  const SecuritySnapshot({
    required this.score,
    required this.status,
    required this.backupComplete,
    required this.recoveryPhraseVerified,
    required this.biometricsEnabled,
    required this.pinEnabled,
    required this.activeSessions,
    required this.connectedDapps,
    required this.trustedDevices,
    required this.recentAlerts,
    required this.preferences,
    required this.checkSteps,
    this.recommendations = const [],
  });

  final int score;
  final SecurityStatus status;
  final bool backupComplete;
  final bool recoveryPhraseVerified;
  final bool biometricsEnabled;
  final bool pinEnabled;
  final List<ActiveSession> activeSessions;
  final List<ConnectedDapp> connectedDapps;
  final List<TrustedDevice> trustedDevices;
  final List<SecurityAlertItem> recentAlerts;
  final SecurityPreferences preferences;
  final List<SecurityCheckStep> checkSteps;
  final List<String> recommendations;
}

/// Points come only from conditions the device can actually observe.
/// A self-recorded backup is not the same as a completed recovery check.
int securityProtectionScore({
  required bool backupRecorded,
  required bool recoveryVerified,
  required bool pinEnabled,
  required bool biometricsEnabled,
  required bool trustedDeviceReview,
  required bool dappReview,
  required bool sessionsReview,
  required bool notificationPrivacyChosen,
  required bool appUpdated,
  required bool recentReview,
  required bool hasUntrustedDevices,
  required bool hasRiskyDapps,
  required bool unknownSessions,
}) {
  var score = 0;
  if (pinEnabled) score += 20;
  if (biometricsEnabled) score += 15;
  if (recoveryVerified) {
    score += 25;
  } else if (backupRecorded) {
    score += 10;
  }
  if (recentReview) score += 10;
  if (trustedDeviceReview) score += 5;
  if (dappReview) score += 5;
  if (sessionsReview) score += 5;
  if (notificationPrivacyChosen) score += 5;
  if (appUpdated) score += 5;
  if (hasUntrustedDevices) score -= 10;
  if (hasRiskyDapps) score -= 5;
  if (unknownSessions) score -= 10;
  return score.clamp(0, 100);
}

SecurityStatus securityStatusForScore(int score) {
  if (score >= 90) return SecurityStatus.excellent;
  if (score >= 75) return SecurityStatus.good;
  if (score >= 55) return SecurityStatus.fair;
  return SecurityStatus.needsAttention;
}
