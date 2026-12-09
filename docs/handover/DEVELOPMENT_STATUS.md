# Auvora Wallet — development status

**As of:** 2026-12-09  
**Committed app on `main`:** `8c7bc2b` (matches `origin/main`)  
**Local branch:** `development/v36`, tracking `origin/development/v36`. Stages 1–5 are in `bcb3d16` through `ecb8c3f`. `adf198c` locks funding addresses. `919895f` marks versionName `1.0.0-alpha.7` and versionCode 37. That signed APK is installed on the Note10+. It is a private candidate, not a production release. Report: `V37_RELEASE_CANDIDATE_REPORT.md`. The earlier v36 install is recorded in `V36_RELEASE_CANDIDATE_REPORT.md`. Production Next.js hotfix: `PRODUCTION_SECURITY_HOTFIX.md`. Not deployed.  
**Legend:** IMPLEMENTED = code exists on `main`. TESTED = exercised and recorded. NOT RETESTED = last evidence is older than this date, or the phone could not be reached.

## Circumstances (2026-12-08)

- Previous test phone Samsung SM-S918U is **missing**. September 2026 results stay historical. They are not a test of the new phone.
- The connected phone is a **Samsung Galaxy Note10+ SM-N975F**, Android 12 (API 31), arm64-v8a, serial `RF8MC0GDVJM`. USB debugging is authorized. This is not the missing SM-S918U.
- Existing signed v35 APK was verified (SHA-256 `807EEA4C…C949`, signer `1339d68f…a564`) and installed with plain `adb install`. Installed versionName **1.0.0-alpha.5**, versionCode **35**, firstInstallTime 2026-12-08 21:33:29 phone time. `MainActivity` launched to Welcome. No crash. Cold start skipped 51 frames.
- Pre-wallet UI was walked on 2026-12-08. Full report: `docs/handover/V35_UI_UX_AND_PERFORMANCE_AUDIT.md`. The owner then created an empty wallet. That v35 walk is in `E:\AuvoraPortable\QA\DeviceTesting\v35\Note10Plus\Screenshots`. On 2026-12-09 the same install was updated in place to versionCode 36, then to versionCode 37. `firstInstallTime` stayed `2026-12-08 21:33:29`. Home still showed the empty wallet, and Receive was locked. Details: `V37_RELEASE_CANDIDATE_REPORT.md`.
- Sign-in to production replaced the form with an unlabeled spinner, then returned an empty form with no error. That is a mobile defect. On 2026-12-08 `https://api.auvorawallet.com` returned HTTP 404 from Railway’s edge. `https://auvorawallet.com` and the admin host are serving from Vercel. Details: `VERCEL_DEPLOYMENT_STATUS.md`.
- `main` matches `origin/main` at `8c7bc2b`. Do not push handover commits to `main`, because that starts production CD. The installed v37 app has `allowFundingAddresses = false` and `liveBroadcastEnabled = false`. The replaced v35 binary had funding addresses enabled.

On 2026-12-09 the Alchemy configuration was audited from source. Six networks are wired, and no seventh network was found in the repository. Token identifiers were recorded and left non-sendable. Transaction intents moved to one preference key per record. No Solana transfer was broadcast. The installed v37 and QA APKs were not replaced.

The September 2026 table below is unchanged history.

Do not mark something TESTED only because a file exists.

---

## Customer mobile app (`apps/mobile`)

| Feature                                                          | Code                                                                                                                                                                  | Last evidence                                                                                                 | Status                                                                                                |
| ---------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Package `com.auvora.auvora_wallet`, versionCode 35, targetSdk 36 | IMPLEMENTED                                                                                                                                                           | APK badging on 2026-09-12                                                                                     | TESTED then; NOT RETESTED 2026-12-05                                                                  |
| Signed release APK and AAB with existing cert `1339d68f…a564`    | IMPLEMENTED                                                                                                                                                           | Artifacts in `Release\GooglePlay\Builds\v35`                                                                  | TESTED 2026-09-12; not uploaded                                                                       |
| In-place update v34 → v35 (`adb install -r`)                     | IMPLEMENTED                                                                                                                                                           | Samsung SM-S918U, firstInstallTime preserved                                                                  | TESTED 2026-09-12; phone not connected today                                                          |
| Home: greeting, security state, $0 portfolio, Receive            | IMPLEMENTED                                                                                                                                                           | Device screenshot 2026-09-12                                                                                  | TESTED that day. Home can still show “updating balances” / “prices may be a few minutes old” banners. |
| No “Demo / seeded” on Home                                       | IMPLEMENTED                                                                                                                                                           | UI dump 2026-09-12                                                                                            | TESTED that day                                                                                       |
| Buy / Sell / Swap / Bridge / Stake hidden from primary Home      | IMPLEMENTED                                                                                                                                                           | Home actions were Send + Receive                                                                              | TESTED that day. Asset detail can still say “coming later”.                                           |
| Receive for 6 networks, QR, network warning                      | IMPLEMENTED                                                                                                                                                           | Device UI 2026-09-12; addresses recorded in `Reports\v35-address-fingerprints-safe.json`                      | TESTED that day                                                                                       |
| Send screen exists; broadcast stays off                          | IMPLEMENTED                                                                                                                                                           | `liveBroadcastEnabled = false`                                                                                | Broadcast NOT a live feature. Full send UX not retested today.                                        |
| Prices                                                           | Phone uses CoinGecko → CoinCap → Alchemy → cache. A Nest `services/market-data` service also exists (CoinGecko plus a simulator) and is **not** what the phone calls. | Assets screen showed 24h percents on 2026-09-12. CoinGecko HTTP 200 from the PC. CoinCap DNS failed that day. | PARTIAL. Do not turn on the market-data simulator for customers.                                      |
| Optional account sign-in                                         | IMPLEMENTED                                                                                                                                                           | Prior account work; not re-walked today                                                                       | NOT RETESTED 2026-12-05                                                                               |
| Account deletion in app                                          | IMPLEMENTED (`DELETE` account flow; API `DELETE /api/v1/me` in auth service)                                                                                          | Synthetic deletion was reported earlier against production auth                                               | NOT RETESTED 2026-12-05                                                                               |
| Biometrics / passcode                                            | IMPLEMENTED                                                                                                                                                           | Home showed “Protected · biometrics” on device                                                                | TESTED as visible state only                                                                          |
| Consumer MFA                                                     | Admin TOTP models and admin enroll/verify exist. Consumer `login()` issues tokens with no MFA challenge.                                                              | `services/auth` login path                                                                                    | NOT a customer login step                                                                             |
| WalletConnect / Reown                                            | IMPLEMENTED dependency `reown_walletkit`                                                                                                                              | Not part of v35 device acceptance                                                                             | NOT VERIFIED as a customer-ready flow                                                                 |
| iOS release                                                      | Project files exist                                                                                                                                                   | No iOS device test in this handover                                                                           | NOT VERIFIED                                                                                          |

## Web and admin

| Feature                             | Code                                       | Evidence                                                                        | Status                                                             |
| ----------------------------------- | ------------------------------------------ | ------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| Marketing site                      | IMPLEMENTED in `apps/web`                  | v35 commit changed homepage/preview copy so it does not sell live swap/send     | Source PASS. Live site deploy was **not** rechecked on 2026-12-05. |
| Buy/Sell/Swap/Bridge/Staking routes | IMPLEMENTED as **Coming soon** pages       | Code audit 2026-09-12                                                           | Deferred, not live products                                        |
| Web companion Send                  | Preview; broadcast off                     | Dashboard copy says preview / no broadcast                                      | Do not market as live sending                                      |
| `/status`                           | IMPLEMENTED                                | Browser snapshot 2026-09-12 showed a health page, not a fake “swap is up” board | NOT RETESTED today                                                 |
| Privacy and Terms                   | IMPLEMENTED as **drafts**                  | Live pages contained counsel-required banners on 2026-09-12                     | **Not final**                                                      |
| Admin app                           | IMPLEMENTED (`apps/admin`)                 | Not acceptance-tested in this handover                                          | NOT VERIFIED end-to-end today                                      |
| Account deletion page               | IMPLEMENTED `apps/web` `/account-deletion` | URL declared for Play                                                           | NOT RETESTED today                                                 |

## Backend

| Area                                                         | Code                                            | Status                                                                                                                     |
| ------------------------------------------------------------ | ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| Gateway + auth + sessions + CSRF                             | IMPLEMENTED `services/gateway`, `services/auth` | Production health returned OK on 2026-09-12. NOT RETESTED 2026-12-05.                                                      |
| Wallet / blockchain services                                 | IMPLEMENTED                                     | Live broadcast env is rejected when production + broadcast are both true (`services/blockchain/src/config/env.schema.ts`). |
| Compliance / KYC                                             | IMPLEMENTED first-party admin review path       | Retention period is **not** decided.                                                                                       |
| Payments, swap, staking, bridge, nft, custody, ai, analytics | IMPLEMENTED as services in the monorepo         | **Not** live customer features. Prisma also has `Simulation*` models. Do not describe these as production money movement.  |
| Postgres via Prisma                                          | IMPLEMENTED `database/prisma/schema.prisma`     | Production DB was not queried in this audit.                                                                               |
| Redis                                                        | Used by auth/session design                     | NOT VERIFIED today                                                                                                         |

## Tested vs not working

**Tested on 2026-09-12 (do not assume it still matches the phone):**

- Signed v35 install over v34, one app, same signer, same install time
- Six receive addresses
- Home without demo/seeded wording
- Assets showed market percentages

**Not verified on 2026-12-05:**

- Whether the phone still has v35
- Crashes, blank screens, login failures
- Whether the public website matches commit `8c7bc2b`
- Whether production API is healthy

**QA device check on 2026-12-09, commit `2423f70`:** Cancelling the Samsung unlock prompt stays on the passcode screen. Local SOL balance, Receive test SOL, funding, recovery import, and a local transfer are not done yet. The owner has to unlock the QA app. Production v37 was not updated.

**Known product gaps (code, not guesses about crashes):**

- Mainnet send is off
- Buy/sell/swap/bridge/stake are deferred
- Privacy, Terms, KYC retention, and legal operator text are not counsel-final
- Play Console organization verification is not finished
- Screenshot set is incomplete as a store gallery (see `KNOWN_ISSUES.md`)
- Root README is stale

## Rough completion (evidence, not a promise)

| Scope                                                                                     | Estimate                          | Why                                                                                                          |
| ----------------------------------------------------------------------------------------- | --------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| Scoped 1.0 phone app (custody, 6-chain receive, portfolio, account, deletion, send gated) | about **80%**                     | Implemented and device-checked in September; not rechecked in December; legal copy and some UI polish remain |
| Live trading / on-ramp / broadcast product                                                | **not started as a live product** | Flags and “coming soon” routes                                                                               |
| Google Play publication                                                                   | **not ready**                     | Organization verification unfinished; legal docs unfinished; do not upload                                   |

The README “phases 1–14 complete” table is a historical engineering checklist. It is **not** this completion estimate.
