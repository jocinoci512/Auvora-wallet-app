import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';

import '../connections/tron_local_signer.dart';
import 'tron_testnet_broadcast.dart';
import 'verified_token_catalog.dart';

/// Checks a node-built Tron transaction against the transfer the customer approved.
///
/// The raw bytes are decoded independently of the JSON. A mismatch, an unexpected
/// contract, or a public-chain identity is rejected before any signature is made.
void requireApprovedTronNodeTransaction({
  required Map<String, dynamic> transaction,
  required String ownerBase58,
  required String recipientBase58,
  required BigInt amount,
  required String connectedGenesisBlockId,
  String? approvedGenesisBlockId,
  String? tokenContractBase58,
  int maxFeeLimitSun = 0,
  required int nowMs,
}) {
  final rawHex = transaction['raw_data_hex'];
  final txId = transaction['txID'];
  if (rawHex is! String || rawHex.isEmpty || rawHex.length.isOdd || !_hex.hasMatch(rawHex)) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  if (txId is! String || txId.length != 64 || !_hex.hasMatch(txId)) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  final raw = Uint8List.fromList(hex.decode(rawHex));
  final digest = sha256.convert(raw).toString();
  if (digest.toLowerCase() != txId.toLowerCase()) {
    throw StateError('The Tron transaction hash did not match its bytes. Nothing was signed.');
  }
  final genesis = connectedGenesisBlockId.trim().toLowerCase();
  if (genesis.length != 64 || !_hex.hasMatch(genesis)) {
    throw StateError('The Tron chain identity was incomplete. Nothing was signed.');
  }
  if (TronTestnetBroadcast.refusedGenesisBlockIds.contains(genesis)) {
    throw StateError('Refusing a public Tron chain. Nothing was signed.');
  }
  final approvedGenesis = approvedGenesisBlockId?.trim().toLowerCase();
  if (approvedGenesis == null || approvedGenesis != genesis) {
    throw StateError('The Tron chain identity changed. Nothing was signed.');
  }

  final decoded = decodeTronRawData(raw);
  if (decoded.unexpectedField) {
    throw StateError('The Tron transaction contained an unexpected field. Nothing was signed.');
  }
  if (decoded.contracts.length != 1) {
    throw StateError('The Tron transaction type was not the approved transfer. Nothing was signed.');
  }
  if (decoded.expirationMs < nowMs - 60000 || decoded.expirationMs > nowMs + 600000) {
    throw StateError('The Tron transaction expired or was not limited. Nothing was signed.');
  }
  if (decoded.feeLimitSun > maxFeeLimitSun) {
    throw StateError('The Tron fee limit exceeded the approved maximum. Nothing was signed.');
  }

  final contract = decoded.contracts.single;
  final ownerHex = _hex21(ownerBase58);
  if (contract.ownerHex != ownerHex) {
    throw StateError('The Tron transaction sender was not the approved account. Nothing was signed.');
  }
  final recipientHex = _hex21(recipientBase58);
  if (tokenContractBase58 == null) {
    if (contract.type != 1 || contract.toHex != recipientHex || BigInt.from(contract.amountSun ?? -1) != amount) {
      throw StateError('The Tron transaction was not the approved transfer. Nothing was signed.');
    }
  } else {
    if (isOfficialTronContract(tokenContractBase58)) {
      throw StateError('Refusing an official token contract. Nothing was signed.');
    }
    final contractHex = _hex21(tokenContractBase58);
    if (contract.type != 31 ||
        contract.contractHex != contractHex ||
        contract.callValueSun != 0 ||
        contract.tokenAmount != amount ||
        contract.tokenRecipientHex != recipientHex) {
      throw StateError('The Tron token transaction was not the approved transfer. Nothing was signed.');
    }
  }
  _requireJsonAgrees(transaction, contract);
}

bool isOfficialTronContract(String contract) {
  final normalized = contract.trim();
  for (final token in VerifiedTokenCatalog.tokens) {
    if (token.standard != 'TRC20' || token.contractOrMint.isEmpty) continue;
    if (token.contractOrMint == normalized) return true;
    try {
      if (_hex21(token.contractOrMint) == _hex21(normalized)) return true;
    } on FormatException {
      continue;
    }
  }
  return false;
}

class DecodedTronRawData {
  const DecodedTronRawData({
    required this.expirationMs,
    required this.feeLimitSun,
    required this.contracts,
    required this.unexpectedField,
  });

  final int expirationMs;
  final int feeLimitSun;
  final List<DecodedTronContract> contracts;
  final bool unexpectedField;
}

class DecodedTronContract {
  const DecodedTronContract({
    required this.type,
    required this.ownerHex,
    this.toHex,
    this.amountSun,
    this.contractHex,
    this.callValueSun = 0,
    this.tokenRecipientHex,
    this.tokenAmount,
  });

  final int type;
  final String ownerHex;
  final String? toHex;
  final int? amountSun;
  final String? contractHex;
  final int callValueSun;
  final String? tokenRecipientHex;
  final BigInt? tokenAmount;
}

DecodedTronRawData decodeTronRawData(Uint8List raw) {
  final fields = _readFields(raw);
  const allowed = {1, 3, 4, 8, 11, 14, 18};
  final unexpected = fields.keys.any((field) => !allowed.contains(field));
  final expiration = fields[8];
  final contractField = fields[11];
  final List<Object> contracts;
  if (contractField is Uint8List) {
    contracts = [contractField];
  } else if (contractField is List && contractField.isNotEmpty) {
    contracts = contractField.cast<Object>();
  } else {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  if (expiration is! int) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  if (fields[1] is! Uint8List || fields[4] is! Uint8List) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  final decoded = <DecodedTronContract>[];
  for (final item in contracts) {
    if (item is! Uint8List) {
      throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
    }
    decoded.add(_decodeContract(item));
  }
  final fee = fields[18];
  return DecodedTronRawData(
    expirationMs: expiration,
    feeLimitSun: fee is int ? fee : 0,
    contracts: decoded,
    unexpectedField: unexpected,
  );
}

/// Transfer rows from a Trongrid TRC20 history response. The symbol is the one
/// the provider returned. A disposable contract is not renamed to USDT.
List<Map<String, Object>> parseTronTrc20History(Map<String, dynamic> payload) {
  final rows = payload['data'];
  if (payload['success'] == false || rows is! List) {
    throw const FormatException('Tron token history response was invalid.');
  }
  final parsed = <Map<String, Object>>[];
  for (final row in rows) {
    if (row is! Map) continue;
    final type = row['type'];
    if (type != 'Transfer') continue;
    final hash = row['transaction_id'];
    final from = row['from'];
    final to = row['to'];
    final value = row['value'];
    final info = row['token_info'];
    if (hash is! String ||
        hash.length != 64 ||
        from is! String ||
        to is! String ||
        value is! String ||
        info is! Map) {
      continue;
    }
    final contract = info['address'];
    final decimals = info['decimals'];
    final symbol = info['symbol'];
    if (contract is! String || decimals is! num || symbol is! String || symbol.isEmpty) continue;
    parsed.add({
      'hash': hash,
      'from': from,
      'to': to,
      'value': value,
      'contract': contract,
      'decimals': decimals.toInt(),
      'symbol': symbol,
      'officialUsdt': isOfficialTronContract(contract),
    });
  }
  return parsed;
}

final RegExp _hex = RegExp(r'^[0-9a-fA-F]+$');
const String _transferSelector = 'a9059cbb';

void _requireJsonAgrees(Map<String, dynamic> transaction, DecodedTronContract contract) {
  final rawData = transaction['raw_data'];
  if (rawData is! Map) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  final contracts = rawData['contract'];
  if (contracts is! List || contracts.length != 1 || contracts.single is! Map) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  final jsonContract = Map<String, dynamic>.from(contracts.single as Map);
  final parameter = jsonContract['parameter'];
  if (parameter is! Map) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  final value = parameter['value'];
  if (value is! Map) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  final owner = value['owner_address'];
  if (owner is! String || _hex21(owner) != contract.ownerHex) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  if (contract.type == 1) {
    if (jsonContract['type'] != 'TransferContract') {
      throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
    }
    final to = value['to_address'];
    final amount = value['amount'];
    if (to is! String || _hex21(to) != contract.toHex || amount is! num || amount.toInt() != contract.amountSun) {
      throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
    }
    return;
  }
  if (jsonContract['type'] != 'TriggerSmartContract') {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  final token = value['contract_address'];
  final data = value['data'];
  if (token is! String || _hex21(token) != contract.contractHex) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
  if (data is! String || data.toLowerCase().replaceFirst(RegExp(r'^0x'), '') != _calldata(contract)) {
    throw StateError('The Tron transaction JSON did not match its bytes. Nothing was signed.');
  }
}

String _calldata(DecodedTronContract contract) {
  final recipient = contract.tokenRecipientHex;
  final amount = contract.tokenAmount;
  if (recipient == null || amount == null) {
    throw StateError('The Tron token transaction was not the approved transfer. Nothing was signed.');
  }
  return '$_transferSelector${recipient.substring(2).padLeft(64, '0')}${amount.toRadixString(16).padLeft(64, '0')}';
}

DecodedTronContract _decodeContract(Uint8List bytes) {
  final fields = _readFields(bytes);
  if (fields.keys.any((field) => field != 1 && field != 2)) {
    throw StateError('The Tron transaction contained an unexpected field. Nothing was signed.');
  }
  final type = fields[1];
  final parameter = fields[2];
  if (type is! int || parameter is! Uint8List) {
    throw StateError('The Tron transaction type was not the approved transfer. Nothing was signed.');
  }
  if (type != 1 && type != 31) {
    throw StateError('The Tron transaction type was not the approved transfer. Nothing was signed.');
  }
  final anyFields = _readFields(parameter);
  final value = anyFields[2];
  if (value is! Uint8List) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  final body = _readFields(value);
  final allowedBody = type == 1 ? const {1, 2, 3} : const {1, 2, 3, 4};
  if (body.keys.any((field) => !allowedBody.contains(field))) {
    throw StateError(
      type == 1
          ? 'The Tron transaction contained an unexpected field. Nothing was signed.'
          : 'The Tron transaction contained an unexpected token value. Nothing was signed.',
    );
  }
  final owner = body[1];
  if (owner is! Uint8List) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  final ownerHex = hex.encode(owner);
  if (type == 1) {
    final to = body[2];
    final amount = body[3];
    if (to is! Uint8List || amount is! int) {
      throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
    }
    return DecodedTronContract(
      type: type,
      ownerHex: ownerHex,
      toHex: hex.encode(to),
      amountSun: amount,
    );
  }
  final token = body[2];
  final callValue = body[3];
  final data = body[4];
  if (token is! Uint8List || data is! Uint8List) {
    throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
  }
  final transfer = _decodeTransferData(data);
  return DecodedTronContract(
    type: type,
    ownerHex: ownerHex,
    contractHex: hex.encode(token),
    callValueSun: callValue is int ? callValue : 0,
    tokenRecipientHex: transfer.$1,
    tokenAmount: transfer.$2,
  );
}

(String, BigInt) _decodeTransferData(Uint8List data) {
  if (data.length != 68) {
    throw StateError('The Tron token transaction was not the approved transfer. Nothing was signed.');
  }
  final selector = hex.encode(data.sublist(0, 4));
  if (selector != _transferSelector) {
    throw StateError('The Tron token transaction was not the approved transfer. Nothing was signed.');
  }
  final word = data.sublist(4, 36);
  final leading = word.sublist(0, 12);
  if (leading.any((byte) => byte != 0)) {
    throw StateError('The Tron token transaction was not the approved transfer. Nothing was signed.');
  }
  final recipient = hex.encode([0x41, ...word.sublist(12)]);
  final amount = _uint256(data.sublist(36));
  return (recipient, amount);
}

BigInt _uint256(Uint8List bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

/// Repeated length-delimited fields are kept as a list. A later singular field replaces itself.
Map<int, Object> _readFields(Uint8List bytes) {
  final fields = <int, Object>{};
  var offset = 0;
  while (offset < bytes.length) {
    final tag = _varint(bytes, offset);
    offset = tag.$2;
    final field = tag.$1 >> 3;
    final wire = tag.$1 & 7;
    if (wire == 0) {
      final value = _varint(bytes, offset);
      offset = value.$2;
      fields[field] = value.$1;
    } else if (wire == 2) {
      final length = _varint(bytes, offset);
      offset = length.$2;
      final end = offset + length.$1;
      if (end > bytes.length) {
        throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
      }
      final slice = Uint8List.sublistView(bytes, offset, end);
      offset = end;
      final existing = fields[field];
      if (existing is List) {
        existing.add(Uint8List.fromList(slice));
      } else if (existing is Uint8List) {
        fields[field] = <Uint8List>[existing, Uint8List.fromList(slice)];
      } else {
        fields[field] = Uint8List.fromList(slice);
      }
    } else {
      throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
    }
  }
  return fields;
}

(int, int) _varint(Uint8List bytes, int offset) {
  var value = 0;
  var shift = 0;
  var index = offset;
  while (index < bytes.length && shift <= 63) {
    final byte = bytes[index++];
    value |= (byte & 0x7f) << shift;
    if (byte & 0x80 == 0) return (value, index);
    shift += 7;
  }
  throw StateError('The Tron transaction bytes were incomplete. Nothing was signed.');
}

String _hex21(String address) {
  final value = address.trim();
  if (value.startsWith('T')) return TronLocalSigner.addressToHex(value).toLowerCase();
  final body = value.toLowerCase().replaceFirst(RegExp(r'^0x'), '');
  final hex21 = body.length == 40 ? '41$body' : body;
  if (!hex21.startsWith('41') || hex21.length != 42 || !_hex.hasMatch(hex21)) {
    throw const FormatException('Invalid Tron address');
  }
  return hex21;
}
