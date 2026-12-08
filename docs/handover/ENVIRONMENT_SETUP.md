# Environment setup — portable Windows machine

**As of:** 2026-12-08  
**This file is the PC/SDK guide.**  
The older template guide for API secrets is still `docs/ENVIRONMENT_SETUP.md`. Do not put real secrets in either file.

The owner authorized a permanent user-level SDK path on 2026-12-08. Gradle and Pub caches on D: were left in place. Flutter, Java, and the Android SDK were not reinstalled.

---

## Drives (measured 2026-12-05)

| Drive | Free space                             | Role                                                                                                                        |
| ----- | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| C:    | about **8.1 GB**                       | Windows and some leftover caches. Too small for new SDKs or emulators.                                                      |
| D:    | about **104 GB**                       | `GRADLE_USER_HOME` and `PUB_CACHE` point here. `D:\Android\Sdk` is **missing**. `D:\auvora-wallet` still exists (old tree). |
| E:    | about **839 GB**, file system **NTFS** | External development drive. Project, Flutter, Android SDK, and release files live here.                                     |

E: volume label observed earlier as `AuvoraDrive`.

---

## Use these paths

| Tool                      | Path                                                                 |
| ------------------------- | -------------------------------------------------------------------- |
| Committed source (`main`) | `E:\AuvoraPortable\QA\hotfix-audit-enum`                             |
| Flutter                   | `E:\AuvoraPortable\Flutter\flutter-sdk\bin\flutter.bat`              |
| Android SDK               | `E:\AuvoraPortable\Android\Sdk`                                      |
| adb                       | `E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe`               |
| Release files             | `E:\AuvoraPortable\Release\GooglePlay`                               |
| Java (already installed)  | `C:\Program Files\Microsoft\jdk-17.0.20.8-hotspot` (OpenJDK 17.0.20) |

Versions checked 2026-12-05:

- Flutter 3.44.8, Dart 3.12.2
- Node v24.18.0 (repo asks for Node >= 22)
- pnpm 9.15.9
- Gradle wrapper 9.1.0
- Android Gradle Plugin 9.0.1
- Kotlin plugin 2.3.20

Flutter is **not** on PATH. That is fine. Call `flutter.bat` by its full path.

---

## Broken or split configuration

| Setting                             | Current value                                                                | Problem                                                                                                                        |
| ----------------------------------- | ---------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `ANDROID_HOME` / `ANDROID_SDK_ROOT` | User: `E:\AuvoraPortable\Android\Sdk` (set 2026-12-08). Machine: empty.      | Verified `platform-tools\adb.exe` exists. Already-open programs need a new Windows sign-in before they see the user variables. |
| `GRADLE_USER_HOME`                  | `D:\AuvoraDevCache\gradle`                                                   | Exists; D: has room                                                                                                            |
| `PUB_CACHE`                         | `D:\AuvoraDevCache\pub-cache`                                                | Exists; D: has room                                                                                                            |
| Also on C:                          | `C:\Users\kwasi\.gradle`, `AppData\Local\Pub\Cache`, `AppData\Local\Android` | Can fill the 8 GB of free space on C:                                                                                          |

`apps/mobile/android/local.properties` (gitignored) on the machine points `sdk.dir` and `flutter.sdk` at **E:**. Keep it that way. Do not commit that file.

---

## Safe build commands (after the phone is the only change)

Run in PowerShell. This does **not** change system environment variables. It only sets them for that window.

```powershell
cd E:\AuvoraPortable\QA\hotfix-audit-enum\apps\mobile
$env:ANDROID_HOME = "E:\AuvoraPortable\Android\Sdk"
$env:ANDROID_SDK_ROOT = "E:\AuvoraPortable\Android\Sdk"
& "E:\AuvoraPortable\Flutter\flutter-sdk\bin\flutter.bat" --version
& "E:\AuvoraPortable\Flutter\flutter-sdk\bin\flutter.bat" pub get
& "E:\AuvoraPortable\Flutter\flutter-sdk\bin\flutter.bat" build apk --release
```

Install onto a connected phone **without** wiping data:

```powershell
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" devices
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" install -r .\build\app\outputs\flutter-apk\app-release.apk
```

Never use `adb uninstall` or `pm clear` on the owner phone unless the owner explicitly asks.

Check the installed version:

```powershell
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" shell dumpsys package com.auvora.auvora_wallet
```

Look for `versionCode` and `versionName` only.

---

## Recommended storage plan (ask before doing it)

1. Keep the Git repo, keystores, and `E:\AuvoraPortable` where they are.
2. Do not download a second Android SDK onto C:.
3. User `ANDROID_HOME` and `ANDROID_SDK_ROOT` now point at `E:\AuvoraPortable\Android\Sdk`. Do not point them back at `D:\Android\Sdk`.
4. After approval, stop using the C: Gradle and Pub caches so only `D:\AuvoraDevCache` (or a new folder on E:) is used. Do not delete them until a build succeeds with the new paths.
5. Do not install an Android emulator. A physical phone avoids multi-gigabyte system images. The phone was unplugged on 2026-12-05; testing requires plugging it in and accepting the USB debugging prompt.
6. Do not format C:, D:, or E:.

---

## Backend local setup (only when you need it)

From the repo root, when D: or E: has room and you are not trying to fix the phone UI:

```powershell
cd E:\AuvoraPortable\QA\hotfix-audit-enum
pnpm install
```

Database and service secrets come from a local `.env` copied from `.env.example`. Never commit `.env`. Production already uses hosted API and database; you do not need a local database to install the Android app.

---

## Secrets locations (names only)

- Android release signing: `key.properties` and the keystore, gitignored, not copied into docs
- Play reviewer password: `E:\AuvoraPortable\Secrets\play\GOOGLE_PLAY_REVIEW_ACCOUNT.txt`
- Service secrets: environment on the host, not in Git

If a file contains a private key, password, or recovery phrase, do not paste it into chat.
