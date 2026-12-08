import 'dart:async';

import 'package:auvora_wallet/account/account_controller.dart';
import 'package:auvora_wallet/account/auth_api_client.dart';
import 'package:auvora_wallet/account/auth_token_store.dart';
import 'package:auvora_wallet/account/auvora_connectivity.dart';
import 'package:auvora_wallet/account/ui/account_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final data = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = (call.arguments as Map?) ?? {};
        final key = args['key'] as String?;
        switch (call.method) {
          case 'write':
            data[key!] = args['value'] as String;
            return null;
          case 'read':
            return data[key];
          case 'delete':
            data.remove(key);
            return null;
          case 'containsKey':
            return data.containsKey(key);
          default:
            return null;
        }
      },
    );
  });

  testWidgets('failed sign-in keeps the email and shows the offline message', (tester) async {
    final gate = Completer<http.Response>();
    var calls = 0;
    final account = AccountController(
      client: AuthApiClient(
        httpClient: MockClient((_) {
          calls++;
          return gate.future;
        }),
        baseUrl: 'https://api.test.local',
      ),
      store: AuthTokenStore(),
      gatewayReachable: () async => false,
    );
    await account.bootstrap();
    addTearDown(account.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AccountController>.value(
        value: account,
        child: const MaterialApp(
          home: AccountScreen(onboardingMode: true, preferSignIn: true),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Auvora account'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'qa.note10@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'NotARealPass12');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();

    expect(find.text('Signing in…'), findsOneWidget);
    expect(find.text('qa.note10@example.com'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Signing in…')).onPressed, isNull);

    await tester.tap(find.widgetWithText(FilledButton, 'Signing in…'));
    await tester.pump();
    expect(calls, 1);

    gate.completeError(http.ClientException('down'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('qa.note10@example.com'), findsOneWidget);
    expect(find.text(AuvoraConnectivity.offlineMessage), findsWidgets);
    expect(find.text('Signing in…'), findsNothing);
    expect(calls, 1);
  });

  testWidgets('failed registration keeps the email and blocks a second submit', (tester) async {
    final gate = Completer<http.Response>();
    var calls = 0;
    final account = AccountController(
      client: AuthApiClient(
        httpClient: MockClient((_) {
          calls++;
          return gate.future;
        }),
        baseUrl: 'https://api.test.local',
      ),
      store: AuthTokenStore(),
      gatewayReachable: () async => false,
    );
    await account.bootstrap();
    addTearDown(() {
      if (!gate.isCompleted) {
        gate.completeError(http.ClientException('cancelled'));
      }
      account.dispose();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<AccountController>.value(
        value: account,
        child: const MaterialApp(
          home: AccountScreen(onboardingMode: true),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'qa.note10@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'NotARealPass12');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), 'NotARealPass12');
    await tester.tap(find.text('I accept the Auvora Terms of Service'));
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create account'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();

    expect(find.text('Creating account…'), findsOneWidget);
    expect(find.text('qa.note10@example.com'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Creating account…'));
    await tester.pump();
    expect(calls, 1);

    gate.completeError(http.ClientException('down'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('qa.note10@example.com'), findsOneWidget);
    expect(find.text(AuvoraConnectivity.offlineMessage), findsWidgets);
    expect(find.text('Creating account…'), findsNothing);
    expect(account.status, AccountStatus.signedOut);
  });
}
