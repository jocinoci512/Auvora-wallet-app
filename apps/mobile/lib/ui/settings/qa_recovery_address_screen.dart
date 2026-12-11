import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../portfolio/models.dart';
import '../../release/qa_app_identity.dart';
import '../../state/wallet_controller.dart';
import '../../theme/aether_theme.dart';

/// QA-only public-address comparison. It does not enable receiving or show a QR code.
class QaRecoveryAddressScreen extends StatelessWidget {
  const QaRecoveryAddressScreen({super.key});

  static const networks = <AssetNetwork>[
    AssetNetwork.bitcoin,
    AssetNetwork.ethereum,
    AssetNetwork.tron,
    AssetNetwork.bnbSmartChain,
    AssetNetwork.solana,
    AssetNetwork.polygon,
  ];

  @override
  Widget build(BuildContext context) {
    if (!QaAppIdentity.isQaApp) {
      return const Scaffold(body: Center(child: Text('Unavailable')));
    }
    final wallet = context.watch<WalletController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Recovery address check')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          const Text(
            'Public addresses derived on this device for comparison. This is not a deposit screen. Do not send real cryptocurrency.',
            style: TextStyle(color: AetherColors.muted, height: 1.45),
          ),
          const SizedBox(height: 16),
          for (final network in networks) ...[
            Text(network.label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            SelectableText(
              wallet.addressFor(network) ?? 'Not derived',
              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}
