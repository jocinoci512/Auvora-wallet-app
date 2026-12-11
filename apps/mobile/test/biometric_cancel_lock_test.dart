import 'package:auvora_wallet/state/wallet_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A cancelled biometric result must not open the wallet or a transfer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/local_auth');
  final auth = _AuthProbe();

  setUp(() {
    auth
      ..result = false
      ..throwOnAuthenticate = false
      ..lastStickyAuth = null
      ..lastBiometricOnly = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, auth.handle);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('a cancelled biometric unlock stays locked', () async {
    final wallet = WalletController()
      ..biometricsEnabled = true
      ..hasPin = true
      ..unlocked = false
      ..stage = AppStage.unlock;

    await wallet.unlockWithBiometrics();

    expect(auth.lastBiometricOnly, isTrue);
    expect(auth.lastStickyAuth, isFalse);
    expect(wallet.unlocked, isFalse);
    expect(wallet.stage, AppStage.unlock);
    expect(wallet.errorMessage, contains('passcode'));
  });

  test('a biometric platform failure stays locked', () async {
    auth.throwOnAuthenticate = true;
    final wallet = WalletController()
      ..biometricsEnabled = true
      ..hasPin = true
      ..unlocked = false
      ..stage = AppStage.unlock;

    await wallet.unlockWithBiometrics();

    expect(wallet.unlocked, isFalse);
    expect(wallet.stage, AppStage.unlock);
    expect(wallet.errorMessage, isNotNull);
  });

  test('a cancelled transfer biometric does not open signing', () async {
    final wallet = WalletController()
      ..biometricsEnabled = true
      ..hasPin = true
      ..unlocked = false
      ..stage = AppStage.unlock;

    final ok = await wallet.authenticateForTransfer(reason: 'Confirm this transfer');

    expect(ok, isFalse);
    expect(wallet.unlocked, isFalse);
    expect(wallet.stage, AppStage.unlock);
    expect(auth.lastStickyAuth, isTrue);
  });
}

class _AuthProbe {
  bool result = false;
  bool throwOnAuthenticate = false;
  bool? lastStickyAuth;
  bool? lastBiometricOnly;

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'isDeviceSupported':
        return true;
      case 'getAvailableBiometrics':
        return <String>['fingerprint'];
      case 'authenticate':
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        lastStickyAuth = args['stickyAuth'] as bool?;
        lastBiometricOnly = args['biometricOnly'] as bool?;
        if (throwOnAuthenticate) {
          throw PlatformException(code: 'NotAvailable', message: 'cancelled');
        }
        return result;
      default:
        return null;
    }
  }
}
