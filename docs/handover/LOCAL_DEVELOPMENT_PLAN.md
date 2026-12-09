# Local development plan — no new hosting spend

**Date:** 2026-12-08  
**Status:** Proposal below. The 2026-12-09 remeasure is the current result. The local lifecycle was not run.

## QA Solana validator

On 2026-12-09 the cached Solana test validator was started from this checkout on `127.0.0.1:8899` only. `getGenesisHash` was `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`, not the public mainnet genesis. It was stopped after the identity check. No transfer was broadcast. Postgres and Redis stayed on `127.0.0.1`. The later Alchemy and transaction-safety pass did not start the validator again and did not call Alchemy. The verified bundle for that pass is `E:\AuvoraPortable\Release\GitBackups\auvora-alchemy-safety-2026-12-09.bundle`. It includes `development/v36`, `hotfix/next-15.5.29`, `research/zod-4-assessment`, and `main`. A copy that exists only on E: does not protect against loss of that drive.

## Local stack after Stage A

Docker Engine 29.10.1 was running, with Postgres 16 and Redis 7 images already cached. No image was downloaded. Anvil, the Solana validator, and Mailpit were stopped because they were published on every interface. Postgres and Redis were recreated on `127.0.0.1` only. The existing `auvora_wallet` database still has 9 user rows, which were not read. Migrations were applied to a new database, `auvora_phase3_local`.

Auth and gateway then ran on `127.0.0.1` with console mail. The synthetic lifecycle results are in `TRANSACTION_SAFETY_STAGE_A.md`. Those processes were stopped afterward, and the acceptance runner key was removed. The signed v37 APK was not changed.

The containers originally came from `D:\auvora-wallet\docker-compose.yml`. This checkout's `docker-compose.yml` now publishes local ports on `127.0.0.1`. A future `docker compose up` from `D:\auvora-wallet` can still publish `0.0.0.0` until that copy is updated.

## Remeasure on 2026-12-09

| Resource | Value                                                                                    |
| -------- | ---------------------------------------------------------------------------------------- |
| RAM      | 15.85 GB installed. 5.71 GB free before any local service was considered.                |
| C: free  | about 6.7 GB. Tighter than the 8 GB noted on 2026-12-08. Do not put images or SDKs here. |
| D: free  | about 106.8 GB.                                                                          |
| E: free  | about 838.3 GB.                                                                          |

What was already on disk:

- Node 24.18.0 and pnpm 9.15.9.
- The Windows embedded-Postgres binary in the pnpm store, about 104 MB. No `.local-data` cluster existed.
- `redis-memory-server` without a Redis binary. On Windows its first start downloads Memurai. That download was not started.
- Docker CLI installed. At the first check the engine pipe was down, `com.docker.service` was Stopped, and `docker-desktop` WSL was Stopped. The WSL disk file seen then was about 0.09 GB.

Docker Desktop later came up on its own for a few minutes. These existing containers were already running, published on `0.0.0.0`:

- `auvora-postgres` (`postgres:16-alpine`) on 5432
- `auvora-redis` (`redis:7-alpine`) on 6379
- `auvora-mailpit` on 1025 and 8025
- `auvora-anvil` on 8545
- `auvora-solana` on 8899–8900 and 9900

Free RAM while they were up was about 2.67 GB. The firewall profiles were enabled with DefaultInboundAction NotConfigured. No compose file was edited and no image was pulled.

`auvora_wallet` in that Postgres had 9 user rows and 24 session rows. Those rows were not read. `auvora_staging` had 0 user rows. A new empty database was not created.

The engine pipe then disappeared. Auth and gateway were not started. The lifecycle harness was not executed. Docker was not started again, because the previous window had already dropped free RAM to 2.67 GB and a Nest auth plus gateway process was not going to fit beside Anvil and Solana.

The signed v37 APK was not rebuilt and was not pointed at localhost.

### What would make the local lifecycle practical

1. Leave Anvil, Solana, and Mailpit stopped so Postgres, Redis, auth, and gateway are the only extra processes.
2. Confirm at least 3 GB free RAM after that.
3. Create a new empty database. Do not migrate or seed into `auvora_wallet`.
4. Start auth and gateway with `HOST=127.0.0.1` only. `c8750d3` adds that optional bind. Unset `HOST` still uses the existing platform bind.
5. Use `scripts/qa/prepare-local-phase3-env.mjs` and `scripts/qa/local-account-lifecycle.mjs`. They write gitignored files under `.local-data` and print status codes only.
6. Point the acceptance runner at `@auvora-acceptance.test` accounts. Delete the Redis runner key afterward.
7. Do not publish the ports on `0.0.0.0`. The containers that were already running did. That publish was not changed and was not left running by this pass; the engine exited.
8. Do not build a debug APK until the owner asks. The installed release must keep `https://api.auvorawallet.com`.

## Original proposal (2026-12-08)

## Machine budget (measured)

| Resource | Value                                                                              |
| -------- | ---------------------------------------------------------------------------------- |
| C: free  | about 8 GB. Do not put images or SDKs here.                                        |
| D: free  | about 104 GB. Gradle user home and Pub cache already point at `D:\AuvoraDevCache`. |
| E: free  | about 839 GB NTFS. Repo and Android SDK live here.                                 |
| RAM      | 15.8 GB installed, about 5.5 GB free at check time.                                |

Docker CLI is installed. The engine pipe `docker_engine` was **not** running (`failed to connect to the docker API`). Starting it and pulling images needs the owner’s approval because images are large.

## What already exists

`docker-compose.yml` at the repo root defines:

- `postgres:16-alpine` on port 5432, database name `auvora_wallet`, data volume `auvora-postgres-data`
- `redis:7-alpine` on port 6379, volume `auvora-redis-data`
- Optional Mailpit (local inbox, no Resend bill)
- Optional Anvil and Solana test validator (not needed for account UI; large)

Nest services in that file are commented and use a `services` profile. `.env.example` points `DATABASE_URL` and `REDIS_URL` at localhost. Copy that to an untracked `.env`. Do not point it at production.

Prisma migrate and seed scripts already exist (`pnpm db:generate`, `pnpm db:migrate`, `pnpm db:seed` in the root `package.json`).

## Minimum set for account testing

| Piece                              | Why                                       |
| ---------------------------------- | ----------------------------------------- |
| Postgres 16                        | Auth users and sessions                   |
| Redis 7                            | Sessions / rate limits as designed        |
| Auth service on port 4001          | Register, login, `DELETE /api/v1/me`      |
| Gateway on port 4000               | The only URL the phone is allowed to call |
| Mailpit or a log-only mail adapter | Email verify without Resend               |

Not required for that slice: blockchain, market-data, wallet ledger, connections, compliance, payments, swap, stake, bridge.

Image size guess (not downloaded): Postgres alpine plus Redis alpine is typically well under 1 GB. A full Nest image build can be several GB of caches. Put Docker’s disk image on E: or D: before the first pull. Do not use C:.

RAM guess: Postgres + Redis + two Node processes can fit in 2–3 GB if other apps are closed. 5.5 GB free is tight if Android Studio and a browser are also open. Close extra apps first. Do not add an emulator.

## The signed v35 APK cannot see localhost

`AuvoraApiConfig.allowLocalApi` defaults to **false**. The release APK rejects loopback URLs and uses `https://api.auvorawallet.com`.

So:

- Installing the existing APK tests the **production** client against an API the owner says is down.
- Talking to a PC gateway requires a **separate debug build** with  
  `--dart-define=AUVORA_ALLOW_LOCAL_API=true` and  
  `--dart-define=AUVORA_API_BASE_URL=http://127.0.0.1:4000`  
  plus `adb reverse tcp:4000 tcp:4000` so the phone’s 127.0.0.1 is the PC.
- That debug build must not replace the Play signing key, must not be uploaded, and must not be described as v35 production.
- Do not rebuild until the owner approves it. First finish USB debugging and install the existing release APK.

## Suggested order after approval

1. Enable USB debugging and install the existing release APK. Create a new empty wallet. Do not fund it.
2. Only if account screens must be tested: approve Docker data on E: or D:, start **only** postgres and redis, then auth and gateway from source with a local `.env`.
3. Build a debug APK with the two dart-defines. `adb reverse tcp:4000 tcp:4000`. Install that debug build **beside** the investigation, or on the phone only after noting it is not the Play artifact.
4. Never copy production database volumes into this Postgres. Never weaken HTTPS checks on the release APK.

## Play work that does not need Railway

Can continue: organization verification in Play Console, counsel review of Privacy and Terms, Data Safety and financial-features drafts, listing text that says send/buy/swap are not live, screenshot plan.

Cannot honestly continue: production login proof, production account-deletion proof, “backend operational” status, store submission.
