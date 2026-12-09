import '../connections/tron_local_signer.dart';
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

/// ABI argument for Tron `balanceOf(address)`. The 0x41 prefix is not part of the 20-byte address word.
String tronBalanceOfParameter(String ownerBase58) {
  final hex21 = TronLocalSigner.addressToHex(ownerBase58);
  if (!hex21.startsWith('41') || hex21.length != 42) {
    throw const FormatException('Invalid Tron address');
  }
  return hex21.substring(2).padLeft(64, '0');
}

/// Official SPL Token program. Token-2022 accounts are not included.
const splTokenProgramId = 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5x';

/// Sums raw amounts for one mint. An empty account list is a confirmed zero.
/// A missing or invalid body is unavailable and must not be treated as zero.
BigInt splMintBalance({
  required Object? rpcResult,
  required String mint,
}) {
  if (rpcResult is! Map) {
    throw const FormatException('Invalid token account response');
  }
  final value = rpcResult['value'];
  if (value is! List) {
    throw const FormatException('Invalid token account response');
  }
  var total = BigInt.zero;
  for (final entry in value) {
    if (entry is! Map) throw const FormatException('Invalid token account');
    final account = entry['account'];
    if (account is! Map) throw const FormatException('Invalid token account');
    if (account['owner'] != splTokenProgramId) {
      throw const FormatException('Unexpected token program');
    }
    final data = account['data'];
    if (data is! Map) throw const FormatException('Invalid token account data');
    final parsed = data['parsed'];
    if (parsed is! Map) throw const FormatException('Invalid token account data');
    final info = parsed['info'];
    if (info is! Map) throw const FormatException('Invalid token account data');
    if (info['mint'] != mint) {
      throw const FormatException('Token account mint does not match');
    }
    final amount = info['tokenAmount'];
    if (amount is! Map || amount['amount'] is! String) {
      throw const FormatException('Invalid token amount');
    }
    total += BigInt.parse(amount['amount'] as String);
  }
  return total;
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
