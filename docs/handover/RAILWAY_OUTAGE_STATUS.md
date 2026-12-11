# Railway outage status — owner report plus repo review

**Date:** 2026-12-08  
**Source of “offline”:** the owner’s Railway dashboard (unpaid invoice, expired trial, insufficient funds, Postgres and Redis offline, historical failed deploys).  
This session did **not** log into Railway, change billing, delete services, or redeploy.

Production API health was **not** called on 2026-12-08. Treat that section as the outage record. The 2026-12-11 check is below.

## Public check, 2026-12-11

The owner reported that the existing Railway services are online. No new project was created, no deploy was started, and no billing change was made. The local Railway user token in `~/.railway/config.json` is expired, so the dashboard inventory, volumes, and environment variables were not read. The linked project name on this checkout is still `Auvora Wallet Production`.

Public HTTPS checks against `https://api.auvorawallet.com`:

| Request                                                         | Result                                                                                                                                          |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `GET /`                                                         | 404. There is no site at the hostname root.                                                                                                     |
| `GET /health`                                                   | 200. `{"status":"ok","service":"gateway","version":"1.0.0-alpha.1"}`. Uptime was about 71 minutes at 22:12 UTC. Edge `railway-hikari` / `lhr1`. |
| `GET /ready`                                                    | 200. Gateway process ok and auth liveness ok. This ready check calls auth `/health`, not auth `/ready`.                                         |
| `POST /api/v1/auth/login` with an empty body                    | 400. The auth route is mounted.                                                                                                                 |
| `POST /api/v1/auth/login` with a synthetic unknown account      | 401. No customer record was printed.                                                                                                            |
| `GET /api/v1/me`                                                | 401                                                                                                                                             |
| `GET /api/v1/wallets`                                           | 401                                                                                                                                             |
| `GET /api/v1/blockchain/providers/health`                       | 401                                                                                                                                             |
| `GET /api/v1/market-data/prices`                                | 401                                                                                                                                             |
| `https://auvorawallet.com` and `https://admin.auvorawallet.com` | 200 from Vercel                                                                                                                                 |

HSTS is present. A 401 means the gateway reached a service that enforces authentication. It does not prove the original Postgres volume survived, because an empty database would also reject an unknown login. Auth `/ready` is the check that includes database and Redis, and that route is not public. No Alchemy key was read and no metered Alchemy request was made. The included allowance is still unknown.

## What the current mobile release needs

The signed v35 APK calls `https://api.auvorawallet.com` by default (`apps/mobile/lib/account/auvora_api_config.dart`). It does **not** call the Nest market-data service. Prices use CoinGecko, CoinCap, and Alchemy from the phone.

From `docs/RAILWAY_SERVICE_MATRIX.md` (written 2026-08-03; still the repo’s service map):

| Need                                                                           | Services                                                                            | Needed while Railway is down?                                              |
| ------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| Create a local wallet, passcode, receive addresses, local sign (no broadcast)  | None. On-device.                                                                    | App can do this with no server.                                            |
| Portfolio balances                                                             | Phone RPC calls, not Railway Postgres.                                              | Depends on public RPCs, category C.                                        |
| Prices                                                                         | Phone providers.                                                                    | Category C. Market-data service is unused by the APK.                      |
| Account register, login, deletion, cloud vault                                 | **gateway** (public) → **auth**, plus **Postgres** and **Redis**. Mail uses Resend. | Yes for those features. They will fail while auth/Postgres/Redis are down. |
| Server wallet ledger                                                           | gateway → **wallet** → Postgres, Redis                                              | Not required to show an on-device wallet.                                  |
| Server chain index                                                             | **blockchain**                                                                      | Not required for on-device receive.                                        |
| WalletConnect companion records                                                | **connections**                                                                     | Not required for a local test wallet.                                      |
| Buy, swap, stake, bridge, NFT, AI, payments, custody, analytics, observability | Deferred in the matrix                                                              | Leave inactive.                                                            |

## Duplicates and history

- `railway.toml` is the shared Nest image recipe (`Dockerfile.service`, `node dist/main.js`, health `/health`).
- Dedicated files also exist: `railway.gateway.toml`, `railway.blockchain.toml`, `railway.wallet.toml`, `railway.market-data.toml`, `railway.connections.toml`, `railway.compliance.toml`, `railway.notifications.toml`, `railway.acceptance.toml`, `railway.migrate.toml`.
- `railway.market-data.toml` says public networking stays **off** and tells operators not to deploy from an agent and not to edit gateway, auth, blockchain, or wallet services.
- `DEPLOYMENT.md` still describes a brand-new GitHub repo and Helm. That is older than the Railway matrix. Do not follow it blindly.
- Compliance is “not required” in the 2026-08-03 matrix but has its own Railway file. Treat it as optional for this offline period, not as a second production database.
- A depth-limited search of `E:\AuvoraPortable` on 2026-12-08 found QA SQL scripts under `Deploy\admin-final-stage\scripts\qa\` and embedded-Postgres package files under a Vercel stage `node_modules`. Those are not a production Postgres backup. Do not restore them into a new database as if they were the Railway volume.

## Reduced future bill (proposal only)

When the owner can pay again, the smallest set that matches v35 **account** features is:

1. Postgres 16
2. Redis 7
3. gateway (the only public service)
4. auth

Wallet, blockchain, connections, and market-data can stay off until those products are in the phone. Payments, swap, staking, bridge, NFT, AI, custody, analytics, and observability stay off.

That is a cost hypothesis from the matrix, not a change made today.

## How to classify failures once the phone runs

| Class | Meaning                                                                                                                                                                     |
| ----- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A     | Mobile defect (crash, wrong screen, seed phrase shown in the UI, navigation trap) even when the network is down.                                                            |
| B     | Account, sync-to-server, or deletion errors while Railway is unpaid. Expected until the API is back. The app should say the service is unavailable, not show a stack trace. |
| C     | Price or balance gaps from CoinGecko, CoinCap, or a public RPC. Not a Railway bug.                                                                                          |
| D     | Send broadcast, buy, sell, swap, bridge, stake. Off on purpose.                                                                                                             |
| E     | Not opened on the new phone yet. **Everything in the device list is E until ADB works.**                                                                                    |

Behavior of the installed app while the gateway is down was **not observed** on 2026-12-08. From source, Home already has an offline banner and a “prices temporarily unavailable” path. Whether those appear instead of raw errors is untested on the new phone.

Do not mark account login or deletion as tested. Do not tell Google Play the production backend is operational.
