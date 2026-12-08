# v36 release readiness

**Date:** 2026-12-08  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`, not pushed. Funding lock is `adf198c`. This note is on that branch.  
**Installed phone build:** `com.auvora.auvora_wallet` `1.0.0-alpha.5` versionCode 35 on Galaxy Note10+ SM-N975F  
**Proposed next build:** `1.0.0-alpha.6` / versionCode 36 / output `E:\AuvoraPortable\Release\GooglePlay\Builds\v36`  
**Decision:** do not build yet. Do not bump `versionCode`. Do not overwrite the v35 APK or AAB.

The proposed install, when it is built later, must use the existing signer (`1339d68f…a564`) and `adb install -r`. It must not uninstall the package or clear wallet data.

## What was verified

Stages 1–5 are the commits below. They were not reimplemented.

| Commit    | What it contains                                                                                                                      |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `bcb3d16` | Account form stays mounted on a failed sign-in, with the email kept and a second submit blocked while busy                            |
| `10c32d2` | Android Back follows the in-app setup action                                                                                          |
| `ad51d1c` | Welcome leads with create and import. Neither path needs an account                                                                   |
| `ecb8c3f` | Release UI stops treating demo data and seeded prices as confirmed market data                                                        |
| `767328c` | Handover for the work above, including the SDK path                                                                                   |
| `adf198c` | Public funding addresses locked. Seeded prices are not called last-known. A confirmed-zero portfolio no longer says it changed little |

`flutter test` in `apps/mobile`: **369 passed, 1 failed**.  
The failure is `test/reliability_test.dart`, “SyncEngine paints cache then survives partial chain failure”. It expects `syncDelayed == true` after one simulated chain failure. Actual value was false. `sync_engine.dart` and that test file have no diff against `8c7bc2b`. The engine comment says one struggling chain must not mark Home delayed. This failure is pre-existing. It is not a v36 regression.

`flutter analyze --no-fatal-infos lib test`: no errors. One warning, an unused import in `lib/account/vault_recovery_service.dart`. That file is not in the v36 commits. Infos are pre-existing style notes. Analyze exits 1 because that warning remains fatal.

Targeted regressions that passed with the suite, and again in the earlier targeted run:

- Failed registration keeps the form and blocks a second submit.
- Failed sign-in keeps the email and blocks a second submit.
- Android Back during setup calls the in-app back action.
- Welcome create and import move to local wallet stages without an account.
- `internalDemoControlsVisible(false)` is false. Widget tests run in debug, so the release tree is covered by that function rather than by `kDebugMode` inside the widget test.
- Seeded provider copy does not say “last known” or “cached”.
- A live provider with a price error may say last known. A seeded provider may not.
- A confirmed-zero portfolio summary is empty. An unconfirmed zero says “Some balances could not be refreshed.”
- `allowFundingAddresses` and `liveBroadcastEnabled` are both false.

## Device assessment (installed v35)

The owner had already reached Home with an empty wallet. No recovery phrase, private key, or passcode was captured. Screenshots `09`–`30` are in `E:\AuvoraPortable\QA\DeviceTesting\v35\Note10Plus\Screenshots`. Two Receive frames contain a full address and QR. Do not transcribe them.

| Check                                                               | Result                                                                                                                                                                                                       | Class                       |
| ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------- |
| Home, tabs, Assets, Activity, More, Security, Settings, Diagnostics | Opened. Empty wallet. Six assets at 0. Activity empty.                                                                                                                                                       | Observed                    |
| Prices                                                              | Diagnostics: CoinGecko, about 4 minutes old, not from cache, not offline. Bitcoin detail showed a live dollar price, not the seeded $64,210 row. 24h percents on a zero balance are the asset’s market move. | D, not B                    |
| “Your portfolio changed little today.” on $0                        | Seen on Home. Source no longer emits that line for a confirmed zero.                                                                                                                                         | A, fixed in source only     |
| Receive                                                             | Real QR and address for the selected network. Only a wrong-network warning. No statement that a withdrawal cannot be broadcast.                                                                              | E on the phone              |
| Security Center                                                     | Score 63, backup recorded, biometrics on. Review backup and Lock now were not tapped.                                                                                                                        | Observed                    |
| Appearance                                                          | Dark applied, then System restored.                                                                                                                                                                          | Passed                      |
| Airplane mode                                                       | Setting was 1 and the status icon showed airplane. Assets kept the last percents and $0.00 with no stale or offline label. Radios were turned back on afterward.                                             | A on v35                    |
| `svc wifi disable` before that                                      | Did not produce a confirmed offline screen. Do not use that capture as evidence.                                                                                                                             | Inconclusive                |
| Scroll frame stats                                                  | `dumpsys gfxinfo` reported 0 frames and a 4950 ms sentinel. Not a jank measurement.                                                                                                                          | Inconclusive                |
| More → Preview data                                                 | Present and collapsed on this release APK. Not opened. Source hides it outside debug.                                                                                                                        | A on v35                    |
| Permission Center                                                   | No connections. The screen shows `WC_PROJECT_ID not configured via --dart-define`.                                                                                                                           | F                           |
| Short background and resume                                         | Returned to Permission Center. No passcode screen appeared. A longer lock timeout was not measured.                                                                                                          | H for the timeout           |
| Railway                                                             | Not used by the price path. The API host was not retried on this walk. Account sign-in remains a separate defect plus the API 404.                                                                           | B remains for account calls |

## Receive safety

A warning on the current Receive screen is not sufficient. The screen already tells the sender the address is verified, and the app cannot broadcast a withdrawal while `liveBroadcastEnabled` is false.

`adf198c` sets `allowFundingAddresses` to false. The existing locked Receive UI then hides the QR, copy, and share actions and shows the blocked message: “Receive is temporarily unavailable on this build. Your keys stay on this device.” Signing, recovery cryptography, key derivation, and the vault format were not changed. No transaction was sent.

The phone still has funding unlocked. Users of the installed v35 build can still be shown a deposit address.

## GitHub and Vercel

`gh` is logged in as `jocinoci512`. Dependabot was re-read on 2026-12-08: 7 critical, 52 high, 52 medium, and 4 low open alerts. The September “5 high” count is stale. No packages were upgraded. The largest incompatible fix is Zod 3.25.76 to 4.6.6. Next.js 15.5.24 to 15.5.28 stays on the same release line.

Vercel authentication succeeded for the existing Hobby account. Projects `auvora-wallet-app-web` and `auvora-wallet-app-admin` are present, with staging projects beside them. The web project’s latest deployment target was null, and a `git-` preview hostname is attached. That is enough to treat a push of `development/v36` as a possible preview deployment. The in-repo GitHub Actions workflows do not list this branch as a push trigger, and `cd.yml` still runs on `main`. Those two facts do not make the Vercel preview safe.

`development/v36` was not pushed. `main` was not pushed. No tag was created. No integration was disconnected. Railway, domains, and the production API hostname were not changed.

## Still required before a build

1. Owner review of this note, including the funding lock and the fact that v35 on the phone is unchanged.
2. Choose individual dependency fixes. Next.js 15.5.28 is the closest critical patch. Do not jump Zod to 4.x as a group upgrade.
3. A decision that a push will not create a paid or unwanted Vercel preview, or an explicit choice to keep the commits only on E:.
4. The same signing certificate as v35, checked before Gradle runs.
5. Version bump to `1.0.0-alpha.6` and versionCode 36 only at build time, into `Builds\v36`, leaving `Builds\v35` untouched.
