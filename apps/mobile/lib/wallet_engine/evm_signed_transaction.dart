import 'dart:typed_data';

import 'package:convert/convert.dart';

/// Confirms a signed legacy transaction still matches the approved fields.
///
/// Decoding happens after the signature exists and before any broadcast.
void requireSignedLegacyTransfer({
  required Uint8List signed,
  required int chainId,
  required String to,
  required BigInt valueWei,
  required BigInt gasPriceWei,
  required int gasLimit,
  required Uint8List data,
}) {
  final fields = _decodeLegacy(signed);
  if (fields.chainId != chainId) {
    throw StateError('The signed chain does not match the approved transfer. Nothing was broadcast.');
  }
  if (fields.to.toLowerCase() != to.toLowerCase()) {
    throw StateError('The signed recipient does not match the approved transfer. Nothing was broadcast.');
  }
  if (fields.value != valueWei) {
    throw StateError('The signed amount does not match the approved transfer. Nothing was broadcast.');
  }
  if (fields.gasPrice != gasPriceWei || fields.gasLimit != gasLimit) {
    throw StateError('The signed fee does not match the approved transfer. Nothing was broadcast.');
  }
  if (!_sameBytes(fields.data, data)) {
    throw StateError('The signed contract data does not match the approved transfer. Nothing was broadcast.');
  }
}

class _LegacyFields {
  const _LegacyFields({
    required this.gasPrice,
    required this.gasLimit,
    required this.to,
    required this.value,
    required this.data,
    required this.chainId,
  });

  final BigInt gasPrice;
  final int gasLimit;
  final String to;
  final BigInt value;
  final Uint8List data;
  final int chainId;
}

_LegacyFields _decodeLegacy(Uint8List signed) {
  final reader = _RlpReader(signed);
  final items = reader.readList();
  if (reader.offset != signed.length || items.length != 9) {
    throw StateError('The signed transaction could not be read. Nothing was broadcast.');
  }
  final gasPrice = _uint(items[1]);
  final gasLimit = _uint(items[2]);
  final toBytes = items[3];
  if (toBytes.length != 20) {
    throw StateError('The signed transaction had no approved recipient. Nothing was broadcast.');
  }
  final value = _uint(items[4]);
  final data = items[5];
  final v = _uint(items[6]);
  if (v < BigInt.from(35)) {
    throw StateError('The signed transaction had no chain id. Nothing was broadcast.');
  }
  final chainId = ((v - BigInt.from(35)) ~/ BigInt.two).toInt();
  if (gasLimit.bitLength > 53) {
    throw StateError('The signed gas limit was unusable. Nothing was broadcast.');
  }
  return _LegacyFields(
    gasPrice: gasPrice,
    gasLimit: gasLimit.toInt(),
    to: '0x${hex.encode(toBytes)}',
    value: value,
    data: data,
    chainId: chainId,
  );
}

BigInt _uint(Uint8List bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

bool _sameBytes(Uint8List left, Uint8List right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

class _RlpReader {
  _RlpReader(this.bytes);

  final Uint8List bytes;
  int offset = 0;

  List<Uint8List> readList() {
    if (offset >= bytes.length) {
      throw StateError('The signed transaction could not be read. Nothing was broadcast.');
    }
    final prefix = bytes[offset];
    if (prefix < 0xc0) {
      throw StateError('The signed transaction could not be read. Nothing was broadcast.');
    }
    final header = prefix <= 0xf7 ? 1 : 1 + (prefix - 0xf7);
    final length = prefix <= 0xf7 ? prefix - 0xc0 : _length(header);
    offset += header;
    final end = offset + length;
    if (end > bytes.length) {
      throw StateError('The signed transaction could not be read. Nothing was broadcast.');
    }
    final items = <Uint8List>[];
    while (offset < end) {
      items.add(readString());
    }
    if (offset != end) {
      throw StateError('The signed transaction could not be read. Nothing was broadcast.');
    }
    return items;
  }

  Uint8List readString() {
    final prefix = bytes[offset];
    if (prefix < 0x80) {
      offset += 1;
      return Uint8List.fromList([prefix]);
    }
    final header = prefix <= 0xb7 ? 1 : 1 + (prefix - 0xb7);
    final length = prefix <= 0xb7 ? prefix - 0x80 : _length(header);
    offset += header;
    final end = offset + length;
    if (end > bytes.length) {
      throw StateError('The signed transaction could not be read. Nothing was broadcast.');
    }
    final value = Uint8List.sublistView(bytes, offset, end);
    offset = end;
    return Uint8List.fromList(value);
  }

  int _length(int header) {
    var length = 0;
    for (var i = 1; i < header; i++) {
      length = (length << 8) | bytes[offset + i];
    }
    return length;
  }
}
