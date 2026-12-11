# Solana testnet acceptance

**Date:** 2026-12-09  
**Result:** no transaction was broadcast.

## Validator

A cached `tchambard/solana-test-validator` image was started from this checkout with ports bound to `127.0.0.1` only. No image was downloaded.

- Health: the container reported healthy.
- `getVersion`: solana-core `2.3.7`.
- `getGenesisHash`: `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`.
- Mainnet genesis `5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d` was not returned.

The validator was stopped after that check. Postgres and Redis remained on `127.0.0.1` only.

## Why the transfer did not run

The QA application is installed and can target the loopback validator, but there is no disposable wallet inside that app. Creating one on the phone would display a recovery phrase. The phone was also on the lock screen. Those steps were not taken.

No airdrop, signature, or balance change was made. The skipped Flutter integration test is not a successful transfer.

## Recovery evidence that did run

`recovery_restore_test.dart` generates a disposable mnemonic in memory, derives all six networks, restores the same phrase, and rejects a reordered phrase with `validateMnemonic`. `persistent_transfer_intent_test.dart` checks that the public BIP-39 abandon vector derives the same address twice on every network. The installed v37 phrase was not read.

Biometric cancellation and passcode fallback were not exercised on the QA app.

## Still required before a Solana send

On 2026-12-09 the owner created a disposable wallet in Auvora Wallet QA and confirmed Home was visible. The phrase and passcode were not captured.

The cached validator was started on `127.0.0.1:8899` only. `getVersion` was solana-core `2.3.7`. `getGenesisHash` was `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`, the approved hash. `adb reverse tcp:8899 tcp:8899` was set. No airdrop was made and no transaction was broadcast.

Receive says receiving is unavailable. There is no deposit address, QR code, copy, or share. The disposable Solana address was therefore not available for a local-validator airdrop. Send shows "Sending is not broadcast in this release" because `liveBroadcastEnabled` is false, including while the QA banner says local Solana broadcast is on. The transfer was not submitted.

After a restart the app asked to unlock. Cancelling that prompt returned to Home without a passcode screen. Passcode fallback was not demonstrated. Invalid-phrase import was not run, because that would require the phrase and a second profile. The v37 wallet was not opened.

## Corrections checked on 2026-12-09

Native SOL was queried at `127.0.0.1:8899` together with the mainnet USDT and USDC mints. A failed local call left all three as `Not confirmed`. The QA build now keeps native SOL on the approved loopback validator and reads those two SPL mints from public Solana mainnet, labeled `mainnet read`. An empty local mint is not reported as a mainnet balance. Local test SOL is excluded from the dollar total.

USDT TRC20 was queried on Nile because the QA build is in testnet mode, while the catalog contract is the mainnet contract. That call is now sent to `https://api.trongrid.io` and labeled `mainnet read`. The six EVM token rows that already showed a confirmed zero were left on their existing path so that result is not replaced by a different host.

Receive can show "Receive test SOL" and copy the QA wallet's public Solana address only when the package is `com.auvora.auvora_wallet.qa`, local Solana mode is on, the endpoint is loopback port 8899, and the genesis hash is `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`. Otherwise the address stays hidden. `allowFundingAddresses` remains false. The screen says the address can also exist on mainnet. There is no QR code and no payment request.

The QA banner no longer says broadcast is on. It says local-validator SOL is allowed after the safety checks, mainnet is off, other networks are off, token transfers are off, and real cryptocurrency is not part of this test. Send uses the same distinction. Production Send copy is unchanged when those QA flags are off.

The validator was started again and `getGenesisHash` was still `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`. `adb reverse tcp:8899 tcp:8899` was set. No airdrop and no QA-wallet transfer were made. The phone is on the QA passcode screen, so the confirmed-zero local SOL check and the address copy are not done yet.

Two full Flutter runs while the validator was up executed `solana_local_transfer_integration_test.dart`. That test uses the public abandon mnemonic, not the disposable QA wallet, and each of those runs broadcast one local transfer between those public test accounts. Runs with the validator stopped skipped the test. None of those runs is the controlled QA transfer.

## Transaction preparation, 2026-12-10

`POST /api/v1/wallets/transfers/prepare` is a Nest wallet-service large-transfer review gate. It requires a signed-in Auvora account, an access token, asset and amount validation, USD notional or QA notional, and may create a large-transfer review or require KYC. It does not estimate Solana fees, does not simulate the transfer message, and does not sign. The unavailable service at `127.0.0.1:4000` stopped the previous 0.1 SOL attempt before signing. Sender and recipient balances were unchanged, Activity stayed empty, and no unresolved intent was left on screen.

For the QA app in local Solana mode, native SOL preparation now continues on device after the package and approved genesis checks. Account prepare remains for other assets. An unavailable review service is reported as a pre-sign failure. No fabricated preparation response is returned.

`solana-test-validator` already enables RPC transaction history. The earlier missing receipts came from the default `--limit-ledger-size` of 10,000 shreds. The compose service now uses `--limit-ledger-size 1000000`. After a recreate without `--reset`, genesis stayed `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`, the QA sender stayed at `1,000,000,000` lamports, and a new public-account transfer returned a readable `getTransaction` receipt with fee `5,000`. Older pruned history was not restored. The public-account probe moved the controlled recipient to `1,999,784,000` lamports.

Independent recovery import into a second profile is still required before the next owner-authorized transfer.

1. Install a QA build that contains those corrections, beside v37, without clearing either application's data.
2. Unlock the phone.
3. Create a disposable wallet in Auvora Wallet QA without logging or dumping the phrase.
4. Start the local validator and read its genesis hash immediately before signing. The earlier hash was `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`. A reset changes it. A hostname or port is not enough.
5. Fund the disposable wallet from the local validator only.
6. Confirm a live fee and a verified balance.
7. Broadcast one transfer, then reconcile it through the persistent intent record.
8. Leave mainnet flags false. EVM, Bitcoin, and Tron broadcast stay off.

## Authorized 0.1 SOL check, 2026-12-11

The owner authorized one new 0.1 SOL transfer in Auvora Wallet QA. No second transaction was submitted during verification.

The local validator was crash-looping before that check. `validator.log` still recorded genesis `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`, then panicked while unpacking a 0-byte snapshot archive, `snapshot-50902-G8a8EqTtk3B4aQ6imHTKF9RWF2msBBDC887db2s2ssED.tar.zst`. That empty archive and its partial unpack directory were moved to `/data/corrupt-snapshot-hold` on the existing volume. The ledger, the earlier 359 KB snapshot at slot 50802, and the volume were kept. `--reset` was not used.

After restart, RPC is on `127.0.0.1:8899` only.

- Genesis: `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`.
- Sender `AVnGybWvqoQXuqYMTNo2s6y25miLnDMpmRh4a1msEFC`: `1,000,000,000` lamports at finalized commitment.
- Recipient `HAgk14JpMQLgt6rVgv7cBQFJWFto5Dqxi472uT3DKpqk`: `1,999,679,000` lamports at finalized commitment.
- `getSignaturesForAddress` for the sender returned no signatures. There is no local signature and no RPC signature to match.
- No `getTransaction` receipt exists for this authorization. The expected post-transfer balances and the 5,000 lamport fee were not observed.
- Activity before and after a QA restart says "No transactions yet" and "No transfers have been recorded on this device." Home recent activity says "No moves yet."
- After restart the app reopened the same wallet without a passcode prompt. Solana refreshed to `1 SOL` and `$0.00`. Total balance stayed `$0.00`.

This is a definite pre-sign failure. The journal row is created only when submit begins, and Activity has no intent row. The outcome is not Unknown, and the authorization was not retried.

Solana recovery is a separate result: Receive test SOL showed the same public address, `AVnGybWvqoQXuqYMTNo2s6y25miLnDMpmRh4a1msEFC`. Bitcoin, Ethereum, Tron, BNB Smart Chain, and Polygon full addresses were not shown because deposit addresses stay locked. Six-network recovery acceptance has not passed.

Production `com.auvora.auvora_wallet` `lastUpdateTime` remained `2026-12-09 02:24:09`. QA `firstInstallTime` remained `2026-12-09 17:53:32`. No v38 build, mainnet broadcast, or SPL transfer was started.

Sanitized screenshots: `E:\AuvoraPortable\QA\DeviceTesting\qa-908b010-verify\home-refresh.png`, `home-top.png`, `home-restart.png`, `activity2.png`, and `activity-restart.png`.

## Root cause of that pre-sign stop

The APK that was installed during that authorization was source `908b010`. Its Send screen creates the durable intent only inside `TransactionEngine.submitSend`, after the validator identity check and the live-fee refresh. Both of those checks run after the owner has already authenticated. On 2026-12-11 the validator was crash-looping on a 0-byte snapshot while that authorization happened, so `readAccess` could not return the approved genesis hash. The failure was a disappearing snackbar, and the screen returned to Confirm. Activity therefore stayed empty. That is a definite pre-sign stop, not an unknown broadcast.

Source `3b09098` keeps that stop on a Not sent screen with a local reference id. The reference is not a signature. An uncertain broadcast stays Unknown and is not offered as a new send. The corrective QA APK was built from that commit and installed with `adb install -r` into `com.auvora.auvora_wallet.qa` on 2026-12-12 00:07:01. Wallet data was not cleared. QA `firstInstallTime` stayed `2026-12-09 17:53:32`. Production `lastUpdateTime` stayed `2026-12-09 02:24:09`. Artifact: `E:\AuvoraPortable\Release\QA\Solana\qa-3b09098\auvora-wallet-qa-3b09098.apk`, SHA-256 `4544A28A6EA05886DAD6A0DE5E51999DDE3C18AFB8E3F6A92652AF8808289457`. Signer certificate SHA-256 matches the previous QA APK: `4ccddc5af136206652c2e8cfeb6c9eae6d7231c5d290d79bb2efdf8e1be2da54`. The previous `qa-908b010` APK was left in place.

A 0-byte `snapshot-*.tar.zst` is moved aside on the next validator start, without `--reset`. Applying that startup change recreated the container. The new process aborted in `SnapshotStorageRebuilder` at `process_append_vec_file` (exit 139) because the unclean shutdown left header-only append vecs. Those `accounts` and unpacked `snapshot` directories were moved to `/data/ledger-hold-2026-12-11` on the same volume. They were not deleted. A tar of the volume before that move is `E:\AuvoraPortable\QA\validator-backups\ledger-before-rebuild-2026-12-11.tar`. The validator then started from the intact snapshot archives.

On 2026-12-11 the recovered RPC is `127.0.0.1:8899` only, genesis `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`, sender `1,000,000,000`, recipient `1,999,679,000`. `adb reverse tcp:8899 tcp:8899` is set. The QA home showed `1 SOL` after the RPC returned. Confirmed slot moved and a confirmed block could be read. Finalized slot stayed at `50916`, and `getSignaturesForAddress` for the sender is empty, so older receipts are not available. No new owner authorization was requested.

The installed `3b09098` APK contains the Not sent screen and the QA six-address list. It does not contain the later BIP-32 HMAC correction. Another manual authorization waits until finalized history is available and that correction is on a QA build.

BIP-32 for Bitcoin, Ethereum, Tron, BNB, and Polygon used a SHA-512 HMAC with block size 64. SHA-512's block size is 128, so those addresses did not match other wallets. Solana uses a separate SLIP-0010 implementation and already matched. The public BIP-39 vector now derives Ethereum `0x9858effd232b4033e47d90003d41ec34ecaeda94`, Bitcoin `bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu`, Tron `TUEZSdKsoDHQMeZwihtdoBiN46zxhGWYdH`, and the same Solana address as before. BNB and Polygon share the Ethereum address. This correction is source-only until the next QA APK. The funded wallet's Solana address is unchanged.
