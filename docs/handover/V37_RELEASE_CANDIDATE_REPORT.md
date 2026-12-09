# v37 private release candidate

**Date:** 2026-12-09  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`  
**Status:** private physical-device candidate. Not production-ready. Not published. Not a Google Play upload.

This build does not patch the live website or admin app. Those deployments remain on Next.js 15.5.24. Nothing was uploaded to Google Play. No payment was made. Railway, Vercel, GitHub, database, domain, and API connections were not changed.

## Source and tests

The signed APK was built from `919895fc46fb14bff4fd9733b61c699c25253282`.

| Commit    | Subject                                           |
| --------- | ------------------------------------------------- |
| `ffc2620` | Stop release screens from offering sample pairing |
| `919895f` | Mark the private candidate as `1.0.0-alpha.7`     |

Parent of that pair is `64fcb502281ffad4b8a289dffb6057267ab00c2a`. Derivation, vault format, transaction signing, application ID, and the signing certificate were not changed. `liveBroadcastEnabled` and `allowFundingAddresses` stay false. Every per-chain mainnet broadcast flag stays false. `isReleaseCandidate` stays false because the version string does not contain `-rc.`.

Before the build, `flutter analyze --no-fatal-infos` exited 0 with 35 infos and no warnings. `flutter test` in `apps/mobile` reported **376 passed, 0 failed**.

The release build printed a future-Flutter warning: `mobile_scanner`, `package_info_plus`, and `share_plus` still apply the Kotlin Gradle plugin. The build completed. No `--dart-define` was passed. No AAB was built.

## Artifact

| Item               | Value                                                                                                              |
| ------------------ | ------------------------------------------------------------------------------------------------------------------ |
| Version name       | `1.0.0-alpha.7`                                                                                                    |
| Version code       | 37                                                                                                                 |
| Application ID     | `com.auvora.auvora_wallet`                                                                                         |
| APK                | `E:\AuvoraPortable\Release\GooglePlay\Builds\v37\auvora-wallet-37.apk`                                             |
| APK SHA-256        | `849DE98B93EF28CB85A292F9E0EDD7415B7337E37ED34CFDB8D471FB8EE4EAB5`                                                 |
| APK size           | 89,357,707 bytes                                                                                                   |
| Build type         | Release. The manifest has no `debuggable` attribute. Package flags omit `DEBUGGABLE`. `allowBackup` is false.      |
| Signer SHA-256     | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564`                                                 |
| Signer SHA-1       | `a26ab1bd42a9a93eee9e26452683939d106b3cb2`                                                                         |
| minSdk / targetSdk | 24 / 36                                                                                                            |
| Native ABIs        | `arm64-v8a`, `armeabi-v7a`, `x86_64`                                                                               |
| v36 APK            | Still present. SHA-256 `F7D5EB558A2DA439B5A959375BFD62DFAF5217D06943513BBE38A0B86AF71F69`. It was not overwritten. |
| v35 APK            | Still present. SHA-256 `807EEA4C71CE0FF8E21C31E0A1EDEEA7B0F0431095A94A2DE8359858792FC949`. It was not overwritten. |

`aapt` badging reported `com.auvora.auvora_wallet`, versionCode 37, versionName `1.0.0-alpha.7`, and the label Auvora Wallet. `apksigner` reported the same certificate as v35 and v36.

## Install

`adb install -r` succeeded. The package was not uninstalled and its data was not cleared.

| Item                      | Value                                                     |
| ------------------------- | --------------------------------------------------------- |
| Phone                     | Galaxy Note10+ SM-N975F, serial `RF8MC0GDVJM`, Android 12 |
| versionCode / versionName | 37 / `1.0.0-alpha.7`                                      |
| firstInstallTime          | `2026-12-08 21:33:29` (unchanged from the v35 install)    |
| lastUpdateTime            | `2026-12-09 02:24:09`                                     |
| pkgFlags                  | `HAS_CODE`, `ALLOW_CLEAR_USER_DATA`                       |

After launch, Home opened on the existing wallet. Biometrics were still on. More shows the same truncated address as the v35 and v36 walks, `0x094c…e85c`, and Copy is locked. Total balance is $0.00, with zero holdings for the supported assets. No recovery phrase, passcode, or private key was captured.

## Device results

### Outstanding v36 checks, before this APK

These were done on the installed v36 build, then the network was restored.

- Airplane mode produced `You appear offline. Cached 6m ago.` after a Home refresh, together with `Live prices are unavailable.` The truncated address and $0.00 remained.
- Airplane mode was then turned off. The setting returned to 0. The offline sentence cleared.
- After reconnect, Home said prices were temporarily unavailable and that last known values were being shown. That is an honest delay, not a successful price refresh and not a crash.
- Account sign-in and account creation both showed `That resource was not found. Please try again.` The form stayed filled. This is the Railway 404. It is not an account success and it is not the offline sentence.
- A second Sign in tap could not be shown to overlap the first, because the 404 returned too quickly. The source still ignores a submit while the account call is busy.
- No fatal crash was observed. `AndroidRuntime` had no error lines in the captured log after the v37 walk.

### v37 visual and functional walk

Light and dark screenshots are in `E:\AuvoraPortable\QA\DeviceTesting\v37\AUVORA_V37_SCREENSHOTS.zip`. Dumps stayed on the E: drive and are not in git.

Confirmed on the installed v37 app:

- Home says Total balance, shows one Send and one Receive, and uses the local geometric asset marks.
- A confirmed zero is labeled as a balance. The 24h line is labeled `24h market`. On the light Assets screenshot, that line’s sampled color is the muted gray `#4E5F5E`, not the success or danger color.
- Assets and Activity filter chips fit on the screen when the list is at the top, including `24h market`, `Balance`, and `Cancelled`.
- Receive says receiving is unavailable. Copy address and Share address are disabled. No QR and no deposit address are shown.
- Send says nothing is broadcast and that receiving is not available in this release.
- Connect an app does not show `Use sample pair code` or `Try sample Uniswap pairing`. The status line says WalletConnect is not connected. The desktop field still shows the placeholder `AUVR-7K2M`. That is hint text, not a button that submits a sample pairing.
- Permission Center says WalletConnect is not connected. It does not show the raw `WC_PROJECT_ID` fallback, and it has no connections.
- Ethereum detail shows a live unit price (about $1,426, not the seeded $3,240.12), a chart labeled `7D market price`, Copy address (locked), Swap unavailable, and Buy unavailable.
- About shows `Version 1.0.0-alpha.7` and channel alpha.
- Diagnostics showed sync idle, not from cache, not offline, failed chains none, cache 3/2, network requests/failures 24/14, retries 0, last updated `2026-12-09T02:29:40`. The failure count is shown. It is not a current failed-chain state.
- Dark mode text is readable. Status-bar icons stay visible. Theme was returned to System after the dark captures.
- Security Center opened without showing a recovery phrase. Lock now and Remove wallet were not used.

## Security and product limits

Funding addresses stay locked. Mainnet broadcast stays disabled. No customer screen in this walk offered a usable deposit address, QR, copy, or share. Sample pairing actions are absent from the release UI. Demo portfolio controls stay behind the debug-only gate.

No new credential was created. The signing certificate did not change.

Account, vault backup to the server, and session success remain blocked while `api.auvorawallet.com` answers HTTP 404 from Railway. The owner’s report that the Railway trial is unpaid still stands. This pass did not pay, restore, or restart Railway.

Production web remains deployment `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` at commit `8c7bc2b`, Next.js 15.5.24. Production admin remains `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` at `8fc2be7`. The isolated Next.js 15.5.29 hotfix and the Zod 4 assessment were not merged and were not deployed. Dependabot on the default branch was last counted at 115 open alerts. That count was not redone in this pass, and production was not patched.

## GitHub

`development/v36` was pushed from `64fcb50` to `16e973423dc2b61ce58f6d5bb04fe647f8760453`. `main` was not pushed. No tag was created. No force-push was used.

The three new commits touch `apps/mobile` and `docs/handover` only. They do not touch `apps/web`, `apps/admin`, `apps/docs`, `packages/`, `pnpm-lock.yaml`, `package.json`, or `turbo.json`.

Vercel created six preview records for the tip `16e9734`. Every record has no production target. At the time they were read, four were `CANCELED` and two were still `QUEUED`:

- web `dpl_GvMLMo9WoMBviGyVyrNzcJ5aKE4J` (queued, target null)
- admin staging `dpl_84xvc8qVcC6XiyRwpYCAoWR6uDXt` (queued, target null)
- web staging `dpl_9tChwawzJ9BzhtRWFLmrghdCDaGA` (canceled)
- `auvora-web-staging` `dpl_AAAGoEnFnUQLSsHr5o27MgGhF6eh` (canceled)
- admin `dpl_H2HQwPNKVQwbarfqbS8dkc8HuJfx` (canceled)
- `auvora-admin-staging` `dpl_EejjabEAYBbZfB3tYGfuSci9qnGs` (canceled)

The version commit and the pairing-copy commit had no deployment records of their own. Production web and admin were not replaced by this push. GitHub still reports 115 Dependabot alerts on the default branch (7 critical, 52 high, 52 moderate, 4 low).

A new git bundle is `E:\AuvoraPortable\Release\GitBackups\auvora-v37-rc-2026-12-09.bundle` (8,114,488 bytes). It contains `development/v36` at `16e9734`, the hotfix at `5de0c43`, the Zod branch at `de193fc`, and `main` at `8c7bc2b`. `git bundle verify` said the history is complete. It is on the same E: drive as the checkout, so it does not protect against loss of that drive. Older bundles were kept.

## Play blockers

This candidate is not a Play submission.

- No AAB was built.
- Organization verification is still open.
- Privacy and Terms are still drafts.
- KYC retention is undecided.
- Funding is locked and broadcast is off, so this is not a live send or receive wallet.
- Railway is still offline, so account creation cannot complete.

## Remaining defects

- The Connect pairing field still hints `AUVR-7K2M` even though the sample actions are gone.
- Prices can remain temporarily unavailable for a short time after the radio returns. The app says so.
- Account calls fail visibly with the not-found error while the API is offline.
- The release build warns that three plugins still apply the Kotlin Gradle plugin. A future Flutter version can fail that build until those plugins are upgraded.
