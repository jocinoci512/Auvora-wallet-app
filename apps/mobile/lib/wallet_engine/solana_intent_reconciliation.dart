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

  for (final intent in open) {
    try {
      final statuses = await rpc.getSignatureStatuses(url, [intent.chainReference!]);
      final status = statuses.isEmpty ? null : statuses.first;
      int? height;
      if (status == null) {
        height = await rpc.getBlockHeight(url);
      }
      final next = reconcileSolanaIntent(
        intent: intent,
        observation: SolanaChainObservation(
          found: status != null,
          confirmationStatus: status?['confirmationStatus'] as String?,
          err: status?['err'],
          currentBlockHeight: height,
        ),
      );
      if (next.state != intent.state) {
        await resolved.save(next);
      }
    } catch (_) {
      // Keep the recorded state. A failed lookup is not a new outcome.
    }
  }
}
