import 'package:auvora_wallet/security/security_controller.dart';
import 'package:auvora_wallet/security/security_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('security controller boots with empty devices/sessions when signed out', () async {
    final controller = SecurityController();
    await controller.bootstrap();

    final snapshot = controller.buildSnapshot();
    expect(snapshot.trustedDevices, isEmpty);
    expect(snapshot.activeSessions, isEmpty);
    expect(snapshot.connectedDapps, isEmpty);
    expect(snapshot.score, inInclusiveRange(0, 100));
    expect(snapshot.checkSteps.length, greaterThanOrEqualTo(7));
    expect(snapshot.recommendations, isNotEmpty);
  });

  test('security preferences persist review updates', () async {
    final controller = SecurityController();
    await controller.bootstrap();
    await controller.markDevicesReviewed();
    await controller.markDappsReviewed();
    await controller.markSessionsReviewed();
    await controller.confirmAppUpdated();

    final refreshed = SecurityController();
    await refreshed.bootstrap();
    expect(refreshed.preferences.reviewedTrustedDevices, isTrue);
    expect(refreshed.preferences.reviewedConnectedDapps, isTrue);
    expect(refreshed.preferences.reviewedSessions, isTrue);
    expect(refreshed.preferences.appUpdated, isTrue);
  });

  test('score uses observed conditions and does not award a free baseline', () {
    final recordedOnly = securityProtectionScore(
      backupRecorded: true,
      recoveryVerified: false,
      pinEnabled: true,
      biometricsEnabled: true,
      trustedDeviceReview: false,
      dappReview: false,
      sessionsReview: false,
      notificationPrivacyChosen: false,
      appUpdated: false,
      recentReview: false,
      hasUntrustedDevices: false,
      hasRiskyDapps: false,
      unknownSessions: false,
    );
    expect(recordedOnly, 45);
    expect(securityStatusForScore(recordedOnly), SecurityStatus.needsAttention);

    final verified = securityProtectionScore(
      backupRecorded: true,
      recoveryVerified: true,
      pinEnabled: true,
      biometricsEnabled: true,
      trustedDeviceReview: false,
      dappReview: false,
      sessionsReview: false,
      notificationPrivacyChosen: false,
      appUpdated: false,
      recentReview: false,
      hasUntrustedDevices: false,
      hasRiskyDapps: false,
      unknownSessions: false,
    );
    expect(verified, 60);
    expect(securityStatusForScore(verified), SecurityStatus.fair);
  });

  test('status buckets map correctly from score', () {
    expect(securityStatusForScore(95), SecurityStatus.excellent);
    expect(securityStatusForScore(80), SecurityStatus.good);
    expect(securityStatusForScore(60), SecurityStatus.fair);
    expect(securityStatusForScore(30), SecurityStatus.needsAttention);
  });

  test('send funds always require auth (fail-closed)', () async {
    final controller = SecurityController();
    await controller.bootstrap();
    expect(controller.requiresAuth(AuthRequirementScope.sendFunds), isTrue);
    await controller.patchPreferences(controller.preferences.copyWith(requireAuthForSend: false));
    expect(controller.requiresAuth(AuthRequirementScope.sendFunds), isTrue);
  });

  test('sign out other sessions keeps current', () async {
    final controller = SecurityController();
    await controller.bootstrap();
    controller.sessions = [
      ...controller.sessions,
      ActiveSession(
        id: 'sess-other',
        deviceName: 'Other device',
        platform: 'Web',
        location: 'Unknown',
        loginAt: DateTime.now().subtract(const Duration(days: 1)),
        lastActiveAt: DateTime.now().subtract(const Duration(hours: 2)),
        authMethod: 'PIN',
        current: false,
      ),
    ];
    await controller.signOutAllOtherSessions();
    expect(controller.sessions.every((s) => s.current), isTrue);
    expect(controller.alerts.any((a) => a.title.contains('signed out')), isTrue);
  });

  test('data export and deletion requests persist', () async {
    final controller = SecurityController();
    await controller.bootstrap();
    await controller.requestDataExport();
    await controller.requestDataDeletion();
    expect(controller.preferences.dataExportRequestedAt, isNotNull);
    expect(controller.preferences.dataDeletionRequestedAt, isNotNull);

    final refreshed = SecurityController();
    await refreshed.bootstrap();
    expect(refreshed.preferences.dataExportRequestedAt, isNotNull);
    expect(refreshed.preferences.dataDeletionRequestedAt, isNotNull);
  });

  test('emergency lock records alert and privacy prefs', () async {
    final controller = SecurityController();
    await controller.bootstrap();
    await controller.emergencyLock();
    expect(controller.preferences.hideSensitiveInfo, isTrue);
    expect(controller.preferences.notificationPrivacy, isTrue);
    expect(controller.preferences.emergencyNotificationsMuted, isTrue);
    expect(controller.alerts.any((a) => a.title.toLowerCase().contains('emergency')), isTrue);
  });
}
