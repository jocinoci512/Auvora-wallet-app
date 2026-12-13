import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../portfolio/models.dart';
import '../portfolio/portfolio_controller.dart';
import '../intelligence/intelligence_controller.dart';
import '../release/auvora_qa_local_solana.dart';
import '../release/network_env.dart';
import '../release/qa_app_identity.dart';
import '../release/release_config.dart';
import '../state/wallet_controller.dart';
import '../wallet_engine/solana_qa_identity.dart';
import '../theme/aether_theme.dart';
import '../transfer/address_validation.dart';
import 'home/home_shared.dart';
import 'testnet_banner.dart';

class ReceiveFlowScreen extends StatefulWidget {
  const ReceiveFlowScreen({super.key, this.initialAssetId});

  final String? initialAssetId;

  @override
  State<ReceiveFlowScreen> createState() => _ReceiveFlowScreenState();
}

class _ReceiveFlowScreenState extends State<ReceiveFlowScreen> {
  AssetNetwork _network = AssetNetwork.ethereum;
  String? _assetId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<IntelligenceController>().noteEvent('onReceive');
      // Soft portfolio refresh so Sepolia (and other) balances update when Receive opens.
      final wallet = context.read<WalletController>();
      context.read<PortfolioController>().refresh(
            wallet.address,
            soft: true,
            accountAddresses: wallet.networkAddresses,
          );
      final p = context.read<PortfolioController>();
      if (QaAppIdentity.isQaApp && AuvoraQaLocalSolana.isActive && widget.initialAssetId == null) {
        setState(() => _network = AssetNetwork.solana);
        return;
      }
      if (widget.initialAssetId != null) {
        final a = p.assetById(widget.initialAssetId!);
        if (a != null) {
          setState(() {
            _assetId = a.id;
            _network = AddressValidation.canReceiveOnDevice(a.network) ? a.network : AssetNetwork.ethereum;
          });
          return;
        }
      }
      final first = p.snapshot?.assets
          .where((a) => AddressValidation.canReceiveOnDevice(a.network))
          .toList();
      if (first != null && first.isNotEmpty) {
        setState(() {
          _assetId = first.first.id;
          _network = first.first.network;
        });
      }
    });
  }

  bool get _qaTestSol =>
      _network == AssetNetwork.solana &&
      QaAppIdentity.isQaApp &&
      AuvoraQaLocalSolana.isActive &&
      !ReleaseConfig.allowFundingAddresses;

  String _qrPayload(String address) {
    return buildPaymentUri(network: _network, address: address);
  }

  String _netLabel(AssetNetwork n) => AuvoraNetworkEnv.displayName(n);

  String _laneLabel(AssetNetwork n) => AuvoraNetworkEnv.laneName(n);

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletController>();
    final portfolio = context.watch<PortfolioController>();
    final address = wallet.addressFor(_network) ?? '';
    final assets = portfolio.snapshot?.assets ?? const <AssetHolding>[];
    final safe = AddressValidation.canReceiveOnDevice(_network);
    final fundingUnlocked = ReleaseConfig.allowFundingAddresses;
    AssetHolding? asset = portfolio.assetById(_assetId ?? '');
    if (asset == null) {
      for (final a in assets) {
        if (a.network == _network) {
          asset = a;
          break;
        }
      }
    }
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final walletLabel = wallet.wallet?.name ?? 'Primary wallet';
    final qrData = address.isEmpty ? '' : _qrPayload(address);
    final netLabel = _netLabel(_network);
    final laneLabel = _laneLabel(_network);
    final chainId = AuvoraNetworkEnv.evmChainId(_network);

    return Scaffold(
      appBar: AppBar(title: const Text('Receive')),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (AuvoraNetworkEnv.isTestnet) const TestnetBanner(),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 520 : double.infinity),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                Text(
                  _qaTestSol
                      ? 'Receive test SOL'
                      : fundingUnlocked
                          ? 'Show this to the sender'
                          : 'Receiving is unavailable',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  _qaTestSol
                      ? 'Local Solana validator only. Do not send real cryptocurrency. Test SOL has no monetary value.'
                      : fundingUnlocked
                          ? 'Match the network exactly. A wrong network can permanently lose funds.'
                          : 'This release cannot show a deposit address, and sending is not enabled. Your keys stay on this device.',
                  style: TextStyle(color: AetherColors.mutedFor(context), height: 1.4),
                ),
                if (fundingUnlocked) ...[
                  const SizedBox(height: 12),
                  SoftBanner(
                    tone: BannerTone.warn,
                    message: 'You’re receiving on $netLabel. Confirm the sender uses the same network.',
                  ),
                ],
                if (wallet.vaults.length > 1) ...[
                  const SizedBox(height: 12),
                  _kv(context, 'Wallet', walletLabel),
                ],
                const SizedBox(height: 12),
                _kv(context, 'Network', laneLabel),
                if (chainId != null) _kv(context, 'Chain ID', '$chainId'),
                const SizedBox(height: 18),
                Text('Network', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final n in wallet.availableNetworks)
                      ChoiceChip(
                        label: Text(_netLabel(n)),
                        selected: _network == n,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        visualDensity: VisualDensity.comfortable,
                        onSelected: (_) {
                          setState(() {
                            _network = n;
                            for (final a in assets) {
                              if (a.network == n) {
                                _assetId = a.id;
                                break;
                              }
                            }
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_qaTestSol)
                  _QaTestSolAddress(address: address, unlocked: wallet.unlocked)
                else if (!fundingUnlocked) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    label: 'Receiving is locked. No deposit address, QR code, copy, or share is available.',
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                      decoration: BoxDecoration(
                        color: AetherColors.lagoon.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AetherColors.lagoon.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 36, color: AetherColors.lagoon),
                          const SizedBox(height: 12),
                          Text(
                            ReleaseConfig.fundingBlockedMessage,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy address (locked)'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.ios_share_rounded),
                    label: const Text('Share address (locked)'),
                  ),
                ] else if (!safe) ...[
                  SoftBanner(
                    tone: BannerTone.error,
                    message:
                        '$netLabel deposit addresses aren’t ready on this device yet. Wait for full network sync before receiving here.',
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'We never show a QR for the wrong network. That keeps your funds safe.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AetherColors.mutedFor(context),
                          height: 1.45,
                        ),
                  ),
                ] else ...[
                  if (assets.any((a) => a.network == _network || AddressValidation.isEvm(a.network))) ...[
                    Text('Asset', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: asset?.id,
                      items: [
                        for (final a in assets.where((x) => x.network == _network))
                          DropdownMenuItem(
                            value: a.id,
                            child: Row(
                              children: [
                                AssetAvatar(asset: a, size: 28),
                                const SizedBox(width: 10),
                                Flexible(child: Text('${a.name} (${a.ticker})')),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id == null) return;
                        final a = portfolio.assetById(id);
                        setState(() {
                          _assetId = id;
                          if (a != null) _network = a.network;
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (address.isEmpty) ...[
                    SoftBanner(
                      tone: BannerTone.error,
                      message:
                          'No $netLabel address is ready yet. Finish wallet setup, then try again.',
                    ),
                  ] else ...[
                    Center(
                      child: Semantics(
                        label: 'Receiving QR code for $netLabel',
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AetherColors.border),
                          ),
                          child: QrImageView(
                            data: qrData,
                            size: wide ? 280 : 240,
                            backgroundColor: Colors.white,
                            eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AetherColors.ink),
                            dataModuleStyle: const QrDataModuleStyle(
                              dataModuleShape: QrDataModuleShape.square,
                              color: AetherColors.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      netLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (AuvoraNetworkEnv.isTestnet)
                      Text(
                        'Network: $laneLabel',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AetherColors.mutedFor(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (asset != null)
                      Text(
                        asset.ticker,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AetherColors.mutedFor(context)),
                      ),
                    const SizedBox(height: 12),
                    SelectableText(
                      address,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600),
                    ),
                    Builder(
                      builder: (context) {
                        final check = AddressValidation.validate(address, expected: _network);
                        return Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: SoftBanner(
                            tone: check.ok ? BannerTone.info : BannerTone.error,
                            message: check.ok
                                ? 'Address format verified for $netLabel. Confirm the first and last characters match your records.'
                                : (check.message ?? 'This address did not pass format checks for $netLabel.'),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    SoftBanner(
                      tone: BannerTone.warn,
                      message:
                          'Only send $netLabel-compatible assets here. Sending on the wrong network can permanently lose funds.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => copyText(context, address, label: 'Address copied'),
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copy address'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => Share.share(
                        'My Auvora $netLabel address ($walletLabel):\n$address',
                        subject: 'Auvora receive address',
                      ),
                      icon: const Icon(Icons.ios_share_rounded),
                      label: const Text('Share address'),
                    ),
                  ],
                ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text('$k: ', style: TextStyle(color: AetherColors.mutedFor(context))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _QaTestSolAddress extends StatefulWidget {
  const _QaTestSolAddress({required this.address, required this.unlocked});

  final String address;
  final bool unlocked;

  @override
  State<_QaTestSolAddress> createState() => _QaTestSolAddressState();
}

class _QaTestSolAddressState extends State<_QaTestSolAddress> {
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final allowed = widget.unlocked && await SolanaQaIdentity.testSolReceiveAllowed();
    if (!mounted) return;
    setState(() => _allowed = allowed);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.unlocked || _allowed != true) {
      return const SoftBanner(
        tone: BannerTone.warn,
        message:
            'Receive test SOL stays hidden until the QA app, the loopback validator, and the approved genesis hash are all verified.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Receive test SOL', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const SoftBanner(
          tone: BannerTone.warn,
          message:
              'Local Solana validator only. Do not send real cryptocurrency. Test SOL has no monetary value. This public address can also exist on Solana mainnet, so do not send mainnet funds to it.',
        ),
        const SizedBox(height: 12),
        SelectableText(widget.address, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Center(
          child: QrImageView(
            data: widget.address,
            size: 180,
            backgroundColor: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: widget.address.isEmpty
              ? null
              : () => Clipboard.setData(ClipboardData(text: widget.address)),
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Copy test SOL address'),
        ),
      ],
    );
  }
}
