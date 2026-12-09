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

The later transaction-safety source changes are not in this APK. A replacement QA APK was not built in that pass, and this file was not overwritten.
