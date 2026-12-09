# Dependency security remediation

**Date:** 2026-12-08  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`  
**Baseline preserved:** `cf3ee23` and the earlier v36 mobile commits  
**GitHub account used:** `jocinoci512`  
**Open Dependabot snapshot:** 115 alerts, grouped below into 66 package advisories. The September count of 5 high and 3 moderate is stale.

115 alerts are not 115 independent vulnerabilities. The same advisory is repeated once per manifest. Next.js image advisories appear four times each (web, admin, docs, and the lockfile). Zod appears 21 times, once per service or app that declares it.

A local patch does not close the GitHub alert. Dependabot reads the default branch, `main`, which is still `8c7bc2b`. `development/v36` is on GitHub. `main` is not, so the 115 alerts stay open.

## What changed

| Package     | Previous resolved version | New resolved version | Commit                          | Why this version                                                                            |
| ----------- | ------------------------- | -------------------- | ------------------------------- | ------------------------------------------------------------------------------------------- |
| next        | 15.5.24                   | 15.5.29              | `ff392ea`                       | Newest published 15.5 release. npm `backport` tag is 15.5.29. Next.js 16 was not installed. |
| sharp       | 0.35.4                    | 0.35.5               | `3e5e049`                       | Same 0.35 line. Next already uses sharp as an optional image dependency.                    |
| proxy-addr  | 2.0.7                     | 2.0.8                | `8bad2c2`                       | Express 4 accepts `~2.0.7` and Express 5 accepts `^2.0.7`.                                  |
| handlebars  | 4.7.9                     | 4.7.10               | `95a5ffa`                       | ts-jest accepts `^4.7.9`.                                                                   |
| tar         | 7.5.22                    | 7.5.24               | `fefe5f2`                       | Last 7.5 release. `redis-memory-server` accepts `^7.5.4` and does not accept tar 8.         |
| fast-uri    | 3.1.5                     | 3.1.9                | `fc6ea32`, `3e5e049`, `743d4cc` | Ajv 8 accepts `^3.0.1`. 3.1.9 is the newest 3.1 release. fast-uri 4 was not installed.      |
| cross-spawn | 7.0.6                     | 7.1.1                | `3e5e049`                       | eslint, execa, foreground-child, and redis-memory-server all accept `^7.0.x`.               |

The lockfile was updated with `pnpm install`. It was not deleted. `pnpm audit --fix` was not used. pnpm was not replaced or self-updated.

## Next.js

Direct dependency of `@auvora/web`, `@auvora/admin`, and `@auvora/docs`. Production runtime. Not a transitive dependency.

| Advisory            | Alerts  | CVE                                   | Vulnerable range on the 15.5 line | First patched 15.5 release |
| ------------------- | ------- | ------------------------------------- | --------------------------------- | -------------------------- |
| GHSA-2464-fhr4-w9xw | 163–166 | none published on the advisory record | `>= 10.0.0, <= 15.5.27`           | 15.5.28                    |
| GHSA-7qx7-33qx-rqx2 | 176–179 | CVE-2026-119347                       | `>= 15.0.0, <= 15.5.28`           | 15.5.29                    |
| GHSA-f3mh-rxg3-f5g2 | 172–175 | CVE-2026-119346                       | `>= 15.0.0, <= 15.5.28`           | 15.5.29                    |
| GHSA-pc58-hwjq-p385 | 180–183 | CVE-2026-119348                       | `<= 15.5.28`                      | 15.5.29                    |
| GHSA-p3m5-59mp-jv5r | 155–158 | CVE-2026-94482                        | `>= 13.0.0, <= 15.5.27`           | 15.5.28                    |

15.5.28 would have left the SVG rejection bypass and the other 15.5.29 advisories in range. 15.5.29 is the newest 15.5 release on npm. Advisories whose first patched 15.5 version is 15.5.29 or earlier are covered by this pin. Advisories that exist only on the 16.x line do not apply to this repo.

`apps/web/next.config.ts` enables the image optimizer (`formats` include AVIF and WebP, `remotePatterns` are set). It does not set `dangerouslyAllowSVG` and it does not set `unoptimized`. App source does not import `next/image`. The optimizer route is still part of the default Next server. No request was sent to production to test that route.

Resolved sharp for Next is the optional dependency `sharp@0.35.5`. The previous override was 0.35.4. `pnpm audit` reported GHSA-wq5f-xc86-pv6w for sharp below 0.35.5. That advisory was not in the 115-alert GitHub snapshot.

### Tests

Local Node is 24.18.0. The web and admin engines ask for Node 22.x, and the Vercel projects are set to Node 22.x. pnpm warned and continued. A second Node install was not added.

- `pnpm --filter @auvora/web typecheck` passed
- `pnpm --filter @auvora/admin typecheck` passed
- `pnpm --filter @auvora/docs typecheck` passed
- web Jest: 24 suites, 60 tests passed, including auth copy, middleware, and release gates
- admin Jest: 7 suites, 37 tests passed, including middleware, RBAC, and MFA enrollment helpers
- docs Jest: no test files
- production build of web, admin, and docs passed on 15.5.29. Web includes `/auth/login`. Admin includes `/login`.
- web was built again after sharp moved to 0.35.5. That build passed.

## Handlebars

Resolved 4.7.9, now 4.7.10. The only lockfile parent is `ts-jest@29.4.12`, which depends on `handlebars@^4.7.9`. Dependabot labels the edge runtime because Handlebars is a production dependency of ts-jest. ts-jest itself is a development tool. No application file imports `handlebars`.

Notification templates are rendered by `services/notifications/src/domain/template-engine.ts`, not by Handlebars.

Advisories closed locally by 4.7.10:

- GHSA-p8wg-vrv2-v86f, CVE-2026-106445, alert 115, critical
- GHSA-8r5x-fm3f-whwj, CVE-2026-106446, alert 112, critical
- GHSA-xw65-4hp5-5hc7, CVE-2026-106444, alert 111, medium

`template-engine.spec.ts`: 8 tests passed.

## proxy-addr

Resolved 2.0.7, now 2.0.8. Transitive through `express@4.22.2` (`~2.0.7`) and `express@5.2.1` (`^2.0.7`). Production runtime of the Nest services.

GHSA-jqcg-44mw-7w3h, CVE-2026-90711, alert 110, critical. Range `>= 1.1.0, < 2.0.8`.

Gateway and auth set `trust proxy` to `1`, which trusts one hop. `hardenProxyRequest` replaces `X-Forwarded-For` with the connecting address. Those controls were not loosened.

Gateway Jest: 7 suites and 28 tests passed. Two suites failed to load because `@auvora/resilience` had no `dist` build. That package was built, and the health and unified-proxy specs then passed (3 tests). The health request completed with status 200. This was a missing local build output, not a proxy-addr failure.

## Zod

Not upgraded.

Resolved version is 3.25.76 from declarations of `zod@^3.24.2` in web, admin, docs, and the Nest services (auth, wallet, blockchain, payments, compliance, custody, notifications, and the other service packages). No file under `packages/` declares Zod. GHSA-mrhx-c7xc-m3w5, CVE-2023-54404, alerts 134–154, high. The advisory range is `< 4.6.6`. The only listed patched release is 4.6.6.

That is a major migration. A repository override to Zod 4 was not added. Approval is required before that migration starts.

Incremental plan, not started:

1. Keep Zod 3 for the running services.
2. Move one shared validation module at a time, starting with environment schemas, then request DTOs.
3. Cover auth, wallet, blockchain, compliance, and payment parsers with the existing tests before switching the next service.
4. Check libraries that still import Zod 3 before any override.
5. Do not relax `.strict()`, amount checks, or address checks to make Zod 4 compile.

The advisory is memory use while validating oversized constrained collections. Gateway `main.ts` does not raise Nest's JSON body limit. That existing limit was not changed and is not a substitute for the Zod 4 fix. A migration plan is being prepared on local branch `research/zod-4-assessment`. It is not merged here and Zod stays at 3.25.76.

## tar

The only parent is `redis-memory-server@0.17.0`, a root devDependency. `pnpm.neverBuiltDependencies` includes that package, so install does not download or extract Redis. tar is not a production runtime dependency. It can still run if a developer starts the in-memory Redis test helper.

7.5.24 is the last 7.5 release and matches GHSA-ph3c-p786-j4rp, CVE-2026-140242, alert 195. The other tar alerts in the appendix require tar 8. `redis-memory-server` depends on `tar@^7.5.4`, so tar 8 was not forced.

## Other high findings left in place

These were reviewed again and not upgraded in this pass. They need their own compatibility check. The internet-facing production issue is still Next.js 15.5.24 on the live Vercel deployments. On the API, which is offline, the next runtime concerns are `http-proxy-middleware` 3.0.7 in the gateway, `proxy-addr` (already pinned on this branch, not on the production hotfix), and `nodemailer` if mail is enabled. Financial request DTOs use class-validator, not Zod. Zod 3.25.76 is the environment-schema parser. `systeminformation` and `tar` are not the public request path. Do not dismiss the remaining alerts.

| Package               | Resolved now                         | Listed fix              | Note                                                                                                        |
| --------------------- | ------------------------------------ | ----------------------- | ----------------------------------------------------------------------------------------------------------- |
| nodemailer            | 9.1.1 via the existing root override | several 10.x releases   | `services/auth/package.json` still declares 9.0.5. The override wins at install time. 10.x was not applied. |
| http-proxy-middleware | 3.0.7                                | 3.0.11                  | Used by the gateway proxy. Left for a focused pass.                                                         |
| follow-redirects      | 1.16.0                               | 1.16.2                  | Transitive.                                                                                                 |
| systeminformation     | 5.33.1                               | 5.33.16                 | Transitive. The high advisory is a Windows command-injection issue in `services()`.                         |
| body-parser           | 1.20.6 and 2.3.0                     | 2.4.0 for the 2.x alert | Express 4 and Express 5 pull different majors.                                                              |
| multer                | 2.3.0 via override                   | 2.5.0                   | The current override is below the listed fix.                                                               |
| @grpc/grpc-js         | see lockfile                         | 1.14.5                  | Transitive.                                                                                                 |
| source-map-js         | see lockfile                         | 1.2.2                   | Transitive.                                                                                                 |
| markdown-it           | see lockfile                         | 14.3.x                  | Development.                                                                                                |
| fast-uri 4.x          | not installed                        | 4.2.4 is current latest | Staying on 3.1.9.                                                                                           |

`cross-spawn` 7.0.6 was not in the 115-alert snapshot. `pnpm audit` reported GHSA-ghv9-86vm-4v8m and two related Windows injection advisories, patched in 7.1.0 and 7.1.1. It is now 7.1.1.

## Production exposure

Checked through the existing Vercel account. No exploit request was sent.

| Project                   | Production deployment              | Commit              | Next.js in that commit |
| ------------------------- | ---------------------------------- | ------------------- | ---------------------- |
| `auvora-wallet-app-web`   | `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` | `8c7bc2b` on `main` | 15.5.24                |
| `auvora-wallet-app-admin` | `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` | `8fc2be7` on `main` | 15.5.24                |

Both deployed versions are inside GHSA-2464-fhr4-w9xw and GHSA-7qx7-33qx-rqx2. The public site and the admin app are therefore on a vulnerable Next.js release. Railway being offline does not change that. The admin production deployment is older than the current `main` commit. The web production deployment matches `main`.

Local branch `hotfix/next-15.5.29` is `5de0c43`. It contains Next.js 15.5.29 (`2cc7f44`) and a sharp-only override to 0.35.5 (`03f844d`). The lockfile diff against `main` is limited to Next, sharp, and the sharp platform packages. It does not contain the mobile v36 commits or the other dependency pins. Independent typecheck, Jest, and production builds passed on that branch. `pnpm audit` there still reports 4 critical advisories (Handlebars, proxy-addr, and cross-spawn) because those pins were intentionally left on `development/v36`. `next` and `sharp` are absent from that audit.

The hotfix has not been pushed and has not been deployed. A `main` push would run `cd.yml` and `build-images.yml`, retagging every GHCR `latest` image, and the Vercel team is on a paid Pro plan without a verified spend cap. The full hold is in `PRODUCTION_SECURITY_HOTFIX.md`.

Do not deploy `development/v36` to production. It contains the mobile v36 work. Nothing was deployed.

## Local audit

`pnpm audit` after Next.js 15.5.29, proxy-addr 2.0.8, Handlebars 4.7.10, tar 7.5.24, sharp 0.35.5, cross-spawn 7.1.1, and fast-uri 3.1.7 reported:

- critical: 0
- high: 43
- moderate: 36
- low: 5

Those are audit advisories, not the 115 GitHub rows. Next, Handlebars, proxy-addr, sharp, cross-spawn, and fast-uri were not in the critical or high lists. High packages still reported: `@grpc/grpc-js`, `body-parser`, `brace-expansion`, `follow-redirects`, `http-proxy-middleware`, `markdown-it`, `multer`, `nodemailer`, `source-map-js`, `systeminformation`, `tar`, `ws`, and `zod`. fast-uri was then moved from 3.1.7 to 3.1.9. GitHub will keep the old alerts until `main` changes.

## Grouped alert appendix

| Alerts                                                                                                  | GHSA                | CVE             | Severity | Package                             | Patched | Scope       | Manifests                                  | Status                                                                            |
| ------------------------------------------------------------------------------------------------------- | ------------------- | --------------- | -------- | ----------------------------------- | ------- | ----------- | ------------------------------------------ | --------------------------------------------------------------------------------- |
| 166, 165, 164, 163                                                                                      | GHSA-2464-fhr4-w9xw |                 | critical | next                                | 15.5.28 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 115                                                                                                     | GHSA-p8wg-vrv2-v86f | CVE-2026-106445 | critical | handlebars                          | 4.7.10  | runtime     | pnpm-lock.yaml                             | Local 4.7.10 (95a5ffa). GitHub alert stays open until main is updated.            |
| 112                                                                                                     | GHSA-8r5x-fm3f-whwj | CVE-2026-106446 | critical | handlebars                          | 4.7.10  | runtime     | pnpm-lock.yaml                             | Local 4.7.10 (95a5ffa). GitHub alert stays open until main is updated.            |
| 110                                                                                                     | GHSA-jqcg-44mw-7w3h | CVE-2026-90711  | critical | proxy-addr                          | 2.0.8   | runtime     | pnpm-lock.yaml                             | Local 2.0.8 (8bad2c2). GitHub alert stays open until main is updated.             |
| 154, 153, 152, 151, 150, 149, 148, 147, 146, 145, 144, 143, 142, 141, 140, 139, 138, 137, 136, 135, 134 | GHSA-mrhx-c7xc-m3w5 | CVE-2023-54404  | high     | zod                                 | 4.6.6   | runtime     | 21 manifests                               | Not applied. The listed fix is Zod 4.6.6. Major migration needs approval.         |
| 158, 157, 156, 155                                                                                      | GHSA-p3m5-59mp-jv5r | CVE-2026-94482  | high     | next                                | 15.5.28 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 99, 98                                                                                                  | GHSA-v53p-9fqp-m79j |                 | high     | nodemailer                          | 10.0.6  | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 195                                                                                                     | GHSA-ph3c-p786-j4rp | CVE-2026-140242 | high     | tar                                 | 7.5.24  | development | pnpm-lock.yaml                             | Local 7.5.24 (fefe5f2). GitHub alert stays open until main is updated.            |
| 194                                                                                                     | GHSA-rgjp-p5j7-w36x | CVE-2026-140235 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 193                                                                                                     | GHSA-jmj2-9c5q-vw73 | CVE-2026-140245 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 192                                                                                                     | GHSA-3wwj-8j6r-q339 | CVE-2026-140250 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 191                                                                                                     | GHSA-4pf9-5fpx-xmr6 | CVE-2026-140249 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 189                                                                                                     | GHSA-6wwr-g865-f46r | CVE-2026-140248 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 188                                                                                                     | GHSA-98v3-7xjr-fg83 | CVE-2026-140251 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 187                                                                                                     | GHSA-hvp5-3mrg-q5hg | CVE-2026-140102 | high     | http-proxy-middleware               | 3.0.11  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 186                                                                                                     | GHSA-25mm-r35j-6hgm | CVE-2026-140252 | high     | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 170                                                                                                     | GHSA-mrwp-f3q8-3g9p | CVE-2026-116689 | high     | follow-redirects                    | 1.16.2  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 169                                                                                                     | GHSA-3f7j-7jwc-fxfj | CVE-2026-116576 | high     | systeminformation                   | 5.33.16 | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 126                                                                                                     | GHSA-27r3-jxmh-p828 | CVE-2026-111181 | high     | body-parser                         | 2.4.0   | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 123                                                                                                     | GHSA-q7qp-rjg7-q26m | CVE-2026-113872 | high     | multer                              | 2.5.0   | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 120                                                                                                     | GHSA-q3jh-wrc6-jgq8 | CVE-2026-111756 | high     | follow-redirects                    | 1.16.1  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 119                                                                                                     | GHSA-8r9p-f939-6h3c | CVE-2026-111755 | high     | follow-redirects                    | 1.16.1  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 118                                                                                                     | GHSA-r7fv-28h4-cvq7 | CVE-2026-111759 | high     | markdown-it                         | 14.3.2  | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 117                                                                                                     | GHSA-gfr2-rv44-r23c | CVE-2026-111758 | high     | markdown-it                         | 14.3.3  | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 114                                                                                                     | GHSA-68fv-2mgg-jv7q | CVE-2026-93749  | high     | source-map-js                       | 1.2.2   | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 97                                                                                                      | GHSA-m9gg-hp2v-232j | CVE-2026-101916 | high     | @grpc/grpc-js                       | 1.14.5  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 94                                                                                                      | GHSA-prgh-xp8r-p3m5 | CVE-2026-90776  | high     | nodemailer                          | 10.0.5  | runtime     | pnpm-lock.yaml                             | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 86                                                                                                      | GHSA-2x7j-588g-ccc2 |                 | high     | nodemailer                          | 9.1.0   | runtime     | services/auth/package.json                 | Root override is already 9.1.1. No further 9.x change in this pass.               |
| 66                                                                                                      | GHSA-f65p-4m7j-42xc | CVE-2026-75975  | high     | fast-uri                            | 3.1.6   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 65                                                                                                      | GHSA-jqff-g426-hqxp | CVE-2026-76172  | high     | fast-uri                            | 3.1.6   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 62                                                                                                      | GHSA-fph4-wmhf-6fwf | CVE-2026-75899  | high     | fast-uri                            | 3.1.6   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 61                                                                                                      | GHSA-5jgf-p345-68v8 | CVE-2026-75931  | high     | fast-uri                            | 3.1.6   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 167                                                                                                     | GHSA-4vjg-vx72-qq4g | CVE-2026-116673 | low      | systeminformation                   | 5.33.14 | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 133                                                                                                     | GHSA-xhq7-xmqj-769h | CVE-2026-110095 | low      | fast-uri                            | 3.1.9   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 132                                                                                                     | GHSA-333x-w4r6-6crp | CVE-2026-110725 | low      | fast-uri                            | 3.1.9   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 121                                                                                                     | GHSA-vfgh-jcmw-g37q | CVE-2026-111766 | low      | markdown-it                         | 14.3.3  | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 183, 182, 181, 180                                                                                      | GHSA-pc58-hwjq-p385 | CVE-2026-119348 | medium   | next                                | 15.5.29 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 179, 178, 177, 176                                                                                      | GHSA-7qx7-33qx-rqx2 | CVE-2026-119347 | medium   | next                                | 15.5.29 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 175, 174, 173, 172                                                                                      | GHSA-f3mh-rxg3-f5g2 | CVE-2026-119346 | medium   | next                                | 15.5.29 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 109, 108, 107, 106                                                                                      | GHSA-mcj8-r9mp-w47p | CVE-2026-94484  | medium   | next                                | 15.5.27 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 105, 104, 103, 102                                                                                      | GHSA-4jqv-mc3x-m676 | CVE-2026-94543  | medium   | next                                | 15.5.27 | runtime     | 4 manifests                                | Local Next.js 15.5.29 (ff392ea). GitHub alert stays open until main is updated.   |
| 162, 160                                                                                                | GHSA-4g23-2xm8-66gc |                 | medium   | nodemailer                          | 10.0.10 | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 161, 159                                                                                                | GHSA-g73g-hqqh-jr95 |                 | medium   | nodemailer                          | 10.0.13 | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 130, 127                                                                                                | GHSA-m943-m63m-w62w |                 | medium   | nodemailer                          | 10.1.4  | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 129, 128                                                                                                | GHSA-8c8m-p3m8-cjg8 |                 | medium   | nodemailer                          | 10.1.4  | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 125, 124                                                                                                | GHSA-39m8-27wv-hr27 | CVE-2026-110871 | medium   | nodemailer                          | 10.0.10 | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 96, 95                                                                                                  | GHSA-8vvx-rff5-p5rq |                 | medium   | nodemailer                          | 10.0.2  | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 92, 91                                                                                                  | GHSA-6vj9-mwq6-2f5v |                 | medium   | nodemailer                          | 10.0.2  | runtime     | pnpm-lock.yaml, services/auth/package.json | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 197                                                                                                     | GHSA-6jpm-p5cq-9q44 | CVE-2026-140012 | medium   | terser                              | 5.51.3  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 196                                                                                                     | GHSA-p96f-8xj2-g85p | CVE-2026-140237 | medium   | tar                                 | 8.0.0   | development | pnpm-lock.yaml                             | Not applied. redis-memory-server accepts 7.x only. The listed fix is tar 8.       |
| 185                                                                                                     | GHSA-vp89-2qrg-8fwc | CVE-2026-140103 | medium   | http-proxy-middleware               | 3.0.10  | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 184                                                                                                     | GHSA-qxr8-q827-836c | CVE-2026-137196 | medium   | glob                                | 14.0.6  | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 171                                                                                                     | GHSA-3v2p-hm54-8qcq | CVE-2026-128080 | medium   | @opentelemetry/instrumentation-http | 0.222.0 | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 168                                                                                                     | GHSA-7648-jmwf-vw7j | CVE-2026-116674 | medium   | systeminformation                   | 5.33.13 | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 131                                                                                                     | GHSA-w74x-v6f9-j3xg | CVE-2026-110306 | medium   | fast-uri                            | 3.1.9   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 122                                                                                                     | GHSA-wjr9-j795-jxcr | CVE-2026-110180 | medium   | fast-uri                            | 3.1.9   | development | pnpm-lock.yaml                             | Local override is 3.1.9 (743d4cc). GitHub alert stays open until main is updated. |
| 113                                                                                                     | GHSA-q2hr-2g5m-vwhr | CVE-2026-102277 | medium   | brace-expansion                     | 1.1.21  | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 111                                                                                                     | GHSA-xw65-4hp5-5hc7 | CVE-2026-106444 | medium   | handlebars                          | 4.7.10  | runtime     | pnpm-lock.yaml                             | Local 4.7.10 (95a5ffa). GitHub alert stays open until main is updated.            |
| 101                                                                                                     | GHSA-jggr-w7fw-pc2j |                 | medium   | fast-copy                           | 4.1.0   | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 93                                                                                                      | GHSA-253c-mchw-3w2r |                 | medium   | markdown-it                         | 14.3.1  | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 90                                                                                                      | GHSA-g57g-f23g-4646 |                 | medium   | nodemailer                          | 10.0.9  | runtime     | pnpm-lock.yaml                             | Not applied. The listed fix is Nodemailer 10.x.                                   |
| 89                                                                                                      | GHSA-r3ph-w7gj-g6xm |                 | medium   | js-yaml                             | 5.4.1   | development | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 88                                                                                                      | GHSA-3pph-fpjx-jg34 | CVE-2026-88932  | medium   | multer                              | 2.4.0   | runtime     | pnpm-lock.yaml                             | Not changed in this pass.                                                         |
| 87                                                                                                      | GHSA-wmmp-3585-3rmp |                 | medium   | nodemailer                          | 9.1.0   | runtime     | services/auth/package.json                 | Root override is already 9.1.1. No further 9.x change in this pass.               |
| 85                                                                                                      | GHSA-cc9r-2j5m-2m83 |                 | medium   | nodemailer                          | 9.1.0   | runtime     | services/auth/package.json                 | Root override is already 9.1.1. No further 9.x change in this pass.               |
| 84                                                                                                      | GHSA-8m3c-c648-2xjj |                 | medium   | nodemailer                          | 9.1.1   | runtime     | services/auth/package.json                 | Root override is already 9.1.1. No further 9.x change in this pass.               |

## Phase 3 review (2026-12-09)

No dependency was upgraded in this pass. A lockfile change would make a push of `development/v36` fail the Vercel ignore check, and the owner asked not to start deployments. Production web and admin are still Next.js 15.5.24. `hotfix/next-15.5.29` remains `5de0c43` and is not deployed. `research/zod-4-assessment` remains unmerged. Zod in this branch is still 3.25.76.

The internet-facing issue is still the live Next.js version. Temporary mitigation that does not add a charge or a user-facing change: do not deploy, do not push `main`, and do not retag the GHCR images. There is no application-level workaround in this repo that closes the Next.js advisories while 15.5.24 stays in production.

Highest remaining items, unchanged from the table above and still not dismissed:

| Area                           | Package                                             | Why it stays open                                                                                                              |
| ------------------------------ | --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| Internet-facing site and admin | next 15.5.24 in production                          | Patched on the hotfix branch only. Not deployed.                                                                               |
| Gateway proxy                  | http-proxy-middleware 3.0.7                         | Listed fix 3.0.11. The gateway is the public API edge. Left for a focused lockfile change, which was not made here.            |
| Auth mail                      | nodemailer, override 9.1.1                          | Several fixes are 10.x. Auth declares 9.0.5. Not upgraded. Console mail is the local adapter and does not remove the advisory. |
| Auth and service env parsing   | zod 3.25.76                                         | The listed fix is Zod 4.6.6. The research branch is isolated.                                                                  |
| Request parsing                | multer 2.3.0, body-parser 1.20.6 and 2.3.0          | Overrides or transitive majors are still below the listed fixes. Financial DTOs use class-validator.                           |
| Supply chain / local tooling   | tar 7.5.24, with further tar alerts requiring tar 8 | `redis-memory-server` accepts tar 7 only. Not a production request path.                                                       |

Flutter analyze for the mobile corrections reported 35 infos and no warnings. The future Kotlin Gradle plugin warning is unchanged and was not fixed by upgrading Flutter. `mobile_scanner` 6.0.11, `package_info_plus` 9.0.1, and `share_plus` 10.1.4 still apply the Kotlin Gradle plugin. The v37 release build completed with that warning. A later Flutter toolchain can fail the Android build until those plugins move to the built-in Kotlin plugin. Do not upgrade the Flutter SDK for this warning alone.

GitHub Dependabot on `main` was last counted at 115 alerts (7 critical, 52 high, 52 moderate, 4 low). That count was not refreshed in this pass. `main` is still `8c7bc2b`, so those alerts stay open.

## Synchronization as of the dependency pass

`development/v36` was not pushed in that pass. Later mobile and docs commits were pushed through `08a1b9e`. The Phase 3 commits are recorded in `CORE_FUNCTIONALITY_READINESS.md`. The branch tip changes `apps/web`, `apps/admin`, `apps/docs`, and `pnpm-lock.yaml`. The Vercel `ignoreCommand` skips a build only when those paths are unchanged, so a push would not be skipped. The web project already has a Git preview hostname and a non-production deployment. GitHub Actions in this repo do not run on `development/v36`. That does not stop Vercel.

`main` was not pushed. No tag was created. No integration was disconnected.

A git bundle of the local branches is on E:. It is another copy on the same drive. It does not protect against loss of that drive.

## Mobile work left intact

Account errors, form preservation, Android Back, Welcome ordering, debug-only demo controls, price wording, and the funding-address lock remain on this branch. `liveBroadcastEnabled` is still false. No signing, recovery, or vault format code was edited. VersionCode is still 35. No APK was built.
