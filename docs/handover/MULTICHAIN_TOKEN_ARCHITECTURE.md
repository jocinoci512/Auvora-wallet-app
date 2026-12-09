# Multi-chain and token architecture

**Date:** 2026-12-09  
**Branch:** `development/v36`

Native assets that the wallet already derives are Bitcoin (BTC), Ethereum (ETH), Tron (TRX), BNB Smart Chain (BNB), Solana (SOL), and Polygon (POL). Derivation and the encrypted vault were not changed.

Token identity is the network plus the contract or mint. A ticker is not an identity. USDT on Tron and USDT on Ethereum are different assets. The catalog is `apps/mobile/lib/wallet_engine/verified_token_catalog.dart`. Every entry has `transferReady == false`.

The older asset registry still contains `preview-usdc`, `preview-usdt`, and `preview-avax`. Those strings are not contracts. `TransactionEngine` now refuses a send when the ticker is not the native asset of the selected network, so those preview rows cannot be signed as if they were BTC, ETH, TRX, BNB, SOL, or POL.

No ERC20, TRC20, BEP20, or SPL transfer encoder was added. Token balances are not read from the chain. A name in the catalog is not a working transfer.

## Standards that are prepared, not enabled

| Standard         | Network                | Fee asset                 | Status                                                              |
| ---------------- | ---------------------- | ------------------------- | ------------------------------------------------------------------- |
| Native           | The six networks above | The same asset            | Solana local broadcast exists only in the QA lane. It was not used. |
| ERC20            | Ethereum               | ETH                       | Not implemented.                                                    |
| TRC20            | Tron                   | TRX, bandwidth, or energy | Not implemented.                                                    |
| BEP20            | BNB Smart Chain        | BNB                       | Not implemented.                                                    |
| SPL              | Solana                 | SOL                       | Not implemented. Token-2022 is not claimed.                         |
| ERC20-compatible | Polygon                | POL                       | Not implemented.                                                    |

An address that looks like an Ethereum address does not choose among Ethereum, BNB Smart Chain, and Polygon. The selected network has to match.

Buy, sell, swap, bridge, and staking stay preview-only. If a QA broadcast gate is on, `submitEngineQuote` throws before it can sign or broadcast those products.

## Later custom tokens

A future import can take a network and a contract or mint, then read metadata from that network. It must keep unverified tokens visually separate, refuse duplicate symbols as if they were the same asset, and must not send an approval or an arbitrary contract call. That importer is not built.

Additional assets such as LINK, DAI, or WBTC wait until one token standard has passed an acceptance test. No extra blockchain was added.
