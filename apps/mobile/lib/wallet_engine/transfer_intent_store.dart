import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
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
    this.recentBlockhash,
    this.networkIdentity,
    this.blockchainIdentity,
    this.sequence,
    this.revision = 0,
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
  final String? recentBlockhash;
  final String? networkIdentity;
  final String? blockchainIdentity;
  final int? sequence;
  final int revision;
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
    String? recentBlockhash,
    String? networkIdentity,
    String? blockchainIdentity,
    int? sequence,
    int? revision,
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
      recentBlockhash: recentBlockhash ?? this.recentBlockhash,
      networkIdentity: networkIdentity ?? this.networkIdentity,
      blockchainIdentity: blockchainIdentity ?? this.blockchainIdentity,
      sequence: sequence ?? this.sequence,
      revision: revision ?? this.revision,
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
        'recentBlockhash': recentBlockhash,
        'networkIdentity': networkIdentity,
        'blockchainIdentity': blockchainIdentity,
        'sequence': sequence,
        'revision': revision,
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
      recentBlockhash: json['recentBlockhash'] as String?,
      networkIdentity: json['networkIdentity'] as String?,
      blockchainIdentity: json['blockchainIdentity'] as String?,
      sequence: (json['sequence'] as num?)?.toInt(),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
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
  Future<bool> remove(String key);
  Set<String> keys();

  Future<T> exclusive<T>(Future<T> Function() action);
}

const Symbol _journalOwner = #auvoraJournalOwner;

/// Serializes journal writes. A nested call from the same operation reenters.
/// An overlapping call from outside that operation waits. A setup failure
/// releases the queue so later writes are not stuck.
class _JournalGate {
  Future<void>? _tail;

  Future<T> run<T>(
    Future<T> Function() action, {
    Future<void> Function()? acquire,
    Future<void> Function()? release,
  }) {
    if (Zone.current[_journalOwner] == this) return action();
    final previous = _tail ?? Future<void>.value();
    final done = Completer<void>();
    _tail = done.future;
    final started = previous.then<void>((_) {}).catchError((Object _) {});
    return started.then((_) async {
      try {
        if (acquire != null) await acquire();
        return await runZoned(action, zoneValues: {_journalOwner: this});
      } finally {
        try {
          if (release != null) await release();
        } on Object {
          // Cleanup must not keep the next writer waiting.
        }
        if (!done.isCompleted) done.complete();
      }
    });
  }
}

class MemoryIntentKeyValue implements IntentKeyValue {
  final Map<String, String> values = {};
  bool failWrites = false;
  final _JournalGate _gate = _JournalGate();

  @override
  Future<T> exclusive<T>(Future<T> Function() action) => _gate.run(action);

  @override
  String? getString(String key) => values[key];

  @override
  Future<bool> setString(String key, String value) async {
    if (failWrites) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }

  @override
  Set<String> keys() => values.keys.toSet();
}

/// One file per intent. A write lands in a temporary file, then replaces the
/// previous file. A crash keeps either the old file or the new file.
class FileIntentKeyValue implements IntentKeyValue {
  FileIntentKeyValue(this.directory);

  final Directory directory;

  static final Map<String, _JournalGate> _gates = {};

  @override
  Future<T> exclusive<T>(Future<T> Function() action) {
    final key = directory.absolute.path.toLowerCase();
    final gate = _gates.putIfAbsent(key, _JournalGate.new);
    RandomAccessFile? handle;
    return gate.run(
      action,
      acquire: () async {
        if (!directory.existsSync()) directory.createSync(recursive: true);
        handle = await File('${directory.path}${Platform.pathSeparator}.journal.lock').open(mode: FileMode.write);
        await handle!.lock(FileLock.blockingExclusive);
      },
      release: () async {
        try {
          await handle?.unlock();
        } on FileSystemException {
          // The process is exiting or the lock was already released.
        }
        await handle?.close();
      },
    );
  }

  String _name(String key) => '${key.replaceAll(':', '_').replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.json';

  File _file(String key) => File('${directory.path}${Platform.pathSeparator}${_name(key)}');

  @override
  String? getString(String key) {
    final file = _file(key);
    final backup = File('${file.path}.bak');
    if (file.existsSync()) return _openSealed(file.readAsStringSync());
    if (backup.existsSync()) return _openSealed(backup.readAsStringSync());
    return null;
  }

  static String _seal(String body) {
    final checksum = sha256.convert(utf8.encode(body)).toString();
    return jsonEncode({'checksum': checksum, 'body': body});
  }

  static String _openSealed(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['checksum'] is String && decoded['body'] is String) {
        final body = decoded['body'] as String;
        final checksum = sha256.convert(utf8.encode(body)).toString();
        if (checksum != decoded['checksum']) {
          throw TransferIntentPersistenceException(
            'A stored transfer record is unreadable. It was not deleted or replaced.',
          );
        }
        return body;
      }
    } on TransferIntentPersistenceException {
      rethrow;
    } catch (_) {
      throw TransferIntentPersistenceException(
        'A stored transfer record is unreadable. It was not deleted or replaced.',
      );
    }
    return raw;
  }

  /// Test hook. When set, the temporary file is flushed and the replacement is not performed.
  bool stopAfterFlush = false;

  @override
  Future<bool> setString(String key, String value) async {
    if (!directory.existsSync()) directory.createSync(recursive: true);
    final file = _file(key);
    final temporary = File('${file.path}.tmp');
    final backup = File('${file.path}.bak');
    final encoded = _seal(value);
    try {
      final handle = await temporary.open(mode: FileMode.write);
      await handle.truncate(0);
      await handle.writeFrom(utf8.encode(encoded));
      await handle.flush();
      await handle.close();
    } on FileSystemException {
      throw TransferIntentPersistenceException(
        'The transfer record could not be saved.',
      );
    }
    if (stopAfterFlush) return false;
    try {
      if (file.existsSync() && Platform.isWindows) {
        if (backup.existsSync()) backup.deleteSync();
        file.renameSync(backup.path);
        temporary.renameSync(file.path);
        if (backup.existsSync()) backup.deleteSync();
      } else {
        temporary.renameSync(file.path);
      }
    } on FileSystemException {
      throw TransferIntentPersistenceException(
        'The transfer record could not be saved.',
      );
    }
    return file.existsSync();
  }

  @override
  Future<bool> remove(String key) async {
    final file = _file(key);
    if (file.existsSync()) file.deleteSync();
    final backup = File('${file.path}.bak');
    if (backup.existsSync()) backup.deleteSync();
    return true;
  }

  @override
  Set<String> keys() {
    if (!directory.existsSync()) return {};
    final names = <String>{};
    for (final entity in directory.listSync()) {
      if (entity is! File) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (!name.endsWith('.json') || name.endsWith('.tmp') || name.endsWith('.bak')) continue;
      names.add(name.substring(0, name.length - 5).replaceFirst('auvora_transfer_intent_v2_', 'auvora_transfer_intent_v2:'));
    }
    return names;
  }
}

class SharedPreferencesIntentKeyValue implements IntentKeyValue {
  SharedPreferencesIntentKeyValue(this._prefs);
  final SharedPreferences _prefs;
  final _JournalGate _gate = _JournalGate();

  @override
  Future<T> exclusive<T>(Future<T> Function() action) => _gate.run(action);

  @override
  String? getString(String key) => _prefs.getString(key);

  @override
  Future<bool> setString(String key, String value) => _prefs.setString(key, value);

  @override
  Future<bool> remove(String key) => _prefs.remove(key);

  @override
  Set<String> keys() => _prefs.getKeys();
}

/// One preference key per intent. A failed write leaves every other record in place.
/// An unreadable record is kept and reported. It is not replaced with an empty store.
class TransferIntentStore {
  TransferIntentStore(this._store);

  static const storageKey = 'auvora_transfer_intents_v1';
  static const recordPrefix = 'auvora_transfer_intent_v2:';

  final IntentKeyValue _store;

  static Future<TransferIntentStore> open() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}auvora_transfer_journal');
    if (!directory.existsSync()) {
      directory.createSync(recursive: true);
    }
    final store = TransferIntentStore(FileIntentKeyValue(directory));
    final prefs = await SharedPreferences.getInstance();
    await store.importPreferences(SharedPreferencesIntentKeyValue(prefs));
    return store;
  }

  static String recordKey(String intentId) => '$recordPrefix$intentId';

  Future<TransferIntent?> read(String intentId) async {
    await _migrateLegacy();
    final raw = _store.getString(recordKey(intentId));
    if (raw == null || raw.isEmpty) return null;
    return _decodeRecord(raw);
  }

  Future<List<TransferIntent>> all() async {
    await _migrateLegacy();
    final rows = <TransferIntent>[];
    for (final key in _store.keys()) {
      if (!key.startsWith(recordPrefix)) continue;
      final raw = _store.getString(key);
      if (raw == null || raw.isEmpty) continue;
      rows.add(_decodeRecord(raw));
    }
    return rows;
  }

  Future<TransferIntent> save(TransferIntent intent) {
    return _store.exclusive(() => _saveSerialized(intent));
  }

  Future<T> exclusive<T>(Future<T> Function() action) => _store.exclusive(action);

  static int reserveNonce({
    required int chainNonce,
    required String walletAddress,
    required String blockchainIdentity,
    required Iterable<TransferIntent> records,
  }) {
    var nonce = chainNonce;
    final wallet = walletAddress.toLowerCase();
    for (final row in records) {
      if (!row.unresolved || row.sequence == null) continue;
      if (row.walletAddress.toLowerCase() != wallet) continue;
      if (row.blockchainIdentity != blockchainIdentity) continue;
      if (row.sequence! >= nonce) nonce = row.sequence! + 1;
    }
    return nonce;
  }

  Future<TransferIntent> _saveSerialized(TransferIntent intent) async {
    if (intent.intentId.isEmpty) {
      throw TransferIntentPersistenceException('A transfer record needs an identifier.');
    }
    await _migrateLegacy();
    final current = await read(intent.intentId);
    if (current != null && intent.revision != current.revision) {
      throw TransferIntentPersistenceException(
        'The transfer record changed. It was not replaced.',
      );
    }
    final next = intent.copyWith(revision: (current?.revision ?? 0) + 1);
    final wrote = await _store.setString(recordKey(intent.intentId), jsonEncode(next.toJson()));
    if (!wrote) {
      throw TransferIntentPersistenceException(
        'The transfer record could not be saved.',
      );
    }
    final stored = await read(intent.intentId);
    if (stored == null || stored.revision != next.revision) {
      throw TransferIntentPersistenceException(
        'The transfer record could not be read back.',
      );
    }
    return stored;
  }

  /// Copies preference records into the journal and removes them only after
  /// the journal copy can be read back.
  Future<void> importPreferences(IntentKeyValue preferences) async {
    final legacy = preferences.getString(storageKey);
    if (legacy != null && legacy.isNotEmpty) {
      final Object? decoded;
      try {
        decoded = jsonDecode(legacy);
      } catch (_) {
        throw TransferIntentPersistenceException(
          'Stored transfer records are unreadable. They were not deleted.',
        );
      }
      if (decoded is! Map) {
        throw TransferIntentPersistenceException(
          'Stored transfer records are unreadable. They were not deleted.',
        );
      }
      for (final value in decoded.values) {
        if (value is! Map) {
          throw TransferIntentPersistenceException(
            'Stored transfer records are unreadable. They were not deleted.',
          );
        }
        final intent = TransferIntent.fromJson(Map<String, Object?>.from(value));
        if (intent.intentId.isEmpty) continue;
        if (await read(intent.intentId) == null) {
          final wrote = await _store.setString(recordKey(intent.intentId), jsonEncode(intent.toJson()));
          if (!wrote || await read(intent.intentId) == null) {
            throw TransferIntentPersistenceException(
              'Stored transfer records could not be moved. The previous record was kept.',
            );
          }
        }
      }
      if (!await preferences.remove(storageKey)) {
        throw TransferIntentPersistenceException(
          'Stored transfer records were copied but the previous record is still present.',
        );
      }
    }
    for (final key in preferences.keys().where((key) => key.startsWith(recordPrefix))) {
      final raw = preferences.getString(key);
      if (raw == null || raw.isEmpty) continue;
      final intent = _decodeRecord(raw);
      if (await read(intent.intentId) == null) {
        final wrote = await _store.setString(key, jsonEncode(intent.toJson()));
        if (!wrote || await read(intent.intentId) == null) {
          throw TransferIntentPersistenceException(
            'Stored transfer records could not be moved. The previous record was kept.',
          );
        }
      }
      if (!await preferences.remove(key)) {
        throw TransferIntentPersistenceException(
          'Stored transfer records were copied but the previous record is still present.',
        );
      }
    }
  }

  TransferIntent _decodeRecord(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('not a record');
      }
      final intent = TransferIntent.fromJson(Map<String, Object?>.from(decoded));
      if (intent.intentId.isEmpty) {
        throw const FormatException('missing id');
      }
      return intent;
    } catch (error) {
      if (error is TransferIntentPersistenceException) rethrow;
      throw TransferIntentPersistenceException(
        'A stored transfer record is unreadable. It was not deleted or replaced.',
      );
    }
  }

  Future<void> _migrateLegacy() async {
    final raw = _store.getString(storageKey);
    if (raw == null || raw.isEmpty) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw TransferIntentPersistenceException(
        'Stored transfer records are unreadable. They were not deleted.',
      );
    }
    if (decoded is! Map) {
      throw TransferIntentPersistenceException(
        'Stored transfer records are unreadable. They were not deleted.',
      );
    }
    for (final entry in decoded.entries) {
      final value = entry.value;
      if (value is! Map) {
        throw TransferIntentPersistenceException(
          'Stored transfer records are unreadable. They were not deleted.',
        );
      }
      final intent = TransferIntent.fromJson(Map<String, Object?>.from(value));
      if (intent.intentId.isEmpty) continue;
      final wrote = await _store.setString(recordKey(intent.intentId), jsonEncode(intent.toJson()));
      if (!wrote) {
        throw TransferIntentPersistenceException(
          'Stored transfer records could not be moved. The previous record was kept.',
        );
      }
    }
    final removed = await _store.remove(storageKey);
    if (!removed) {
      throw TransferIntentPersistenceException(
        'Stored transfer records were copied but the previous record is still present.',
      );
    }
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
    this.historyComplete = false,
  });

  final bool found;
  final String? confirmationStatus;
  final Object? err;
  final int? currentBlockHeight;

  /// True only after a historical lookup was actually completed.
  final bool historyComplete;
}

/// Does not build or send a replacement transaction.
TransferIntent reconcileSolanaIntent({
  required TransferIntent intent,
  required SolanaChainObservation? observation,
}) {
  if (intent.preview || intent.state == TransferIntentState.preview) return intent;
  if (intent.state == TransferIntentState.confirmed ||
      intent.state == TransferIntentState.failed ||
      intent.state == TransferIntentState.expired) {
    return intent;
  }
  if (observation == null) return intent;
  final reference = intent.chainReference ?? '';
  final neverSubmitted = reference.isEmpty || reference.startsWith('unknown:');
  if (!observation.found && observation.historyComplete && neverSubmitted) {
    final height = observation.currentBlockHeight;
    final expiry = intent.lastValidBlockHeight;
    if (height != null && expiry != null && height > expiry) {
      return intent.copyWith(state: TransferIntentState.expired, updatedAt: DateTime.now());
    }
  }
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
    final reference = intent.chainReference ?? '';
    final neverSubmitted = reference.isEmpty || reference.startsWith('unknown:');
    final height = observation.currentBlockHeight;
    final expiry = intent.lastValidBlockHeight;
    if (observation.historyComplete &&
        neverSubmitted &&
        height != null &&
        expiry != null &&
        height > expiry) {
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
