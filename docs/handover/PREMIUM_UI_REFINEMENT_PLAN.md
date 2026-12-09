# Premium UI refinement plan

**Date:** 2026-12-09  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`  
**Installed phone build:** unchanged. Version `1.0.0-alpha.6`, versionCode 36, source `75288ecadd41ba94b98f5753b2f9355c00f2c498`.  
**Status:** source refinements are committed. They are not installed. v37 was not built. Production was not deployed.

The lagoon accent, mist background, typography, navigation, and wallet implementation stay. This is not a redesign.

## Confirmed visual defects

From the v36 screenshots, before this source pass:

- Home said “Your money” and offered Receive twice.
- Asset tiles were letters. Bitcoin and BNB were not distinct.
- The Assets filter row clipped the last chip to “Bala”. Activity clipped “Cancelled” the same way.
- Receive stacked engineering copy: BIP32, SLIP-0010, derivation preview, Alpha addresses, and testers.
- Activity search said “Search hash, asset, address…”.
- More led with “Alpha feedback”.
- A 24-hour percent sat beside a zero holding and could be read as a personal gain.
- Dark Appearance used the light-theme secondary color, so explanatory text was faint.
- Light screens kept dark-on-light status-bar handling from a one-time system setting, which showed light status icons on a light background.

## Proposed visual improvements

These are now in source, not on the installed APK.

- Home says “Total balance”. A confirmed zero uses the portfolio formatter. A balance that could not be loaded says “Balance unavailable” and does not claim zero. The empty card no longer repeats Receive or a redacted address. The primary Send and Receive row remains.
- A zero portfolio says “No holdings to value” instead of a green daily percent.
- Asset rows name the cryptocurrency, network, ticker, quantity, unit price, holdings value, and “24h market”. A zero quantity does not use a gain or loss color. Missing prices say the market figure is unavailable.
- Filters wrap, so the last chip is not clipped. A 320-wide widget test at 1.6 text scale kept “Balance” and “Cancelled” inside the screen.
- Receive, while funding is locked, is one unavailable panel. Copy and share stay disabled. No QR is built on that path. Network chips remain. Derivation, storage, and signing were not changed.
- Asset detail does not draw a seeded series as market history. If history cannot be loaded, the chart says it is unavailable. Send still opens the prepare flow and says it will not broadcast. Swap and Buy are labeled unavailable. Copy address stays locked.
- Activity search says “Search asset, address, or reference” and still matches hash, from, and to. The empty state no longer invites a deposit while funding is locked.
- More is grouped into Wallet, Settings, Guidance, Web3, Security, and Help. Feedback is “Send feedback”. WalletConnect is described as not connected unless the live relay is actually on. Remove wallet stays a danger-colored control.
- Icons are original geometric marks drawn in the app, keyed by holding id and then ticker plus network. They are not a downloaded icon pack and not official logo files. Bitcoin is an orange circle with a B. Ethereum, Solana, BNB, Polygon, and Tron use distinct shapes in their public colors. Anything else, including USDC, USDT, and AVAX, uses a stroked-circle fallback.
- Secondary text on the screens touched here uses the dark or light muted token. Status-bar and navigation-bar icon brightness follow the theme.

## Functional acceptance results

The phone window was `com.auvora.auvora_wallet.MainActivity`. No screenshot or UI dump was taken, because the last known screen was the unlock keypad.

| Check                                                  | Result                                                                                                                                                                                                                  |
| ------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Same wallet after the v36 update                       | Passed on the installed candidate. `firstInstallTime` was unchanged and Home showed the same truncated address. Not rechecked after this source pass, because that pass is not installed.                               |
| Home opens                                             | Passed before the later cold start. After `force-stop`, the app returned to unlock. Home after unlock was not reopened.                                                                                                 |
| Empty wallet intact                                    | Passed on the installed candidate. The wallet was not deleted.                                                                                                                                                          |
| Account sign-in offline error                          | Not opened on the phone. Widget tests still cover the offline message and the email remaining on the form. Railway was not restarted.                                                                                   |
| Registration failure and form persistence              | Same as sign-in. Covered by `account_form_network_test.dart` in the full suite. Not repeated on the phone.                                                                                                              |
| Duplicate submissions blocked                          | Not repeated on the phone. Existing account tests remain in the suite that passed.                                                                                                                                      |
| Send and other unavailable actions                     | Source now says sending is not broadcast, and Swap and Buy say unavailable. The installed APK does not contain that copy. Send was not used.                                                                            |
| Connections without demo signature or demo transaction | Passed on the installed candidate by scrolling More and by the absence of those labels in the earlier UI dumps. Permission Center was not opened again. Release builds keep demo controls behind debug-only visibility. |
| Offline and restored network                           | Not repeated on the phone. Sync recovery is covered by the new engine test.                                                                                                                                             |
| Persistence after restart                              | Passed. Cold start opened the existing unlock screen in 248 ms.                                                                                                                                                         |
| Biometrics                                             | Home had said “Protected · biometrics” before the restart. Lock and unlock were not re-performed.                                                                                                                       |
| Theme switching                                        | Appearance dark, then System, passed on the installed candidate. The contrast fix is source-only until a later build.                                                                                                   |
| First-run Welcome, create, and import                  | Not run on this phone. The wallet already exists. Widget tests cover that path.                                                                                                                                         |

`allowFundingAddresses` and `liveBroadcastEnabled` stay false.

## Reliability test findings

The old failure expected `syncDelayed == true` after one simulated Solana failure. The engine comment and formula say Home is delayed only when two or more chains fail, or when a majority of probed endpoints are degraded. One chain failure was already the intended contract. The assertion was updated to expect false. The threshold was not lowered to force a pass.

A real defect was found beside that test. An offline refresh writes `EndpointState.offline` without probing. The next online portfolio load skips probes, so those synthetic marks still counted as a degraded majority and Home stayed delayed after balances had loaded. Coming back online now drops health marks that are only `offline`. Probe failures stay `degraded` and still count.

Regression coverage now includes:

- one failed chain, with the failed asset unconfirmed and the healthy asset confirmed
- two failed chains, which do mark the sync delayed
- every adapter failing, which keeps zeros unconfirmed
- no cache before the first load, a saved cache, offline reuse of that cache, and a live load after reconnect
- seeded price history returning an empty series instead of a chart

A failed native balance with no earlier value is balance 0 and `balanceUnavailable`. A failed native balance with an earlier value keeps that value and marks it unavailable. Non-native tokens with no earlier value are omitted. That is how an unknown balance stays distinct from a verified zero.

The unused-import warning was `portfolio/models.dart` in `lib/account/vault_recovery_service.dart`. That import was removed. `network_env.dart` is still required for `NetworkCatalog`.

## Accessibility findings

Token pairs checked against WCAG AA for normal text, 4.5:1, all passed:

- muted `#49605E` on mist `#F2F6F3` and on white
- muted on dark `#C5D0CE` on surface `#163036`
- ink on mist, and near-white `#F2F4F7` on the dark surface
- success and danger, including the lighter dark-theme pair

Status-bar and navigation-bar icon brightness is dark in the light theme and light in the dark theme. `MaterialApp.builder` applies the same overlay from the active brightness, so a later theme change is not stuck on the first setting.

The Appearance, Home, Assets, Activity, asset detail, More, and Diagnostics strings that were using the light muted color as a constant now take the brightness-aware color. This was checked in widget tests and by building those widgets. It was not recaptured on the phone, because the phone is still on the previous APK and was not photographed while it might be unlocked.

## Network request investigation

The Diagnostics line “Network requests / failures” is `SyncEngine` `rpcRequests` / `rpcFailures`. It is not an HTTP log and it does not include Railway.

On the installed candidate the screen showed 24 requests, 14 failures, failed chains none, last sync 3978 ms, average latency about 1000 ms, CoinGecko, and freshness 6 minutes. No per-URL log of those 14 calls was stored. The classification below comes from the counters and the adapter code.

- **Failed chains none** means every native balance eventually succeeded. A native failure is the only thing added to that list.
- **Requests** increment when a balance or history call returns.
- **Failures** increment once when that call gives up. They are not hidden.
- **Expected non-network failures.** EVM, Solana, Bitcoin, and Tron adapters reject non-native token balances before a request. Those calls were still retried once, after 120 ms. That retry did not change the outcome and added delay on every sync. Unsupported token errors are no longer retried. The failure is still counted once.
- **History.** The EVM adapter returns an empty history on purpose, so that call counts as a request, not a failure. A history call that throws counts as a failure and does not mark the chain failed.
- **Railway.** Account, vault, and session calls use `api.auvorawallet.com`. That host previously returned HTTP 404 from Railway’s edge. Those calls are outside the 24/14 counter. Railway was not restored.
- **Prices.** CoinGecko was the live provider. The phone quote was not the seeded Ethereum price of 3240.12. Seeded history is no longer returned as a chart.
- **Average latency** is the mean of endpoint health samples, not the price-provider time.
- **Optional integrations.** Alchemy and WalletConnect keys were absent in Diagnostics. Demo signature and demo transaction controls stay out of release builds.

The failure count was not reduced by dropping the counter or by reporting success for a failed call.

## Source files changed

Reliability, `922eede72f5504996f36e98c2d5f28e42898c8a3`:

- `apps/mobile/lib/wallet_engine/sync_engine.dart`
- `apps/mobile/lib/wallet_engine/network_manager.dart`
- `apps/mobile/lib/wallet_engine/price_service.dart`
- `apps/mobile/lib/account/vault_recovery_service.dart`
- `apps/mobile/test/reliability_test.dart`
- `apps/mobile/test/wallet_engine_test.dart`

Theme, `748ad52f3555a44afd56d70bcfea50fcfb39a7e2`:

- `apps/mobile/lib/theme/aether_theme.dart`
- `apps/mobile/lib/main.dart`
- `apps/mobile/lib/ui/settings/appearance_settings_screen.dart`
- `apps/mobile/test/theme_contrast_test.dart`

Customer UI, `e1c3c610813a45aa59e067c07884fc0d7ffbd895`:

- `apps/mobile/lib/ui/home/home_tab.dart`
- `apps/mobile/lib/ui/home/home_shared.dart`
- `apps/mobile/lib/ui/home/assets_tab.dart`
- `apps/mobile/lib/ui/home/activity_tab.dart`
- `apps/mobile/lib/ui/home/more_tab.dart`
- `apps/mobile/lib/ui/receive_flow_screen.dart`
- `apps/mobile/lib/ui/send_flow_screen.dart`
- `apps/mobile/lib/ui/asset_detail_screen.dart`
- `apps/mobile/lib/ui/settings/about_screen.dart`
- `apps/mobile/lib/ui/settings/help_support_screen.dart`
- `apps/mobile/lib/ui/settings/diagnostics_screen.dart`
- `apps/mobile/lib/ui/beta/beta_feedback_screen.dart`
- `apps/mobile/test/play_store_screenshots_test.dart`

Unrelated dirty files were left unstaged: `docs/ENVIRONMENT_SETUP.md`, `infrastructure/docker/Dockerfile.acceptance`, and `scripts/qa/cloud-acceptance-account-deletion.mjs`.

## Automated test results

- Focused reliability, price, and contrast tests passed before the full run.
- `flutter analyze --no-fatal-infos`: exit 0, 35 infos, no warnings, no errors.
- `flutter test` in `apps/mobile`: **376 passed, 0 failed**.

## Local commit references

| Commit                                     | Purpose                                                 |
| ------------------------------------------ | ------------------------------------------------------- |
| `922eede72f5504996f36e98c2d5f28e42898c8a3` | Sync contract, reconnect, seeded history, unused import |
| `748ad52f3555a44afd56d70bcfea50fcfb39a7e2` | Theme contrast and status bar                           |
| `e1c3c610813a45aa59e067c07884fc0d7ffbd895` | Customer copy, icons, filters, and locks                |

Parent of this group: `b2577d70f09cb0bdd167824107ec21c8e25e03b6`.

## GitHub synchronization status

`development/v36` was pushed from `b2577d7` to `e1c3c61`. `main` was not pushed. No tag was created. No force-push was used.

The tip commit changes only `apps/mobile`. It does not change `apps/web`, `apps/admin`, `apps/docs`, `packages/`, `pnpm-lock.yaml`, `package.json`, or `turbo.json`. Vercel created six preview records for `e1c3c61`. Every record has no production target and is `CANCELED`:

- web `dpl_8xhtQMqbwLeMML7kgJGev5i4GF6V`
- admin `dpl_A8uvKSSrARfuXJxeXtx1DAnPmUeE`
- web staging `dpl_FPtL9rtag5y4fm9V8wyyQBcRXzUv`
- admin staging `dpl_4nU31xfbnzHw8HD8GFKCsYsZ7jjx`
- `auvora-web-staging` `dpl_Fw2aCFbFBqwVhy2XNxxEKnThePnq`
- `auvora-admin-staging` `dpl_9LesFUnDDh8N73c4DCWHsQhoFYhh`

The web record’s error link is the ignored-build step. The preview was canceled before a build replaced production.

Production web remains `dpl_WTDQhHo5vmCMx6AtZmLZd3K5n2dw` (`8c7bc2b`). Production admin remains `dpl_3TpAfmvFUXAZFrffJ8iWPRVoUydK` (`8fc2be7`). Dependabot on the default branch remains 115 open alerts. The Next.js 15.5.29 hotfix and the Zod 4 branch were not merged or deployed.

The handover commit `dd2857cc07f28448e31704eccef690d9de6d7ab8` also produced six preview records, all with no production target and all `CANCELED`. The web record `dpl_8EwrsNbP3weGhfDkLfKKbnLvxNs9` points at the ignored-build step. This follow-up note is documentation only and is expected to cancel the same way.

## Remaining release blockers

- The phone still runs the signed v36 APK. These source changes are not on the device.
- Unlock-gated checks are not repeated. The passcode was not requested and was not entered by this session.
- Account, vault, and session success remain blocked while Railway is offline.
- Production web and admin remain Next.js 15.5.24.
- Play organization verification, Privacy, Terms, and KYC retention remain open. No AAB was built and nothing was uploaded.
- Funding addresses and mainnet broadcast stay off. That is intentional. It also means this build cannot be described as a live send or receive wallet.

## v37 recommendation

Do not build v37 yet. One later build can carry this group after it is reviewed and the phone checks above are repeated. Building now would put an unreviewed binary on the device and would not answer the unlock-gated acceptance list.
