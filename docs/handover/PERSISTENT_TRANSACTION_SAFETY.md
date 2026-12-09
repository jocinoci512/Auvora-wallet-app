# Persistent transaction safety

**Date:** 2026-12-09  
**Branch:** `development/v36`  
**Baseline:** Stage A commit `5421afa`. This work starts from `2abc9e6`.

## What was added

Transfer intents now use a file journal under the app support directory, `auvora_transfer_journal`. Each record is sealed with a checksum and flushed to a temporary file before it replaces the previous file. On Android that replacement is one rename. On Windows the previous file is moved aside first. A flush that never replaces the file leaves the previous record. A bad checksum is kept and reported. SharedPreferences remains only as a migration source: records are copied into the journal and removed from preferences after the copy can be read back. A stale revision cannot overwrite a newer record. An unreadable record throws and is left in place. `path_provider` 2.1.5, already present in the Flutter lockfile, supplies the support directory. Its license is the BSD 3-Clause license used by the Flutter team. The encrypted wallet vault was not used.

Each record has an intent id, wallet address, network, asset, destination, exact minor-unit amount, the exact fee minor units when the fee was live, a Solana recent blockhash and last valid block height when the draft contains them, and a state. It does not store a recovery phrase, private key, passcode, or raw signed transaction. A Solana signature may be stored after signing and before broadcast. The signed wire bytes are not stored.

States: draft, preview, signed, submitting, submitted, pending, confirmed, failed, expired, unknown.

The same intent id cannot be broadcast again after it is recorded. A new intent id is a new authorization, including when the recipient and amount match an older transfer. Wallets and networks are separate fields.

`SubmissionGate` still blocks overlapping taps. The store is what survives a restart.

`reconcileSolanaIntent` does not build a replacement. A missing observation leaves the stored state as it is. A chain error is failed. `confirmed` or `finalized` is confirmed. A signature that is absent after the last valid block height is expired. Confirmed, failed, and expired are not downgraded by a later lookup. A timeout is not treated as failure, and an RPC acceptance is `submitted`, not confirmed.

`reconcileOpenSolanaIntents` runs from `SyncCoordinator` after an online portfolio refresh, including start, resume, reconnect, and the pending-transaction tick. A lookup error leaves the stored record unchanged.

A new send for the same wallet, network, and asset is refused while another intent is still unresolved. A different intent id does not bypass that record. After the earlier record reaches a terminal state, a new transfer with the same recipient and amount is allowed. `getFeeForMessage` returns null on an RPC error, a null fee, or an invalid fee. That result is not marked live. `submitEngineQuote` throws before signing when any QA broadcast gate is on, so buy, sell, swap, and the other quote products cannot broadcast through that path. Non-native tickers are refused before the native signer runs.

Preview records stay `preview` even if a later observation says finalized.

## Tests

`flutter test` after commit `2423f70`, with the local validator running: 409 passed, 0 skipped, 0 failed. That run executed the local Solana integration test. The test uses the public abandon mnemonic, not the disposable QA wallet, and it broadcast one local transfer between those public test accounts. An earlier run the same day did the same thing once. With the validator stopped, the same suite was 408 passed and 1 skipped. Neither run is the controlled QA-wallet transfer.  
`flutter analyze --no-fatal-infos` before `2423f70`: 35 infos, 0 warnings, 0 errors.

`persistent_transfer_intent_test.dart` covers repeated taps, a failed save, restart of the same intent, unknown versus confirmed, failed, expired, and still-unknown, separate intents with the same amount, wallet isolation, preview records, a corrupt record, migration of the old document, a confirmed record that a later lookup must not downgrade, reconciliation, and separate non-sendable stablecoin identities.

The local-validator integration test is now a framework skip when `127.0.0.1:8899` is down. It is the one skipped test above. No Solana transfer was broadcast. Free RAM at the end of this pass was about 4.6 GB, so a new QA APK was not built.
