# Persistent transaction safety

**Date:** 2026-12-09  
**Branch:** `development/v36`  
**Baseline:** Stage A commit `5421afa`. This work starts from `2abc9e6`.

## What was added

`TransferIntentStore` keeps one JSON document in SharedPreferences under `auvora_transfer_intents_v1`. It is not the encrypted wallet vault. A failed write throws and the send stops before broadcast.

Each record has an intent id, wallet address, network, asset, destination, exact minor-unit amount, fee text when the fee was live, and a state. It does not store a recovery phrase, private key, passcode, or raw signed transaction. A Solana signature may be stored after signing and before broadcast. The signed wire bytes are not stored.

States: draft, preview, signed, submitting, submitted, pending, confirmed, failed, expired, unknown.

The same intent id cannot be broadcast again after it is recorded. A new intent id is a new authorization, including when the recipient and amount match an older transfer. Wallets and networks are separate fields.

`SubmissionGate` still blocks overlapping taps. The store is what survives a restart.

`reconcileSolanaIntent` does not build a replacement. A missing observation stays unknown. A chain error is failed. `confirmed` or `finalized` is confirmed. A signature that is absent after the last valid block height is expired. A timeout is not treated as failure, and an RPC acceptance is `submitted`, not confirmed.

Preview records stay `preview` even if a later observation says finalized.

## Tests

`flutter test`: 392 passed, 0 failed.  
`flutter analyze --no-fatal-infos`: 35 infos, 0 warnings, 0 errors.

`persistent_transfer_intent_test.dart` covers repeated taps, a failed save, restart of the same intent, unknown versus confirmed, failed, expired, and still-unknown, separate intents with the same amount, wallet isolation, and preview records.

The Solana local-validator integration test in the suite was skipped because the validator was not running during that run. A later health check is in `SOLANA_TESTNET_ACCEPTANCE.md`. No Solana transfer was broadcast.
