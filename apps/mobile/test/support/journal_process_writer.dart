import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Writes one sealed journal file and exits. The parent process reopens it.
Future<void> main(List<String> args) async {
  final directory = Directory(args.single);
  final body = jsonEncode({
    'intentId': 'process-intent',
    'walletAddress': '0x9858effd232b4033e47d90003d41ec34ecaeda94',
    'network': 'ethereum',
    'asset': 'ETH',
    'destination': '0x70997970c51812dc3a010c7d01b50e0d17dc79c8',
    'amountMinor': '1',
    'feeMinor': null,
    'feeLive': false,
    'state': 'submitted',
    'chainReference': '0x${'ab' * 32}',
    'lastValidBlockHeight': null,
    'recentBlockhash': null,
    'networkIdentity': 'chain:31337',
    'sequence': 3,
    'revision': 1,
    'updatedAt': '2026-12-12T00:00:00.000Z',
    'preview': false,
  });
  final sealed = jsonEncode({
    'checksum': sha256.convert(utf8.encode(body)).toString(),
    'body': body,
  });
  final file = File(
    '${directory.path}${Platform.pathSeparator}auvora_transfer_intent_v2_process-intent.json',
  );
  await file.writeAsString(sealed, flush: true);
}
