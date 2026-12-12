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
  const TrendChart({
    super.key,
    required this.values,
    this.times,
    this.height = 72,
    this.color = AetherColors.lagoon,
  });

  final List<double> values;
  final List<DateTime>? times;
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
      child: CustomPaint(painter: _TrendPainter(values: values, times: times, color: color)),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.values, required this.times, required this.color});

  final List<double> values;
  final List<DateTime>? times;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final span = (max - min).abs() < 0.0001 ? 1.0 : max - min;
    final timed = times != null &&
        times!.length == values.length &&
        times!.last.isAfter(times!.first);
    final startMs = timed ? times!.first.millisecondsSinceEpoch.toDouble() : 0;
    final spanMs = timed
        ? times!.last.millisecondsSinceEpoch - times!.first.millisecondsSinceEpoch
        : 1;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = timed
          ? size.width * ((times![i].millisecondsSinceEpoch - startMs) / spanMs)
          : size.width * (i / (values.length - 1));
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
      oldDelegate.values != values || oldDelegate.times != times || oldDelegate.color != color;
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
  const AssetAvatar({super.key, required this.asset, this.size = 40, this.showNetworkBadge = true})
      : ticker = null,
        network = null,
        assetId = null;

  const AssetAvatar.parts({
    super.key,
    required this.ticker,
    required this.network,
    this.assetId,
    this.size = 40,
    this.showNetworkBadge = true,
  }) : asset = null;

  final bool showNetworkBadge;

  final AssetHolding? asset;
  final String? ticker;
  final AssetNetwork? network;
  final String? assetId;
  final double size;

  String get _ticker => (asset?.ticker ?? ticker ?? '').toUpperCase();
  AssetNetwork get _network => asset?.network ?? network ?? AssetNetwork.ethereum;
  String get _id => asset?.id ?? assetId ?? '';
  String get _name => asset?.name ?? _ticker;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kind = assetMarkKind(id: _id, ticker: _ticker, network: _network);
    final badge = showNetworkBadge ? _networkBadge(_ticker, _network) : null;
    return Semantics(
      label: '$_name, ${_network.label}',
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF24363A) : _markColor(kind).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(size * 0.32),
              ),
              child: CustomPaint(
                size: Size.square(size * 0.62),
                painter: _AssetMark(kind),
              ),
            ),
            if (badge != null)
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: size * 0.42,
                  height: size * 0.42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badge.$1,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? const Color(0xFF102022) : Colors.white,
                      width: 1.5,
                    ),
                  ),
                  child: CustomPaint(
                    size: Size.square(size * 0.24),
                    painter: _NetworkGlyph(badge.$2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Local marks for supported assets. Tokens that share a symbol get a network badge.
String assetMarkKind({
  required String id,
  required String ticker,
  required AssetNetwork network,
}) {
  final root = id.split(':').first.toLowerCase();
  final symbol = ticker.toUpperCase();
  if (symbol == 'USDT' || root.startsWith('usdt')) return 'usdt';
  if (symbol == 'USDC' || symbol == 'USDC.E' || root.startsWith('usdc')) return 'usdc';
  if (root.startsWith('btc') || (symbol == 'BTC' && network == AssetNetwork.bitcoin)) return 'btc';
  if (root.startsWith('eth') || (symbol == 'ETH' && network == AssetNetwork.ethereum)) return 'eth';
  if (root.startsWith('sol') || (symbol == 'SOL' && network == AssetNetwork.solana)) return 'sol';
  if (root.startsWith('bnb') || (symbol == 'BNB' && network == AssetNetwork.bnbSmartChain)) {
    return 'bnb';
  }
  if (root.startsWith('pol') || (symbol == 'POL' && network == AssetNetwork.polygon)) return 'pol';
  if (root.startsWith('trx') || (symbol == 'TRX' && network == AssetNetwork.tron)) return 'trx';
  return 'unknown';
}

(Color, String)? _networkBadge(String ticker, AssetNetwork network) {
  final symbol = ticker.toUpperCase();
  final token = symbol == 'USDT' || symbol == 'USDC' || symbol == 'USDC.E';
  if (!token) return null;
  return switch (network) {
    AssetNetwork.ethereum => (const Color(0xFF627EEA), 'eth'),
    AssetNetwork.bitcoin => (const Color(0xFFF7931A), 'btc'),
    AssetNetwork.solana => (const Color(0xFF14F195), 'sol'),
    AssetNetwork.bnbSmartChain => (const Color(0xFFF3BA2F), 'bnb'),
    AssetNetwork.tron => (const Color(0xFFFF0013), 'trx'),
    AssetNetwork.polygon => (const Color(0xFF8247E5), 'pol'),
  };
}

Color _markColor(String kind) {
  return switch (kind) {
    'btc' => const Color(0xFFF7931A),
    'eth' => const Color(0xFF627EEA),
    'sol' => const Color(0xFF14F195),
    'bnb' => const Color(0xFFF3BA2F),
    'pol' => const Color(0xFF8247E5),
    'trx' => const Color(0xFFFF0013),
    'usdt' => const Color(0xFF26A17B),
    'usdc' => const Color(0xFF2775CA),
    _ => const Color(0xFF49605E),
  };
}

/// Names the networks that failed, without treating an unconfirmed balance as zero.
String unavailableNetworksMessage(List<String> chainKeys, {bool localTestSolana = false}) {
  const labels = {
    'bitcoin': 'Bitcoin',
    'ethereum': 'Ethereum',
    'solana': 'Solana',
    'bnb-smart-chain': 'BNB Smart Chain',
    'tron': 'Tron',
    'polygon': 'Polygon',
  };
  final localSolana = localTestSolana && chainKeys.contains('solana');
  final names = [
    for (final key in chainKeys)
      if (labels[key] != null && !(localSolana && key == 'solana')) labels[key]!,
  ];
  const tail = 'Last known balances stay visible, and an unconfirmed balance is not shown as zero.';
  final sentences = <String>[];
  if (names.length == 1) {
    sentences.add('${names.single} could not update. $tail');
  } else if (names.length > 1) {
    final list = '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    sentences.add('$list could not update. $tail');
  }
  if (localSolana) {
    sentences.add('Local test Solana is not connected. It has no real monetary value.');
  }
  if (sentences.isEmpty) return 'Some networks could not update. $tail';
  return sentences.join(' ');
}

/// Local geometric marks keyed by asset id and network, not the first letter.
class _AssetMark extends CustomPainter {
  const _AssetMark(this.kind);

  final String kind;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final w = size.width;
    final h = size.height;
    switch (kind) {
      case 'btc':
        paint.color = const Color(0xFFF7931A);
        canvas.drawCircle(Offset(w / 2, h / 2), w / 2, paint);
        _bitcoinSign(canvas, size, Colors.white);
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
      case 'usdt':
        paint.color = const Color(0xFF26A17B);
        canvas.drawCircle(Offset(w / 2, h / 2), w / 2, paint);
        _tetherMark(canvas, size);
      case 'usdc':
        paint.color = const Color(0xFF2775CA);
        canvas.drawCircle(Offset(w / 2, h / 2), w / 2, paint);
        _dollarMark(canvas, size);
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

void _bitcoinSign(Canvas canvas, Size size, Color color) {
  final w = size.width;
  final h = size.height;
  final mark = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.07
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.drawLine(Offset(w * 0.40, h * 0.18), Offset(w * 0.40, h * 0.82), mark);
  canvas.drawLine(Offset(w * 0.24, h * 0.36), Offset(w * 0.74, h * 0.31), mark);
  canvas.drawLine(Offset(w * 0.20, h * 0.66), Offset(w * 0.78, h * 0.60), mark);
  canvas.drawArc(Rect.fromLTWH(w * 0.24, h * 0.20, w * 0.42, h * 0.26), -1.15, 2.5, false, mark);
  canvas.drawArc(Rect.fromLTWH(w * 0.20, h * 0.46, w * 0.50, h * 0.30), -1.1, 2.45, false, mark);
}

void _tetherMark(Canvas canvas, Size size) {
  final w = size.width;
  final h = size.height;
  final mark = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.08
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(Offset(w * 0.28, h * 0.30), Offset(w * 0.72, h * 0.30), mark);
  canvas.drawLine(Offset(w * 0.50, h * 0.30), Offset(w * 0.50, h * 0.74), mark);
  canvas.drawLine(Offset(w * 0.34, h * 0.46), Offset(w * 0.66, h * 0.46), mark);
}

void _dollarMark(Canvas canvas, Size size) {
  final w = size.width;
  final h = size.height;
  final mark = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.08
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(Offset(w * 0.50, h * 0.18), Offset(w * 0.50, h * 0.82), mark);
  canvas.drawArc(
    Rect.fromLTWH(w * 0.28, h * 0.22, w * 0.40, h * 0.26),
    math.pi * 0.15,
    math.pi * 1.15,
    false,
    mark,
  );
  canvas.drawArc(
    Rect.fromLTWH(w * 0.28, h * 0.48, w * 0.40, h * 0.26),
    -math.pi * 0.85,
    math.pi * 1.15,
    false,
    mark,
  );
}

class _NetworkGlyph extends CustomPainter {
  const _NetworkGlyph(this.kind);

  final String kind;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kind == 'sol' || kind == 'bnb' ? const Color(0xFF102022) : Colors.white
      ..style = PaintingStyle.fill;
    final w = size.width;
    final h = size.height;
    switch (kind) {
      case 'btc':
        _bitcoinSign(canvas, size, paint.color);
      case 'eth' || 'bnb':
        final gem = Path()
          ..moveTo(w / 2, 0)
          ..lineTo(w, h / 2)
          ..lineTo(w / 2, h)
          ..lineTo(0, h / 2)
          ..close();
        canvas.drawPath(gem, paint);
      case 'sol':
        for (var i = 0; i < 3; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(0, h * (0.08 + i * 0.32), w, h * 0.16),
              const Radius.circular(1),
            ),
            paint,
          );
        }
      case 'pol':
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
        canvas.drawPath(
          Path()
            ..moveTo(w / 2, 0)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          paint,
        );
      default:
        canvas.drawCircle(Offset(w / 2, h / 2), w * 0.18, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NetworkGlyph oldDelegate) => oldDelegate.kind != kind;
}
