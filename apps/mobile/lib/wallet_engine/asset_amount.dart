/// Exact decimal amounts for transfers. Rejects values that are not an integer
/// number of the asset's smallest unit.
abstract final class AssetAmount {
  static const int btcDecimals = 8;
  static const int evmNativeDecimals = 18;
  static const int solDecimals = 9;
  static const int trxDecimals = 6;

  /// 21 million BTC, in satoshis.
  static final BigInt maxBitcoinSats = BigInt.from(21000000) * BigInt.from(100000000);

  /// Largest signed 64-bit integer. Solana lamports and Tron sun must fit.
  static final BigInt maxInt64 = BigInt.parse('9223372036854775807');

  /// 2^256 - 1. Ethereum-style wei must fit in a 256-bit unsigned integer.
  static final BigInt maxUint256 = (BigInt.one << 256) - BigInt.one;

  static BigInt parseDecimal(
    String raw, {
    required int decimals,
    bool requirePositive = true,
    BigInt? maxMinor,
  }) {
    if (decimals < 0 || decimals > 36) {
      throw AssetAmountException('Unsupported asset precision.');
    }
    final text = raw.trim().replaceAll(',', '');
    if (text.isEmpty) {
      throw AssetAmountException('Enter an amount.');
    }
    if (text.startsWith('-')) {
      throw AssetAmountException('Amount cannot be negative.');
    }
    if (text.contains('e') || text.contains('E') || text.contains('+')) {
      throw AssetAmountException('Enter the amount as a plain decimal number.');
    }
    if (!RegExp(r'^(?:0|[1-9]\d*)(?:\.\d+)?$').hasMatch(text)) {
      throw AssetAmountException('Enter a valid amount.');
    }
    final parts = text.split('.');
    final whole = parts[0];
    final fraction = parts.length == 2 ? parts[1] : '';
    if (fraction.length > decimals) {
      throw AssetAmountException(
        'This asset allows at most $decimals digits after the decimal point.',
      );
    }
    final digits = '$whole${fraction.padRight(decimals, '0')}'.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final minor = BigInt.parse(digits);
    if (requirePositive && minor <= BigInt.zero) {
      throw AssetAmountException('Enter an amount greater than zero.');
    }
    if (minor < BigInt.zero) {
      throw AssetAmountException('Amount cannot be negative.');
    }
    if (maxMinor != null && minor > maxMinor) {
      throw AssetAmountException('Amount is too large for this asset.');
    }
    return minor;
  }

  /// Accepts a double only when its decimal text is exact for [decimals].
  static BigInt parseDoubleExact(
    double value, {
    required int decimals,
    bool requirePositive = true,
    BigInt? maxMinor,
  }) {
    if (!value.isFinite) {
      throw AssetAmountException('Enter a valid amount.');
    }
    return parseDecimal(
      value.toString(),
      decimals: decimals,
      requirePositive: requirePositive,
      maxMinor: maxMinor,
    );
  }

  static int toInt64(BigInt minor) {
    if (minor < BigInt.zero || minor > maxInt64) {
      throw AssetAmountException('Amount is too large for this network.');
    }
    return minor.toInt();
  }
}

class AssetAmountException extends ArgumentError {
  AssetAmountException(super.message);
}

/// One transfer preparation at a time. A second call fails instead of signing again.
class SubmissionGate {
  var _busy = false;

  bool get isBusy => _busy;

  Future<T> run<T>(Future<T> Function() action) async {
    if (_busy) {
      throw AssetAmountException(
        'A transfer is already being prepared. Wait for it to finish. Nothing else was signed.',
      );
    }
    _busy = true;
    try {
      return await action();
    } finally {
      _busy = false;
    }
  }
}
