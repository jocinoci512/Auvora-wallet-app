# Auvora Wallet — development roadmap

**As of:** 2026-12-08  
v35 is installed on the Note10+ SM-N975F. The empty-wallet walk is done. Stages 1–5 plus the funding lock (`adf198c`) are on local `development/v36`. The branch is not pushed. Vercel can create a preview for a non-production branch, so the branch stays on E:. Do not build versionCode 36 until the owner reviews `V36_RELEASE_READINESS.md`. Do not push `main`.

---

## Now

1. The disposable empty wallet exists. Do not open the recovery phrase, Review backup, Lock now, or Remove wallet.
2. Leave the phone on v35. Do not install a new APK until the owner accepts the readiness note. The next install must be `adb install -r` with the same signing certificate.
3. Compatible dependency pins are on `development/v36`. Do not push that branch while Vercel would build a preview. Do not deploy the Next.js hotfix until the owner approves a `main` release. Do not start the Zod 4 migration without approval.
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
