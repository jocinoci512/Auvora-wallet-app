import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../account/account_controller.dart';
import '../account/ui/account_screen.dart';
import '../state/wallet_controller.dart';
import '../state/wallet_session_restore.dart';
import '../theme/aether_theme.dart';

/// Welcome: local wallet setup first. An Auvora account is optional.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<WalletController>();
    final account = context.watch<AccountController>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Signed-in routing waits for wallet restore. A late vault read must not
    // be overwritten by Create Wallet.
    if (account.isSignedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final wallet = context.read<WalletController>();
        if (wallet.hasLocalWallet) {
          wallet.resumeExistingSession();
          return;
        }
        if (!wallet.restoreResolved || wallet.stage == AppStage.splash) return;
        if (!wallet.onboardingComplete) wallet.goWalletChoice();
      });
    }

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF0F1318), Color(0xFF121A1F), AetherColors.lagoonDeep]
                : const [Color(0xFFF7FAFB), AetherColors.mist, Color(0xFFE4EEF0)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: constraints.maxHeight),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                Center(
                  child: Image.asset(
                    isDark
                        ? 'assets/brand/Auvora_Reverse.png'
                        : 'assets/brand/Auvora_Primary.png',
                    height: 72,
                    fit: BoxFit.contain,
                    semanticLabel: 'Auvora Wallet',
                    errorBuilder: (_, __, ___) => Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AetherColors.lagoon.withValues(alpha: isDark ? 0.28 : 0.1),
                      ),
                      child: Center(
                        child: Image.asset(
                          'assets/brand/Auvora_Symbol.png',
                          height: 40,
                          errorBuilder: (_, __, ___) => Text(
                            'A',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: isDark ? AetherColors.lagoonMist : AetherColors.lagoon,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Welcome to Auvora',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.4,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Your wallet stays on this phone.\n'
                  'We never ask for your recovery phrase or private keys.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: AetherColors.mutedFor(context),
                    height: 1.5,
                  ),
                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (account.isSessionExpired) ...[
                  Text(
                    WalletSessionRestore.sessionExpiredMessage,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AetherColors.mutedFor(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (!c.hasLocalWallet && !account.isSessionExpired) ...[
                  FilledButton(
                    onPressed: c.startCreate,
                    child: const Text('Create a new wallet'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: c.startImport,
                    child: const Text('Import an existing wallet'),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Optional Auvora account',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AetherColors.mutedFor(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'An account is for Android and Web sign-in. It is not required to create a wallet on this phone.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AetherColors.mutedFor(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AccountScreen(onboardingMode: true),
                        ),
                      );
                    },
                    child: const Text('Create account'),
                  ),
                  const SizedBox(height: 12),
                ],
                Builder(
                  builder: (context) {
                    void openSignIn() {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AccountScreen(
                            onboardingMode: true,
                            preferSignIn: true,
                          ),
                        ),
                      );
                    }

                    final label = account.isSessionExpired ? 'Sign in again' : 'Sign in';
                    if (c.hasLocalWallet || account.isSessionExpired) {
                      return FilledButton(onPressed: openSignIn, child: Text(label));
                    }
                    return OutlinedButton(onPressed: openSignIn, child: Text(label));
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
