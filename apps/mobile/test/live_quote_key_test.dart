import 'package:auvora_wallet/transfer/live_quote_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const original = LiveQuoteKey(
    amountText: '0.001',
    recipient: '5P2eQoLncuFMjAmNNF4PspnAXYNaDSE2t1gb5os76Svw',
    assetId: 'sol',
    networkName: 'solana',
  );

  test('a live quote matches only the same amount, recipient, asset, and network', () {
    expect(original.matches(original), isTrue);
    expect(
      original.matches(
        const LiveQuoteKey(
          amountText: '0.002',
          recipient: '5P2eQoLncuFMjAmNNF4PspnAXYNaDSE2t1gb5os76Svw',
          assetId: 'sol',
          networkName: 'solana',
        ),
      ),
      isFalse,
    );
    expect(
      original.matches(
        const LiveQuoteKey(
          amountText: '0.001',
          recipient: 'HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk',
          assetId: 'sol',
          networkName: 'solana',
        ),
      ),
      isFalse,
    );
    expect(
      original.matches(
        const LiveQuoteKey(
          amountText: '0.001',
          recipient: '5P2eQoLncuFMjAmNNF4PspnAXYNaDSE2t1gb5os76Svw',
          assetId: 'eth',
          networkName: 'ethereum',
        ),
      ),
      isFalse,
    );
  });
}
