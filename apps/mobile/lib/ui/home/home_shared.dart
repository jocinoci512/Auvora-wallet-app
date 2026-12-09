import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../portfolio/models.dart';
import '../../privacy/clipboard_guard.dart';
import '../../theme/aether_theme.dart';

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

String relativeTime(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  if (d.inDays < 7) return '${d.inDays}d ago';
  return '${t.month}/${t.day}/${t.year}';
}

Color statusColor(TxStatus s) {
  switch (s) {
    case TxStatus.pending:
    case TxStatus.confirming:
      return const Color(0xFFB54708);
    case TxStatus.completed:
      return const Color(0xFF067647);
    case TxStatus.failed:
      return AetherColors.danger;
    case TxStatus.cancelled:
    case TxStatus.preview:
      return AetherColors.muted;
    case TxStatus.unknown:
      return const Color(0xFFB54708);
    case TxStatus.expired:
      return AetherColors.danger;
  }
}

IconData typeIcon(TxType t) {
  switch (t) {
    case TxType.send:
      return Icons.arrow_upward_rounded;
    case TxType.receive:
      return Icons.arrow_downward_rounded;
    case TxType.swap:
      return Icons.swap_horiz_rounded;
    case TxType.buy:
      return Icons.shopping_bag_outlined;
    case TxType.sell:
      return Icons.sell_outlined;
    case TxType.bridge:
      return Icons.hub_outlined;
    case TxType.stake:
    case TxType.unstake:
      return Icons.savings_outlined;
  }
}

Future<void> copyText(BuildContext context, String text, {String label = 'Copied'}) async {
  try {
    await copyTextSecure(context, text, label: label);
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
    }
  }
}

void showActionSheet(BuildContext context, {required String title, required String body}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(body, style: TextStyle(color: AetherColors.mutedFor(ctx), height: 1.45)),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it')),
        ],
      ),
    ),
  );
}

class SoftBanner extends StatelessWidget {
  const SoftBanner({super.key, required this.message, this.actionLabel, this.onAction, this.tone = BannerTone.info});

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final BannerTone tone;

  @override
  Widget build(BuildContext context) {
    final bg = switch (tone) {
      BannerTone.info => AetherColors.lagoon.withValues(alpha: 0.08),
      BannerTone.warn => AetherColors.warn.withValues(alpha: 0.1),
      BannerTone.error => AetherColors.danger.withValues(alpha: 0.1),
    };
    final fg = switch (tone) {
      BannerTone.info => AetherColors.lagoonFor(context),
      BannerTone.warn => AetherColors.warnFor(context),
      BannerTone.error => AetherColors.dangerFor(context),
    };
    final icon = switch (tone) {
      BannerTone.info => Icons.info_outline_rounded,
      BannerTone.warn => Icons.warning_amber_rounded,
      BannerTone.error => Icons.error_outline_rounded,
    };
    final roleLabel = switch (tone) {
      BannerTone.info => 'Status',
      BannerTone.warn => 'Warning',
      BannerTone.error => 'Error',
    };
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$roleLabel: $message',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: fg.withValues(alpha: 0.14)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: fg, height: 1.35, fontSize: 13, fontWeight: FontWeight.w500),
              ),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      ),
    );
  }
}

enum BannerTone { info, warn, error }

class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.values, this.height = 72, this.color = AetherColors.lagoon});

  final List<double> values;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return SizedBox(height: height);
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _TrendPainter(values: values, color: color)),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final span = (max - min).abs() < 0.0001 ? 1.0 : max - min;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * (i / (values.length - 1));
      final y = size.height - ((values[i] - min) / span) * size.height * 0.85 - size.height * 0.08;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = color.withValues(alpha: 0.12),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class AllocationBar extends StatelessWidget {
  const AllocationBar({super.key, required this.assets});

  final List<AssetHolding> assets;

  @override
  Widget build(BuildContext context) {
    final total = assets.fold<double>(0, (s, a) => s + a.fiatValue);
    if (total <= 0) {
      return Container(
        height: 10,
        decoration: BoxDecoration(color: AetherColors.border, borderRadius: BorderRadius.circular(99)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            for (final a in assets.where((x) => x.fiatValue > 0))
              Expanded(
                flex: (a.fiatValue / total * 1000).round().clamp(1, 1000),
                child: ColoredBox(color: Color(a.color)),
              ),
          ],
        ),
      ),
    );
  }
}

class AssetAvatar extends StatelessWidget {
  const AssetAvatar({super.key, required this.asset, this.size = 40});

  final AssetHolding asset;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mark = _AssetMark.forHolding(asset);
    return Semantics(
      label: '${asset.name}, ${asset.network.label}',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF24363A) : Color(asset.color).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: CustomPaint(
          size: Size.square(size * 0.62),
          painter: mark,
        ),
      ),
    );
  }
}

/// Local geometric marks keyed by asset id and network, not the first letter.
class _AssetMark extends CustomPainter {
  const _AssetMark(this.kind);

  final String kind;

  static _AssetMark forHolding(AssetHolding asset) {
    final id = asset.id.split(':').first.toLowerCase();
    final ticker = asset.ticker.toUpperCase();
    final network = asset.network;
    if (id.startsWith('btc') || (ticker == 'BTC' && network == AssetNetwork.bitcoin)) {
      return const _AssetMark('btc');
    }
    if (id.startsWith('eth') || (ticker == 'ETH' && network == AssetNetwork.ethereum)) {
      return const _AssetMark('eth');
    }
    if (id.startsWith('sol') || (ticker == 'SOL' && network == AssetNetwork.solana)) {
      return const _AssetMark('sol');
    }
    if (id.startsWith('bnb') || (ticker == 'BNB' && network == AssetNetwork.bnbSmartChain)) {
      return const _AssetMark('bnb');
    }
    if (id.startsWith('pol') || (ticker == 'POL' && network == AssetNetwork.polygon)) {
      return const _AssetMark('pol');
    }
    if (id.startsWith('trx') || (ticker == 'TRX' && network == AssetNetwork.tron)) {
      return const _AssetMark('trx');
    }
    return const _AssetMark('unknown');
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final w = size.width;
    final h = size.height;
    switch (kind) {
      case 'btc':
        paint.color = const Color(0xFFF7931A);
        canvas.drawCircle(Offset(w / 2, h / 2), w / 2, paint);
        final text = TextPainter(
          text: TextSpan(
            text: 'B',
            style: TextStyle(color: Colors.white, fontSize: w * 0.62, fontWeight: FontWeight.w800),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(canvas, Offset((w - text.width) / 2, (h - text.height) / 2));
      case 'eth':
        paint.color = const Color(0xFF627EEA);
        final diamond = Path()
          ..moveTo(w / 2, 0)
          ..lineTo(w, h * 0.5)
          ..lineTo(w / 2, h)
          ..lineTo(0, h * 0.5)
          ..close();
        canvas.drawPath(diamond, paint);
      case 'sol':
        paint.color = const Color(0xFF14F195);
        for (var i = 0; i < 3; i++) {
          final top = h * (0.08 + i * 0.32);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(0, top, w, h * 0.16),
              const Radius.circular(2),
            ),
            paint,
          );
        }
      case 'bnb':
        paint.color = const Color(0xFFF3BA2F);
        final gem = Path()
          ..moveTo(w / 2, 0)
          ..lineTo(w, h / 2)
          ..lineTo(w / 2, h)
          ..lineTo(0, h / 2)
          ..close();
        canvas.drawPath(gem, paint);
        paint.color = const Color(0xFF1E2329);
        canvas.drawCircle(Offset(w / 2, h / 2), w * 0.16, paint);
      case 'pol':
        paint.color = const Color(0xFF8247E5);
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final angle = (math.pi / 3) * i - math.pi / 2;
          final point = Offset(w / 2 + (w / 2) * math.cos(angle), h / 2 + (h / 2) * math.sin(angle));
          if (i == 0) {
            hex.moveTo(point.dx, point.dy);
          } else {
            hex.lineTo(point.dx, point.dy);
          }
        }
        hex.close();
        canvas.drawPath(hex, paint);
      case 'trx':
        paint.color = const Color(0xFFFF0013);
        final triangle = Path()
          ..moveTo(w / 2, 0)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        canvas.drawPath(triangle, paint);
      default:
        paint
          ..color = const Color(0xFF49605E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
        canvas.drawCircle(Offset(w / 2, h / 2), w / 2 - 1, paint);
        paint.style = PaintingStyle.fill;
        canvas.drawCircle(Offset(w / 2, h / 2), w * 0.16, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AssetMark oldDelegate) => oldDelegate.kind != kind;
}
