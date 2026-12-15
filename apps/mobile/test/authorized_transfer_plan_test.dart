import 'package:auvora_wallet/transfer/authorized_transfer_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final approvedAt = DateTime.utc(2026, 12, 14, 18);

  AuthorizedTransferPlan plan({
    String walletId = 'wallet-2',
    String accountId = 'account-0',
    String accountAddress = 'bcrt1qsender',
    String chainIdentity = 'regtest-genesis',
    String recipient = 'bcrt1qrecipient',
    String amountMinor = '100000',
    String asset = 'BTC',
    String contract = '',
    String feeKey = '280',
    String inputsFingerprint = 'txid:0',
    DateTime? expiresAt,
  }) {
    return AuthorizedTransferPlan(
      walletId: walletId,
      accountId: accountId,
      accountAddress: accountAddress,
      chainIdentity: chainIdentity,
      recipient: recipient,
      amountMinor: amountMinor,
      asset: asset,
      contract: contract,
      feeKey: feeKey,
      inputsFingerprint: inputsFingerprint,
      expiresAt: expiresAt ?? approvedAt.add(AuthorizedTransferPlan.lifetime),
    );
  }

  test('an unchanged plan is still authorized', () {
    final approved = plan();
    expect(approved.compare(plan(), approvedAt.add(const Duration(seconds: 30))), AuthorizationMismatch.accepted);
  });

  test('a changed fee is not authorized', () {
    final approved = plan();
    expect(
      approved.compare(plan(feeKey: '12000'), approvedAt),
      AuthorizationMismatch.fee,
    );
  });

  test('a changed recipient is not authorized', () {
    final approved = plan();
    expect(
      approved.compare(plan(recipient: 'bcrt1qother'), approvedAt),
      AuthorizationMismatch.recipient,
    );
  });

  test('a changed amount is not authorized', () {
    final approved = plan();
    expect(
      approved.compare(plan(amountMinor: '200000'), approvedAt),
      AuthorizationMismatch.amount,
    );
  });

  test('a changed account is not authorized', () {
    final approved = plan();
    expect(
      approved.compare(plan(accountId: 'account-1'), approvedAt),
      AuthorizationMismatch.account,
    );
  });

  test('an expired authorization is not accepted even when the quote matches', () {
    final approved = plan(expiresAt: approvedAt);
    expect(
      approved.compare(plan(expiresAt: approvedAt), approvedAt.add(const Duration(seconds: 1))),
      AuthorizationMismatch.expired,
    );
  });

  test('changed inputs are not authorized when the fee stays the same', () {
    final approved = plan();
    expect(
      approved.compare(plan(inputsFingerprint: 'other:1'), approvedAt),
      AuthorizationMismatch.inputs,
    );
  });
}
