import 'authorized_transfer_plan.dart';
import '../wallet_engine/asset_amount.dart';

/// Rechecks the customer-approved plan against the transaction about to be signed.
///
/// Call this after asynchronous quotes and again immediately before the
/// cryptographic call. A mismatch or expiry refuses signing.
void requireSigningAuthorization({
  required AuthorizedTransferPlan authorization,
  required DateTime now,
  required String accountAddress,
  required String recipient,
  required BigInt amountMinor,
  required int amountDecimals,
  required String chainIdentity,
  required String asset,
  required String contract,
  required String feeKey,
  bool evmAddresses = false,
  int? maximumLiveFee,
}) {
  if (!now.isBefore(authorization.expiresAt)) {
    throw StateError('The approved transfer expired. Nothing was signed.');
  }
  String same(String value) => evmAddresses ? value.trim().toLowerCase() : value.trim();
  if (authorization.walletId.trim().isEmpty || authorization.accountId.trim().isEmpty) {
    throw StateError('The approved wallet is incomplete. Nothing was signed.');
  }
  if (same(authorization.accountAddress) != same(accountAddress)) {
    throw StateError('The approved account does not match this transfer. Nothing was signed.');
  }
  if (same(authorization.recipient) != same(recipient)) {
    throw StateError('The approved recipient does not match this transfer. Nothing was signed.');
  }
  if (authorization.chainIdentity != chainIdentity) {
    throw StateError('The approved chain does not match this transfer. Nothing was signed.');
  }
  if (authorization.asset.toUpperCase() != asset.toUpperCase()) {
    throw StateError('The approved asset does not match this transfer. Nothing was signed.');
  }
  if (same(authorization.contract) != same(contract)) {
    throw StateError('The approved contract does not match this transfer. Nothing was signed.');
  }
  final approvedAmount = AssetAmount.parseDecimal(
    authorization.amountMinor,
    decimals: amountDecimals,
    maxMinor: AssetAmount.maxUint256,
  );
  if (approvedAmount != amountMinor) {
    throw StateError('The approved amount does not match this transfer. Nothing was signed.');
  }
  if (maximumLiveFee != null) {
    final approved = int.tryParse(authorization.feeKey);
    if (approved == null || maximumLiveFee > approved) {
      throw StateError('The approved fee does not cover this transfer. Nothing was signed.');
    }
  } else if (authorization.feeKey != feeKey) {
    throw StateError('The approved fee does not match this transfer. Nothing was signed.');
  }
}
