# Local development plan — no new hosting spend

**Date:** 2026-12-08  
**Status:** Proposal only. Docker was not started. No images were pulled. No system setting was changed. The signed v35 APK was not modified.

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
