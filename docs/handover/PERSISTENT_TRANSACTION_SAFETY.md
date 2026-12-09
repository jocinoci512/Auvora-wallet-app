# Persistent transaction safety

**Date:** 2026-12-09  
**Branch:** `development/v36`  
**Baseline:** Stage A commit `5421afa`. This work starts from `2abc9e6`.

## What was added

The first store kept every intent in one SharedPreferences JSON document, `auvora_transfer_intents_v1`. That document is now only a migration source. Each intent is written to its own key, `auvora_transfer_intent_v2:<id>`, using the existing SharedPreferences dependency. A failed write throws and does not clear the other keys. An unreadable record throws and is left in place. It is not replaced with an empty store. After a successful copy, the old document is removed. No new database dependency was added. The encrypted wallet vault was not used.

Each record has an intent id, wallet address, network, asset, destination, exact minor-unit amount, the exact fee minor units when the fee was live, a Solana recent blockhash and last valid block height when the draft contains them, and a state. It does not store a recovery phrase, private key, passcode, or raw signed transaction. A Solana signature may be stored after signing and before broadcast. The signed wire bytes are not stored.

States: draft, preview, signed, submitting, submitted, pending, confirmed, failed, expired, unknown.

The same intent id cannot be broadcast again after it is recorded. A new intent id is a new authorization, including when the recipient and amount match an older transfer. Wallets and networks are separate fields.

`SubmissionGate` still blocks overlapping taps. The store is what survives a restart.

`reconcileSolanaIntent` does not build a replacement. A missing observation leaves the stored state as it is. A chain error is failed. `confirmed` or `finalized` is confirmed. A signature that is absent after the last valid block height is expired. Confirmed, failed, and expired are not downgraded by a later lookup. A timeout is not treated as failure, and an RPC acceptance is `submitted`, not confirmed.

`reconcileOpenSolanaIntents` runs from `SyncCoordinator` after an online portfolio refresh, including start, resume, reconnect, and the pending-transaction tick. A lookup error leaves the stored record unchanged.

A new send for the same wallet, network, and asset is refused while another intent is still unresolved. A different intent id does not bypass that record. After the earlier record reaches a terminal state, a new transfer with the same recipient and amount is allowed. `getFeeForMessage` returns null on an RPC error, a null fee, or an invalid fee. That result is not marked live. `submitEngineQuote` throws before signing when any QA broadcast gate is on, so buy, sell, swap, and the other quote products cannot broadcast through that path. Non-native tickers are refused before the native signer runs.

Preview records stay `preview` even if a later observation says finalized.

## Tests

`flutter test`: 399 completed with a pass result, 0 failed.  
`flutter analyze --no-fatal-infos`: 35 infos, 0 warnings, 0 errors.

`persistent_transfer_intent_test.dart` covers repeated taps, a failed save, restart of the same intent, unknown versus confirmed, failed, expired, and still-unknown, separate intents with the same amount, wallet isolation, preview records, a corrupt record, migration of the old document, a confirmed record that a later lookup must not downgrade, reconciliation, and separate non-sendable stablecoin identities.

The local-validator integration test printed SKIP and returned because `127.0.0.1:8899` was not running. Flutter still counted that return as a passing test. It did not broadcast. No Solana transfer was broadcast.
