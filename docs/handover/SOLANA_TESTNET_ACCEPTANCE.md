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

The QA APK from `32de0bd` is installed beside v37. It contains the file journal, the genesis-hash gate, the exact-message fee check, and the read-only token balance code. The local validator was not started. No disposable wallet was created in this pass, and no transaction was broadcast. If the validator's genesis hash is not `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`, the runtime gate will refuse to sign. A new hash needs a separate approval.

1. Install a QA build that contains those corrections, beside v37, without clearing either application's data.
2. Unlock the phone.
3. Create a disposable wallet in Auvora Wallet QA without logging or dumping the phrase.
4. Start the local validator and read its genesis hash immediately before signing. The earlier hash was `Gi75iB28c6zmXRB7C1Z9xqQjzqUjnYZ6mmRFhfQuQpn`. A reset changes it. A hostname or port is not enough.
5. Fund the disposable wallet from the local validator only.
6. Confirm a live fee and a verified balance.
7. Broadcast one transfer, then reconcile it through the persistent intent record.
8. Leave mainnet flags false. EVM, Bitcoin, and Tron broadcast stay off.
