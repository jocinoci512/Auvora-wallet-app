# New-phone diagnostics — 2026-12-08

**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch / commit:** `main` / `8c7bc2b4576f5422605623bbdc0626ba467cfd0d`  
**APK used:** `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.apk`  
**No new APK was built. No app data was deleted. No source was changed.**

## What was verified on the PC

| Check                            | Result                                                                                                                    |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| APK exists                       | Yes                                                                                                                       |
| SHA-256                          | `807EEA4C71CE0FF8E21C31E0A1EDEEA7B0F0431095A94A2DE8359858792FC949` (matches the handover)                                 |
| Signer SHA-256                   | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564`                                                        |
| Package / version inside the APK | `com.auvora.auvora_wallet`, versionCode **35**, versionName **1.0.0-alpha.5**                                             |
| minSdk / targetSdk               | 24 / 36                                                                                                                   |
| Native ABIs in the APK           | `arm64-v8a`, `armeabi-v7a`, `x86_64`                                                                                      |
| `adb devices -l` after restart   | Empty at 12:19 and 12:28. **Authorized** at 12:32 after USB debugging was enabled.                                        |
| ADB binary                       | `E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe` 1.0.41 (37.0.0-14910828). Only this process. No second ADB server. |
| USB driver status                | Samsung composite, MTP, and modem were already OK. After USB debugging, ADB enumerated without a new driver install.      |

## Phone

Connection method: USB debugging, state `device`. Not wireless ADB.

| Field                      | Value                 | How it was known                                     |
| -------------------------- | --------------------- | ---------------------------------------------------- |
| Marketing name             | Galaxy Note10+        | `ro.product.model` plus earlier WPD name             |
| Model                      | **SM-N975F**          | `ro.product.model`                                   |
| Product / device           | `d2seea` / `d2s`      | `adb devices -l`                                     |
| Manufacturer               | samsung               | `getprop`                                            |
| Android / SDK              | **12** / **31**       | `ro.build.version.release`, `ro.build.version.sdk`   |
| CPU ABI                    | **arm64-v8a**         | `ro.product.cpu.abi`. Matches an ABI inside the APK. |
| USB serial                 | `RF8MC0GDVJM`         | ADB and PnP                                          |
| USB debugging              | Authorized on this PC | `adb devices` state `device`                         |
| Auvora before this install | Not installed         | `pm path` returned nothing                           |

This is **not** the missing SM-S918U (Galaxy S23 Ultra).

## Install result

**Installed and launched.** Command was plain `adb install` of the existing APK. The package was not already present, so `-r` was not used. Nothing was uninstalled and no app data was cleared.

| Check                        | Result                                                                                                                                                                                                        |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `adb install`                | `Success`                                                                                                                                                                                                     |
| Installed versionName        | **1.0.0-alpha.5**                                                                                                                                                                                             |
| Installed versionCode        | **35**                                                                                                                                                                                                        |
| minSdk / targetSdk on device | 24 / 36                                                                                                                                                                                                       |
| Installed ABI                | arm64-v8a                                                                                                                                                                                                     |
| firstInstallTime             | 2026-12-08 21:33:29 (phone clock)                                                                                                                                                                             |
| lastUpdateTime               | same as first install                                                                                                                                                                                         |
| Launch                       | `am start` → `com.auvora.auvora_wallet/.MainActivity` resumed                                                                                                                                                 |
| First screen                 | Welcome: Create Account, Sign In, Restore or import wallet. Screenshot: `docs/handover/note10-launch.png`                                                                                                     |
| Launch log                   | Impeller OpenGLES. Cold start skipped 51 frames. No app crash and no Flutter exception in the app process. Google Play Services auth noise in the full log belongs to `com.google.android.gms`, not this app. |

USB debugging was enabled by the owner and the authorization prompt was approved. That is what changed the empty device list into `device`. No extra driver was installed.

## Fresh acceptance

Launch is confirmed. The pre-wallet walk is recorded in `V35_UI_UX_AND_PERFORMANCE_AUDIT.md`.

Device results from that walk:

- Light and dark Welcome both render. Dark mode followed the system night setting.
- Create Account, Sign In, validation, wallet choice, and the create-wallet explanation were opened. The recovery phrase was not revealed.
- A disposable sign-in replaced the form with a spinner, then restored an empty form and showed no error.
- The import screen blocked the screenshot capture (0-byte file). That is the screenshot guard, not a failed pull of a normal screen.
- No wallet exists yet, so Home, Assets, Activity, Receive, Security, Connections, Diagnostics, Settings, prices, and the bottom bar were not opened.

Do not type a real recovery phrase into Cursor, the terminal, or a screenshot. For a first test, create a **new** wallet in the app and do not fund it. The missing phone’s wallet does not move over by installing the APK.

### Recovery options for the missing phone (do not run them now)

Supported by the architecture, not exercised today:

1. **Recovery phrase** the owner wrote down, entered by the owner on the new phone’s import screen. The assistant must not ask to paste that phrase.
2. **Encrypted cloud vault**, if the owner previously backed up and can sign in. Production auth is reported offline (Railway). Do not delete cloud data. Restore cannot be proven until the API is reachable.
3. **No automatic transfer** from the missing phone. Without the phrase or a working encrypted backup, the old wallet cannot be reconstructed. Coins already sent to those addresses stay on-chain; this app cannot broadcast a sweep while mainnet send is off.

## Issue log

### N1 — USB debugging interface absent — resolved

USB debugging was off at 12:28. After the owner enabled it and approved the PC, `RF8MC0GDVJM` showed as `device`. No driver was installed.

### N2 — Device acceptance incomplete — install done, screen walk open

v35 is installed and Welcome is on screen. Screen-by-screen results are not recorded yet. Do not build a new APK.

### N3 — Cold start dropped frames

|          |                                                                                                                       |
| -------- | --------------------------------------------------------------------------------------------------------------------- |
| Severity | Low. Observation, not a crash.                                                                                        |
| Evidence | Log at 21:33:43 phone time: `Skipped 51 frames!` during the first Flutter frame. Impeller OpenGLES then drew Welcome. |
| Class    | Possible mobile performance issue on this Note10+. Not caused by Railway.                                             |

September 2026 findings (Home banners, Alpha feedback, demo connection buttons, missing v35 recovery screenshot) remain historical. They were not reconfirmed on this phone.
