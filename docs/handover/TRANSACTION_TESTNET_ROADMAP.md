# Transaction testnet roadmap

**Date:** 2026-12-09  
**Branch:** `development/v36`  
**Purpose:** Record the gaps and the order for a later testnet acceptance. This pass does not enable broadcast, does not change derivation or vault format, and does not use the owner's phrase or keys.

**Stage A status:** implemented in source. See `TRANSACTION_SAFETY_STAGE_A.md`. Persistent intents and the QA app are in `PERSISTENT_TRANSACTION_SAFETY.md` and `QA_ANDROID_ENVIRONMENT.md`. No Solana transfer has been broadcast. Stage B has not started.

## Locks that stay

| Switch                                                                                                                                        | Value                                              |
| --------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| `liveBroadcastEnabled`                                                                                                                        | false                                              |
| `mainnetEthereumEnabled`, `mainnetBnbEnabled`, `mainnetPolygonEnabled`, `mainnetSolanaEnabled`, `mainnetBitcoinEnabled`, `mainnetTronEnabled` | false                                              |
| `TESTNET_BROADCAST_ENABLED`                                                                                                                   | false unless a future build passes the dart-define |
| `allowFundingAddresses`                                                                                                                       | false                                              |
| Release API                                                                                                                                   | `https://api.auvorawallet.com`                     |

`TransactionEngine` still throws if a submission is not marked preview while mainnet broadcast is off and the testnet gate is off. That guard stays.

## What the current code does

Address checks live in `apps/mobile/lib/transfer/address_validation.dart` for the six networks, including empty, invalid, wrong-network, and checksum cases. Send also warns on a self-transfer.

Amount checks exist in the send flow, including insufficient balance when the fee is in the same asset. Bitcoin rejects amounts below 546 satoshis. Bitcoin selection is largest-first in `BitcoinLocalSigner.selectCoins`, with a default 10 sat/vB when a live rate is not applied. The satoshi conversion uses `amount * 100000000` rounded from a double. That is a precision gap to close before a testnet send is accepted.

EVM signing, when the testnet gate is on, loads the nonce, uses the confirmed gas quote when present, and signs a legacy native transfer. When the gate is off, `signTransaction` returns a local hash marker and `broadcast` returns `preview: true`. The unsigned payload in the current release is a descriptive string, not a raw transaction.

Solana stores a recent blockhash, last valid block height, and the approved local-validator genesis hash on the draft. Signing and broadcast recheck that identity, the exact transfer message fee, and the live spendable balance. A failed `getFeeForMessage` is not a live fee. A display estimate is not a live fee. No Solana transfer has been broadcast. A missing historical status does not expire a transfer that already has a signature. Token sends are not enabled. Base and opBNB are enabled on the Alchemy application and stay future networks. They are not customer assets. The later order remains local SOL, then a labeled local SPL test token, then the other networks one at a time.

Tron stores ref-block fields and a 60-second expiration. Resource fields are read from a receipt after a real broadcast. Signing is gated the same way as the other chains.

Bitcoin `buildTransaction` used to fill an empty UTXO fetch with a fixed placeholder outpoint. That path now fails closed, and signing rejects the placeholder before the signer runs. See `TRANSACTION_SAFETY_STAGE_A.md`.

There is no client idempotency key around `submitSend`. A double tap could build two previews today, and two broadcasts later. Preview hashes include the current timestamp, so they do not match chain transaction ids. History reconciliation against a chain receipt is not possible until a real testnet broadcast exists.

Confirmation pollers exist for EVM, Bitcoin, Solana, and Tron. They are for a live or testnet submission, not for a preview hash.

## Evidence already collected

The Flutter suite passed 379 tests. That includes live-fee regressions and the existing chain unit tests. It does not mean mainnet send works.

While a local Solana validator was briefly healthy, `solana_local_transfer_integration_test.dart` completed one sign, broadcast, and confirm. It used the standard abandon mnemonic and a local RPC on port 8899. That is a local validator, not devnet and not mainnet. The owner's wallet was not used. The validator went away when the Docker engine exited. This is not acceptance of Solana sending in the release APK.

## Staged plan

Use a new debug or QA build. Do not replace the signed v37 APK. Do not set `liveBroadcastEnabled`. Do not set any mainnet chain flag. Pass `AUVORA_NETWORK_ENV=testnet` and `TESTNET_BROADCAST_ENABLED=true` only on that separate build.

Wallets must be new disposable test wallets. Fund them only with testnet faucet assets. Do not ask for the owner's recovery phrase.

### Stage A — close the unsafe gaps in source, still with broadcast off

Done in source. Regression coverage is `test/transaction_safety_stage_a_test.dart`. The full Flutter suite passed with 385 tests. Persistent idempotency across an app restart is still open and is listed in `TRANSACTION_SAFETY_STAGE_A.md`.

No derivation, vault, or signer-algorithm change belongs in this stage.

### Stage B — one network at a time on testnet

Order: Solana devnet or the already-used local validator, then an EVM testnet (one of Ethereum Sepolia, BSC testnet, or Polygon Amoy), then Bitcoin testnet, then Tron testnet. Do not turn on all six in one build.

For each network, on a disposable wallet:

1. Validate a good address, a bad address, and an address for a different network.
2. Quote a fee and show it as live or unavailable. Do not substitute the legacy static fee.
3. Reject an amount above the balance, including the fee.
4. Sign locally and broadcast one small transfer.
5. Confirm the receipt, including a failed or dropped case where the network provides one.
6. Restart the app and reconcile the history row with the chain.
7. Attempt a second submit of the same confirmation and show that only one broadcast happened.

Solana specifically: refresh the blockhash if the draft is older than the last valid block height, and show expiration instead of broadcasting a stale transaction.

EVM specifically: record the nonce that was signed, and do not reuse it for a second transaction while the first is pending.

Bitcoin specifically: select only real UTXOs, use a quoted fee rate when one is available, and keep change above dust or absorb dust into the fee as the selector already does for real inputs.

Tron specifically: refresh the ref-block and expiration if the 60-second window has passed, and show bandwidth or energy as an estimate rather than a guaranteed fee.

### Stage C — still not mainnet

After Stage B is written up for all six networks, funding addresses can be reviewed. `allowFundingAddresses` stays false until both send and recovery have a written pass. Mainnet flags stay false until a separate approval names one chain at a time.

Public faucets and public testnets are acceptable. A local Anvil or Solana validator is also acceptable if it is bound to `127.0.0.1` and is not published on every interface. The compose file that was already on this machine published Anvil and Solana on `0.0.0.0`. A future run should bind localhost before those containers are used again.

## Out of scope

Buy, sell, swap, bridge, and staking are not part of this testnet send plan. WalletConnect must not be used to sneak a mainnet transaction around `liveBroadcastEnabled`.
