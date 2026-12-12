import 'models.dart';
import 'rpc_endpoints.dart';
import 'solana_json_rpc.dart';
import 'transfer_intent_store.dart';

/// Looks up recorded Solana intents. A failed lookup leaves the stored state
/// unchanged and never builds a replacement transaction.
Future<void> reconcileOpenSolanaIntents({
  SolanaJsonRpcClient? client,
  TransferIntentStore? store,
  String? rpcUrl,
  void Function(List<TransferIntent> intents)? onIntents,
}) async {
  final resolved = store ?? await TransferIntentStore.open();
  final rows = await resolved.all();
  final open = rows.where((intent) {
    if (intent.network != 'solana' || !intent.unresolved) return false;
    final reference = intent.chainReference ?? '';
    return reference.isNotEmpty &&
        !reference.startsWith('preview:') &&
        !reference.startsWith('unknown:');
  }).toList(growable: false);
  if (open.isEmpty) return;

  final urls = rpcUrl == null || rpcUrl.isEmpty
      ? RpcEndpoints.urlsFor(ChainId.solana)
      : [rpcUrl];
  if (urls.isEmpty || urls.first.isEmpty) return;
  final url = urls.first;
  final rpc = client ?? SolanaJsonRpcClient();
  final String connectedGenesis;
  try {
    connectedGenesis = await rpc.getGenesisHash(url);
  } catch (_) {
    return;
  }
  if (connectedGenesis.isEmpty) return;

  for (final intent in open) {
    if (!solanaIntentMatchesConnectedGenesis(intent: intent, connectedGenesis: connectedGenesis)) {
      continue;
    }
    try {
      final statuses = await rpc.getSignatureStatuses(url, [intent.chainReference!]);
      final status = statuses.isEmpty ? null : statuses.first;
      int? height;
      var historyComplete = false;
      if (status == null) {
        final historical = await rpc.getTransaction(url, intent.chainReference!);
        historyComplete = true;
        if (historical != null) {
          final observation = solanaHistoricalObservation(
            transaction: historical,
            signature: intent.chainReference!,
          );
          if (observation == null) continue;
          final next = reconcileSolanaIntent(intent: intent, observation: observation);
          if (next.state != intent.state) await resolved.save(next);
          continue;
        }
        height = await rpc.getBlockHeight(url);
      }
      if (status != null && !status.containsKey('err')) continue;
      final next = reconcileSolanaIntent(
        intent: intent,
        observation: SolanaChainObservation(
          found: status != null,
          confirmationStatus: status?['confirmationStatus'] as String?,
          err: status?.containsKey('err') == true ? status!['err'] : null,
          currentBlockHeight: height,
          historyComplete: historyComplete,
        ),
      );
      if (next.state != intent.state) {
        await resolved.save(next);
      }
    } catch (_) {
      // Keep the recorded state. A failed lookup is not a new outcome.
    }
  }
  if (onIntents != null) onIntents(await resolved.all());
}

/// A historical receipt confirms only when it names this signature, has a
/// slot, and explicitly includes an error field. A missing error field is
/// incomplete and must not be treated as success. A present error fails the
/// transfer instead of confirming it.
SolanaChainObservation? solanaHistoricalObservation({
  required Map<String, dynamic> transaction,
  required String signature,
}) {
  final expected = signature.trim();
  if (expected.isEmpty) return null;
  final meta = transaction['meta'];
  if (meta is! Map || !meta.containsKey('err')) return null;
  final slot = transaction['slot'];
  if (slot is! num) return null;
  final body = transaction['transaction'];
  if (body is! Map) return null;
  final signatures = body['signatures'];
  if (signatures is! List || signatures.isEmpty || signatures.first != expected) return null;
  final err = meta['err'];
  if (err != null) {
    return SolanaChainObservation(
      found: true,
      err: err,
      historyComplete: true,
    );
  }
  return const SolanaChainObservation(
    found: true,
    confirmationStatus: 'confirmed',
    historyComplete: true,
  );
}

/// A lookup is allowed only when the stored identity is the connected genesis.
bool solanaIntentMatchesConnectedGenesis({
  required TransferIntent intent,
  required String connectedGenesis,
}) {
  final stored = intent.networkIdentity?.trim() ?? '';
  if (stored.isEmpty || connectedGenesis.trim().isEmpty) return false;
  return stored == connectedGenesis.trim();
}
