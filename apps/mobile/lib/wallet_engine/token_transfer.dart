import 'package:convert/convert.dart';

import '../connections/tron_local_signer.dart';
import '../portfolio/models.dart';
import 'asset_amount.dart';
import 'verified_token_catalog.dart';

/// Official stablecoin transfer construction.
///
/// The catalog contracts are the issuer or documented peg contracts on public
/// networks. Building the transfer does not broadcast it. Mainnet broadcast
/// stays off until that network passes acceptance.
abstract final class OfficialTokenTransfer {
  static const transferSelector = 'a9059cbb';

  /// SPL Token program `Transfer` instruction discriminator.
  static const splTransferDiscriminator = 3;

  static VerifiedTokenIdentity? identityFor({
    required AssetNetwork network,
    required String symbol,
  }) {
    final networkKey = _catalogNetwork(network);
    if (networkKey == null) return null;
    final matches = VerifiedTokenCatalog.tokens
        .where(
          (token) =>
              token.network == networkKey &&
              token.symbol.toUpperCase() == symbol.trim().toUpperCase(),
        )
        .toList(growable: false);
    if (matches.length != 1) return null;
    return matches.single;
  }

  static PreparedTokenTransfer prepare({
    required AssetNetwork network,
    required String symbol,
    required String recipient,
    required String amountText,
  }) {
    if (recipient.trim().isEmpty) {
      throw const TokenTransferException(
        'The recipient address could not be verified. Nothing was signed.',
      );
    }
    final identity = identityFor(network: network, symbol: symbol);
    if (identity == null) {
      throw const TokenTransferException(
        'Transfers for this asset are not available yet. Nothing was signed.',
      );
    }
    final amountMinor = AssetAmount.parseDecimal(
      amountText,
      decimals: identity.decimals,
      maxMinor: AssetAmount.maxUint256,
    );
    final calldata = switch (identity.standard) {
      'ERC20' || 'BEP20' => erc20TransferCalldata(
        recipient: recipient,
        amountMinor: amountMinor,
      ),
      'TRC20' => trc20TransferCalldata(
        recipientBase58: recipient,
        amountMinor: amountMinor,
      ),
      'SPL' => splTransferData(amountMinor),
      _ => throw TokenTransferException(
          '${identity.symbol} on ${identity.network} is not ready to build. Nothing was signed.',
        ),
    };
    return PreparedTokenTransfer(
      identity: identity,
      recipient: recipient.trim(),
      amountMinor: amountMinor,
      calldata: calldata,
    );
  }

  /// `transfer(address,uint256)` calldata. Recipient is a 20-byte hex address.
  static String erc20TransferCalldata({
    required String recipient,
    required BigInt amountMinor,
  }) {
    final body = _hex20(recipient);
    _requireUint256(amountMinor);
    return '0x$transferSelector${body.padLeft(64, '0')}${_hex256(amountMinor)}';
  }

  /// Same ABI word as ERC-20. The Tron 0x41 prefix is not part of the address word.
  static String trc20TransferCalldata({
    required String recipientBase58,
    required BigInt amountMinor,
  }) {
    final hex21 = _tronHex21(recipientBase58);
    return erc20TransferCalldata(
      recipient: hex21.substring(2),
      amountMinor: amountMinor,
    );
  }

  /// SPL Token `Transfer` instruction data: one-byte discriminator plus u64 LE amount.
  static String splTransferData(BigInt amountMinor) {
    if (amountMinor < BigInt.zero || amountMinor > AssetAmount.maxInt64) {
      throw const TokenTransferException('Enter an amount this asset can represent. Nothing was signed.');
    }
    final data = List<int>.filled(9, 0);
    data[0] = splTransferDiscriminator;
    var remaining = amountMinor;
    for (var i = 0; i < 8; i++) {
      data[1 + i] = (remaining & BigInt.from(0xff)).toInt();
      remaining = remaining >> 8;
    }
    return hex.encode(data);
  }

  static String? _catalogNetwork(AssetNetwork network) => switch (network) {
        AssetNetwork.ethereum => 'ethereum',
        AssetNetwork.bnbSmartChain => 'bnbSmartChain',
        AssetNetwork.polygon => 'polygon',
        AssetNetwork.tron => 'tron',
        AssetNetwork.solana => 'solana',
        AssetNetwork.bitcoin => null,
      };

  static String _hex20(String recipient) {
    final body = recipient.trim().toLowerCase().replaceFirst(RegExp(r'^0x'), '');
    if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(body)) {
      throw const TokenTransferException('The recipient address could not be verified. Nothing was signed.');
    }
    return body;
  }

  static String _tronHex21(String address) {
    try {
      final hex21 = TronLocalSigner.addressToHex(address.trim());
      if (!hex21.startsWith('41') || hex21.length != 42) {
        throw const TokenTransferException(
          'The recipient address could not be verified. Nothing was signed.',
        );
      }
      return hex21;
    } on FormatException {
      throw const TokenTransferException(
        'The recipient address could not be verified. Nothing was signed.',
      );
    }
  }

  static void _requireUint256(BigInt amountMinor) {
    if (amountMinor <= BigInt.zero || amountMinor > AssetAmount.maxUint256) {
      throw const TokenTransferException('Enter an amount this asset can represent. Nothing was signed.');
    }
  }

  static String _hex256(BigInt value) => value.toRadixString(16).padLeft(64, '0');
}

class PreparedTokenTransfer {
  const PreparedTokenTransfer({
    required this.identity,
    required this.recipient,
    required this.amountMinor,
    required this.calldata,
  });

  final VerifiedTokenIdentity identity;
  final String recipient;
  final BigInt amountMinor;
  final String calldata;

  /// Catalog contracts identify mainnet assets. They are not broadcast from this build.
  bool get mayBroadcast => false;
}

class TokenTransferException implements Exception {
  const TokenTransferException(this.message);
  final String message;
  @override
  String toString() => message;
}
