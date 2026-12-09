# v36 implementation plan

**Written:** 2026-12-08  
**Base:** `main` @ `8c7bc2b` in `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Installed phone build:** private v36 `1.0.0-alpha.6` (versionCode 36) on SM-N975F, updated in place from v35.  
**Do not overwrite** `E:\AuvoraPortable\Release\GooglePlay\Builds\v35`.  
**Source for stages 1–5 is on `development/v36`.** The private APK is `E:\AuvoraPortable\Release\GooglePlay\Builds\v36\auvora-wallet-36.apk`. Do not build another APK. Mainnet broadcast stays off. No new signing key. The candidate is not production-ready.

## Implementation record (2026-12-08)

`development/v36` was created from `8c7bc2b` and has been pushed. `main` has not. Commits:

- `bcb3d16` account form stays mounted on failure
- `10c32d2` Android Back follows wallet setup
- `ad51d1c` Welcome leads with create and import
- `ecb8c3f` demo controls and unverified prices stay out of release UI

Automated tests that passed:

- `test/account/account_controller_test.dart` (19 tests, including a transport-failure sign-in)
- `test/account/account_form_network_test.dart` (form stays mounted, email kept, offline message shown, second tap does not send a second request)
- `test/ui/setup_back_navigation_test.dart` (system back calls the setup callback)
- `test/premium_visual_test.dart` (4 tests, including the new Welcome actions)

The empty-wallet walk was completed later the same day. The pre-build note is `V36_RELEASE_READINESS.md`. Commit `adf198c` sets `allowFundingAddresses` to false. The private v36 install now has that lock. The replaced v35 binary did not.

The post-wallet screens are still untested. The owner has to create the disposable wallet. The fixes below are already reproduced or confirmed in the installed source and do not depend on that remaining walk.

## Stage 1 — Account failure stays on screen

**Defect:** Sign-in and registration replace the form with a spinner, then return an empty form and no error.  
**Cause:** `AccountScreen` unmounts `_AuthForms` when status is `authenticating` (`apps/mobile/lib/account/ui/account_screen.dart`). `_guard` sets that status (`apps/mobile/lib/account/account_controller.dart`). The snackbar runs only if the form is still mounted.  
**Change:** Keep the form mounted. Disable the submit button and show a labeled progress state on the button. Render `account.error` inline. Do not clear the email or password controllers when the request fails.  
**Class:** A mobile defect. The unreachable host is B (Railway). The copy for a transport failure should be `AuvoraConnectivity.offlineMessage`.  
**Test:** Widget or controller test that a network `AuthException` leaves the email intact and exposes the message. On the phone, repeat the disposable sign-in and confirm the sentence is visible.

## Stage 2 — Android Back follows the in-app arrow

**Defect:** From “Create your wallet”, the system Back key leaves the app. The arrow returns to “Set up your wallet”.  
**Cause:** Setup stages share one `MainActivity`. `ScreenScaffold.onBack` is only the arrow (`apps/mobile/lib/ui/app_shell.dart`).  
**Change:** `PopScope` on the shell. If the stage is above Welcome, call the same callback as the arrow and do not finish the activity. From Welcome, Back may leave the app.  
**Test:** On the Note10+, Back from the explanation screen opens wallet choice, then Welcome, then the launcher.

## Stage 3 — Welcome makes the local wallet obvious

**Defect:** Create Account and Sign In dominate. The only path that works without Railway is the quiet “Restore or import wallet” link.  
**Change:** In `apps/mobile/lib/ui/welcome_screen.dart`, add a clear “Create a wallet on this phone” action and an “Import a wallet” action that reach the existing `goWalletChoice` / create / import stages. Keep account creation as optional and labeled as an Auvora account, not as the wallet. Do not remove account sign-in.  
**Test:** From a fresh install, both wallet actions are visible without opening an account, and neither calls `api.auvorawallet.com` before a phrase or passcode screen.

## Stage 4 — Wording and progress

- App bar on the account route: “Create account” or “Sign in”, not “Welcome to Auvora”.
- One capitalization for “Sign in” / “Create account”.
- Progress label must not look like the 1–2–3 instruction list is the six-step wizard (`wallet_controller.dart` `onboardingStepCount`, `create_explain_screen.dart`).
- Customer-facing “mnemonic” on `wallet_choice_screen.dart` becomes “recovery phrase”.
- Leave the “drafts” legal sentence until counsel publishes. Do not pretend the policies are final.

## Stage 5 — Remove customer-facing demo data

- `apps/mobile/lib/ui/home/more_tab.dart`: “Load sample portfolio” / “Preview data”.
- `apps/mobile/lib/ui/connections/permission_center_screen.dart`: “Demo signature” and “Demo transaction”.
- `apps/mobile/lib/ui/settings/diagnostics_screen.dart`: customer-visible “stale/demo”.

Hide these unless a debug or explicit internal flag is on. Do not replace live balances with seeded prices to make Home look funded. `SeededMarketDataProvider` may remain a last-resort code path, but the UI must say the figure is unavailable or cached, not a confirmed balance.

## Explicitly out of v36

- Key derivation, vault format, signing, or recovery-phrase changes.
- Mainnet broadcast.
- New Railway services, paid plans, or a new Vercel project.
- A new application id or signing certificate.
- Play upload.

## Release gate

After stages 1–5 and the device walk of Home, Assets, Receive, Activity, Security, Settings, and Diagnostics:

1. Confirm `applicationId` is still `com.auvora.auvora_wallet`.
2. Confirm the existing signer `1339d68f…a564` is the one the build uses. Do not open the keystore in chat.
3. User `ANDROID_HOME` and `ANDROID_SDK_ROOT` are `E:\AuvoraPortable\Android\Sdk`. Machine variables are empty.
4. Check free space on E: (about 839 GB on 2026-12-08) and do not write build outputs to C:.
5. `versionCode` 36, version name still on the alpha line unless the owner picks a new name.
6. Output only under `E:\AuvoraPortable\Release\GooglePlay\Builds\v36`.
7. Install with `adb install -r` on `RF8MC0GDVJM`. Do not uninstall. Confirm `firstInstallTime` stays 2026-12-08 21:33:29 if a wallet was created on that install, or the later first-install time if the wallet is created before the update.

## Deposits while broadcast is off

The installed v35 app can show a real address while it cannot broadcast a withdrawal. `development/v36` does not rely on a warning alone: `allowFundingAddresses` is false, and Receive blocks the QR, copy, and share actions. That lock is not on the phone until a later install. Do not enable mainnet broadcast as part of v36, and do not tell people to fund the wallet.

## Git

`development/v36` is on GitHub. The push of tip `2e6cb20` created Vercel deployments that were canceled by the ignore command, because that commit did not change an app or the lockfile. Do not push `main`. A push to `main` starts `.github/workflows/cd.yml` and can also build container images. See `VERCEL_DEPLOYMENT_STATUS.md` and `PRODUCTION_SECURITY_HOTFIX.md`. GitHub Actions workflow files in this repo do not list `development/v36` as a push trigger. `release.yml` runs on `v*` tags. `deploy.yml` and `promote-release.yml` are manual.
