/// The transfer details a live fee quote was calculated for.
///
/// A later response must not replace the fee after the amount, recipient,
/// asset, or network has changed.
class LiveQuoteKey {
  const LiveQuoteKey({
    required this.amountText,
    required this.recipient,
    required this.assetId,
    required this.networkName,
  });

  final String amountText;
  final String recipient;
  final String assetId;
  final String networkName;

  bool matches(LiveQuoteKey other) {
    return amountText == other.amountText &&
        recipient == other.recipient &&
        assetId == other.assetId &&
        networkName == other.networkName;
  }
}
