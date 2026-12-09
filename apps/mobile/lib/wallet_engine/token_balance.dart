import 'verified_token_catalog.dart';

/// ERC-20 `balanceOf(address)` calldata. The address is the holder, not the token.
String erc20BalanceOfCalldata(String holder) {
  final body = holder.trim().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
  if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(body)) {
    throw const FormatException('Invalid token holder');
  }
  return '0x70a08231${body.padLeft(64, '0')}';
}

BigInt decodeUint256(String hex) {
  final body = hex.trim().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
  if (body.isEmpty) return BigInt.zero;
  if (!RegExp(r'^[0-9a-f]+$').hasMatch(body)) {
    throw const FormatException('Invalid token balance');
  }
  return BigInt.parse(body, radix: 16);
}

/// Exact decimal text. Trailing zeros in the fraction are removed.
String formatTokenUnits(BigInt minor, int decimals) {
  if (decimals < 0) throw ArgumentError('Invalid token decimals');
  final negative = minor.isNegative;
  final value = minor.abs();
  final scale = BigInt.from(10).pow(decimals);
  final whole = value ~/ scale;
  var fraction = (value % scale).toString().padLeft(decimals, '0');
  fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
  final text = fraction.isEmpty ? '$whole' : '$whole.$fraction';
  return negative ? '-$text' : text;
}

VerifiedTokenIdentity? verifiedEvmToken({
  required String chainKey,
  required String symbol,
}) {
  final matches = VerifiedTokenCatalog.tokens.where(
    (token) =>
        token.network == chainKey &&
        token.symbol.toUpperCase() == symbol.toUpperCase() &&
        token.contractOrMint.startsWith('0x'),
  );
  if (matches.length != 1) return null;
  return matches.single;
}
