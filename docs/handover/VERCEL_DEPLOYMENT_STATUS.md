# Vercel deployment status

**Checked:** 2026-12-08, from the authoritative checkout and public HTTPS responses.  
**Updated after Vercel sign-in:** the existing team can list projects. Billing records show Pro, Speed Insights Plus, and Web Analytics Plus. `gh` is logged in as `jocinoci512`. The repository is public. Repository Actions secrets: none. Secret values were not read.

## What is deployed right now

| Host                                          | Result                                                                 | Server           |
| --------------------------------------------- | ---------------------------------------------------------------------- | ---------------- |
| `https://auvorawallet.com`                    | HTTP 200, Next.js HTML, deployment id fragment `dpl_WTDQhHo5vmCMx6AtZ` | Vercel           |
| `https://www.auvorawallet.com`                | HTTP 200, same app shell and CSS hash as the apex                      | Vercel           |
| `https://admin.auvorawallet.com`              | HTTP 307 to `/login?next=%2F`                                          | Vercel           |
| `https://auvorawallet.com/legal/privacy`      | HTTP 200                                                               | Vercel           |
| `https://api.auvorawallet.com/` and `/health` | HTTP 404                                                               | `railway-hikari` |

The marketing site and the admin host are serving. Vercel deployment metadata, not the HTML, identifies the commits. Web production `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` is `8c7bc2b` and READY. Admin production `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` is `8fc2be7` and READY. A later admin production deployment for `8c7bc2b` was canceled. Both ready deployments use Next.js 15.5.24.

`www` returns 200. `apps/web/vercel.json` asks for a permanent redirect from `www.auvorawallet.com` to `https://auvorawallet.com/:path*`. That redirect is not what the live `www` host did on this check. Both hosts currently serve the site. This is a configuration difference, not evidence that the site is down.

## What the repository says

Three Vercel project roots already exist. Do not create new Vercel projects.

| App   | Config                   | Install                                                       | Build                                       |
| ----- | ------------------------ | ------------------------------------------------------------- | ------------------------------------------- |
| Web   | `apps/web/vercel.json`   | from repo root: `pnpm install --frozen-lockfile --prod=false` | `pnpm turbo run build --filter=@auvora/web` |
| Admin | `apps/admin/vercel.json` | same pattern                                                  | `--filter=@auvora/admin`                    |
| Docs  | `apps/docs/vercel.json`  | `pnpm install --frozen-lockfile`                              | `--filter=@auvora/docs`                     |

Node is pinned to 22 (`.nvmrc` and `cd.yml`). pnpm in the CD workflow is 9.15.9.

`apps/web/src/env.ts` requires these public names. Empty strings are treated as unset. Production on Vercel rejects a localhost API URL.

- `NEXT_PUBLIC_API_URL` (default `http://localhost:4000` when unset; production must be the public HTTPS gateway)
- `NEXT_PUBLIC_APP_NAME`
- `NEXT_PUBLIC_APP_URL`
- `NEXT_PUBLIC_ADMIN_URL`
- `NEXT_PUBLIC_DOCS_URL`
- `NEXT_PUBLIC_STATUS_URL`
- `NEXT_PUBLIC_MARKETING_URL`
- `NEXT_PUBLIC_CDN_ASSET_BASE_URL`
- `NEXT_PUBLIC_WC_PROJECT_ID` (public Reown project id only)

Secret values were not read.

Each `vercel.json` has an `ignoreCommand` that skips a Vercel Git build when the commit does not touch that app, `packages/`, the lockfile, `package.json`, or `turbo.json`. A docs-only commit should skip those Git-triggered builds if the deployed project is using this file.

## GitHub Actions can still deploy production

`.github/workflows/cd.yml` runs on every push to `main`. After lint, typecheck, test, and `pnpm build`, it:

- Deploys `apps/web` and `apps/admin` with `npx vercel@39 deploy --prebuilt --prod` when `VERCEL_TOKEN`, `VERCEL_ORG_ID`, and `VERCEL_PROJECT_ID_WEB` / `VERCEL_PROJECT_ID_ADMIN` are set.
- Builds and pushes GHCR images for the Nest services and the Next apps.
- Runs Helm staging only when `KUBE_CONFIG_DATA` is set.

`deploy.yml` and `promote-release.yml` are manual. `release.yml` runs on `v*` tags, not on a normal main push.

A push of handover notes to `main` would still start that production workflow. It can spend GitHub Actions minutes and publish a production Vercel deploy plus container images. It is not a docs-only publish. Do not push handover commits to `main` while the budget is $0.

Vercel sign-in on 2026-12-08 listed `auvora-wallet-app-web` (`prj_LpWMLOO1Suog8lpnnAJ6vkykuf5R`) and `auvora-wallet-app-admin` (`prj_eU4BhAoLXEs3NlVzPx12LEccPPmw`), plus staging projects. Both production projects use Node 22.x. Domains `auvorawallet.com`, `www.auvorawallet.com`, and `admin.auvorawallet.com` are attached and were not changed.

Pushing `development/v36` at `2e6cb20` created web deployment `dpl_EidHTzE1B1dFQdrNAGqJ4TAfVqxW`. Its state is CANCELED and its error link is the ignored-build-step document. The tip commit only changed handover docs, so the ignore command skipped the build. An admin preview for the same commit was also canceled. A later commit that changes `pnpm-lock.yaml` or an app will not be skipped.

The team is not on the Hobby plan. Charges from 2026-10-31 through 2026-11-11 are subscription lines only: Pro about $7.10, Speed Insights Plus about $3.55, and Web Analytics Plus about $3.55, totaling about $14.19 for those 11 days. No usage-overage line was in that window. A December charge query returned `costs_not_found`. No spend cap was visible. Do not disconnect the Git integration. No project settings were changed. The production hotfix was not deployed. See `PRODUCTION_SECURITY_HOTFIX.md`.

## Cause split

| Possible cause          | What today’s evidence says                                                                                                                                                 |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Railway offline         | Confirmed for the API. The hostname still answers at Railway’s edge and returns 404 for `/` and `/health`. The Nest services are not serving. This is not a Vercel defect. |
| Missing web env vars    | Not proven. The site built and is serving HTML. Account features on the site will fail while the API 404s.                                                                 |
| Wrong build commands    | The repo commands are consistent. A failed historical build was not retrieved.                                                                                             |
| Dependency conflicts    | Not observed on the live pages.                                                                                                                                            |
| GitHub integration      | The repository is public. `gh` is authenticated. Actions secrets are empty, so `cd.yml` would skip its own Vercel deploy. The Git integration still creates deployments.   |
| Application code errors | Not shown by the homepage or the privacy page.                                                                                                                             |
| Vercel plan limits      | Hosts respond. The team is on Pro with two paid add-ons. Incremental deploy cost was not certified as zero.                                                                |
| DNS                     | Apex, www, and admin resolve to Vercel. `api.auvorawallet.com` resolves to Railway. Do not change these records because the API is 404.                                    |

## What is needed for the build-log half

1. In Cursor, authenticate the existing Vercel connection (the Vercel plugin is present and waiting for sign-in). Do not create a new Vercel team or project.
2. Or sign in with `gh auth login` for `jocinoci512/Auvora-wallet-app` so Actions runs for `cd.yml` can be read.

Until then, failed-build history stays unverified. The live site itself is up.
