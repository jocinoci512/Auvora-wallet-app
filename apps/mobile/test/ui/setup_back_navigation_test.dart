import 'package:auvora_wallet/state/wallet_controller.dart';
import 'package:auvora_wallet/ui/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('system back follows the setup arrow instead of leaving the page', (tester) async {
    final wallet = WalletController();
    wallet.stage = AppStage.createExplain;
    var backs = 0;

    await tester.pumpWidget(
      ChangeNotifierProvider<WalletController>.value(
        value: wallet,
        child: MaterialApp(
          home: ScreenScaffold(
            title: 'Create your wallet',
            onBack: () => backs++,
            showProgress: true,
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Wallet setup · 1 of 6'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(backs, 1);
    expect(find.text('Create your wallet'), findsOneWidget);
  });
}
