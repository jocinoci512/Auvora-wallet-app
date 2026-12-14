import 'dart:convert';

import 'models.dart';

/// One device-originated transfer, scoped to the wallet and account that signed it.
class DeviceTxRecord {
  const DeviceTxRecord({
    required this.walletId,
    required this.accountId,
    required this.chainIdentity,
    required this.tx,
    this.tokenContract,
    this.outputIdentity,
  });

  final String walletId;
  final String accountId;
  final String chainIdentity;
  final String? tokenContract;

  /// Log index or Bitcoin output index when the transfer is one part of a transaction.
  final String? outputIdentity;
  final PortfolioTx tx;

  Map<String, Object?> toJson() => {
        'walletId': walletId,
        'accountId': accountId,
        'chainIdentity': chainIdentity,
        'tokenContract': tokenContract,
        'outputIdentity': outputIdentity,
        'tx': _txToJson(tx),
      };

  static DeviceTxRecord fromJson(Map<String, Object?> json) {
    return DeviceTxRecord(
      walletId: json['walletId'] as String? ?? '',
      accountId: json['accountId'] as String? ?? '',
      chainIdentity: json['chainIdentity'] as String? ?? '',
      tokenContract: json['tokenContract'] as String?,
      outputIdentity: json['outputIdentity'] as String?,
      tx: _txFromJson(Map<String, Object?>.from(json['tx'] as Map)),
    );
  }
}

/// EVM addresses are case-insensitive. Bitcoin, Tron, and Solana addresses are not.
String normalizeTxAddress(AssetNetwork network, String address) {
  final value = address.trim();
  switch (network) {
    case AssetNetwork.ethereum:
    case AssetNetwork.bnbSmartChain:
    case AssetNetwork.polygon:
      return value.toLowerCase();
    case AssetNetwork.bitcoin:
    case AssetNetwork.tron:
    case AssetNetwork.solana:
      return value;
  }
}

/// Persistent transfer records. The portfolio snapshot is a view, not the source.
class DeviceTransactionJournal {
  DeviceTransactionJournal({Map<String, DeviceTxRecord>? records})
      : _records = Map<String, DeviceTxRecord>.from(records ?? const {});

  final Map<String, DeviceTxRecord> _records;
  final Map<String, String> _aliases = {};

  Iterable<DeviceTxRecord> get records => _records.values;

  /// Keeps the first transaction id so an already opened details link still resolves.
  void remember(DeviceTxRecord record) {
    final existingKey = _sameTransferKey(record);
    if (existingKey == null) {
      _records[record.tx.id] = record;
      return;
    }
    final existing = _records[existingKey]!;
    _records[existingKey] = _merge(existing, record);
    if (record.tx.id != existingKey) {
      _aliases[record.tx.id] = existingKey;
    }
  }

  /// Visible only when [ownerAddresses] contains the sender or recipient.
  PortfolioTx? findById(String id, {required Set<String> ownerAddresses}) {
    final record = _records[_aliases[id] ?? id];
    if (record == null || !owns(record.tx, ownerAddresses)) return null;
    return record.tx;
  }

  List<PortfolioTx> visibleTo(Set<String> ownerAddresses) {
    return [
      for (final record in _records.values)
        if (owns(record.tx, ownerAddresses)) record.tx,
    ];
  }

  String encode() => jsonEncode({
        'records': [for (final record in _records.values) record.toJson()],
        'aliases': _aliases,
      });

  void replaceFromEncoded(String? raw) {
    _records.clear();
    _aliases.clear();
    if (raw == null || raw.isEmpty) return;
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      for (final item in decoded) {
        if (item is! Map) continue;
        remember(DeviceTxRecord.fromJson(Map<String, Object?>.from(item)));
      }
      return;
    }
    if (decoded is! Map) return;
    final records = decoded['records'];
    if (records is List) {
      for (final item in records) {
        if (item is! Map) continue;
        final record = DeviceTxRecord.fromJson(Map<String, Object?>.from(item));
        _records[record.tx.id] = record;
      }
    }
    final aliases = decoded['aliases'];
    if (aliases is Map) {
      for (final entry in aliases.entries) {
        _aliases[entry.key.toString()] = entry.value.toString();
      }
    }
  }

  bool owns(PortfolioTx tx, Set<String> ownerAddresses) {
    if (ownerAddresses.isEmpty) return false;
    bool matches(String value) {
      final needle = normalizeTxAddress(tx.network, value);
      if (needle.isEmpty) return false;
      return ownerAddresses.any(
        (owner) => normalizeTxAddress(tx.network, owner) == needle,
      );
    }

    return matches(tx.from) || matches(tx.to);
  }

  String? _sameTransferKey(DeviceTxRecord record) {
    final hash = record.tx.hash.trim().toLowerCase();
    if (hash.isEmpty || hash.startsWith('preview')) return null;
    for (final entry in _records.entries) {
      final sameWallet = entry.value.walletId.isEmpty ||
          record.walletId.isEmpty ||
          entry.value.walletId == record.walletId;
      final sameNetwork = entry.value.tx.network == record.tx.network;
      final sameHash = entry.value.tx.hash.trim().toLowerCase() == hash;
      final sameOutput = entry.value.outputIdentity == record.outputIdentity;
      final sameToken = (entry.value.tokenContract ?? '').toLowerCase() ==
          (record.tokenContract ?? '').toLowerCase();
      if (sameWallet && sameNetwork && sameHash && sameOutput && sameToken) {
        return entry.key;
      }
    }
    return null;
  }

  DeviceTxRecord _merge(DeviceTxRecord existing, DeviceTxRecord incoming) {
    final current = existing.tx;
    final next = incoming.tx;
    final currentConfirmed = current.confirmedAt != null || current.blockNumber != null;
    final incomingConfirmed = next.confirmedAt != null || next.blockNumber != null;
    if (currentConfirmed && !incomingConfirmed) return existing;
    return DeviceTxRecord(
      walletId: existing.walletId,
      accountId: existing.accountId.isNotEmpty ? existing.accountId : incoming.accountId,
      chainIdentity: existing.chainIdentity.isNotEmpty
          ? existing.chainIdentity
          : incoming.chainIdentity,
      tokenContract: existing.tokenContract ?? incoming.tokenContract,
      outputIdentity: existing.outputIdentity ?? incoming.outputIdentity,
      tx: current.copyWith(
        status: incomingConfirmed ? next.status : current.status,
        fee: current.fee ?? next.fee,
        feeAsset: current.feeAsset ?? next.feeAsset,
        blockNumber: current.blockNumber ?? next.blockNumber,
        confirmedAt: current.confirmedAt ?? next.confirmedAt,
        note: current.note ?? next.note,
      ),
    );
  }
}

Map<String, Object?> _txToJson(PortfolioTx tx) => {
      'id': tx.id,
      'type': tx.type.name,
      'status': tx.status.name,
      'network': tx.network.name,
      'assetTicker': tx.assetTicker,
      'amount': tx.amount,
      'amountUsd': tx.amountUsd,
      'timestamp': tx.timestamp.toIso8601String(),
      'from': tx.from,
      'to': tx.to,
      'hash': tx.hash,
      'fee': tx.fee,
      'feeAsset': tx.feeAsset,
      'note': tx.note,
      'blockNumber': tx.blockNumber,
      'confirmedAt': tx.confirmedAt?.toIso8601String(),
    };

PortfolioTx _txFromJson(Map<String, Object?> json) {
  return PortfolioTx(
    id: json['id'] as String,
    type: TxType.values.byName(json['type'] as String),
    status: TxStatus.values.byName(json['status'] as String),
    network: AssetNetwork.values.byName(json['network'] as String),
    assetTicker: json['assetTicker'] as String,
    amount: (json['amount'] as num).toDouble(),
    amountUsd: (json['amountUsd'] as num?)?.toDouble() ?? 0,
    timestamp: DateTime.parse(json['timestamp'] as String),
    from: json['from'] as String,
    to: json['to'] as String,
    hash: json['hash'] as String,
    fee: (json['fee'] as num?)?.toDouble(),
    feeAsset: json['feeAsset'] as String?,
    note: json['note'] as String?,
    blockNumber: (json['blockNumber'] as num?)?.toInt(),
    confirmedAt: json['confirmedAt'] == null
        ? null
        : DateTime.parse(json['confirmedAt'] as String),
  );
}
