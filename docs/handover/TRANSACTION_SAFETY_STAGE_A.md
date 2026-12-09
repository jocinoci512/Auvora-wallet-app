# Transaction safety — Stage A

**Date:** 2026-12-09  
**Branch:** `development/v36`  
**Starting commit:** `7e12f21`  
**Broadcast remains off.** No v38 APK was built. The installed app is still versionCode 37 from `919895f`.

## Acceptance criteria

| Check                              | Required result                                                                                                   |
| ---------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Empty Bitcoin UTXO list            | Build fails. No invented input is created.                                                                        |
| Bitcoin RPC error or non-200       | Build fails as unavailable. It is not treated as a confirmed empty wallet.                                        |
| Malformed Bitcoin UTXO payload     | Build fails as an invalid response.                                                                               |
| Known placeholder txid             | Signing refuses it before the signer runs.                                                                        |
| Amount text                        | Parsed to integer minor units. Negative, zero, extra decimals, non-numeric text, and overflow are rejected.       |
| Verified balance                   | Amount above the verified balance is rejected. A live fee in the same asset is included.                          |
| Unavailable balance                | Send does not proceed.                                                                                            |
| Broadcast path without a live fee  | Signing does not proceed. Static display fees stay non-live.                                                      |
| Second submit while one is running | The second call fails and does not sign.                                                                          |
| Preview result                     | Hash starts with `preview:` and status is Preview. It is not a 64-character chain id.                             |
| Uncertain broadcast                | Status is Unknown. The device does not submit a replacement.                                                      |
| Kill switches                      | `allowFundingAddresses`, `liveBroadcastEnabled`, `testnetBroadcastEnabled`, and all six mainnet flags stay false. |

## What changed

`apps/mobile/lib/wallet_engine/asset_amount.dart` parses decimal text into satoshis (8), lamports (9), sun (6), or wei (18). Bitcoin is capped at 21 million BTC. Solana and Tron must fit in a signed 64-bit integer. Wei must fit in 256 bits.

`bitcoin_rpc_adapter.dart` no longer fills an empty UTXO response with `0123…cdef`. A confirmed empty list, an unreachable provider, and an invalid payload are separate failures. A failed balance read throws instead of returning a confirmed zero. Coin selection still uses the existing signer. The placeholder cannot reach `signP2wpkhTransaction`.

EVM wei conversion no longer multiplies a double by `10^18`. Solana and Tron amounts use the same decimal parser. Tron no longer stores the fixed ref-block values `1234` / `1234567890abcdef` when the latest block cannot be read.

`TransactionEngine.submitSend` parses the typed amount, refuses an unavailable balance, and refuses a broadcast when the fee quote is not live. `SubmissionGate` allows one preparation at a time. It is in memory only.

Preview broadcasts use status `preview` and a `preview:` reference. A broadcast request that times out or returns an unusable result is `unknown`, with an `unknown:` reference, and is not sent again.

Signing algorithms, derivation, vault format, and the application id were not changed.

## Tests

| Run                                                                                                     | Result                                                                                         |
| ------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `test/transaction_safety_stage_a_test.dart` plus account, Bitcoin, EVM, Tron, and local EVM regressions | Passed                                                                                         |
| `flutter test`                                                                                          | 385 passed, 0 failed                                                                           |
| `flutter analyze --no-fatal-infos`                                                                      | 35 infos, 0 warnings, 0 errors                                                                 |
| Solana local validator integration                                                                      | Skipped. The validator was not healthy at `127.0.0.1:8899` because that container was stopped. |

## Remaining transaction gaps

- The single-flight guard does not survive an app restart. A persistent idempotency key is still required before live transfers.
- An unknown submission is not reconciled with the chain. The device must not build a replacement until that reconciliation exists.
- Older local activity rows that were stored as Pending are not rewritten.
- Tron still uses a static fee estimate, and that estimate is not marked live. A future testnet build cannot sign a Tron transfer until a real resource quote exists.
- Token transfers, where the fee asset differs from the sent asset, are still not a customer path.
- Bitcoin coin selection and the existing signer were not replaced.

## Local backend result

Docker Engine 29.10.1 was running. Images already cached: `postgres:16-alpine`, `redis:7-alpine`, Mailpit, Anvil, and the Solana test validator. No new image was pulled. No second Docker or WSL install was added. Embedded Postgres remains in the pnpm store and was not started, because Docker Postgres was already usable.

The containers had been publishing `0.0.0.0`. Anvil, Solana, and Mailpit were stopped and were not started again. Postgres and Redis were recreated on `127.0.0.1` only, using the existing named volumes. `auvora_wallet` still has 9 user rows. Those rows were not read. A separate database, `auvora_phase3_local`, received the existing Prisma migrations.

Auth and gateway were built from this checkout and started with `HOST=127.0.0.1`. They were stopped after the test. The acceptance runner key was removed. No real email was sent. Console mail was the adapter.

Synthetic lifecycle on that empty database:

| Step                                                  | Result                                                                                                  |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| Closed port                                           | Connection refused                                                                                      |
| Invalid registration body                             | 400                                                                                                     |
| Registration                                          | 201                                                                                                     |
| Duplicate registration                                | 409 on the first run. A later run returned 429 because the local mail limit of 3 had already been used. |
| Login before verification                             | 403                                                                                                     |
| Invalid verification token                            | 422                                                                                                     |
| Acceptance bootstrap for `@auvora-acceptance.test`    | 201, email marked verified                                                                              |
| Wrong password                                        | 401                                                                                                     |
| Login, profile, missing token, bad token              | 200, 200, 401, 401                                                                                      |
| Access token after the short TTL                      | 401, then refresh 200                                                                                   |
| Logout, then refresh                                  | 200, then 401                                                                                           |
| Forgot-password                                       | 200                                                                                                     |
| Reset with a minted token, old password, new password | 200, 401, 200                                                                                           |
| Resend burst                                          | 429                                                                                                     |
| Delete account, then login                            | 200, then 401                                                                                           |
| Internal acceptance route through the gateway         | 403                                                                                                     |

The installed APK was not pointed at this gateway.

## Stage B readiness

Broadcast defines stay false. A future QA build must use a different Android application id and a separate data directory so it cannot open the installed wallet. Use a newly generated disposable wallet for each network. Do not reuse the phone wallet's recovery phrase.

Order and current gates:

| Network                 | Adapter                    | Still required before a testnet build                                                                                                            |
| ----------------------- | -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| Solana local or devnet  | `solana_rpc_adapter.dart`  | Restart the validator bound to `127.0.0.1` only. Confirm blockhash expiry and one disposable transfer. The integration test skipped in this run. |
| Ethereum Sepolia        | `evm_rpc_adapter.dart`     | Check `eth_chainId` against the expected Sepolia id. Require a live gas quote. One disposable native transfer.                                   |
| BNB Smart Chain testnet | same EVM adapter           | Separate chain id check. Do not trust the endpoint label.                                                                                        |
| Polygon Amoy            | same EVM adapter           | Separate chain id check.                                                                                                                         |
| Bitcoin testnet         | `bitcoin_rpc_adapter.dart` | Real UTXOs only. Quoted fee rate. Exact satoshis. No placeholder outpoint.                                                                       |
| Tron testnet            | `tron_rpc_adapter.dart`    | Live block header and a real resource fee. The static fee is not enough to sign.                                                                 |

Every network must show draft, preview, signed, submitted, pending, confirmed, failed, expired, or unknown without using a preview reference as a chain hash.

## Recovery acceptance plan

Use a disposable wallet on a future QA install, not the phone's current wallet.

1. Create the wallet and record only that creation succeeded.
2. Confirm the app stored it in the encrypted local vault.
3. Complete the recovery-phrase check on that disposable wallet.
4. Import the same disposable phrase into a second empty QA profile.
5. Compare derived addresses for all six networks.
6. Restart the QA app and confirm the wallet is still present.
7. Enter an incorrect phrase and confirm import fails without changing the existing vault.
8. Cancel biometrics and confirm the passcode fallback still unlocks.
9. A recorded backup flag or a quiz score by itself is not evidence that recovery succeeded. Matching addresses after import is the check.

Do not delete the installed wallet. Do not ask for its phrase, keys, or passcode.

## Next implementation task

Add a persistent client idempotency record for send, then a QA application id that cannot see the installed wallet. Only after that, enable `TESTNET_BROADCAST_ENABLED` on that separate build for Solana local or devnet. Keep mainnet flags false.
