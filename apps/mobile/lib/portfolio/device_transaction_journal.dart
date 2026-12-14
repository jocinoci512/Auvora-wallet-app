import 'dart:convert';

import 'models.dart';

/// One device-originated transfer, scoped to the wallet that signed it.
class DeviceTxRecord {
  const DeviceTxRecord({
    required this.walletId,
    required this.chainIdentity,
    required this.tx,
    this.tokenContract,
  });

  final String walletId;
  final String chainIdentity;
  final String? tokenContract;
  final PortfolioTx tx;

  Map<String, Object?> toJson() => {
        'walletId': walletId,
        'chainIdentity': chainIdentity,
        'tokenContract': tokenContract,
        'tx': _txToJson(tx),
      };

  static DeviceTxRecord fromJson(Map<String, Object?> json) {
    return DeviceTxRecord(
      walletId: json['walletId'] as String? ?? '',
      chainIdentity: json['chainIdentity'] as String? ?? '',
      tokenContract: json['tokenContract'] as String?,
      tx: _txFromJson(Map<String, Object?>.from(json['tx'] as Map)),
    );
  }
}

/// Persistent transfer records. The portfolio snapshot is a view, not the source.
class DeviceTransactionJournal {
  DeviceTransactionJournal({Map<String, DeviceTxRecord>? records})
      : _records = Map<String, DeviceTxRecord>.from(records ?? const {});

  final Map<String, DeviceTxRecord> _records;

  Iterable<DeviceTxRecord> get records => _records.values;

  void remember(DeviceTxRecord record) {
    final hash = record.tx.hash.trim().toLowerCase();
    if (hash.isNotEmpty && !hash.startsWith('preview')) {
      String? existingKey;
      for (final entry in _records.entries) {
        final sameWallet = entry.value.walletId == record.walletId;
        final sameNetwork = entry.value.tx.network == record.tx.network;
        final sameHash = entry.value.tx.hash.trim().toLowerCase() == hash;
        if (sameWallet && sameNetwork && sameHash) {
          existingKey = entry.key;
          break;
        }
      }
      if (existingKey != null && existingKey != record.tx.id) {
        _records.remove(existingKey);
      }
    }
    _records[record.tx.id] = record;
  }

  /// Visible only when [ownerAddresses] contains the sender or recipient.
  PortfolioTx? findById(String id, {required Set<String> ownerAddresses}) {
    final record = _records[id];
    if (record == null || !_owned(record.tx, ownerAddresses)) return null;
    return record.tx;
  }

  List<PortfolioTx> visibleTo(Set<String> ownerAddresses) {
    return [
      for (final record in _records.values)
        if (_owned(record.tx, ownerAddresses)) record.tx,
    ];
  }

  String encode() => jsonEncode([for (final record in _records.values) record.toJson()]);

  void replaceFromEncoded(String? raw) {
    _records.clear();
    if (raw == null || raw.isEmpty) return;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return;
    for (final item in decoded) {
      if (item is! Map) continue;
      remember(DeviceTxRecord.fromJson(Map<String, Object?>.from(item)));
    }
  }

  /// Records already verified on the isolated chains for the disposable QA wallet.
  void recoverKnownEvidence(Set<String> ownerAddresses) {
    for (final record in knownIsolatedReceipts) {
      if (_owned(record.tx, ownerAddresses)) remember(record);
    }
  }

  static bool _owned(PortfolioTx tx, Set<String> ownerAddresses) {
    if (ownerAddresses.isEmpty) return false;
    bool matches(String value) {
      final needle = value.trim().toLowerCase();
      if (needle.isEmpty) return false;
      return ownerAddresses.any((owner) => owner.trim().toLowerCase() == needle);
    }

    return matches(tx.from) || matches(tx.to);
  }
}

final DateTime _recoveredAt = DateTime.utc(2026, 12, 13, 23, 30);

/// Confirmed isolated receipts. Not shown unless the active wallet owns an address.
final List<DeviceTxRecord> knownIsolatedReceipts = [
  DeviceTxRecord(
    walletId: 'disposable-qa',
    chainIdentity: 'chain:31337',
    tx: PortfolioTx(
      id: 'recovered:0x5e844454fb534c78bcced590d4b419ea740d0b621dda428a28aba2b670232bc8',
      type: TxType.send,
      status: TxStatus.completed,
      network: AssetNetwork.ethereum,
      assetTicker: 'ETH',
      amount: 0.001,
      amountUsd: 0,
      timestamp: _recoveredAt,
      from: '0x9858effd232b4033e47d90003d41ec34ecaeda94',
      to: '0x70997970c51812dc3a010c7d01b50e0d17dc79c8',
      hash: '0x5e844454fb534c78bcced590d4b419ea740d0b621dda428a28aba2b670232bc8',
      blockNumber: 23906,
      confirmedAt: _recoveredAt,
      note: 'Recovered from the isolated Ethereum receipt. Not sent again.',
    ),
  ),
  DeviceTxRecord(
    walletId: 'disposable-qa',
    chainIdentity: 'chain:97',
    tx: PortfolioTx(
      id: 'recovered:0x2f295f47d121d1a3b73ee598101996a64dcc29b0b2742578677d570209433441',
      type: TxType.send,
      status: TxStatus.completed,
      network: AssetNetwork.bnbSmartChain,
      assetTicker: 'BNB',
      amount: 0.001,
      amountUsd: 0,
      timestamp: _recoveredAt,
      from: '0x9858effd232b4033e47d90003d41ec34ecaeda94',
      to: '0x70997970c51812dc3a010c7d01b50e0d17dc79c8',
      hash: '0x2f295f47d121d1a3b73ee598101996a64dcc29b0b2742578677d570209433441',
      fee: 0.00002100000147,
      feeAsset: 'BNB',
      confirmedAt: _recoveredAt,
      note: 'Recovered from the isolated BNB receipt. Not sent again.',
    ),
  ),
  DeviceTxRecord(
    walletId: 'disposable-qa',
    chainIdentity: 'chain:80002',
    tx: PortfolioTx(
      id: 'recovered:0x9c3b5f53bee196488e536543e3e143ff9345f6d57de0f28efe61d74815cf754f',
      type: TxType.send,
      status: TxStatus.completed,
      network: AssetNetwork.polygon,
      assetTicker: 'POL',
      amount: 0.001,
      amountUsd: 0,
      timestamp: _recoveredAt,
      from: '0x9858effd232b4033e47d90003d41ec34ecaeda94',
      to: '0x70997970c51812dc3a010c7d01b50e0d17dc79c8',
      hash: '0x9c3b5f53bee196488e536543e3e143ff9345f6d57de0f28efe61d74815cf754f',
      fee: 0.00002100000147,
      feeAsset: 'POL',
      blockNumber: 2339,
      confirmedAt: _recoveredAt,
      note: 'Recovered from the isolated Polygon receipt. Not sent again.',
    ),
  ),
];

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
