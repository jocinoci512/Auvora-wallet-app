import '../portfolio/models.dart';
import 'address_validation.dart';

/// Decides whether Receive may show a QR or offer copy and share.
///
/// The displayed address, the QR payload, and the copied value are the same
/// active-account address. A failed format or network check exposes nothing.
class ReceiveAddressDecision {
  const ReceiveAddressDecision({
    required this.canExpose,
    required this.address,
    required this.qrPayload,
    required this.message,
  });

  final bool canExpose;
  final String address;
  final String qrPayload;
  final String message;

  static ReceiveAddressDecision evaluate({
    required AssetNetwork network,
    required String? activeAccountAddress,
    required AssetHolding? asset,
    required bool fundingUnlocked,
  }) {
    if (!fundingUnlocked) {
      return const ReceiveAddressDecision(
        canExpose: false,
        address: '',
        qrPayload: '',
        message: 'Receiving is locked on this build.',
      );
    }
    if (!AddressValidation.canReceiveOnDevice(network)) {
      return const ReceiveAddressDecision(
        canExpose: false,
        address: '',
        qrPayload: '',
        message: 'This network cannot show a deposit address yet.',
      );
    }
    if (asset != null && asset.network != network) {
      return const ReceiveAddressDecision(
        canExpose: false,
        address: '',
        qrPayload: '',
        message: 'The selected asset does not belong to this network.',
      );
    }
    final address = activeAccountAddress?.trim() ?? '';
    if (address.isEmpty) {
      return const ReceiveAddressDecision(
        canExpose: false,
        address: '',
        qrPayload: '',
        message: 'No address is ready for this wallet, account, and network.',
      );
    }
    final check = AddressValidation.validate(address, expected: network);
    if (!check.ok) {
      return ReceiveAddressDecision(
        canExpose: false,
        address: '',
        qrPayload: '',
        message: check.message ?? 'This address did not pass checks for this network.',
      );
    }
    final qr = buildPaymentUri(network: network, address: address);
    final parsed = AddressValidation.parsePaymentUri(qr);
    if (parsed.address != address || !qr.endsWith(address)) {
      return const ReceiveAddressDecision(
        canExpose: false,
        address: '',
        qrPayload: '',
        message: 'The receiving code did not match this address.',
      );
    }
    return ReceiveAddressDecision(
      canExpose: true,
      address: address,
      qrPayload: qr,
      message: 'Address format verified. Confirm the first and last characters.',
    );
  }
}
