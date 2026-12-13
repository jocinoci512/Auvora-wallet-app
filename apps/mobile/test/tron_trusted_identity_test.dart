import 'package:auvora_wallet/release/auvora_qa_tron_local.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(AuvoraQaTronLocal.clearTrustedGenesisForTests);

  test('TRC20 refuses signing without an independently established identity', () {
    expect(() => AuvoraQaTronLocal.requireTrustedGenesis(), throwsStateError);
  });

  test('a trusted genesis can be pinned once and reused', () {
    const genesis = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    AuvoraQaTronLocal.establishTrustedGenesis(genesis);
    expect(AuvoraQaTronLocal.requireTrustedGenesis(), genesis);
    expect(
      () => AuvoraQaTronLocal.establishTrustedGenesis(
        'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      ),
      throwsStateError,
    );
  });
}
