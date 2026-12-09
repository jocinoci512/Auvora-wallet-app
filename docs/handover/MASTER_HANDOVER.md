# Auvora Wallet LLC — master handover

**Written:** 2026-12-05  
**Circumstances updated:** 2026-12-09  
**Audience:** A new assistant with no prior chat history.

### Circumstances as of 2026-12-08

- The previous Samsung SM-S918U is **missing**. Do not ask the owner to find it. Its wallet cannot be assumed to transfer.
- The connected phone is a **Samsung Galaxy Note10+ SM-N975F** (product `d2seea`, device `d2s`), Android 12, API 31, arm64-v8a, serial `RF8MC0GDVJM`. That is **not** the old S23 Ultra. USB debugging is authorized. Wireless ADB was not used.
- Existing signed v35 APK was rechecked (SHA-256 `807EEA4C…C949`, signer `1339d68f…a564`) and installed with `adb install`. The package was not already on the phone. Installed versionName **1.0.0-alpha.5**, versionCode **35**. No new APK was built. App data was not cleared. The owner created an empty wallet. Home is open. Biometrics are on. No phrase or passcode was captured.
- The v35 post-wallet walk is recorded in `docs/handover/V36_RELEASE_READINESS.md`. Screenshots `09` through `30` are under `E:\AuvoraPortable\QA\DeviceTesting\v35\Note10Plus\Screenshots`. That v35 Receive screen showed a real deposit address.
- A private v36 release candidate was installed on the same phone. VersionName `1.0.0-alpha.6`, versionCode 36, source `75288ec`. `adb install -r` kept `firstInstallTime` `2026-12-08 21:33:29`. That binary is no longer the installed app. Its APK file was kept. Report: `docs/handover/V36_RELEASE_CANDIDATE_REPORT.md`.
- A private v37 candidate replaced it in place on 2026-12-09. VersionName `1.0.0-alpha.7`, versionCode 37, source `919895f`. `firstInstallTime` is still `2026-12-08 21:33:29`. Home reopened the same empty wallet, and More still shows `0x094c…e85c` with copy locked. Funding addresses and mainnet broadcast stay off. This is not a production release and not a Play upload. Report: `docs/handover/V37_RELEASE_CANDIDATE_REPORT.md`.
- Git: `main` equals `origin/main` at `8c7bc2b`. Remote is `https://github.com/jocinoci512/Auvora-wallet-app.git`. `development/v36` is on GitHub and includes the funding lock `adf198c`. Do not push `main`. A push to `main` runs `.github/workflows/cd.yml`, including GHCR image builds. The Vercel team is on Pro, with Speed Insights Plus and Web Analytics Plus. The isolated production hotfix is local branch `hotfix/next-15.5.29` and is not deployed. See `PRODUCTION_SECURITY_HOTFIX.md` and `VERCEL_DEPLOYMENT_STATUS.md`.
- User `ANDROID_HOME` and `ANDROID_SDK_ROOT` are `E:\AuvoraPortable\Android\Sdk`. D: Gradle and Pub caches were left alone.
- Live check 2026-12-08: `auvorawallet.com` and `admin.auvorawallet.com` respond from Vercel. `api.auvorawallet.com` responds HTTP 404 from Railway’s edge (`railway-hikari`). Do not change the API hostname.
- The owner reports Railway trial expired, invoice unpaid, and production services including Postgres and Redis **offline**. Do not pay, redeploy, or mark the production API as up.
- Immediate work is local development and device testing at no extra cost. Details: `NEW_PHONE_DEVICE_DIAGNOSTICS.md`, `RAILWAY_OUTAGE_STATUS.md`, `LOCAL_DEVELOPMENT_PLAN.md`.  
  **Scope as of the private v37 candidate:** one signed APK was built from `919895f` and installed in place over v36. Signing keys were not rotated. Nothing was deployed. Funding addresses stay locked and mainnet broadcast stays off. Production web and admin remain on Next.js 15.5.24.
- Persistent transfer records and the QA app `com.auvora.auvora_wallet.qa` are documented in `PERSISTENT_TRANSACTION_SAFETY.md`, `QA_ANDROID_ENVIRONMENT.md`, and `SOLANA_TESTNET_ACCEPTANCE.md`. The installed corrective QA APK is commit `2423f70`. Cancelling biometrics stays on the passcode screen. The disposable QA wallet has not been funded and has not sent a transfer. The v37 package was not replaced.
- Alchemy Agent Skills are installed from `alchemyplatform/skills`. The hosted MCP server stays configured, and its `redirect_uri not allowed` callback was not retried. `@alchemy/cli` 0.22.0 device sign-in is authenticated. The Auvora Wallet application was read. Base and opBNB are enabled there and are not customer assets. December usage after the read-only checks was 200 compute units and $0.00. The included allowance was not returned, so later development did not make more Alchemy calls. Transfer records use a checksummed file journal. Local Solana signing checks the approved genesis hash. Read-only USDT TRC20 and SPL USDT and USDC balances are implemented. Token sends stay closed. A QA APK from `32de0bd` is installed beside v37. A disposable QA wallet exists. The local validator genesis matched the approved hash, and no local Solana transfer was broadcast because Receive does not show an address to fund. Details: `ALCHEMY_INTEGRATION_AUDIT.md`, `PERSISTENT_TRANSACTION_SAFETY.md`, and `TOKEN_SUPPORT_MATRIX.md`.
- Stage A transaction safety is in source on `development/v36` after `7e12f21`. Broadcast and funding locks stay off. Details: `TRANSACTION_SAFETY_STAGE_A.md`. The installed APK is still versionCode 37.
- Phase 3 source corrections are pushed on `development/v36`. Readiness is `1d16589`, after `08a1b9e`, and the sync note follows it: account-outage wording `9fee1ea`, WalletConnect controls `481093b`, security score `b3847c4`, price recovery `430dc11`, dark contrast `05f97da`, and optional auth `HOST` bind `c8750d3`. No v38 APK was built. The installed APK is still versionCode 37 from `919895f`. Flutter tests: 379 passed. The local account lifecycle was not run because Docker did not stay up with enough free RAM. Details: `CORE_FUNCTIONALITY_READINESS.md`, `LOCAL_DEVELOPMENT_PLAN.md`, `TRANSACTION_TESTNET_ROADMAP.md`.

Read this file first. The shorter notes in this same folder are preserved and still valid:

- `PROJECT_CONTEXT.md`
- `DEVELOPMENT_STATUS.md`
- `KNOWN_ISSUES.md`
- `DEVELOPMENT_ROADMAP.md`
- `GOOGLE_PLAY_CHECKLIST.md`
- `ENVIRONMENT_SETUP.md`

Owner pack (copies, not the Git source of truth): `E:\AuvoraPortable\Release\GooglePlay\OWNER_REVIEW\START_HERE.md`

Do not put secrets, recovery phrases, passwords, API keys, or keystore material in this file or in chat.

---

## 0. Confirmed facts that must not be “fixed” by recommitting

1. `E:\AuvoraPortable\Project\auvora-wallet` is **not** a second application. It is a detached Git worktree of the same repository.
2. Its 15 uncommitted source files are already the commit on `main`: `8c7bc2b` (`feat(mobile,web): ship v35 customer home and product claim alignment`).
3. Do **not** commit those 15 files again from the detached folder.
4. Customer login does **not** require MFA. `services/auth` `login()` issues a session and tokens after password, lockout, and email-verification checks. There is no consumer MFA challenge.
5. TOTP exists on the **admin** authentication path (`MfaTotpCredential`, admin enroll/verify/recovery). It is not a customer login step.
6. A Nest `services/market-data` service exists, and it includes a **simulator** with hardcoded seed prices.
7. The Flutter app does **not** call that service. `PriceService` in `apps/mobile/lib/wallet_engine/price_service.dart` calls CoinGecko, then CoinCap, then Alchemy, then a seeded on-device fallback.
8. The installed v35 More screen still contains Preview data. Source on `development/v36` shows demo controls only when `internalDemoControlsVisible()` is true. A release build keeps that false.
9. Phone Diagnostics said CoinGecko with a live poll. Source no longer labels that customer row “stale/demo”.
10. `KNOWN_LIMITATIONS.md` (dated 2026-07-31) says funding receive is locked. The installed v35 build has `allowFundingAddresses = true` and showed a real deposit address on 2026-12-08. Source commit `adf198c` sets the flag to `false` because this build cannot broadcast a withdrawal. Do not turn it on again to match the phone.
11. The v35 screenshot folder has **no** `07-recovery` frame.
12. Older recovery images at `E:\AuvoraPortable\Release\GooglePlay\Screenshots\Phone\07-recovery.png` and `...\Phone\PlayReady\07-recovery.png` are **not** v35 screenshots. Do not submit them as v35.

---

## 1. What this product is

Auvora Wallet is a **non-custodial (self-custody)** multi-chain wallet for Auvora Wallet LLC.

Evidence, not a marketing slogan:

- The phone generates and stores the mnemonic in Android encrypted storage (`apps/mobile/lib/wallet_engine/key_store.dart`, `FlutterSecureStorage` with `encryptedSharedPreferences: true`).
- Signing is local. `ReleaseConfig.liveBroadcastEnabled` is `false`, and every per-chain mainnet switch is `false`.
- The server `Wallet` model is an account/ledger row. It is not the on-device key.
- `EncryptedVaultBlob` in `database/prisma/schema.prisma` is client-encrypted ciphertext. The server is not given a plaintext mnemonic.
- A separate `services/custody` module holds server-side signing **policy and key metadata**. That is not the customer’s phone vault. Do not describe it as Auvora holding user keys.
- Admin cannot sign the customer’s on-device wallet. Admin MFA does not unlock that vault.

Auvora is **not** a bank, exchange, or money transmitter in the shipping v35 app. LLC registration and a D-U-N-S number are not a financial license. Buy, sell, swap, bridge, staking, and mainnet broadcast are not live.

The root `README.md` still says product version `1.0.0-alpha.1`, funding locked, and “phases 1–14 complete.” Treat that phase table as a historical engineering checklist, not as proof those features are live.

### Owner-reported Play business facts (not independently verified)

The owner said that on 2026-12-05 Google Play showed:

- Legal name: Auvora Wallet LLC
- D-U-N-S: 135493071
- Address: 30 N Gould St, Sheridan, WY 82801-6317, United States
- Organization account: payments-profile / D-U-N-S confirmation stage
- Organization verification: not finished
- Store publication: not done

Do not print this address on the website until the owner and counsel agree.

### Original objective that the code actually supports

Ship a customer Android app that can create a self-custody wallet, show a portfolio, receive on six networks, optionally sign in to an Auvora account, and delete that cloud account — without broadcasting mainnet transactions and without claiming buy/swap/stake.

---

## 2. Project locations and Git status

Checked 2026-12-05. Both checkouts share one Git directory: `E:\AuvoraPortable\Project\auvora-wallet\.git`.

|                       | Authoritative checkout                     | Detached folder                                                            |
| --------------------- | ------------------------------------------ | -------------------------------------------------------------------------- |
| Path                  | `E:\AuvoraPortable\QA\hotfix-audit-enum`   | `E:\AuvoraPortable\Project\auvora-wallet`                                  |
| Branch                | `main`                                     | detached `HEAD` (no branch)                                                |
| Commit                | `8c7bc2b4576f5422605623bbdc0626ba467cfd0d` | `8fc2be70e8327afbad58a5aad991a44e8849ea33`                                 |
| Matches `origin/main` | Yes (`8c7bc2b`)                            | No. Parent of the v35 commit.                                              |
| Use for future work   | **Yes**                                    | **No.** Do not build a release here and do not commit the 15 source files. |

Remote: `https://github.com/jocinoci512/Auvora-wallet-app.git`

### Git status of `hotfix-audit-enum` (`main`)

```
 M docs/ENVIRONMENT_SETUP.md
 M infrastructure/docker/Dockerfile.acceptance
?? docs/handover/
?? scripts/qa/cloud-acceptance-account-deletion.mjs
```

- `docs/handover/` is this documentation pack (untracked, must be kept).
- `docs/ENVIRONMENT_SETUP.md` has a short pointer to `docs/handover/ENVIRONMENT_SETUP.md`. The secret-template content above that pointer was kept.
- `Dockerfile.acceptance` and `scripts/qa/cloud-acceptance-account-deletion.mjs` were already dirty before this handover. They are not part of commit `8c7bc2b`. Do not assume they are production-ready. Do not delete them without the owner’s approval.

### Git status of the detached Project folder

Modified (these 15 files **are** commit `8c7bc2b`; do not commit them again):

- `apps/mobile/lib/intelligence/catalog.dart`
- `apps/mobile/lib/release/release_config.dart`
- `apps/mobile/lib/ui/asset_detail_screen.dart`
- `apps/mobile/lib/ui/home/activity_tab.dart`
- `apps/mobile/lib/ui/home/home_tab.dart`
- `apps/mobile/lib/ui/send_flow_screen.dart`
- `apps/mobile/lib/ui/settings/about_screen.dart`
- `apps/mobile/lib/ui/settings/diagnostics_screen.dart`
- `apps/mobile/lib/ui/transaction_detail_screen.dart`
- `apps/mobile/lib/wallet_engine/price_service.dart`
- `apps/mobile/lib/wallet_engine/sync_engine.dart`
- `apps/mobile/pubspec.yaml`
- `apps/web/src/components/dashboard/DashboardExperience.tsx`
- `apps/web/src/components/marketing/MarketingHome.tsx`
- `apps/web/src/components/marketing/WalletPreview.tsx`

Untracked: `docs/handover/` (a copy of the handover pack).

### Other copies (do not delete)

| Path                                      | What it is                                                                                       |
| ----------------------------------------- | ------------------------------------------------------------------------------------------------ |
| `E:\AuvoraPortable\QA\preflight-branding` | Older detached worktree (`41b16f5`). Not current.                                                |
| `E:\AuvoraPortable\QA\preflight-main`     | Older detached worktree (`0cda1ec`). Not current.                                                |
| `D:\auvora-wallet`                        | Older tree still on D:. Not compared file-by-file. Do not delete. Do not build releases from it. |

### Where the authoritative project lives

**External drive E:** (`AuvoraDrive`, NTFS, about 839 GB free on 2026-12-05).  
The internal C: drive is nearly full (about 8 GB free) and is not where the repo lives.

Unique work that exists only as uncommitted files and must be preserved:

- The whole `docs/handover/` directory (both checkouts; the `main` copy is the one to commit later **if the owner asks**).
- The `ENVIRONMENT_SETUP.md` pointer edit on `main`.
- `Dockerfile.acceptance` and `scripts/qa/cloud-acceptance-account-deletion.mjs` on `main` only.

The 15 detached-folder source edits are **not** unique. They already exist in `8c7bc2b`.

---

## 3. Feature classification

Chains named in the mobile release config: Ethereum, BNB Smart Chain, Polygon, Solana, Bitcoin, Tron.

| Feature                                                             | Class                                                                                                                                                                   | Evidence                                                                |
| ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------- |
| Self-custody wallet create/import, BIP-39 mnemonic, on-device vault | Implemented. Device-tested only as “wallet survived v34→v35 update” on 2026-09-12. Not retested 2026-12-05.                                                             | `key_store.dart`, `release_config.dart` `derivationMode = bip32Partial` |
| Passcode and biometrics                                             | Implemented. Home showed “Protected · biometrics” on 2026-09-12.                                                                                                        | `local_auth`, Home screenshot                                           |
| Receive address, QR, copy, share for six networks                   | Present on the installed v35 APK, which showed a real address on 2026-12-08. Source `adf198c` locks QR, copy, and share because withdrawals cannot be broadcast.        | `receive_flow_screen.dart`, `allowFundingAddresses = false` in source   |
| Portfolio and asset list, including a correct $0 wallet             | Implemented and seen on device 2026-09-12.                                                                                                                              | `home_tab.dart`, Assets screenshot                                      |
| Activity list                                                       | Implemented. Empty-state copy cleaned. Not a full transaction history test.                                                                                             | `activity_tab.dart`                                                     |
| Optional Auvora account (email, session) separate from keys         | Implemented. Not rewalked 2026-12-05.                                                                                                                                   | `services/auth`, `apps/mobile/lib/account/`                             |
| Customer MFA                                                        | **Not implemented** on the consumer login path.                                                                                                                         | `auth.service.ts` `login()`                                             |
| Admin TOTP                                                          | Implemented in code. Not acceptance-tested in this handover.                                                                                                            | admin auth controller                                                   |
| Account deletion of Auvora cloud data                               | Implemented (`DELETE /api/v1/me` and in-app flow). Synthetic production test was reported before v35. Not retested 2026-12-05.                                          | `me.controller.ts`, `account-deletion/page.tsx`                         |
| Trusted-device / cloud vault recovery                               | Code exists (`EncryptedVaultBlob`, `VaultDeviceRecoveryRequest`, `device_recovery_key_store.dart`). Not device-accepted in v35.                                         | schema + mobile account code                                            |
| Recovery phrase backup education                                    | Implemented as security-center / about copy. A distinct v35 recovery screenshot was not captured.                                                                       | security center screen                                                  |
| Market prices                                                       | **Partially implemented.** Device providers. Live percentages seen on Assets 2026-09-12. CoinCap failed that day. Seeded fallback exists and must not be shown as live. | `price_service.dart`                                                    |
| Send: local review and sign                                         | Implemented, **disabled for broadcast** by configuration.                                                                                                               | `send_flow_screen.dart`, `liveBroadcastEnabled = false`                 |
| Send: mainnet broadcast                                             | **Disabled by configuration.**                                                                                                                                          | mobile release config and `BLOCKCHAIN_LIVE_BROADCAST` schema            |
| Buy, sell, swap, bridge, stake                                      | **Not a live product.** Web routes are Coming soon. Mobile Home does not offer them as primary actions. Some asset-detail sheets say “coming later.”                    | `home_tab.dart`, `apps/web/src/app/*/page.tsx`                          |
| Connections “Demo signature” / “Demo transaction”                   | **Simulated / demo UI.**                                                                                                                                                | `permission_center_screen.dart`                                         |
| Diagnostics “stale/demo”                                            | **Demo/stale label**, not a customer balance.                                                                                                                           | `diagnostics_screen.dart`                                               |
| Nest market-data simulator                                          | **Simulated.** Default flag is on in schema; production `NODE_ENV` must force it off. Phone does not call it.                                                           | `env.schema.ts`, `simulator-market.provider.ts`                         |
| WalletConnect / Reown                                               | Library present (`reown_walletkit`, `WC_PROJECT_ID` dart-define). Not in the v35 device pass.                                                                           | `integration_config.dart`                                               |
| Web companion send/receive                                          | Web receive funding is locked in web `ReleaseConfig` (`allowFundingAddresses: false` was the audit finding). Web send is preview, no broadcast.                         | `apps/web/src/lib/release/config.ts`                                    |
| Admin dashboard                                                     | Implemented as `apps/admin`. Not end-to-end tested in this handover.                                                                                                    | `apps/admin`                                                            |
| Payments, swap, staking, bridge, NFT, AI services                   | Code exists in `services/*`. **Not live customer features.** Prisma also has `SimulationAccount` and related models.                                                    | service folders, schema                                                 |
| iOS release                                                         | Flutter iOS project exists. **Not tested.**                                                                                                                             | `apps/mobile/ios`                                                       |

**Custody verdict:** non-custodial for customer wallet keys. Auvora stores account data and ciphertext, not plaintext keys.

---

## 4. Architecture

### How a request moves

```text
Phone (Flutter) or browser (Next.js)
        │  HTTPS
        ▼
Gateway  :4000   public edge. Denies /api/v1/internal/**
        │  internal HTTP + internal API key
        ▼
Auth :4001, wallet :3002, blockchain :3003, compliance :3005, market-data :3012, ...
        │
        ▼
Postgres (Prisma) and Redis (sessions / cache design)
```

Production hostnames used in the last acceptance (not rechecked live on 2026-12-05):

- API: `https://api.auvorawallet.com`
- Web: `https://auvorawallet.com`
- Admin: `https://admin.auvorawallet.com`

Mobile default API: `apps/mobile/lib/account/auvora_api_config.dart` (`AUVORA_API_BASE_URL`, default the production API). Local URLs are rejected unless `AUVORA_ALLOW_LOCAL_API=true`.

### Mobile

- UI shell: `apps/mobile/lib/ui/home_shell.dart` — Home, Assets, Activity, More.
- Send / Receive are pushed routes, not extra tabs.
- Account: `apps/mobile/lib/account/ui/account_screen.dart`.
- Security center: `apps/mobile/lib/ui/security/security_center_screen.dart`.
- State: `provider` (`WalletController`, `PortfolioController`, `PriceService`).
- Sync: `apps/mobile/lib/wallet_engine/sync_engine.dart` reads balances through chain RPC adapters and asks `PriceService` for quotes.
- Release gates: `apps/mobile/lib/release/release_config.dart`.
- Android: `apps/mobile/android/app/build.gradle.kts` — `applicationId` `com.auvora.auvora_wallet`, minSdk 24, compileSdk/targetSdk 36. Version comes from Flutter pubspec `1.0.0-alpha.5+35`.
- Release minify is off until ProGuard rules are validated (`build.gradle.kts`). That is a release-hardening gap, not a debug build. The accepted v35 APK was a **release** build (`flutter build apk --release`).

### Wallet creation, keys, recovery, signing

1. Mnemonic and wallet JSON are written by `SecureKeyStore` under keys `auvora_mnemonic_v3_<walletId>` and `auvora_wallet_v3_<walletId>`.
2. Android options: `encryptedSharedPreferences: true`, `resetOnError: false`.
3. iOS options: keychain `first_unlock_this_device` (not exercised).
4. Addresses for the six chains are derived on device (`bip32Partial`).
5. Send builds and signs locally. Broadcast stays off, so a signed transaction is not a public mainnet send.
6. Optional cloud recovery stores ciphertext (`EncryptedVaultBlob`), not the phrase in plaintext.
7. Auth tokens use a separate secure-storage helper (`auth_token_store.dart`). They are not the seed.

### Authentication and authorization

- Consumer: register, login, refresh, logout, verify email, password reset (`services/auth/.../auth.controller.ts`).
- Access token is a JWT. Refresh token is httpOnly on web and in the JSON body for Android/iOS.
- Unverified email login is blocked except a non-production or staging flag.
- Admin surface is separate and is where TOTP lives.
- Market-data public routes use bearer JWT plus permission `MARKET_DATA_READ` (`market-data.controller.ts`).
- Market-data internal routes use `InternalApiKeyGuard` (`internal-market-data.controller.ts`). The gateway denies `/api/v1/internal/**` from the public edge.

### NestJS services (all Nest 11)

| Service       | Port | Role                                                              |
| ------------- | ---- | ----------------------------------------------------------------- |
| gateway       | 4000 | Public edge                                                       |
| auth          | 4001 | Identity and sessions                                             |
| wallet        | 3002 | Server ledger rows, not device keys                               |
| blockchain    | 3003 | RPC, addresses, sync. Live broadcast must be false in production. |
| payments      | 3004 | Payments stack (not a live in-app buy)                            |
| compliance    | 3005 | KYC, AML, cases. First-party admin review.                        |
| notifications | 3006 | Templates and delivery                                            |
| analytics     | 3007 | Events and reports                                                |
| ai            | 3008 | Prompts and conversations                                         |
| custody       | 3009 | Server signing policy / key metadata                              |
| observability | 3010 | Metrics and incidents                                             |
| market-data   | 3012 | Quotes, charts, watchlists. See section 7.                        |
| swap          | 3013 | API only. UI is Coming soon.                                      |
| nft           | 3014 | NFT records                                                       |
| staking       | 3015 | Staking records                                                   |
| connections   | 3016 | WalletConnect session records                                     |
| bridge        | 3017 | Bridge records                                                    |

### Database

Schema: `database/prisma/schema.prisma`. Postgres. Models include `User`, `Session`, `Device`, `MfaTotpCredential`, `EncryptedVaultBlob`, `Wallet`, `ChainAddress`, `KycProfile`, `LargeTransferReview`, and `Simulation*` tables. There is no model named `Kyc`. Production data was not queried.

### Blockchain integrations

Mobile RPC endpoint list: `apps/mobile/lib/wallet_engine/rpc_endpoints.dart` (public mainnet URLs such as Solana mainnet-beta and TronGrid). Workstation probes on 2026-09-12: BNB, Solana, and Tron responded; Ethereum llamarpc returned 525; Polygon RPC returned 401; Bitcoin mempool tip timed out. The phone still showed a portfolio that day. This was not retested on 2026-12-05.

KYC thresholds in `services/blockchain/src/domain/mainnet-rollout.ts` (only matter if broadcast is later enabled):

- Under $5,000: no KYC gate in that function.
- $5,000 and above without KYC approval: blocked (`KYC_APPROVAL_REQUIRED`).
- $10,000 and above without admin review: blocked (`ADMIN_POLICY_REVIEW_REQUIRED`).

The phone also has `LargeTransferPolicy` at $10,000 (`apps/mobile/lib/transfer/large_transfer_policy.dart`). Admin approval would still leave signing on the device. Broadcast is off, so these gates do not move money today.

### Environments

|                  | Local                                            | Production (as designed)                                                    |
| ---------------- | ------------------------------------------------ | --------------------------------------------------------------------------- |
| API              | Gateway on port 4000, `.env` from `.env.example` | `https://api.auvorawallet.com`                                              |
| Secrets          | Untracked `.env`                                 | Host secret store. Not in Git.                                              |
| Market simulator | Schema default `true`                            | Must be `false` or the market-data env schema rejects production boot       |
| Live broadcast   | `false`                                          | Schema throws if `NODE_ENV=production` and `BLOCKCHAIN_LIVE_BROADCAST=true` |
| Phone prices     | Direct public APIs                               | Same. No market-data service in the APK path.                               |

Deploy descriptions that are **stale or partial**: root `DEPLOYMENT.md` talks about a brand-new GitHub repo and Helm. Actual remote is the existing GitHub repo. Railway files (`railway.market-data.toml` and other `railway.*.toml`) describe Railway services. Whether every service is running in production was **not** verified on 2026-12-05.

### External APIs (names only)

| Integration | Where the credential lives                                                                                                      |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------- |
| CoinGecko   | Optional `COINGECKO_API_KEY` dart-define. Public API works with an empty key. Server: `COINGECKO_API_KEY` on market-data.       |
| CoinCap     | Optional `COINCAP_API_KEY` dart-define. Phone failover only. Not in `services/market-data`.                                     |
| Alchemy     | Optional `ALCHEMY_API_KEY` dart-define. Comments say not to ship the production key in the APK. Server: blockchain service env. |
| Resend      | Auth mail, server env only.                                                                                                     |
| Reown       | `WC_PROJECT_ID` dart-define. Web: `NEXT_PUBLIC_WC_PROJECT_ID` (public project id).                                              |
| Railway     | Deploy target. Not a client secret.                                                                                             |

---

## 5. Security assessment (2026-12-05 scan)

No keystore was opened. No secret values were printed. No exploit was run against production.

### Confirmed, with severity

| Sev      | Finding                                                                                                                                                                                                               | Evidence                                                             | Confirmed?                                                                                                    |
| -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------- |
| Info     | Customer keys are designed to stay on device in encrypted shared preferences.                                                                                                                                         | `key_store.dart`                                                     | Code confirmed. Hardware StrongBox backing was **not** verified on a phone.                                   |
| Info     | Android backup disabled. Release permissions are INTERNET, CAMERA, USE_BIOMETRIC, USE_FINGERPRINT. POST_NOTIFICATIONS is removed.                                                                                     | `AndroidManifest.xml`                                                | Confirmed                                                                                                     |
| Info     | Keystores, `key.properties`, `.env` are gitignored.                                                                                                                                                                   | root `.gitignore`, `apps/mobile/android/.gitignore`                  | Confirmed                                                                                                     |
| Info     | Mainnet broadcast cannot be “accidentally” true in production blockchain env.                                                                                                                                         | `services/blockchain/src/config/env.schema.ts`                       | Confirmed in schema                                                                                           |
| Info     | Market-data simulator cannot boot when `NODE_ENV=production` and the flag is true.                                                                                                                                    | `services/market-data/src/config/env.schema.ts`                      | Confirmed in schema. Production flag value was **not** read from the host.                                    |
| Info     | Public internal market routes are not the phone’s price path.                                                                                                                                                         | Gateway denies `/api/v1/internal/**`. Phone uses CoinGecko directly. | Confirmed                                                                                                     |
| Low      | Diagnostics can label prices “stale/demo”.                                                                                                                                                                            | `diagnostics_screen.dart`                                            | Confirmed in source                                                                                           |
| Medium   | Connections screen offers “Demo signature” and “Demo transaction”.                                                                                                                                                    | `permission_center_screen.dart`                                      | Confirmed in source. Not proven reachable from Home without opening Connections.                              |
| Medium   | Device-side price calls can fall through to `SeededMarketDataProvider` (fixed demo numbers). Customer Home was cleaned so it does not say “Demo / seeded”, but a seeded number can still be the fallback.             | `price_service.dart`, `seeded_market_data_provider.dart`             | Code confirmed. Not observed as the number on screen on 2026-09-12 (Assets showed moving 24h percents).       |
| Medium   | No customer MFA. Password plus verified email is enough for a consumer session.                                                                                                                                       | auth `login()`                                                       | Code confirmed                                                                                                |
| Medium   | Release build does not minify/obfuscate yet.                                                                                                                                                                          | `build.gradle.kts`                                                   | Confirmed as configuration                                                                                    |
| Medium   | `ANDROID_HOME` points at missing `D:\Android\Sdk`. A mistaken build could fail or pick up a different SDK later.                                                                                                      | Environment check 2026-12-05                                         | Confirmed                                                                                                     |
| High     | Dependabot snapshot: 115 open alerts on `main`. Local Next.js is 15.5.29 and sharp is 0.35.5. Production web and admin are still 15.5.24. Zod 4 and tar 8 were not applied. The production hotfix is tested and held. | `PRODUCTION_SECURITY_HOTFIX.md`                                      | GitHub alerts stay open until `main` is updated. No production deploy in this pass.                           |
| Critical | None confirmed by this scan.                                                                                                                                                                                          | —                                                                    | No confirmed key leak, no confirmed production broadcast, no confirmed custodial signing of customer wallets. |

### Not confirmed (do not file as vulnerabilities yet)

- Whether production logs redact seeds and tokens at runtime (code comments and privacy copy claim redaction; logs were not collected).
- Whether the production market-data service is deployed and whether its simulator flag is actually false.
- Whether EncryptedSharedPreferences on this Samsung is hardware-backed.
- Any crash, blank screen, or auth failure on the installed app (phone unplugged).
- Play Data Safety answers versus real production collection. Worksheets exist; they are drafts.

### Recommended improvements (not done)

1. Remove or hide demo signature/transaction actions before a public listing.
2. Make seeded prices impossible to display as if they were live, or label them only in Diagnostics.
3. Point the phone at an authenticated gateway price route after the market-data service is proven up and the simulator is off. Do not do that until section 7’s checks pass.
4. Triage Dependabot highs before claiming a hardened release.
5. Turn on code shrinking only after a release build is tested on a phone.
6. Customer MFA is a product decision, not a silent default. Do not pretend it exists.

### Real versus simulated money movement

Real: receive addresses are real mainnet-format addresses. A sender can send coins to them. The app cannot yet broadcast a withdrawal.

Simulated: market-data seed prices, phone seeded price fallback, Connections demo sign/tx, Prisma `Simulation*` rows, web Coming-soon trading pages.

---

## 6. Installed Android application

| Item                         | Value                                                                                                                                                                       |
| ---------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Latest versionName in source | `1.0.0-alpha.7` on `development/v36` (`919895f`). `main` is still `1.0.0-alpha.5`.                                                                                          |
| Latest versionCode in source | **37** on `development/v36`. `main` is still 35.                                                                                                                            |
| Source commit for v35        | `8c7bc2b`. The v35 APK was built on 2026-09-12 from the Project working tree before that commit, from the same 15-file delta.                                               |
| APK                          | `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.apk`                                                                                                      |
| APK SHA-256                  | `807EEA4C71CE0FF8E21C31E0A1EDEEA7B0F0431095A94A2DE8359858792FC949`                                                                                                          |
| AAB                          | `E:\AuvoraPortable\Release\GooglePlay\Builds\v35\auvora-wallet-35.aab`                                                                                                      |
| AAB SHA-256                  | `54580A965E9CD9DA443EB9B7449733585CED8D96A4240AFFB3AA04BE3B5AFB86`                                                                                                          |
| Build type                   | **Release**, not debug. Signed with the existing upload/app certificate.                                                                                                    |
| Package / applicationId      | `com.auvora.auvora_wallet`                                                                                                                                                  |
| Signer SHA-256               | `1339d68fedc18b0638d6de73810f518e6b9ebab0629435ea3fbc55577d6da564`                                                                                                          |
| min / target SDK             | 24 / 36                                                                                                                                                                     |
| Installed on the Note10+     | versionCode **37**, versionName `1.0.0-alpha.7`, `firstInstallTime` `2026-12-08 21:33:29` preserved, `lastUpdateTime` `2026-12-09 02:24:09` phone time. See the v37 report. |
| Earlier install              | 2026-09-12, Samsung SM-S918U `R5CW51ZMNLB`, versionCode 35, firstInstallTime `2026-08-18 04:15:16` preserved from v34. That phone is missing.                               |

### Known UI and product problems (from that device session and later source review)

- Home can show large banners: “Cached … Updating balances…” and “Prices may be a few minutes old.”
- More still contains “Alpha feedback.”
- Activity search still mentions hash and explorer.
- `01-welcome.png` in the v35 set was copied from a Home frame. `08-account.png` and `06-security.png` were the same byte size (241846), so account may be a duplicate of More.
- No v35 `07-recovery` screenshot.
- Owner said on 2026-12-05 the installed app is unsatisfactory. The failure mode (crash, freeze, layout, login) is **unknown** until logs are captured.
- `local.properties` on the `main` worktree still showed `flutter.versionCode=34` because that folder was not the one that last ran the release build. The file is gitignored. Trust `pubspec.yaml` and the APK, not `local.properties`.

### Screenshots and tests that exist

- v35 Raw and PlayReady: `E:\AuvoraPortable\Release\GooglePlay\Screenshots\Phone\v35\`
- Address fingerprints: `E:\AuvoraPortable\Release\GooglePlay\Reports\v35-address-fingerprints-safe.json`
- Acceptance write-up: `E:\AuvoraPortable\Release\GooglePlay\Reports\AUVORA_V35_CUSTOMER_RELEASE_ACCEPTANCE.md`
- Flutter analyze on 2026-09-12 reported info-level issues only (exit code 1 because infos count). Not re-run 2026-12-05.

### The private v36 APK exists. Do not build another one unless a confirmed defect requires it. It is not production-ready and it is not a Play upload.

### How to collect logs (owner runs this with the phone plugged in)

```powershell
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" devices
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" shell dumpsys package com.auvora.auvora_wallet
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" logcat -c
```

Open the app, reproduce the bad screen, then:

```powershell
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" logcat -d -t 400 | Select-String "auvora|flutter|AndroidRuntime|FATAL"
```

Look at `versionCode` in the dumpsys output. If it is not 35, say so before anyone installs a different binary. Never `adb uninstall` or `pm clear` unless the owner explicitly asks.

---

## 7. Market-data integration (do not implement yet)

### Why the phone still calls providers itself

`PriceService` is constructed in `apps/mobile/lib/main.dart` with the default provider list in `price_service.dart`. Nothing in that list is an HTTP client of `https://api.auvorawallet.com/api/v1/market-data`. The September product decision was to keep device-side quotes for v35 because the phone path already worked when CoinGecko responded, and a backend cutover was not acceptance-tested.

There is also a safety mismatch: the Nest service’s public routes require a logged-in user with `MARKET_DATA_READ`. A brand-new wallet that has not signed in could not use those routes. The phone price path works with no Auvora account.

### Phone files

- `apps/mobile/lib/wallet_engine/price_service.dart` — failover and cache (`auvora_price_cache_v1`, refresh interval 2 minutes).
- `coingecko_market_data_provider.dart` — `https://api.coingecko.com/api/v3/simple/price` and market chart.
- `coincap_market_data_provider.dart`
- `alchemy_prices_market_data_provider.dart` — no-ops without a dart-define key.
- `seeded_market_data_provider.dart` — last resort, not live.
- `sync_engine.dart` — attaches quotes to balances.
- `home_tab.dart` — customer copy when `showingStaleOrDemo` or `priceError`.

### Server files

- `services/market-data/src/presentation/controllers/market-data.controller.ts`  
  Public, bearer auth, permission `MARKET_DATA_READ`:  
  `GET /api/v1/market-data/prices`, `trending`, `overview`, `metadata`, `charts`, dashboards, `GET /api/v1/market-data/networks/:network/symbols/:symbol`.  
  Quote networks in the DTO: `ETHEREUM`, `BNB_SMART_CHAIN`, `SOLANA`, `TRON`, `BITCOIN`. **Polygon is not in that allow-list.**
- `internal-market-data.controller.ts` — `GET/POST /api/v1/internal/market-data/quotes` and valuation. Internal API key. Not reachable through the public gateway.
- `admin-market-data.controller.ts` — admin sync.
- `watchlist.controller.ts`, `price-alert.controller.ts` — per-user, JWT.
- `infrastructure/providers/coingecko.provider.ts` — live provider.
- `infrastructure/providers/simulator-market.provider.ts` — seeded BTC/ETH/etc. prices (example seed BTC at 65000). Source tag `simulator`.
- `src/config/env.schema.ts` — `MARKET_DATA_SIMULATOR_ENABLED` defaults **true**. Production boot fails if it stays true.
- `railway.market-data.toml` — intended Railway service `market-data-prod`, **public networking OFF**, health `/health`, port 3012, private mesh behind the gateway.

### Is it deployed?

**Not verified on 2026-12-05.** The Railway file is a deployment recipe. It says not to deploy from an agent and not to change gateway/auth/blockchain/wallet services. No production health check of market-data was performed in this handover.

### What a safe integration would require (later)

1. Confirm `market-data-prod` is running, simulator flag is false, and `/health` is OK on the private network.
2. Confirm the gateway exposes a **public** price route that does not require a customer account, or define a signed-in-only price mode and keep device fallback for logged-out users.
3. Add Polygon to the server allow-list or map POL quotes explicitly.
4. Never return simulator prices to the phone. If the server is in simulator mode, the phone should show “Prices are temporarily unavailable.”
5. Cache on the server. Keep the phone cache only as an offline last-known value, with the existing restrained copy.
6. Do not put Alchemy or CoinGecko secret keys in the APK.
7. Tests: logged-out phone, logged-in phone, provider failure, stale cache, and a $0 wallet that does not show a red engineering card.

---

## 8. Disk and toolchain (2026-12-05)

| Drive | Used     | Free              | Role                                                                                                                                                                          |
| ----- | -------- | ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| C:    | ~91 GB   | **~8.0 GB**       | Windows. Too small for a new SDK or emulator.                                                                                                                                 |
| D:    | ~34 GB   | ~104 GB           | `GRADLE_USER_HOME=D:\AuvoraDevCache\gradle` (exists). `PUB_CACHE=D:\AuvoraDevCache\pub-cache` (exists). `D:\Android\Sdk` does **not** exist. `D:\auvora-wallet` exists (old). |
| E:    | ~92.5 GB | **~839 GB**, NTFS | Authoritative repo, Flutter, Android SDK, release artifacts.                                                                                                                  |

| Tool                           | Location                                                                                                                                                      |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Flutter 3.44.8 / Dart 3.12.2   | `E:\AuvoraPortable\Flutter\flutter-sdk` (not on PATH)                                                                                                         |
| Android SDK and adb            | `E:\AuvoraPortable\Android\Sdk`                                                                                                                               |
| Java                           | `C:\Program Files\Microsoft\jdk-17.0.20.8-hotspot` (OpenJDK 17.0.20). `JAVA_HOME` is that directory.                                                          |
| Node                           | v24.18.0 on PATH. Repo engines ask for Node >= 22.                                                                                                            |
| pnpm                           | 9.15.9                                                                                                                                                        |
| Gradle wrapper                 | 9.1.0 (`apps/mobile/android/gradle/wrapper/gradle-wrapper.properties`)                                                                                        |
| Android Gradle Plugin / Kotlin | 9.0.1 / 2.3.20                                                                                                                                                |
| Android Studio                 | **Not located** in this audit. Do not install it on C:.                                                                                                       |
| Emulator images                | **Not located.** Do not create any. Use the physical phone.                                                                                                   |
| Extra caches on C:             | `C:\Users\kwasi\.gradle`, `C:\Users\kwasi\AppData\Local\Pub\Cache`, `C:\Users\kwasi\AppData\Local\Android`                                                    |
| Build outputs                  | Phone release APK/AAB under `apps/mobile/build` (Project tree was the one that built v35) and copies in `E:\AuvoraPortable\Release\GooglePlay\Builds\v35`     |
| User `ANDROID_HOME`            | `D:\Android\Sdk` — **missing**. Session builds must set `ANDROID_HOME` to `E:\AuvoraPortable\Android\Sdk`. `local.properties` already points `sdk.dir` at E:. |

### Storage-efficient setup (recommendation only — do not apply without approval)

1. Leave the Git repo, keystores, and `E:\AuvoraPortable` where they are.
2. After approval, set user `ANDROID_HOME` and `ANDROID_SDK_ROOT` to `E:\AuvoraPortable\Android\Sdk`.
3. After a successful build using `D:\AuvoraDevCache`, delete the **duplicate** C: Gradle and Pub caches only with a separate approval. Do not delete them first.
4. Do not install an emulator.
5. Do not download a second Flutter or Android SDK.
6. Do not format any drive.

Build window (does not change system variables permanently):

```powershell
cd E:\AuvoraPortable\QA\hotfix-audit-enum\apps\mobile
$env:ANDROID_HOME = "E:\AuvoraPortable\Android\Sdk"
$env:ANDROID_SDK_ROOT = "E:\AuvoraPortable\Android\Sdk"
& "E:\AuvoraPortable\Flutter\flutter-sdk\bin\flutter.bat" --version
```

Do not run `flutter build` until the current phone install has been logged.

---

## 9. Google Play preparation

Official rule used: new apps must target API 36 as of 31 August 2026 ([Play target API](https://support.google.com/googleplay/android-developer/answer/11926878)). This app’s `targetSdk` is 36.

| Item                                       | Status                                                                                                                                                                                                  |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Package `com.auvora.auvora_wallet`         | Done. Do not change.                                                                                                                                                                                    |
| versionCode 35 / versionName 1.0.0-alpha.5 | Done in Git and in the existing AAB.                                                                                                                                                                    |
| Existing signing certificate               | Done. SHA-256 above. Keystore file is outside Git. Availability of the keystore file on disk was not re-opened in this pass. `SIGNING_STRATEGY.md` says it is the sideload / intended app-signing cert. |
| Separate Play upload key                   | Prepared as a plan outside Git. Enrollment in Console is **not** done.                                                                                                                                  |
| AAB                                        | Built and signed. **Not uploaded.**                                                                                                                                                                     |
| Target API 36                              | Done.                                                                                                                                                                                                   |
| Privacy policy                             | Page exists and is a **draft**. Counsel must replace it.                                                                                                                                                |
| Terms                                      | Page exists and is a **draft**.                                                                                                                                                                         |
| Data safety worksheet                      | Draft in `Release\GooglePlay\DataSafety\DATA_SAFETY_WORKSHEET.md` and `release/google-play/listing/data-safety-draft.md`. Not submitted.                                                                |
| Financial features                         | Draft. Declare a non-custodial wallet only. Do not declare exchange, banking, or live buy/swap.                                                                                                         |
| Crypto policy / licenses                   | **Incomplete.** No money-transmitter or exchange license is in the repo. Do not claim the LLC or D-U-N-S is that license. Counsel decides if a later buy/sell feature needs one.                        |
| Store icon and feature graphic             | Present under `Release\GooglePlay\Icon` and `FeatureGraphic`.                                                                                                                                           |
| Listing copy for v35                       | `StoreListing\store-listing-v35.md` (send/buy/swap not live).                                                                                                                                           |
| Screenshots                                | Incomplete as a distinct 8-screen set. See section 6.                                                                                                                                                   |
| Reviewer account                           | Ready. Password only in `E:\AuvoraPortable\Secrets\play\`. Not copied here.                                                                                                                             |
| Account deletion URL                       | `https://auvorawallet.com/account-deletion` declared.                                                                                                                                                   |
| Internal testing upload                    | **Blocked.** Owner has not asked. Organization verification is unfinished.                                                                                                                              |
| Production release                         | **Blocked.**                                                                                                                                                                                            |

Release blockers: organization verification, counsel-final Privacy and Terms, KYC retention unset, legal operator text not approved for the site, screenshot retake, Dependabot review, and a new device pass of the binary that would be uploaded.

---

## 10. Roadmap

Status words: DONE, PARTIAL, NOT STARTED. “Blocks production” means a Play production release, not a private sideload.

### Phase 1 — Preserve the project and stabilize the PC

| Task                                     | Files             | Depends on                               | Acceptance                                  | Status                              | Blocks production                                 |
| ---------------------------------------- | ----------------- | ---------------------------------------- | ------------------------------------------- | ----------------------------------- | ------------------------------------------------- |
| Keep using `hotfix-audit-enum` on `main` | this folder       | —                                        | No release build from the detached folder   | DONE as instruction                 | Yes if ignored                                    |
| Do not recommit the 15 files             | detached folder   | —                                        | `git status` there is not committed         | NOT STARTED as a commit (correctly) | Yes if someone commits them onto a new history    |
| Preserve `docs/handover/`                | `docs/handover/*` | Owner may later ask to commit            | Files exist on `main` worktree              | DONE on disk, untracked             | No                                                |
| Fix `ANDROID_HOME` only after approval   | Windows user env  | Owner yes                                | `ANDROID_HOME` is the E: SDK                | NOT STARTED                         | No, if every build sets the variable in the shell |
| Free C: only after approval              | C: caches         | A successful build using D: or E: caches | C: has a safe free margin and no second SDK | NOT STARTED                         | No, until a build fails for disk space            |

### Phase 2 — Security items that are actually confirmed

| Task                                             | Files                                                               | Acceptance                                            | Status                                              | Blocks production                                        |
| ------------------------------------------------ | ------------------------------------------------------------------- | ----------------------------------------------------- | --------------------------------------------------- | -------------------------------------------------------- |
| Remove or gate demo signature/transaction        | `permission_center_screen.dart`                                     | Those buttons are absent in a release build           | NOT STARTED                                         | Yes for a public listing                                 |
| Stop seeded prices looking live                  | `price_service.dart`, `seeded_market_data_provider.dart`, Home copy | Fallback says prices unavailable, or Diagnostics only | PARTIAL (Home copy improved; seed provider remains) | Yes if seeded numbers can show as live                   |
| Dependabot highs                                 | GitHub advisory list                                                | Each high is fixed, accepted, or documented           | NOT RECHECKED                                       | Yes before a public security claim                       |
| Confirm production broadcast and simulator flags | host env, not Git                                                   | Both false in production                              | Code defaults confirmed; host values NOT VERIFIED   | Yes                                                      |
| Customer MFA                                     | auth login                                                          | Only if the owner wants it                            | NOT IMPLEMENTED                                     | No for v35 self-custody scope unless counsel requires it |

### Phase 3 — Core wallet

| Task                         | Acceptance                                     | Status                              | Blocks production                         |
| ---------------------------- | ---------------------------------------------- | ----------------------------------- | ----------------------------------------- |
| Receive on six chains        | Addresses match pre/post update                | Tested 2026-09-12 only              | Re-test blocks a new upload               |
| Local send without broadcast | User can review; nothing hits mainnet          | Code on; full UX not retested       | The feature must stay off, not “finished” |
| Portfolio $0 and non-zero    | No crash, no fake balance                      | $0 seen; funded wallet NOT VERIFIED | Re-test                                   |
| Account deletion             | Cloud account removed; keys not sent to server | Implemented; not retested today     | Yes for Play account-deletion policy      |

### Phase 4 — Market-data

Do not start until Phase 7 shows the current APK’s price behavior. Files are in section 7. Acceptance: phone uses gateway prices or a documented device fallback; simulator never reaches the UI; Polygon included; logged-out behavior defined. Status: NOT STARTED. Blocks production only if current device prices are judged unacceptable after the log pass.

### Phase 5 — UX

Home banners, Alpha feedback row, activity search wording, bottom navigation. Files: `home_tab.dart`, `activity_tab.dart`, More/settings screens. Acceptance: a sober Home on a healthy network, no overlap, no demo words. Status: PARTIAL. Blocks a public listing more than a private sideload.

### Phase 6 — Production configuration and demo isolation

Web Coming-soon pages stay honest. `KNOWN_LIMITATIONS.md` and root `README.md` updated so they match `allowFundingAddresses = true` and version 35. Simulator off in production. Status: PARTIAL (mobile gates are right; docs are stale). Blocks production if the store or site claims live trading.

### Phase 7 — Device testing

Plug in SM-S918U, record versionCode, logcat, and a written pass/fail for Home, Assets, Receive ×6, Activity, More, Account. No new APK until that note exists. Status: NOT STARTED for December. Blocks every release decision.

### Phase 8 — Play

Organization verification (owner), counsel documents, Data Safety and financial forms, new screenshots from the exact AAB, then internal testing only after the owner says upload. Status: paperwork drafted, Console not finished. Blocks publication.

---

## 11. Single next task

The installed app is the private v37 candidate, versionCode 37, source `919895f`. Do not build v38, an AAB, or another APK until the owner asks. Do not upload to Play. Do not enable funding addresses or mainnet broadcast. Do not deploy the Next.js hotfix. Production web and admin are still on Next.js 15.5.24. A `main` push would retag every GHCR image, and the Vercel account is a paid Pro plan without a verified zero-dollar spend cap. Do not push `main`. Zod 4 stays on `research/zod-4-assessment` and is not merged.

The next functionality milestone is the isolated local account lifecycle in `LOCAL_DEVELOPMENT_PLAN.md`: stop Anvil and Solana first, confirm free RAM, create an empty database that is not `auvora_wallet`, bind auth and gateway to `127.0.0.1`, and run `scripts/qa/local-account-lifecycle.mjs`. After that, Stage A of `TRANSACTION_TESTNET_ROADMAP.md` removes the placeholder Bitcoin UTXO before any testnet broadcast build.

---

## 12. Commands the next assistant may run (read-only unless the owner asks)

```powershell
cd E:\AuvoraPortable\QA\hotfix-audit-enum
git status
git rev-parse HEAD
git rev-parse origin/main
```

```powershell
& "E:\AuvoraPortable\Android\Sdk\platform-tools\adb.exe" devices
```

`main` stays at `8c7bc2b`. Current work is `development/v36` in this checkout. Do not commit from the detached Project folder. Do not push `main`.
