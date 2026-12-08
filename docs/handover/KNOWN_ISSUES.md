# Auvora Wallet — known issues

**As of:** 2026-12-08  
Confirmed on SM-N975F with v35, plus the 2026-12-05 file audit.

## Confirmed on the Note10+ (2026-12-08)

The installed application is still v35. The source fixes below are on local branch `development/v36` and are not on the phone.

1. **Sign-in hides the failure on v35.** The form is replaced by a spinner, then an empty form with no error. Railway’s API returns HTTP 404 from `railway-hikari`. The missing message is an application defect. Source on `development/v36` keeps the form mounted and shows `AuvoraConnectivity.offlineMessage`. Not retested on the phone.
2. **System Back leaves wallet setup on v35.** The in-app arrow works. Android Back from “Create your wallet” backgrounds the app. Source on `development/v36` routes system Back through `ScreenScaffold.onBack`. Widget-tested only.
3. **Local wallet creation is easy to miss on v35.** Welcome leads with Create Account and Sign In. Source on `development/v36` leads with Create a new wallet and Import an existing wallet. Not on the installed APK.
4. **User `ANDROID_HOME` and `ANDROID_SDK_ROOT` are `E:\AuvoraPortable\Android\Sdk`.** Machine variables are empty. The SDK and `adb.exe` were present when this was set. Open programs keep the old process environment until the next Windows sign-in.
5. **Do not push `development/v36` yet.** In-repo GitHub Actions do not run on that branch name. Vercel is now signed in. The web project’s latest deployment target is not production, and a `git-` preview alias exists, so a branch push can create a preview. `gh` is still logged out. A push to `main` still starts `.github/workflows/cd.yml`.
6. **The installed Receive screen can fund a wallet that cannot send.** v35 shows a real address and QR, with only a wrong-network warning. `liveBroadcastEnabled` is false. Source `adf198c` sets `allowFundingAddresses` to false and uses the existing locked Receive UI. The phone does not have that lock.
7. **A confirmed-zero portfolio said “Your portfolio changed little today.”** Seen on Home with a $0 balance. Source returns no summary when every balance is zero and none are unavailable, and “Some balances could not be refreshed.” when a zero is unconfirmed.
8. **Airplane mode left last prices on Assets with no stale label.** `settings get global airplane_mode_on` was 1 and the status icon was airplane. Assets still showed the last 24h percents and $0.00. Radios were turned back on. This is the installed v35 UI, not a Railway failure.
9. **Preview data is on the v35 release More screen.** It is collapsed. It was not opened. Source hides it unless debug mode is on.
10. **Permission Center shows `WC_PROJECT_ID not configured via --dart-define`.** No connections were present. That sentence is developer wording on a customer screen.
11. **Full Flutter tests:** 369 passed, 1 failed. The failure is `reliability_test.dart` expecting `syncDelayed` after one simulated chain failure. `sync_engine.dart` and that test are unchanged since `8c7bc2b`. The engine comment says one struggling chain must not mark the portfolio delayed. This is pre-existing. `flutter analyze` reported no errors. One pre-existing unused import warning is in `vault_recovery_service.dart`.

The 2026-12-05 list below remains. The phone section there is historical.

---

## P0 — do not ignore

1. **Wrong folder can build the wrong tree**  
   `E:\AuvoraPortable\Project\auvora-wallet` is detached at `8fc2be7` and has uncommitted edits.  
   Committed v35 is `E:\AuvoraPortable\QA\hotfix-audit-enum` on `main` (`8c7bc2b`).  
   Building a Play binary from the Project folder without updating it can mix old and new files.

2. **`ANDROID_HOME` was wrong until 2026-12-08**  
   User environment variables now point at `E:\AuvoraPortable\Android\Sdk`.  
   The old value `D:\Android\Sdk` does not exist.  
   `apps/mobile/android/local.properties` already points `sdk.dir` at the E: SDK. Do not commit that file.

3. **C: drive is almost full**  
   About **8.1 GB free** on C: (2026-12-05).  
   Gradle/Pub leftovers still exist on C: (`C:\Users\kwasi\.gradle`, `AppData\Local\Pub\Cache`, `AppData\Local\Android`).  
   Do not install Android Studio system images or a second SDK on C:.

4. **Legal blockers**  
   Privacy and Terms are drafts. KYC retention has no approved duration. Counsel has not signed off. Do not submit Play production.

5. **Mainnet is off on purpose**  
   `ReleaseConfig.liveBroadcastEnabled = false`. Do not flip it to “fix” send.

## P1 — product quality

6. **Owner says the installed app is not acceptable (2026-12-05)**  
   Could not be retested: `adb devices` showed no phone.  
   Last good install evidence is 2026-09-12, versionCode 35, on Samsung SM-S918U `R5CW51ZMNLB`.  
   Next step is a physical-device pass, not a blind rewrite.

7. **Home can still look unhealthy when prices or RPCs are slow**  
   September device capture showed banners such as “Cached 5m ago. Updating balances…” and “Prices may be a few minutes old.”  
   Those are customer-worded, but they are still large warning bars on an otherwise empty $0 wallet.

8. **Price stack is device-side and uneven**  
   On 2026-09-12: CoinGecko HTTP 200; CoinCap DNS failure; some public RPCs failed or timed out (Ethereum, Polygon, Bitcoin probes). BNB, Solana, and Tron probes succeeded.  
   Recommendation recorded then: move quotes to the backend later. Not done.

9. **Screenshot pack is not a clean 8-screen store set**  
   Files exist under `Release\GooglePlay\Screenshots\Phone\v35\PlayReady\` (8 PNGs).  
   `01-welcome` was copied from a Home frame in an earlier capture.  
   `08-account.png` and `06-security.png` were the **same byte size** (241846) in the later capture, so account may be a duplicate of More.  
   There is no `07-recovery` file in the v35 folder. Older non-v35 copies exist at `Screenshots\Phone\07-recovery.png` and `Screenshots\Phone\PlayReady\07-recovery.png`. Do not submit those as v35 screens.  
   Do not tell Play these eight files are eight distinct product screens until someone looks at them again.

10. **More screen still says “Alpha feedback”**  
    Seen on the September More screenshot. Fine for a private build. Weak for a public store listing that should not look unfinished.

11. **Activity empty state and filters**  
    Buy/swap/stake chips were removed from the primary filter row in v35.  
    Search hint still mentions hash and explorer. Confirm on device before calling the activity tab customer-final.

11a. **“Demo signature” and “Demo transaction” exist in source**  
On `development/v36` they render only when `internalDemoControlsVisible()` is true. The installed v35 APK still shows a collapsed Preview data row on More. It was not opened.

12. **Root README is stale**  
    `README.md` still says `1.0.0-alpha.1` and “phases complete”.  
    Mobile source says `1.0.0-alpha.5` and versionCode 35. `allowFundingAddresses` is false again in `adf198c`. The installed v35 APK still allows funding addresses.  
    `package.json` version is still `1.0.0-alpha.1` (monorepo package version, not the Android versionCode).

13. **`local.properties` version lag on `main` worktree**  
    Gitignored file on `hotfix-audit-enum` showed `flutter.versionCode=34` while `pubspec.yaml` is `+35`.  
    Flutter rewrites this during a build. Do not edit it by hand as the release version.

14. **GitHub Dependabot**  
    The September push of `8c7bc2b` reported 5 high and 3 moderate. That count is stale.  
    Re-read on 2026-12-08 while signed in as `jocinoci512`: 7 critical, 52 high, 52 medium, and 4 low open alerts.  
    Critical: Next.js 15.5.24 image-optimization advisory (fixed in 15.5.28, same release line), Handlebars (4.7.10), and `proxy-addr` (2.0.8).  
    The largest high group is Zod 3.25.76 across the services; the listed fix is 4.6.6, a major upgrade. Do not apply it in bulk.  
    `tar` 7.5.22 is a development dependency. Some fixes stay on 7.5.x and others require 8.0.0.  
    No packages were upgraded.

15. **Website deploy may lag Git**  
    Marketing copy was fixed in `8c7bc2b`. Whether `https://auvorawallet.com` is serving that commit was **not** checked on 2026-12-05.

## P2 — environment footguns

16. **User `GRADLE_USER_HOME`** = `D:\AuvoraDevCache\gradle` (folder exists).  
    **User `PUB_CACHE`** = `D:\AuvoraDevCache\pub-cache` (folder exists).  
    A second Gradle cache and Pub cache also exist under the user profile on **C:**. Builds can fill C: if a tool ignores the D: variables.

17. **D: still has `D:\auvora-wallet`.** Older tree. Do not delete. Do not build releases from it.

18. **Flutter SDK is not on PATH.** Use  
    `E:\AuvoraPortable\Flutter\flutter-sdk\bin\flutter.bat`  
    Version seen 2026-12-05: Flutter 3.44.8, Dart 3.12.2.

19. **Java** is Microsoft OpenJDK 17.0.20 at  
    `C:\Program Files\Microsoft\jdk-17.0.20.8-hotspot\`.  
    Gradle wrapper: 9.1.0. Android Gradle Plugin: 9.0.1. Kotlin Android plugin: 2.3.20.

20. **No device attached** on 2026-12-05, so install, crash, and layout bugs cannot be confirmed or cleared.

## Explicitly not bugs

- A new wallet showing **$0.00** is correct.
- Send not broadcasting is the intended release gate.
- Buy/swap/stake absent from Home is intended.
- Draft Privacy/Terms banners are intentional until counsel replaces them.
