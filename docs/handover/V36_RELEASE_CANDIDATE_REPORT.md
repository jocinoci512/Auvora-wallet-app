# v36 private release candidate

**Date:** 2026-12-09  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`  
**Status:** private physical-device candidate. Not production-ready. Not published. Not a Google Play upload.

This build does not patch the live website or admin app. Those deployments remain on Next.js 15.5.24 until an approved production deployment.

## Source and artifact

| Item               | Value                                                                        |
| ------------------ | ---------------------------------------------------------------------------- |
| Source commit      | `75288ecadd41ba94b98f5753b2f9355c00f2c498`                                   |
| Commit subject     | `chore(mobile): mark the private v36 release candidate`                      |
| Version name       | `1.0.0-alpha.6`                                                              |
| Version code       | 36                                                                           |
| Application ID     | `com.auvora.auvora_wallet`                                                   |
| APK                | `E:\AuvoraPortable\Release\GooglePlay\Builds\v36\auvora-wallet-36.apk`       |
| APK SHA-256        | `F7D5EB558A2DA439B5A959375BFD62DFAF5217D06943513BBE38A0B86AF71F69`           |
| APK size           | 89,275,783 bytes (85.1 MiB)                                                  |
| Build type         | Release. `aapt` did not mark it debuggable. Package flags omit `DEBUGGABLE`. |
| Signer SHA-256     | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564`           |
| Signer SHA-1       | `a26ab1bd42a9a93eee9e26452683939d106b3cb2`                                   |
| minSdk / targetSdk | 24 / 36                                                                      |
| v35 APK            | Still present. It was not overwritten.                                       |

`aapt` badging on the copied APK reported `com.auvora.auvora_wallet`, versionCode 36, versionName `1.0.0-alpha.6`, and the label Auvora Wallet. `apksigner` reported the same certificate as the installed v35 APK, so `adb install -r` was compatible. No replacement signing key was created. The APK was built with `flutter build apk --release` and no `--dart-define`.

The binary contains `api.auvorawallet.com`. It does not contain `BEGIN PRIVATE KEY`, `BEGIN MNEMONIC`, or `AUVORA_ALLOW_LOCAL_API`. Strings for `localhost`, `127.0.0.1`, and `10.0.2.2` are present because the fail-closed local-API guard compiles those literals in. They are not a configured endpoint. `allowFundingAddresses` appears as a field name; the compiled customer value is false.

## Installed version

Phone: Galaxy Note10+ SM-N975F, serial `RF8MC0GDVJM`, Android 12, API 31.

| Check            | Result                                                                                                                                                    |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Install command  | `adb install -r` of the APK above. The package was not uninstalled. App data was not cleared.                                                             |
| versionCode      | 36                                                                                                                                                        |
| versionName      | `1.0.0-alpha.6`                                                                                                                                           |
| Application ID   | `com.auvora.auvora_wallet`                                                                                                                                |
| firstInstallTime | `2026-12-08 21:33:29` (unchanged from the v35 install)                                                                                                    |
| lastUpdateTime   | `2026-12-09 01:08:21` phone time                                                                                                                          |
| Launch           | `MainActivity` resumed. No `FATAL EXCEPTION` in the captured error log.                                                                                   |
| Install result   | `adb install -r` succeeded. The package was not removed and app data was not cleared.                                                                     |
| Wallet data      | Survived. Home showed the same truncated address as v35. A later cold start opened the existing passcode screen instead of Welcome. No digit was entered. |

## Automated tests

Full `flutter test` in `apps/mobile`, run before the version bump: **369 passed, 1 failed**.

The failure is `test/reliability_test.dart`, “SyncEngine paints cache then survives partial chain failure”. It expects `syncDelayed == true` after one simulated chain failure. The engine returned false. `sync_engine.dart` and that test have no diff against `8c7bc2b`. The product comment says one struggling chain must not mark Home delayed. This is a pre-existing test mismatch. The threshold was not changed to make the test pass.

`flutter analyze --no-fatal-infos`: no errors. One pre-existing warning, an unused import in `lib/account/vault_recovery_service.dart`. Analyze exits 1 because that warning is fatal. It was not part of the version change.

After the version bump, the focused safety tests passed: beta feedback identity, v36 safety, startup, account-form network failure, setup back navigation, and release identity. `marketingVersion` is `1.0.0-alpha.6`. `isReleaseCandidate` stays false because that flag looks for `-rc.` in the version string. `liveBroadcastEnabled` and `allowFundingAddresses` stay false. `buildLabel` stays `Version 1.0`.

## Physical-device results

The disposable wallet already existed before the update. Home after install showed “Good morning”, “Protected · biometrics”, `$0.00`, “Your wallet is ready”, and “Receive is temporarily unavailable”. The truncated address prefix matched the v35 walk (`0x094c…e85c`). Combined with the unchanged `firstInstallTime`, the existing wallet data remained accessible. No recovery phrase, private key, passcode, or token was captured.

Screenshots are outside Git:

`E:\AuvoraPortable\QA\DeviceTesting\v36\Note10Plus\Screenshots`

| File                                                     | What it shows                                                    |
| -------------------------------------------------------- | ---------------------------------------------------------------- |
| `01-home.png`                                            | Empty wallet, funding unavailable, redacted address              |
| `02-receive.png`                                         | Receive (locked), funding QR disabled, copy and share off        |
| `03-assets.png`                                          | Six assets at 0, market 24h moves                                |
| `04-activity.png`                                        | No transactions yet                                              |
| `05-more.png` through `07-more-bottom.png`               | Settings, guidance, Web3, Security Center entry, no Preview data |
| `08-asset-eth.png`                                       | Ethereum detail, chart, Copy address (locked)                    |
| `09-diagnostics.png` through `11-diagnostics-prices.png` | Sync counters and CoinGecko price source                         |
| `12-appearance.png`                                      | System theme                                                     |
| `13-appearance-dark.png`                                 | Dark theme, then System was restored                             |

UI dumps sit beside that folder and are not committed. They were not transcribed where they could contain a full address.

| Check                                  | Result                                                                                                                                                                                                           | Class                                                                      |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| Home                                   | Empty wallet, `$0.00`, funding message, no sample portfolio                                                                                                                                                      | Passed                                                                     |
| Assets                                 | Six assets at 0. 24h percents are market moves, not a personal gain                                                                                                                                              | Passed                                                                     |
| Asset detail                           | Ethereum opened. Copy address is locked. Send, Swap, and Buy were not used                                                                                                                                       | Passed for the lock                                                        |
| Activity                               | Empty. Copy does not invite a deposit                                                                                                                                                                            | Passed                                                                     |
| Receive                                | Locked title, blocked message, no QR, copy and share disabled. Bitcoin preview stayed truncated (`bc1qgv…nxcm`)                                                                                                  | Passed                                                                     |
| More                                   | Scrolled to Remove wallet. No Preview data and no sample-portfolio control. Remove wallet and Lock now were not tapped                                                                                           | Passed                                                                     |
| Diagnostics                            | Sync idle, offline no, failed chains none, 24 requests / 14 failures, cold start 718 ms, last sync 3978 ms                                                                                                       | Observed                                                                   |
| Prices                                 | Price provider CoinGecko. Freshness “6m ago · live”. Seeded ETH in source is 3240.12. The phone showed a different quote, so this was not the seeded table                                                       | D, live provider                                                           |
| Alchemy / WalletConnect / on-ramp keys | Absent in Diagnostics                                                                                                                                                                                            | Passed for release isolation                                               |
| Appearance                             | Dark applied, then System restored. System was selected afterward                                                                                                                                                | Passed                                                                     |
| Biometrics                             | Home still said “Protected · biometrics”. Lock now was not tapped                                                                                                                                                | Observed, not a re-enrollment test                                         |
| Wallet persistence                     | Same install time and the same truncated address after the update. After `force-stop`, cold start took 248 ms and opened the existing unlock screen. Home was not reopened because the passcode was not entered. | Passed. The wallet and lock survived. Home-after-unlock was not rechecked. |
| Welcome, create, import                | Not re-walked. A wallet already existed, so this install does not prove a first-run path                                                                                                                         | Not retested on device. Covered by widget tests                            |
| Account sign-in error                  | Not opened on v36. Railway was not retried                                                                                                                                                                       | Pending. Class B for the API. The form-visibility fix is unit-tested only  |
| Android system Back during setup       | Not retested. The wallet is already created. The in-app Back control on asset detail returned to the previous screen                                                                                             | Unit-tested for setup. Device setup path not retested                      |
| Airplane mode                          | Not repeated on v36                                                                                                                                                                                              | Not retested                                                               |
| Scroll timing                          | More, Settings, and Diagnostics scrolled without a crash. No frame-time measurement                                                                                                                              | Observed, not a performance lab result                                     |

Railway-dependent account, vault, and session calls are unavailable or pending. They are not a pass.

## Funding lock

`allowFundingAddresses` is false. `liveBroadcastEnabled` is false. Every chain broadcast flag stays false.

On the phone:

- Home says receive is temporarily unavailable and shows a redacted address.
- More says the same and shows “Copy locked”.
- Ethereum detail shows “Copy address (locked)”. Receive from that screen was not needed to prove the lock; the dedicated Receive screen was opened from the earlier navigation and is locked.
- Receive says “Receive (locked)”, shows “Funding QR disabled”, and leaves copy and share off. No QR was rendered.

The customer sentence is: “Receive is temporarily unavailable on this build. Your keys stay on this device.”

Recovery, backup, and key storage were not modified. Review backup, Show my recovery phrase, and Remove wallet were not used. No transaction was sent.

## Security limitations

- Mainnet broadcast is off, so this is not a wallet that can send.
- Funding addresses are locked in this candidate. The replaced v35 binary showed them.
- Recovery-phrase screenshot protection was not re-opened. The source guard remains in place. This walk does not add a new screenshot of that screen.
- Production API `https://api.auvorawallet.com` was previously HTTP 404 from Railway’s edge. It was not treated as healthy.
- Live web and admin are still Next.js 15.5.24. The isolated hotfix branch `hotfix/next-15.5.29` (`5de0c43`) is local, tested, and not deployed. No zero-cost production change was applied. A `main` push would retag GHCR `latest` images, and the Vercel account has no verified spend cap.
- GitHub Dependabot on the default branch remains 115 open alerts: 7 critical, 52 high, 52 medium, 4 low. Those alerts stay open until `main` changes. Local pins on this branch are not the same thing as a clean GitHub report.
- Zod 4 was not merged. `research/zod-4-assessment` remains `de193fc`. Sample agreement between Zod 3.25.76 and 4.6.6 does not prove compatibility. `ZodError.errors` is an array on 3.x and was not an array on 4.6.6. Email issue codes differ. This release did not extend that spike, so the migration does not block the candidate and is not approved.

## GitHub synchronization

Before this review note, local `development/v36` and `origin/development/v36` were both `cd6a724`. The APK commit `75288ec` is an ancestor, and no file under `apps/mobile` changed after that commit. Unrelated edits in `docs/ENVIRONMENT_SETUP.md`, `infrastructure/docker/Dockerfile.acceptance`, and `scripts/qa/cloud-acceptance-account-deletion.mjs` stayed unstaged. `development/v36` on GitHub includes the version commit `75288ec` and this report. The push of `f6c8916` changed handover documents only. Vercel created six non-production records for that commit. The web record `dpl_DxCMzBWL9L2YasWTZoNb27iTCdxW` and the admin record `dpl_GDHq7xwkQ17eMjS1eRmbHM1DXjfJ` were canceled at the ignored-build step. The four staging records for the same commit are also canceled. Production web is still `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` (`8c7bc2b`). Production admin is still `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` (`8fc2be7`). `main` was not pushed. No tag was created. No force-push was used. GitHub Actions did not run for this branch. A later push is safe only when its tip does not change `apps/web`, `apps/admin`, `apps/docs`, `packages/`, `pnpm-lock.yaml`, `package.json`, or `turbo.json`.

Older bundles on the same E: drive were left in place. A bundle is not protection against loss of that drive.

## Google Play blockers

- Organization verification is unfinished.
- Privacy and Terms are drafts.
- KYC retention is not decided.
- No v36 AAB was built.
- The candidate locks funding and disables mainnet broadcast, so it must not be listed as a live send or receive product.
- Production API and the production Next.js patch are not in this mobile candidate.
- Nothing was uploaded to Play.

## Final review

Checked again on 2026-12-09 against the installed package, the APK on E:, and the screenshots. No second APK was built. v37 was not started.

### Source versus phone

| Fix                                              | Source                                                                                              | Phone                                                                                                                                                                        |
| ------------------------------------------------ | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Create and import are the first Welcome actions  | `welcome_screen.dart` shows both when no local wallet exists. Account actions are labeled optional. | Not on screen. The wallet already exists, so Welcome is not the current stage. Removing the wallet was not done.                                                             |
| Local wallet creation does not call Railway      | Create and import are local stages.                                                                 | Not re-run. The existing wallet was created on v35 and is still present.                                                                                                     |
| Account errors stay on the form                  | Widget tests cover a failed sign-in.                                                                | Not opened on v36. After the restart the app is on the unlock screen. Railway remains offline, so a successful login cannot be claimed.                                      |
| Android Back during setup                        | `PopScope` tests call the in-app back action.                                                       | Setup was not re-entered. System Back from Receive, during the earlier capture, left that screen.                                                                            |
| No sample portfolio or demo signature in release | `internalDemoControlsVisible()` is debug-only.                                                      | More was scrolled to Remove wallet. The UI dumps contain no “Preview data”, “Load sample”, “Demo signature”, or “Demo transaction”. Permission Center itself was not opened. |
| Seeded prices are not shown as live              | Seeded Ethereum in source is 3240.12. The customer banner calls that state unavailable.             | Diagnostics said CoinGecko, “6m ago · live”. The Ethereum screen showed a different quote. This was a live provider, not the seed table.                                     |
| Unknown zero is not a confirmed zero             | The summary says balances could not be refreshed when a zero is unavailable.                        | Diagnostics said failed chains none and from-cache no. The zeros on screen are an empty wallet, not an unknown balance. The unavailable-zero sentence was not provoked.      |
| Funding lock                                     | `allowFundingAddresses` is false.                                                                   | Home, More, Ethereum detail, and Receive all keep copy, share, and QR off.                                                                                                   |
| Mainnet broadcast off                            | `liveBroadcastEnabled` is false, and every chain flag stays false.                                  | Send was not opened and no transaction was created.                                                                                                                          |
| Recovery screenshot guard                        | Import, backup, verify, and recovery routes use `SensitiveScope`.                                   | Those screens were not opened. No phrase was captured. The v35 import capture already showed the guard blocking a screenshot.                                                |
| Storage and signing unchanged                    | No vault or derivation change is in the v36 commits.                                                | The same truncated address returned after the update, and the lock screen returned after a cold start.                                                                       |

### UI and UX

The shell is consistent: mist background, lagoon accent, white cards, and one type family. Home, Assets, Activity, and More align to the same insets. Empty states are readable. The funding lock is explicit. Light Appearance and Dark Appearance both keep the same control layout. Contrast on the light shell is comfortable. This does not need a redesign.

These still look unfinished:

- Asset icons are the letters B, E, S, T, and P, not cryptocurrency marks. Bitcoin and BNB share the same letter treatment.
- The Assets filter row clips the last chip to “Bala” on this 1080-wide display.
- Receive stacks three warnings and uses “BIP32 / SLIP-0010”, “derivation preview”, “Alpha addresses”, and “testers”. The lock is correct. The wording is for an engineer, not a customer.
- Home offers Receive twice, once as a wide button and again as a card.
- Activity search still says “Search hash, asset, address…”, which was already noted on v35.
- More still has an “Alpha feedback” row. Acceptable on a private build. Weak for a store listing.
- Home no longer says the portfolio “changed little today.” v35 did. The 24h percents remain beside a zero holding, so a reader can still mistake a market move for a personal gain.
- Dark mode was checked on Appearance, then restored to System. Home, Assets, and Receive were not recaptured in dark mode.

Compared with the v35 phone: the silent sign-in failure was not reopened; the sample-portfolio row is gone; Receive no longer shows a QR or a usable address; the zero-balance Home line no longer claims the portfolio changed.

### Screenshot archive

`E:\AuvoraPortable\QA\DeviceTesting\v36\AUVORA_V36_SCREENSHOTS.zip`

The archive contains descriptive copies and `SCREENSHOT_INDEX.md`. It does not contain a recovery phrase, private key, entered passcode, or authentication token. The unlock image shows an empty keypad only.

### Confirmed remaining defects

1. Account-form failure is still unproven on this v36 install. The automated test passes. The phone test is blocked by the lock screen, not by a new crash.
2. Setup-flow Android Back is still unproven on this install because the wallet already exists.
3. The Assets chip row overflows.
4. Receive copy is more technical than the rest of the app.
5. Letter tiles and the Alpha feedback row keep the build looking like a private alpha.
6. Production web and admin are still Next.js 15.5.24. That is not a mobile defect. The hotfix remains local on `hotfix/next-15.5.29` and is not deployed.
7. Railway is still offline. Account, vault, and session success are blocked. Do not record them as passed.

None of these justify a v37 build before this candidate is accepted.

## Refinement after the installed candidate

The installed APK is still the signed v36 binary from `75288ec`. No new APK was built. The phone was left on the wallet. Its window was `MainActivity`. The screen was not dumped or photographed, because the last known screen was the unlock keypad and a capture could record a passcode.

The owner can unlock with the fingerprint already enrolled on the phone, or with the existing passcode, on the device. The passcode should not be sent in chat. After Home is visible, the remaining phone checks are the same empty wallet, account sign-in and registration failure, form text that stays visible, a blocked duplicate submit, truthful Send and other unavailable actions, Connections without demo signature or demo transaction controls, offline and restored network, restart, biometrics, and theme. The existing wallet must not be deleted to test first-run. Those first-run paths stay in widget tests.

Source refinements after `b2577d7` are local and on `origin/development/v36`. They are not what the phone is running.

| Commit                                     | Subject                                              |
| ------------------------------------------ | ---------------------------------------------------- |
| `922eede72f5504996f36e98c2d5f28e42898c8a3` | One chain failure does not mark Home delayed         |
| `748ad52f3555a44afd56d70bcfea50fcfb39a7e2` | Status-bar icons and secondary text follow the theme |
| `e1c3c610813a45aa59e067c07884fc0d7ffbd895` | Customer balances, locks, and local asset marks      |

`flutter analyze --no-fatal-infos` exited 0 with 35 infos and no warnings. The unused import that previously failed analysis was `portfolio/models.dart` in `vault_recovery_service.dart`. `network_env.dart` stays, because address comparison uses `NetworkCatalog`. Full `flutter test` in `apps/mobile`: **376 passed, 0 failed**. The previous 369-pass / 1-fail run was the installed candidate. This run includes the corrected sync cases and the contrast checks.

The plan for the visual work is `docs/handover/PREMIUM_UI_REFINEMENT_PLAN.md`.

A single v37 build is not justified yet. The phone still runs v36, and the remaining unlock-gated checks have not been repeated. Production web and admin were not replaced. `main` was not pushed.

## Remaining development tasks

1. Leave the signed v36 APK installed. Do not build v37 until this source group is reviewed and the unlock-gated checks are repeated.
2. Unlock the phone on the device. Do not send the passcode, a recovery phrase, or a private key.
3. Re-test setup Back only on a disposable wallet, without recording the phrase.
4. Keep the Next.js 15.5.29 hotfix undeployed until a `main` release is approved and the cost gate is accepted.
5. Continue Zod 4 only on `research/zod-4-assessment`. Do not merge it on the current evidence.
6. Build an AAB only after a reviewed candidate is accepted. Do not upload it until Play organization verification and counsel review are finished.

## Superseded by the v37 install

The sections above record the v36 candidate. On 2026-12-09 that install was updated in place to versionCode 37, source `919895f`. The v36 APK file was not overwritten. The current phone result is `V37_RELEASE_CANDIDATE_REPORT.md`. Production was not deployed.
