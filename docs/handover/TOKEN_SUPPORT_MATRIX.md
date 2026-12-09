# Token support matrix

**Date:** 2026-12-09  
**Status:** read-only balances are implemented for the rows below. Transfers are not enabled. On the disposable QA wallet, SPL and TRC20 rows showed `Not confirmed`. Ethereum, BNB, and Polygon token rows showed `0` for that new wallet. Those zeros are the QA wallet's own reads, not balances of a public reference address. No further Alchemy calls were made.

Sources used for the published identifiers: Tether's supported-protocol list (https://tether.to/en/supported-protocols/) and Circle's developer documentation (https://developers.circle.com/). On 2026-12-09 the Alchemy CLI read metadata for the Ethereum, BNB, and Polygon rows. Those reads confirmed the decimals in this table. Alchemy named the BNB contract "Tether USD" and the bridged Polygon contract symbol `USDCE`. The BNB row stays pegged, and the bridged row stays separate from native Polygon USDC. Solana mint decimals and the Tron TRC20 contract were not read back in this pass. A spot USDT price was `0.99969`, so a stablecoin is not treated as exactly one dollar. Do not treat this table as proof that a balance or a transfer works.

Binance-Peg USDT is a pegged token. It is not Tether-issued USDT. Polygon bridged USDC (`USDC.e`) is not Circle's native Polygon USDC. BSC USDT uses 18 decimals. The other listed USDT and USDC entries use 6. A stablecoin price is not assumed to be one dollar.

| Asset            | Network         | Standard | Identifier                                     | Decimals | Fee asset | Issuer-native | Transfer |
| ---------------- | --------------- | -------- | ---------------------------------------------- | -------- | --------- | ------------- | -------- |
| USDT             | Ethereum        | ERC20    | `0xdAC17F958D2ee523a2206206994597C13D831ec7`   | 6        | ETH       | Yes           | No       |
| USDT             | Tron            | TRC20    | `TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t`           | 6        | TRX       | Yes           | No       |
| Binance-Peg USDT | BNB Smart Chain | BEP20    | `0x55d398326f99059fF775485246999027B3197955`   | 18       | BNB       | No            | No       |
| USDT             | Solana          | SPL      | `Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB` | 6        | SOL       | Yes           | No       |
| USDT             | Polygon         | ERC20    | `0xc2132D05D31c914a87C6611C10748AEb04B58e8F`   | 6        | POL       | Yes           | No       |
| USDC             | Ethereum        | ERC20    | `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48`   | 6        | ETH       | Yes           | No       |
| USDC             | Solana          | SPL      | `EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v` | 6        | SOL       | Yes           | No       |
| USDC             | Polygon         | ERC20    | `0x3c499c542cEF5E3811e1192ce70d8cC03d5c3359`   | 6        | POL       | Yes           | No       |
| USDC.e           | Polygon         | ERC20    | `0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174`   | 6        | POL       | No            | No       |

Native SOL, ETH, TRX, BNB, BTC, and POL remain the only assets the send path can sign. Token sends stay closed until a separate acceptance test for that standard.

On the QA build, native SOL stays on the local validator. Solana USDT and USDC are public mainnet mint reads and are labeled `mainnet read` so they are not treated as local test tokens. Tron USDT is read from `https://api.trongrid.io` for the same reason and gets the same label. Those three rows were `Not confirmed` on the previous APK and have not been rechecked on the phone since the update, because the QA app is waiting at the passcode screen. The Ethereum, BNB, and Polygon token rows that showed `0` were not moved to a different host. Stablecoin unit prices of less than $2 are formatted to six decimal places. A missing price stays unavailable. No new market-data request was added.
