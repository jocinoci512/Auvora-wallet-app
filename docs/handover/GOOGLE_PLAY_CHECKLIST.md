# Google Play checklist — Auvora Wallet LLC

**As of:** 2026-12-05  
**Publication status:** not submitted. Play stays paused.  
**Official target API rule used:** [Play Console target API requirements](https://support.google.com/googleplay/android-developer/answer/11926878). New apps must target **API 36** as of 31 August 2026. This app’s `targetSdk` is 36 (`apps/mobile/android/app/build.gradle.kts`).

Organization account progress reported by the owner (not visible inside the repo):

- Organization account type selected
- Developer name step done
- Payments profile step in progress
- Google showed D-U-N-S **135493071** and the Sheridan, WY address for confirmation
- Organization verification **not** finished
- Store listing **not** published

LLC registration and a D-U-N-S number do **not** authorize money transmission, exchange, or custody of customer crypto.

---

## App identity (do not change without approval)

| Item                     | Value                                                                  | Evidence                                                                                     |
| ------------------------ | ---------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| App name                 | Auvora Wallet                                                          | Store listing draft                                                                          |
| Package                  | `com.auvora.auvora_wallet`                                             | `build.gradle.kts` / APK badging                                                             |
| versionName              | 1.0.0-alpha.5 on `main`. Private phone candidate is 1.0.0-alpha.7.     | `pubspec.yaml` on each branch                                                                |
| versionCode              | 35 on `main`. Private phone candidate is 37.                           | `pubspec.yaml`, `release_config.dart`                                                        |
| minSdk                   | 24                                                                     | `build.gradle.kts`                                                                           |
| targetSdk                | 36                                                                     | Meets the Aug 31, 2026 new-app rule                                                          |
| AAB                      | `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.aab` | Built 2026-09-12, SHA-256 `54580A965E9CD9DA443EB9B7449733585CED8D96A4240AFFB3AA04BE3B5AFB86` |
| Test APK                 | `...\Builds\v35\auvora-wallet-35.apk`                                  | SHA-256 `807EEA4C71CE0FF8E21C31E0A1EDEEA7B0F0431095A94A2DE8359858792FC949`                   |
| App signing cert SHA-256 | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564`     | `apksigner` on that APK. Keystore file is **not** in Git.                                    |
| Icon                     | `Release\GooglePlay\Icon\play-icon-512.png`                            | Present                                                                                      |
| Feature graphic          | `Release\GooglePlay\FeatureGraphic\feature-graphic-1024x500.png`       | Present                                                                                      |
| Splash                   | Android 12 launch theme in the Flutter Android project                 | Not re-screenshotted 2026-12-05                                                              |

The private v36 APK at `E:\AuvoraPortable\Release\GooglePlay\Builds\v36\auvora-wallet-36.apk` is a sideload candidate only. No v36 AAB exists. Do not upload either artifact.

Signing plan (no private material): `E:\AuvoraPortable\Release\GooglePlay\Signing\SIGNING_STRATEGY.md`.

`*.jks`, `*.keystore`, and `key.properties` are gitignored.

---

## Permissions (release manifest)

From `apps/mobile/android/app/src/main/AndroidManifest.xml`:

- `INTERNET`
- `CAMERA` (QR scan)
- `USE_BIOMETRIC`
- `USE_FINGERPRINT`
- `POST_NOTIFICATIONS` is **removed** from the merged manifest on purpose

Backup is disabled (`android:allowBackup="false"`).

---

## Policy paperwork already drafted

Copies live in `E:\AuvoraPortable\Release\GooglePlay\OWNER_REVIEW\`.

| Need                  | File                                                | Ready to submit?                                            |
| --------------------- | --------------------------------------------------- | ----------------------------------------------------------- |
| Policy worksheet      | `Compliance\GOOGLE_PLAY_POLICY_WORKSHEET.md`        | Draft for the owner                                         |
| Data safety           | `DataSafety\DATA_SAFETY_WORKSHEET.md`               | Draft; counsel should confirm                               |
| Financial features    | `FinancialFeatures\FINANCIAL_FEATURES.md`           | Draft                                                       |
| Account deletion URL  | `Declarations\ACCOUNT_DELETION_URL.txt`             | URL exists in product; page is not a final legal policy     |
| Deletion behavior     | `AccountDeletion\DELETION_MATRIX.md`                | Engineering matrix, not a statute                           |
| Reviewer instructions | `AppAccess\REVIEWER_INSTRUCTIONS.md`                | Draft                                                       |
| Reviewer login        | Status only in `AppAccess\REVIEW_ACCOUNT_STATUS.md` | Password stays in `E:\AuvoraPortable\Secrets\play\`         |
| Listing copy          | `StoreListing\store-listing-v35.md`                 | Matches “send/buy/swap not live”                            |
| Privacy policy URL    | `https://auvorawallet.com/legal/privacy`            | **NEEDS COUNSEL** — page is a draft                         |
| Terms URL             | `https://auvorawallet.com/legal/terms`              | **NEEDS COUNSEL**                                           |
| Screenshots           | `Screenshots\Phone\v35\PlayReady`                   | 8 files; distinctness of welcome/account frames is doubtful |

---

## What the app actually does with money

Use this in the Financial features form. Do not upgrade it.

| Capability                                 | Live in v35?                      |
| ------------------------------------------ | --------------------------------- |
| User holds their own keys on the device    | Yes (self-custody)                |
| Show public receive addresses and QR codes | Yes                               |
| Portfolio and public price display         | Yes, when price providers respond |
| Broadcast a transaction to mainnet         | **No**                            |
| Buy or sell crypto for fiat inside the app | **No**                            |
| Swap, bridge, stake                        | **No**                            |
| Auvora holds customer crypto               | **No** (do not claim custody)     |

If those deferred features are turned on later, the Play declaration, licenses, and counsel review have to be done again. Nothing in this repo is a license to transmit or exchange money.

---

## Blockers before Internal testing upload

- [ ] Owner finishes Play organization verification
- [ ] Owner explicitly says to upload
- [ ] Privacy and Terms are counsel-final, or Play is only a closed internal track the owner accepts with draft links (owner decision; engineering will not pretend they are final)
- [ ] Listing text does not say users can send, buy, or swap today
- [ ] Screenshots retaken from the exact binary you upload
- [ ] AAB signer still `1339d68f…a564`
- [ ] `liveBroadcastEnabled` still false

## Blockers before production

Everything above, plus:

- [ ] Legal operator block on the website matches the Play organization
- [ ] KYC retention language approved if the form asks about ID storage
- [ ] Data safety submitted and consistent with real collection (account email, device/session data, public addresses sent to RPC providers, no recovery phrase uploaded)
- [ ] Dependabot high issues reviewed
- [ ] Physical device pass on the release build recorded after 2026-12-05

---

## Console actions that are paused

Do not create a production release.  
Do not upload the AAB until the owner asks.  
Do not run PEPK / key export until the owner is at the keyboard.
