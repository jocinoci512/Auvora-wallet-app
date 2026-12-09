# Auvora Wallet LLC — project context

**Written:** 2026-12-05  
**Purpose:** Permanent handover so a new assistant can continue without old chat history.  
**Do not put secrets in this file.**

This file describes the product as it exists in Git and on disk. It does not replace counsel, and it does not claim the installed phone app was retested on 2026-12-05.

---

## What this product is

Auvora Wallet is a **self-custody (non-custodial) cryptocurrency wallet**.

- The customer’s recovery phrase and private keys are meant to stay on the phone.
- Auvora’s servers handle an optional account (email, sessions, preferences, encrypted cloud-vault ciphertext, compliance records).
- Auvora is **not** a bank. LLC registration and a D-U-N-S number are **not** a money-transmitter license or other financial authorization.
- **Live mainnet sending is OFF.** The phone can prepare and sign locally. It must not broadcast production transactions until a separate, explicit mainnet gate is turned on.

Company facts the owner said Google Play displayed on 2026-12-05 (not independently verified in this audit):

- Legal name: Auvora Wallet LLC
- D-U-N-S: 135493071
- Address shown: 30 N Gould St, Sheridan, WY 82801-6317, United States
- Play organization account: payments-profile stage. Organization verification and store publication are **not** done.

---

## Which folder is the real source

There are several Git worktrees. They are **not** the same commit.

| Path                                      | Git state on 2026-12-05                                                                                                                                                | Use it?                                                                                  |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| `E:\AuvoraPortable\QA\hotfix-audit-enum`  | Branch `main`, commit `8c7bc2b`, matches `origin/main`                                                                                                                 | **Yes. This is the committed v35 source.**                                               |
| `E:\AuvoraPortable\Project\auvora-wallet` | **Detached HEAD** at older commit `8fc2be7`. Its uncommitted edits match the 15 files already committed in `8c7bc2b`. Both folders share `Project\auvora-wallet\.git`. | Do **not** commit or build a release from this detached folder. Use the `main` worktree. |
| `E:\AuvoraPortable\QA\preflight-branding` | Detached, older                                                                                                                                                        | No                                                                                       |
| `E:\AuvoraPortable\QA\preflight-main`     | Detached, older                                                                                                                                                        | No                                                                                       |
| `D:\auvora-wallet`                        | Old copy still on disk                                                                                                                                                 | Do not treat as current. Do not delete without approval.                                 |

Remote: `https://github.com/jocinoci512/Auvora-wallet-app.git`  
Latest pushed commit: `8c7bc2b` — `feat(mobile,web): ship v35 customer home and product claim alignment`

`main` is not perfectly clean. Left uncommitted on purpose (not part of the v35 app commit):

- `infrastructure/docker/Dockerfile.acceptance` (modified)
- `scripts/qa/cloud-acceptance-account-deletion.mjs` (untracked)

---

## Version identity (committed source)

From `apps/mobile/pubspec.yaml` and `apps/mobile/lib/release/release_config.dart` on `main`:

| Item                            | Value                                                              |
| ------------------------------- | ------------------------------------------------------------------ |
| Android package / applicationId | `com.auvora.auvora_wallet`                                         |
| versionName                     | `1.0.0-alpha.5`                                                    |
| versionCode                     | **35**                                                             |
| minSdk                          | 24                                                                 |
| targetSdk / compileSdk          | **36**                                                             |
| Production API default          | `https://api.auvorawallet.com`                                     |
| Website                         | `https://auvorawallet.com`                                         |
| Admin site                      | `https://admin.auvorawallet.com`                                   |
| Mainnet broadcast               | **OFF** (`ReleaseConfig.liveBroadcastEnabled = false`)             |
| Production signer SHA-256       | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564` |

`development/v36` at `919895f` and the Note10+ install are versionName `1.0.0-alpha.7`, versionCode 37. That private candidate is not on `main` and is not a Play build. See `V37_RELEASE_CANDIDATE_REPORT.md`. The earlier v36 install remains documented in `V36_RELEASE_CANDIDATE_REPORT.md`.

`apps/mobile/android/local.properties` is **gitignored** and is not the version source of truth. On the `main` worktree it still showed `versionCode=34` on 2026-12-05 because that folder was not the one used for the last Flutter release build. The Project worktree’s `local.properties` showed 35 because the accepted APK was built there. Trust `pubspec.yaml` and the signed APK badging, not `local.properties`.

Accepted local artifacts (not uploaded to Play):

- APK: `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.apk`
- AAB: `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.aab`
- Owner pack: `E:\AuvoraPortable\Release\GooglePlay\OWNER_REVIEW\START_HERE.md`

---

## What “done” means for Auvora 1.0

**In the customer app today**

- Create/import a self-custody wallet, device passcode, biometrics
- Portfolio and asset list
- Receive on Bitcoin, Ethereum, BNB Smart Chain, Polygon, Solana, Tron
- Optional Auvora account (separate from keys)
- Activity list
- Account deletion for Auvora cloud data
- Prices from device-side providers when they respond (CoinGecko first)

**Explicitly not live**

- Send to public networks (mainnet gated)
- Buy, sell, swap, bridge, staking

The root `README.md` still describes an older “alpha.1 / funding locked / phases complete” story. `KNOWN_LIMITATIONS.md` (dated 2026-07-31) still says funding receive is locked. **Both are stale.** Current `release_config.dart` has `allowFundingAddresses = true`. Do not treat the README phase table as proof that buy, swap, stake, or live broadcast work.

---

## Architecture in one page

Monorepo:

- `apps/mobile` — Flutter customer app (Android is the release target; iOS project exists)
- `apps/web` — Next.js marketing site and web companion (`auvorawallet.com`)
- `apps/admin` — Next.js admin
- `apps/docs` — Next.js docs app
- `services/*` — NestJS services behind a gateway
- `database/` — Prisma schema and migrations (Postgres)
- `packages/*` — shared libraries
- `infrastructure/` — Docker, Helm, Terraform

Production shape that was used in prior acceptance (not re-checked live on 2026-12-05):

- Public API: `https://api.auvorawallet.com` (gateway)
- Web: `https://auvorawallet.com`
- Admin: `https://admin.auvorawallet.com`

Clients should talk to the gateway, not to each microservice port, in production.

---

## Rules for the next assistant

- Do not rebuild from scratch.
- Do not change `com.auvora.auvora_wallet`.
- Do not create a new signing key unless the owner approves it after confirming the existing keystore is missing.
- Do not enable mainnet broadcast.
- Do not upload to Google Play.
- Do not run `adb uninstall` or `pm clear` on the owner’s phone.
- Do not invent legal text, retention years, or a claim that counsel approved Privacy or Terms.
- Do not print secrets, seed phrases, private keys, keystore passwords, or database URLs.
- Build Android releases with the portable Flutter SDK on `E:`, and set `ANDROID_HOME` to `E:\AuvoraPortable\Android\Sdk` for that session. The user-level `ANDROID_HOME` still points at `D:\Android\Sdk`, and that folder **does not exist**.
- Prefer the physical Samsung phone over an emulator. The phone was **not connected** on 2026-12-05.
