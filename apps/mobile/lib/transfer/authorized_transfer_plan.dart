/// The transfer the customer approved on Review.
///
/// Signing must use this record. A later quote is not a new approval.
class AuthorizedTransferPlan {
  const AuthorizedTransferPlan({
    required this.walletId,
    required this.accountId,
    required this.accountAddress,
    required this.chainIdentity,
    required this.recipient,
    required this.amountMinor,
    required this.asset,
    required this.contract,
    required this.feeKey,
    required this.inputsFingerprint,
    required this.expiresAt,
  });

  static const Duration lifetime = Duration(minutes: 2);

  final String walletId;
  final String accountId;
  final String accountAddress;
  final String chainIdentity;
  final String recipient;
  final String amountMinor;
  final String asset;
  final String contract;
  final String feeKey;
  final String inputsFingerprint;
  final DateTime expiresAt;

  AuthorizationMismatch compare(AuthorizedTransferPlan current, DateTime now) {
    if (!now.isBefore(expiresAt)) return AuthorizationMismatch.expired;
    if (walletId != current.walletId) return AuthorizationMismatch.wallet;
    if (accountId != current.accountId || accountAddress != current.accountAddress) {
      return AuthorizationMismatch.account;
    }
    if (chainIdentity != current.chainIdentity) return AuthorizationMismatch.chain;
    if (recipient != current.recipient) return AuthorizationMismatch.recipient;
    if (amountMinor != current.amountMinor) return AuthorizationMismatch.amount;
    if (asset != current.asset || contract != current.contract) {
      return AuthorizationMismatch.asset;
    }
    if (feeKey != current.feeKey) return AuthorizationMismatch.fee;
    if (inputsFingerprint != current.inputsFingerprint) return AuthorizationMismatch.inputs;
    return AuthorizationMismatch.accepted;
  }
}

enum AuthorizationMismatch {
  accepted,
  expired,
  wallet,
  account,
  chain,
  recipient,
  amount,
  asset,
  fee,
  inputs,
}
