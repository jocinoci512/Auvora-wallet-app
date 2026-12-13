import 'package:auvora_wallet/release/qa_disposable_wallet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('production defaults do not unlock a session for the disposable address', () {
    expect(
      QaDisposableWallet.allowsUnlockedSession(
        QaDisposableWallet.publicTestEthereumAddress,
      ),
      isFalse,
    );
    expect(
      QaDisposableWallet.allowsUnlockedSession(
        '0x3087549d2da4b6d1f959e7d2a3784c8382560ebb',
      ),
      isFalse,
    );
  });
}
