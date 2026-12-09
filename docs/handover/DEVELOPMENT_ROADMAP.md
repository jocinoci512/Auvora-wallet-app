# Auvora Wallet — development roadmap

**As of:** 2026-12-09  
Private v37 (`1.0.0-alpha.7`, versionCode 37, commit `919895f`) is installed on the Note10+ SM-N975F. The empty wallet survived the in-place update from v36. Funding is locked and mainnet broadcast is off. The candidate is not production-ready. Do not push `main`. Do not upload to Play.

---

## Now

1. The disposable empty wallet exists on v36. Do not open the recovery phrase, Review backup, Lock now, or Remove wallet.
2. Leave this install in place. Do not uninstall, clear data, or build another APK unless a confirmed defect requires it.
3. Compatible dependency pins are on `development/v36`. Do not deploy the Next.js hotfix until the owner approves a `main` release. Do not merge the Zod 4 assessment without approval. A push is safe only when the tip commit does not change `apps/web`, `apps/admin`, `apps/docs`, `packages/`, `pnpm-lock.yaml`, `package.json`, or `turbo.json`.
4. Keep coding in `E:\AuvoraPortable\QA\hotfix-audit-enum` on `development/v36`. Do not code against the detached Project folder. Do not commit the pre-existing unrelated edits in `docs/ENVIRONMENT_SETUP.md`, `infrastructure/docker/Dockerfile.acceptance`, or `scripts/qa/cloud-acceptance-account-deletion.mjs`.
5. Leave mainnet OFF. Do not upload to Play.

## Before any Play upload (owner + counsel)

1. Finish Google Play **organization** verification (payments profile, D-U-N-S confirmation, identity). The owner was on the payments profile step on 2026-12-05.
2. Counsel replaces draft Privacy and Terms.
3. Counsel decides KYC retention. Do not invent “5 years” or “7 years”.
4. Publish the legal operator name that matches **Auvora Wallet LLC** only after the owner and counsel agree the site should show it. The address and D-U-N-S the owner provided must be confirmed by the owner before they are printed on the website.
5. Confirm Data Safety, Financial features, and account-deletion answers still match the app (receive yes, live send no, buy/swap no).
6. Re-shoot store screenshots from the build you will actually upload. Do not reuse duplicate frames.
7. Deploy the website from `8c7bc2b` or later so public pages match the app.

## After Play internal testing exists (still not production)

1. Owner enrolls Play App Signing using the **existing** certificate `1339d68f…a564`, with a separate upload key. Do not let Google replace the app-signing key if current sideload users must keep updating.
2. Upload the v35 AAB to **internal testing** only, after the owner says so.
3. Triage Dependabot high alerts.

## Later product work (not 1.0 launch)

1. Backend market-data cache so phones do not call CoinGecko directly.
2. Per-chain RPC health that does not cover the whole Home screen.
3. Mainnet send, one chain at a time, only with a written go/no-go. Default remains off.
4. Buy/sell only with a real, contracted provider and the licenses counsel says are required.
5. Swap, bridge, and staking only after send and compliance gates exist. Service folders with those names are not a launch.

## Do not do

- Rewrite the app
- Change the package name
- Generate a replacement release keystore
- Turn on `liveBroadcastEnabled`
- Format drives or delete `D:\auvora-wallet`, caches, or keystores without an explicit owner request
- Add fake balances to make screenshots look funded
