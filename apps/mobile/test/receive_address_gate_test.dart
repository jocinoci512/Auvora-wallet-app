import 'package:auvora_wallet/portfolio/models.dart';
import 'package:auvora_wallet/state/wallet_controller.dart';
import 'package:auvora_wallet/transfer/receive_address_gate.dart';
import 'package:auvora_wallet/wallet_engine/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const eth = '0x9858effd232b4033e47d90003d41ec34ecaeda94';
  const btc = 'tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx';

  WalletController controller() {
    final wallet = WalletController();
    wallet.address = eth;
    wallet.wallet = WalletVaultRecord(
      walletId: 'qa-wallet',
      createdAt: DateTime.utc(2026, 1, 1),
      supportedChains: const [ChainId.ethereum, ChainId.bitcoin],
      activeAccountId: 'acct-0',
      accounts: [
        WalletAccountRecord(
          id: 'acct-0',
          name: 'Main',
          index: 0,
          addresses: const [
            WalletAddressRecord(
              chain: ChainId.ethereum,
              address: eth,
              derivationPath: "m/44'/60'/0'/0/0",
            ),
          ],
        ),
      ],
    );
    return wallet;
  }

  test('a missing network address is not replaced with another chain', () {
    final wallet = controller();
    expect(wallet.addressFor(AssetNetwork.ethereum), eth);
    expect(wallet.addressFor(AssetNetwork.bitcoin), isNull);
    expect(wallet.addressFor(AssetNetwork.bitcoin), isNot(eth));
  });

  test('an invalid address is not exposed as a QR or copy value', () {
    final blocked = ReceiveAddressDecision.evaluate(
      network: AssetNetwork.bitcoin,
      activeAccountAddress: eth,
      asset: null,
      fundingUnlocked: true,
    );
    expect(blocked.canExpose, isFalse);
    expect(blocked.address, isEmpty);
    expect(blocked.qrPayload, isEmpty);

    final ready = ReceiveAddressDecision.evaluate(
      network: AssetNetwork.ethereum,
      activeAccountAddress: eth,
      asset: null,
      fundingUnlocked: true,
    );
    expect(ready.canExpose, isTrue);
    expect(ready.address, eth);
    expect(ready.qrPayload, 'ethereum:$eth');
    expect(ready.qrPayload, endsWith(ready.address));
  });

  test('an asset from another network blocks the receiving code', () {
    final decision = ReceiveAddressDecision.evaluate(
      network: AssetNetwork.bitcoin,
      activeAccountAddress: btc,
      asset: const AssetHolding(
        id: 'eth',
        name: 'Ethereum',
        ticker: 'ETH',
        network: AssetNetwork.ethereum,
        balance: 0,
        priceUsd: 0,
        change24hPct: 0,
        color: 0,
      ),
      fundingUnlocked: true,
    );
    expect(decision.canExpose, isFalse);
    expect(decision.qrPayload, isEmpty);
  });

  test('production funding stays locked even with a valid address', () {
    final decision = ReceiveAddressDecision.evaluate(
      network: AssetNetwork.ethereum,
      activeAccountAddress: eth,
      asset: null,
      fundingUnlocked: false,
    );
    expect(decision.canExpose, isFalse);
    expect(decision.qrPayload, isEmpty);
  });
}
