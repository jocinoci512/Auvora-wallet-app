# Production security hotfix — Next.js 15.5.29 and sharp 0.35.5

Date: 2026-12-08. Status: prepared and tested locally. Not deployed. Production is still on Next.js 15.5.24.

This branch is `hotfix/next-15.5.29`, based on `main` at `8c7bc2b`. It does not contain the mobile v36 work.

## Production before this hotfix

| Surface                                                   | Project                                                        | Deployment                         | Commit    | State             | Next.js |
| --------------------------------------------------------- | -------------------------------------------------------------- | ---------------------------------- | --------- | ----------------- | ------- |
| https://auvorawallet.com and https://www.auvorawallet.com | `auvora-wallet-app-web` (`prj_LpWMLOO1Suog8lpnnAJ6vkykuf5R`)   | `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` | `8c7bc2b` | READY, production | 15.5.24 |
| https://admin.auvorawallet.com                            | `auvora-wallet-app-admin` (`prj_eU4BhAoLXEs3NlVzPx12LEccPPmw`) | `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` | `8fc2be7` | READY, production | 15.5.24 |

A later admin production deployment for `8c7bc2b` (`dpl_2XXTamAyjPr1zs9K5zX56F9zN5cS`) is CANCELED. The live admin site remains the older ready deployment. Both live deployments are inside the reported SVG advisories. No exploit testing was performed.

The public API hostname in the web and admin env guards is still `https://api.auvorawallet.com`. Domains were not changed. Railway was not changed. The API remains offline because the Railway subscription is unpaid.

## Patched versions

Registry check on 2026-12-08: `next@15.5.29` is the `backport` dist-tag. `latest` is 16.5.1 and was not installed. `sharp@0.35.5` is the patched 0.35 release.

| Package | Previous | Hotfix  | Where                                       |
| ------- | -------- | ------- | ------------------------------------------- |
| next    | 15.5.24  | 15.5.29 | `apps/web`, `apps/admin`, `apps/docs`       |
| sharp   | 0.35.4   | 0.35.5  | pnpm override, resolved under each Next app |

Resolved with `pnpm list`: each of `@auvora/web`, `@auvora/admin`, and `@auvora/docs` depends on `next 15.5.29` and optional `sharp 0.35.5`.

## Advisories this hotfix addresses

Rechecked against the GitHub Advisory API:

- GHSA-2464-fhr4-w9xw, critical, no CVE on the advisory record. Next.js `>= 10.0.0, <= 15.5.27`. Unauthenticated remote code execution in the Image Optimization API when SVG files are used. Patched in 15.5.28, so 15.5.29 includes it.
- GHSA-7qx7-33qx-rqx2, CVE-2026-119347, medium. Next.js `>= 15.0.0, <= 15.5.28`. SVG rejection bypass in image optimization. Patched in 15.5.29.
- GHSA-wq5f-xc86-pv6w, high, no CVE on the advisory record. sharp `< 0.35.5`. librsvg CVE-2026-96889. Patched in sharp 0.35.5.

15.5.29 is the last release on the 15.5 line, so it also includes the 15.5.28 fixes for the App Router Server Actions denial of service (GHSA-p3m5-59mp-jv5r / CVE-2026-94482) and the 15.5.29 cookie and response-forwarding fixes (GHSA-f3mh-rxg3-f5g2 / CVE-2026-119346, GHSA-pc58-hwjq-p385 / CVE-2026-119348). Next.js 16 advisories do not apply. This hotfix does not move to Next.js 16.

## Image optimization

`apps/web/next.config.ts` sets `images.formats` to AVIF and WebP and allows remote HTTPS patterns for Alchemy, nft.storage, IPFS, and Arweave. It does not set `dangerouslyAllowSVG` or `unoptimized`. Admin and docs use the Next default image config. The installed Next 15.5.29 default is `dangerouslyAllowSVG: false`, with an image content security policy of `script-src 'none'; frame-src 'none'; sandbox;`. No `next/image` import was found under `apps/`. The optimizer route still exists, which is why the version upgrade is the fix. The optimizer was not probed on the live sites.

## Files changed against main

- `apps/web/package.json` — `next` 15.5.29
- `apps/admin/package.json` — `next` 15.5.29
- `apps/docs/package.json` — `next` 15.5.29
- `package.json` — override `sharp` 0.35.5
- `pnpm-lock.yaml` — Next 15.5.29 and sharp 0.35.5, including the matching `@img/sharp-*` packages and libvips 1.3.4
- this document

No mobile source, Zod upgrade, database migration, auth change, Railway config, domain change, or unrelated dirty file is included.

## Commits

- `2cc7f44` — `fix(web): patch Next.js to 15.5.29 on the 15.5 line`
- `03f844d` — `fix(deps): pin sharp to 0.35.5`

`main` is still `8c7bc2b`. This branch has not been pushed.

## Tests on this branch

Local Node is v24.18.0. The apps and `.nvmrc` ask for Node 22.x, and both Vercel projects are set to Node 22.x. pnpm is 9.15.9. A second Node.js was not installed. These checks ran on the hotfix branch, not by reusing the earlier `development/v36` results.

| Check                     | Result                                                                                          |
| ------------------------- | ----------------------------------------------------------------------------------------------- |
| `@auvora/web` typecheck   | pass                                                                                            |
| `@auvora/admin` typecheck | pass                                                                                            |
| `@auvora/docs` typecheck  | pass                                                                                            |
| `@auvora/web` Jest        | 24 suites, 60 tests, pass                                                                       |
| `@auvora/admin` Jest      | 7 suites, 37 tests, pass                                                                        |
| `@auvora/docs` Jest       | no tests, exit 0                                                                                |
| production web build      | pass, Next.js 15.5.29, including `/`, `/auth/login`, `/legal`, `/legal/privacy`, `/legal/terms` |
| production admin build    | pass, Next.js 15.5.29, including `/login` and `/mfa`                                            |
| production docs build     | pass, Next.js 15.5.29                                                                           |
| API hostname and domains  | unchanged                                                                                       |

`pnpm audit` on this branch, after the Next and sharp pins only:

- critical 4: handlebars GHSA-p8wg-vrv2-v86f, handlebars GHSA-8r5x-fm3f-whwj, proxy-addr GHSA-jqcg-44mw-7w3h, cross-spawn GHSA-ghv9-86vm-4v8m
- high 51
- moderate 37
- low 5

`next` and `sharp` are absent from that audit. The four remaining criticals are outside this hotfix. Handlebars, proxy-addr, and cross-spawn are already pinned on `development/v36` and were not copied here, so this audit is not the v36 result. GitHub Dependabot still reports 115 alerts on the default branch until `main` changes.

## Why this was not deployed

Deployment is authorized only if it adds no charge, no unrelated application change, and no destructive infrastructure change. Those conditions are not met.

1. A push to `main` runs `.github/workflows/cd.yml` and `.github/workflows/build-images.yml`. After the quality job, CD builds and pushes 21 GHCR images (18 services plus web, admin, and docs) tagged `latest` and the commit SHA. `build-images.yml` also builds images because `apps/**` changes. The repository is public, so standard GitHub-hosted runner minutes are not billed, but the workflow would still replace every `latest` image. Railway is unpaid and was not changed. The image retag is broader than the frontend hotfix, and the workflows were not disabled.
2. The Vercel team `team_x8FdXANyQGQy4XDHGRELkWKb` is on Pro, plus Speed Insights Plus and Web Analytics Plus. Billing from 2026-10-31 through 2026-11-11 is subscription only: about $14.19 across those three services, with no usage-overage line in that window. A December charge query returned `costs_not_found`. No spend cap or on-demand switch was visible, so a new production build cannot be certified as a zero-dollar event. The additional development budget is $0.
3. GitHub Actions has no repository secrets, so the workflow's own `vercel deploy` step would skip. The live path is the Vercel Git integration. Several projects are connected to this repository, including staging projects. A `main` update can build more than the two production frontends.
4. The `development/v36` push created web deployment `dpl_EidHTzE1B1dFQdrNAGqJ4TAfVqxW` and an admin preview. Both are CANCELED. The web deployment's error link is the ignored-build-step document, because the tip commit `2e6cb20` did not change the app, lockfile, or root manifest. That confirms previews are wired up. It does not make a lockfile change on `main` free to deploy.

No production verification was run after a deploy, because there was no deploy. The live sites are still the deployments in the table above.

## Rollback, if a later deploy is approved

Do not force-push. Vercel can assign the previous ready production deployment back to the domains:

- Web: `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` (`8c7bc2b`)
- Admin: `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` (`8fc2be7`)

That rollback restores Next.js 15.5.24. It is the current production state, not a patched state. GHCR images tagged with the previous SHA remain available if a later `main` push moves `latest`. Production Helm is still manual and was not run.
