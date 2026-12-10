# QA Android environment

**Date:** 2026-12-09

## Identity

| Item           | Production v37                                                     | QA APK                                                             |
| -------------- | ------------------------------------------------------------------ | ------------------------------------------------------------------ |
| Application id | `com.auvora.auvora_wallet`                                         | `com.auvora.auvora_wallet.qa`                                      |
| Label          | Auvora Wallet                                                      | Auvora Wallet QA                                                   |
| versionName    | 1.0.0-alpha.7                                                      | 1.0.0-alpha.7                                                      |
| versionCode    | 37                                                                 | 37                                                                 |
| Signer SHA-256 | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564` | `4ccddc5af136206652c2e8cfeb6c9eae6d7231c5d290d79bb2efdf8e1be2da54` |

The QA signer is the Android debug certificate. The Play upload certificate was not used. `allowBackup` is false. There is no shared content provider. Flutter secure storage and preferences follow the application id, so the QA sandbox is separate. The `auvora` and `wc` schemes can show an Android chooser when both apps are installed. That does not share wallet files.

The production application id and release signing config are unchanged when `auvoraQa` is not set.

## Build

```text
flutter build apk --release -PauvoraQa=true ^
  --dart-define=AUVORA_QA_APP=true ^
  --dart-define=AUVORA_NETWORK_ENV=testnet ^
  --dart-define=AUVORA_QA_LOCAL_SOLANA=true ^
  --dart-define=TESTNET_BROADCAST_ENABLED=true ^
  --dart-define=AUVORA_ALLOW_LOCAL_API=true ^
  --dart-define=AUVORA_API_BASE_URL=http://127.0.0.1:4000
```

Local API access is ignored unless `AUVORA_QA_APP` is also true. A production build still defaults to `https://api.auvorawallet.com` and rejects loopback.

Solana broadcast in this binary also requires the QA flag, testnet mode, the local Solana flag, and RPC `127.0.0.1:8899`. EVM, Bitcoin, and Tron broadcast defines stay off.

The home shell shows `AUVORA WALLET QA · TESTNET` when `AUVORA_QA_APP` is true.

## Installed check

Both packages are on the Galaxy Note10+.

- `com.auvora.auvora_wallet` firstInstallTime `2026-12-08 21:33:29`, lastUpdateTime `2026-12-09 02:24:09`. That is the existing v37 install. It was not replaced.
- `com.auvora.auvora_wallet.qa` firstInstallTime `2026-12-09 17:53:32`.

The phone lock screen was up, so the QA welcome screen was not captured. No recovery phrase was entered.

## Artifact

`E:\AuvoraPortable\Release\QA\Solana\auvora-wallet-qa.apk`  
SHA-256 `FF536063DEBC76B59BB0C5501135DF22AC3CC8AB8CE73F1432ECE820CBFD4A98`  
85.2 MB. The v35, v36, and v37 APKs were not overwritten.

A later QA APK was built from `32de0bd` and saved separately. The original file above was not overwritten.

`E:\AuvoraPortable\Release\QA\Solana\qa-32de0bd\auvora-wallet-qa-32de0bd.apk`  
SHA-256 `813E02CAC36B7E0A1DE6174127B52F5B2A98DB58036933B2C0237819F1848495`  
89,783,703 bytes. Package `com.auvora.auvora_wallet.qa`, label Auvora Wallet QA, versionName `1.0.0-alpha.7`, versionCode 37. Signer SHA-256 `4ccddc5af136206652c2e8cfeb6c9eae6d7231c5d290d79bb2efdf8e1be2da54`, the same debug certificate as the previous QA APK. The build used `-PauvoraQa=true`, testnet, local Solana, and testnet broadcast enabled. EVM, Bitcoin, and Tron broadcast defines stayed off.

It was installed with `adb install -r` on 2026-12-09. QA `firstInstallTime` stayed `2026-12-09 17:53:32` and `lastUpdateTime` became `2026-12-09 21:14:16`. Production `lastUpdateTime` stayed `2026-12-09 02:24:09`. Neither application's data was cleared.

Physical check the same day, with the QA package in front and the phone unlocked: the banner read `AUVORA WALLET QA · TESTNET`, with `LOCAL QA` and `broadcast ON · mainnet OFF`. Assets lists separate rows for USDT ERC20, USDC ERC20, USDT SPL, USDC SPL, Binance-Peg USDT, USDT TRC20, Polygon USDT, Polygon USDC, and bridged USDC.e. SPL and TRC20 rows said `Not confirmed`. Several EVM rows said `0`. Hide zero kept the `Not confirmed` rows. Receive stayed locked. Screenshots of those non-sensitive screens are under `E:\AuvoraPortable\QA\DeviceTesting\qa-32de0bd`.

## Corrective QA update, 2026-12-09

Two APKs were built from the same authorized update. The first, `7f9e4f4`, still reached Home when the Samsung Cancel button was tapped. `2423f70` turns sticky biometric auth off for unlock. That is the APK installed on the phone.

`E:\AuvoraPortable\Release\QA\Solana\qa-2423f70\auvora-wallet-qa-2423f70.apk`  
SHA-256 `FDC7FDEF8FA4F5ABE9AA72D57DF501D2EA7A920B0A3A7BF8A614D97D000D584B`  
89,800,087 bytes. Source commit `2423f70`. Package `com.auvora.auvora_wallet.qa`, label Auvora Wallet QA, versionName `1.0.0-alpha.7`, versionCode 37. Signer SHA-256 `4ccddc5af136206652c2e8cfeb6c9eae6d7231c5d290d79bb2efdf8e1be2da54`. Same dart-defines as the `32de0bd` QA build. Production `allowFundingAddresses` and `liveBroadcastEnabled` stay false. EVM, Bitcoin, and Tron broadcast defines stayed off.

The earlier file from `7f9e4f4` was kept and is not the installed build:  
`E:\AuvoraPortable\Release\QA\Solana\qa-7f9e4f4\auvora-wallet-qa-7f9e4f4.apk`  
SHA-256 `51A699BBA77D80102621A9E791B09DC59143B41CB99FF710C83E890F79A47EB0`.

`adb install -r` updated the QA package only. QA `firstInstallTime` stayed `2026-12-09 17:53:32`. QA `lastUpdateTime` became `2026-12-09 22:44:45`. Production `firstInstallTime` stayed `2026-12-08 21:33:29` and `lastUpdateTime` stayed `2026-12-09 02:24:09`. Neither application's data was cleared.

After that install, force-stop and relaunch showed the Samsung prompt "Unlock Auvora". Tapping Cancel, including a second time after another force-stop, left the QA app on "Unlock with biometrics or enter your passcode". Home was not shown. No passcode or recovery phrase was entered. The disposable QA wallet was not opened past that screen, so local SOL, Receive test SOL, funding, recovery import, and a transfer are still waiting for the owner to unlock. The v37 app was not opened.

## On-device local SOL prepare update

The installed `2423f70` build still called `POST /api/v1/wallets/transfers/prepare` before signing. That account review gate needs a signed-in customer, an access token, and the Nest wallet service. It does not estimate Solana fees or sign. With `127.0.0.1:4000` down, the 0.1 SOL attempt stopped before signing.

A corrective QA APK is required so native local SOL on the QA package can prepare on device after the approved genesis check. Account prepare stays for other assets. Production broadcast and receiving locks stay false. Previous QA APKs are kept under `E:\AuvoraPortable\Release\QA\Solana`.

`E:\AuvoraPortable\Release\QA\Solana\qa-908b010\auvora-wallet-qa-908b010.apk`  
SHA-256 `1B439327B98DF256F6043FCF7087AA252EC1A064142484C54976BFF8A2A50705`  
89,800,087 bytes. Source commit `908b010`. Package `com.auvora.auvora_wallet.qa`, label Auvora Wallet QA, versionName `1.0.0-alpha.7`, versionCode 37. Signer SHA-256 `4ccddc5af136206652c2e8cfeb6c9eae6d7231c5d290d79bb2efdf8e1be2da54`. Same dart-defines as the earlier QA builds.

`adb install -r` updated the QA package only. QA `firstInstallTime` stayed `2026-12-09 17:53:32`. QA `lastUpdateTime` became `2026-12-10 19:31:51`. Production `lastUpdateTime` stayed `2026-12-09 02:24:09`. Neither application's data was cleared.
