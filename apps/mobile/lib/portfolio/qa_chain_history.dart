import 'dart:convert';

import 'package:http/http.dart' as http;

import '../release/auvora_qa_local_evm.dart';
import '../release/qa_app_identity.dart';
import 'device_transaction_journal.dart';
import 'models.dart';

/// Reads isolated Anvil history for the active QA wallet.
///
/// Production builds never call this. Amounts, fees, and timestamps come from
/// the node. Nothing is invented when a field is missing.
/// A missing block keeps the previous checkpoint. A later gap stops above it.
int? floorAfterUnreadHeight({
  required int frontier,
  required int unreadHeight,
  required int? previousFloor,
}) {
  if (unreadHeight >= frontier) return previousFloor;
  return unreadHeight + 1;
}

/// Hashes already broadcast on the isolated QA chains. Amounts and fees are read
/// from the node. A missing receipt produces no record.
const List<({int chainId, String hash})> qaKnownTransferHashes = [
  (chainId: 31337, hash: '0x5e844454fb534c78bcced590d4b419ea740d0b621dda428a28aba2b670232bc8'),
  (chainId: 97, hash: '0x2f295f47d121d1a3b73ee598101996a64dcc29b0b2742578677d570209433441'),
  (chainId: 80002, hash: '0x9c3b5f53bee196488e536543e3e143ff9345f6d57de0f28efe61d74815cf754f'),
];

abstract final class QaChainHistory {
  /// One background batch. Balance refresh does not wait for this.
  static const int blocksPerBatch = 16;

  /// Loads previously broadcast QA transfers by hash. Does not scan blocks.
  static Future<List<DeviceTxRecord>> receiptsForKnownHashes({
    required Set<String> ownerAddresses,
    http.Client? client,
  }) async {
    if (!QaAppIdentity.isQaApp || !AuvoraQaLocalEvm.isActive || ownerAddresses.isEmpty) {
      return const [];
    }
    final httpClient = client ?? http.Client();
    final close = client == null;
    try {
      final records = <DeviceTxRecord>[];
      for (final item in qaKnownTransferHashes) {
        final network = _networkForChain(item.chainId);
        final rpc = network == null ? null : AuvoraQaLocalEvm.rpcUrlFor(network);
        if (network == null || rpc == null) continue;
        final record = await _receipt(
          client: httpClient,
          rpcUrl: rpc,
          chainId: item.chainId,
          network: network,
          hash: item.hash,
          owners: ownerAddresses,
        );
        if (record != null) records.add(record);
      }
      return records;
    } finally {
      if (close) httpClient.close();
    }
  }

  static AssetNetwork? _networkForChain(int chainId) {
    for (final network in const [
      AssetNetwork.ethereum,
      AssetNetwork.bnbSmartChain,
      AssetNetwork.polygon,
    ]) {
      if (AuvoraQaLocalEvm.chainIdFor(network) == chainId) return network;
    }
    return null;
  }

  static Future<DeviceTxRecord?> _receipt({
    required http.Client client,
    required String rpcUrl,
    required int chainId,
    required AssetNetwork network,
    required String hash,
    required Set<String> owners,
  }) async {
    final tx = await _rpc(client, rpcUrl, 'eth_getTransactionByHash', [hash]);
    final receipt = await _rpc(client, rpcUrl, 'eth_getTransactionReceipt', [hash]);
    if (tx is! Map || receipt is! Map) return null;
    final from = tx['from']?.toString() ?? '';
    final to = tx['to']?.toString() ?? '';
    final outgoing = owners.any((owner) => _same(network, owner, from));
    final incoming = owners.any((owner) => _same(network, owner, to));
    if (!outgoing && !incoming) return null;
    final blockHex = receipt['blockNumber']?.toString();
    final block = await _rpc(client, rpcUrl, 'eth_getBlockByNumber', [blockHex, false]);
    if (block is! Map) return null;
    final stamp = _timestamp(block['timestamp']);
    final blockNumber = int.tryParse((blockHex ?? '').replaceFirst('0x', ''), radix: 16);
    final gasUsed = _hex(receipt['gasUsed']);
    final gasPrice = _hex(receipt['effectiveGasPrice']) ?? _hex(tx['gasPrice']);
    final value = _hex(tx['value']);
    if (stamp == null || blockNumber == null || gasUsed == null || gasPrice == null || value == null) {
      return null;
    }
    final success = receipt['status']?.toString().toLowerCase() == '0x1';
    return DeviceTxRecord(
      walletId: '',
      accountId: '',
      chainIdentity: 'chain:$chainId',
      tx: PortfolioTx(
        id: 'chain:$chainId:$hash',
        type: outgoing ? TxType.send : TxType.receive,
        status: success ? TxStatus.completed : TxStatus.failed,
        network: network,
        assetTicker: AuvoraQaLocalEvm.nativeAssetFor(network),
        amount: value.toDouble() / 1e18,
        amountUsd: 0,
        timestamp: stamp,
        from: from,
        to: to,
        hash: hash,
        fee: (gasUsed * gasPrice).toDouble() / 1e18,
        feeAsset: AuvoraQaLocalEvm.nativeAssetFor(network),
        blockNumber: blockNumber,
        confirmedAt: success ? stamp : null,
        note: outgoing && incoming ? 'Self transfer' : null,
      ),
    );
  }

  static Future<List<DeviceTxRecord>> recentTransfers({
    required Set<String> ownerAddresses,
    Map<int, int> floors = const {},
    Map<int, int>? nextFloors,
    int? onlyChainId,
    http.Client? client,
  }) async {
    if (!QaAppIdentity.isQaApp || !AuvoraQaLocalEvm.isActive || ownerAddresses.isEmpty) {
      return const [];
    }
    final httpClient = client ?? http.Client();
    final close = client == null;
    try {
      final records = <DeviceTxRecord>[];
      for (final network in const [
        AssetNetwork.ethereum,
        AssetNetwork.bnbSmartChain,
        AssetNetwork.polygon,
      ]) {
        final rpc = AuvoraQaLocalEvm.rpcUrlFor(network);
        final chainId = AuvoraQaLocalEvm.chainIdFor(network);
        if (rpc == null || chainId == null) continue;
        if (onlyChainId != null && chainId != onlyChainId) continue;
        final scanned = await _scan(
          client: httpClient,
          rpcUrl: rpc,
          chainId: chainId,
          network: network,
          owners: ownerAddresses,
          floor: floors[chainId],
        );
        records.addAll(scanned.records);
        if (scanned.floor != null) nextFloors?[chainId] = scanned.floor!;
      }
      return records;
    } finally {
      if (close) httpClient.close();
    }
  }

  static Future<({List<DeviceTxRecord> records, int? floor})> _scan({
    required http.Client client,
    required String rpcUrl,
    required int chainId,
    required AssetNetwork network,
    required Set<String> owners,
    required int? floor,
  }) async {
    final headHex = await _rpc(client, rpcUrl, 'eth_blockNumber', const []);
    if (headHex is! String) return (records: <DeviceTxRecord>[], floor: floor);
    final head = int.tryParse(headHex.replaceFirst('0x', ''), radix: 16) ?? 0;
    final frontier = floor == null ? head : floor - 1;
    if (frontier < 0) return (records: <DeviceTxRecord>[], floor: 0);
    final start = frontier - blocksPerBatch + 1 < 0 ? 0 : frontier - blocksPerBatch + 1;
    final found = <DeviceTxRecord>[];
    for (var height = frontier; height >= start; height--) {
      final block = await _rpc(client, rpcUrl, 'eth_getBlockByNumber', [
        '0x${height.toRadixString(16)}',
        true,
      ]);
      if (block is! Map) {
        return (
          records: found,
          floor: floorAfterUnreadHeight(
            frontier: frontier,
            unreadHeight: height,
            previousFloor: floor,
          ),
        );
      }
      final stamp = _timestamp(block['timestamp']);
      final txs = block['transactions'];
      if (txs is! List) continue;
      for (final item in txs) {
        if (item is! Map) continue;
        final from = item['from']?.toString() ?? '';
        final to = item['to']?.toString() ?? '';
        if (!owners.any((owner) => _same(network, owner, from) || _same(network, owner, to))) {
          continue;
        }
        final hash = item['hash']?.toString() ?? '';
        if (!RegExp(r'^0x[0-9a-fA-F]{64}$').hasMatch(hash)) continue;
        final receipt = await _rpc(client, rpcUrl, 'eth_getTransactionReceipt', [hash]);
        if (receipt is! Map || stamp == null) continue;
        final blockNumber = int.tryParse(
          (receipt['blockNumber'] ?? '').toString().replaceFirst('0x', ''),
          radix: 16,
        );
        final gasUsed = _hex(receipt['gasUsed']);
        final gasPrice = _hex(receipt['effectiveGasPrice']) ?? _hex(item['gasPrice']);
        final success = receipt['status']?.toString().toLowerCase() == '0x1';
        if (blockNumber == null || gasUsed == null || gasPrice == null) continue;
        final value = _hex(item['value']);
        if (value == null) continue;
        final outgoing = owners.any((owner) => _same(network, owner, from));
        final incoming = owners.any((owner) => _same(network, owner, to));
        found.add(
          DeviceTxRecord(
            walletId: '',
            accountId: '',
            chainIdentity: 'chain:$chainId',
            tx: PortfolioTx(
              id: 'chain:$chainId:$hash',
              type: outgoing ? TxType.send : TxType.receive,
              note: outgoing && incoming ? 'Self transfer' : null,
              status: success ? TxStatus.completed : TxStatus.failed,
              network: network,
              assetTicker: AuvoraQaLocalEvm.nativeAssetFor(network),
              amount: value.toDouble() / 1e18,
              amountUsd: 0,
              timestamp: stamp,
              from: from,
              to: to,
              hash: hash,
              fee: (gasUsed * gasPrice).toDouble() / 1e18,
              feeAsset: AuvoraQaLocalEvm.nativeAssetFor(network),
              blockNumber: blockNumber,
              confirmedAt: success ? stamp : null,
            ),
          ),
        );
      }
    }
    return (records: found, floor: start);
  }

  static bool _same(AssetNetwork network, String left, String right) =>
      normalizeTxAddress(network, left) == normalizeTxAddress(network, right);

  static DateTime? _timestamp(Object? value) {
    final seconds = _hex(value);
    if (seconds == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000, isUtc: true);
  }

  static BigInt? _hex(Object? value) {
    final text = value?.toString() ?? '';
    if (!text.startsWith('0x')) return null;
    return BigInt.tryParse(text.substring(2), radix: 16);
  }

  static Future<Object?> _rpc(
    http.Client client,
    String url,
    String method,
    List<Object?> params,
  ) async {
    try {
      final response = await client
          .post(
            Uri.parse(url),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params}),
          )
          .timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      return decoded['result'];
    } catch (_) {
      return null;
    }
  }
}
