import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../portfolio/models.dart';

/// Durable transfer intent. It never contains a recovery phrase, key, or signed payload.
enum TransferIntentState {
  draft,
  preview,
  signed,
  submitting,
  submitted,
  pending,
  confirmed,
  failed,
  expired,
  unknown,
}

class TransferIntent {
  const TransferIntent({
    required this.intentId,
    required this.walletAddress,
    required this.network,
    required this.asset,
    required this.destination,
    required this.amountMinor,
    required this.state,
    required this.updatedAt,
    this.feeMinor,
    this.feeLive = false,
    this.chainReference,
    this.lastValidBlockHeight,
    this.preview = false,
  });

  final String intentId;
  final String walletAddress;
  final String network;
  final String asset;
  final String destination;
  final String amountMinor;
  final String? feeMinor;
  final bool feeLive;
  final TransferIntentState state;
  final String? chainReference;
  final int? lastValidBlockHeight;
  final DateTime updatedAt;
  final bool preview;

  /// The same authorized intent must not be broadcast again.
  bool get blocksAnotherBroadcast => state != TransferIntentState.draft;

  bool get unresolved =>
      state == TransferIntentState.signed ||
      state == TransferIntentState.submitting ||
      state == TransferIntentState.submitted ||
      state == TransferIntentState.pending ||
      state == TransferIntentState.unknown;

  TransferIntent copyWith({
    TransferIntentState? state,
    String? chainReference,
    int? lastValidBlockHeight,
    bool? preview,
    String? feeMinor,
    bool? feeLive,
    DateTime? updatedAt,
  }) {
    return TransferIntent(
      intentId: intentId,
      walletAddress: walletAddress,
      network: network,
      asset: asset,
      destination: destination,
      amountMinor: amountMinor,
      feeMinor: feeMinor ?? this.feeMinor,
      feeLive: feeLive ?? this.feeLive,
      state: state ?? this.state,
      chainReference: chainReference ?? this.chainReference,
      lastValidBlockHeight: lastValidBlockHeight ?? this.lastValidBlockHeight,
      updatedAt: updatedAt ?? this.updatedAt,
      preview: preview ?? this.preview,
    );
  }

  Map<String, Object?> toJson() => {
        'intentId': intentId,
        'walletAddress': walletAddress,
        'network': network,
        'asset': asset,
        'destination': destination,
        'amountMinor': amountMinor,
        'feeMinor': feeMinor,
        'feeLive': feeLive,
        'state': state.name,
        'chainReference': chainReference,
        'lastValidBlockHeight': lastValidBlockHeight,
        'updatedAt': updatedAt.toIso8601String(),
        'preview': preview,
      };

  factory TransferIntent.fromJson(Map<String, Object?> json) {
    return TransferIntent(
      intentId: json['intentId'] as String? ?? '',
      walletAddress: json['walletAddress'] as String? ?? '',
      network: json['network'] as String? ?? '',
      asset: json['asset'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      amountMinor: json['amountMinor'] as String? ?? '',
      feeMinor: json['feeMinor'] as String?,
      feeLive: json['feeLive'] == true,
      state: TransferIntentState.values.firstWhere(
        (value) => value.name == json['state'],
        orElse: () => TransferIntentState.unknown,
      ),
      chainReference: json['chainReference'] as String?,
      lastValidBlockHeight: (json['lastValidBlockHeight'] as num?)?.toInt(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      preview: json['preview'] == true,
    );
  }
}

class TransferIntentIds {
  static final Random _random = Random.secure();

  static String create() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

/// Thrown when the intent record cannot be saved. Nothing should be broadcast.
class TransferIntentPersistenceException implements Exception {
  TransferIntentPersistenceException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class IntentKeyValue {
  String? getString(String key);
  Future<bool> setString(String key, String value);
}

class MemoryIntentKeyValue implements IntentKeyValue {
  final Map<String, String> values = {};
  bool failWrites = false;

  @override
  String? getString(String key) => values[key];

  @override
  Future<bool> setString(String key, String value) async {
    if (failWrites) return false;
    values[key] = value;
    return true;
  }
}

class SharedPreferencesIntentKeyValue implements IntentKeyValue {
  SharedPreferencesIntentKeyValue(this._prefs);
  final SharedPreferences _prefs;

  @override
  String? getString(String key) => _prefs.getString(key);

  @override
  Future<bool> setString(String key, String value) => _prefs.setString(key, value);
}

/// One JSON document. A failed write leaves the previous document in place.
class TransferIntentStore {
  TransferIntentStore(this._store);

  static const storageKey = 'auvora_transfer_intents_v1';

  final IntentKeyValue _store;

  static Future<TransferIntentStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    return TransferIntentStore(SharedPreferencesIntentKeyValue(prefs));
  }

  Future<TransferIntent?> read(String intentId) async {
    final all = _readAll();
    return all[intentId];
  }

  Future<List<TransferIntent>> all() async => _readAll().values.toList();

  Future<TransferIntent> save(TransferIntent intent) async {
    if (intent.intentId.isEmpty) {
      throw TransferIntentPersistenceException('A transfer record needs an identifier. Nothing was signed.');
    }
    final all = _readAll();
    all[intent.intentId] = intent;
    final wrote = await _store.setString(
      storageKey,
      jsonEncode({for (final entry in all.entries) entry.key: entry.value.toJson()}),
    );
    if (!wrote) {
      throw TransferIntentPersistenceException(
        'The transfer record could not be saved. Nothing was signed.',
      );
    }
    return intent;
  }

  Map<String, TransferIntent> _readAll() {
    final raw = _store.getString(storageKey);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    final out = <String, TransferIntent>{};
    for (final entry in decoded.entries) {
      final value = entry.value;
      if (value is Map) {
        final intent = TransferIntent.fromJson(Map<String, Object?>.from(value));
        if (intent.intentId.isNotEmpty) out[intent.intentId] = intent;
      }
    }
    return out;
  }
}

/// Public signature from a Solana wire transaction. The signed bytes are not stored.
String? solanaSignatureFromWire(String base64Transaction) {
  try {
    final bytes = base64Decode(base64Transaction);
    if (bytes.length < 65 || bytes[0] != 1) return null;
    return _base58(bytes.sublist(1, 65));
  } catch (_) {
    return null;
  }
}

String _base58(List<int> bytes) {
  const alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  final out = StringBuffer();
  while (value > BigInt.zero) {
    final div = value ~/ BigInt.from(58);
    final mod = (value % BigInt.from(58)).toInt();
    out.write(alphabet[mod]);
    value = div;
  }
  for (final byte in bytes) {
    if (byte != 0) break;
    out.write('1');
  }
  return out.toString().split('').reversed.join();
}

class SolanaChainObservation {
  const SolanaChainObservation({
    required this.found,
    this.confirmationStatus,
    this.err,
    this.currentBlockHeight,
  });

  final bool found;
  final String? confirmationStatus;
  final Object? err;
  final int? currentBlockHeight;
}

/// Does not build or send a replacement transaction.
TransferIntent reconcileSolanaIntent({
  required TransferIntent intent,
  required SolanaChainObservation? observation,
}) {
  if (intent.preview || intent.state == TransferIntentState.preview) return intent;
  if (observation == null) {
    return intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now());
  }
  final reference = intent.chainReference ?? '';
  if (reference.isEmpty || reference.startsWith('preview:') || reference.startsWith('unknown:')) {
    return intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now());
  }
  if (observation.err != null) {
    return intent.copyWith(state: TransferIntentState.failed, updatedAt: DateTime.now());
  }
  final status = observation.confirmationStatus;
  if (status == 'confirmed' || status == 'finalized') {
    return intent.copyWith(state: TransferIntentState.confirmed, updatedAt: DateTime.now());
  }
  if (status == 'processed') {
    return intent.copyWith(state: TransferIntentState.pending, updatedAt: DateTime.now());
  }
  if (!observation.found) {
    final height = observation.currentBlockHeight;
    final expiry = intent.lastValidBlockHeight;
    if (height != null && expiry != null && height > expiry) {
      return intent.copyWith(state: TransferIntentState.expired, updatedAt: DateTime.now());
    }
    return intent.copyWith(state: TransferIntentState.unknown, updatedAt: DateTime.now());
  }
  return intent.copyWith(state: TransferIntentState.pending, updatedAt: DateTime.now());
}

TxStatus txStatusForIntent(TransferIntent intent) {
  return switch (intent.state) {
    TransferIntentState.preview => TxStatus.preview,
    TransferIntentState.confirmed => TxStatus.completed,
    TransferIntentState.failed => TxStatus.failed,
    TransferIntentState.expired => TxStatus.expired,
    TransferIntentState.unknown => TxStatus.unknown,
    TransferIntentState.pending ||
    TransferIntentState.submitted ||
    TransferIntentState.submitting ||
    TransferIntentState.signed ||
    TransferIntentState.draft =>
      TxStatus.pending,
  };
}
