# Alchemy integration audit

**Date:** 2026-12-09  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`  
**Dashboard:** not opened. This session has no Alchemy connection. No new Alchemy account, application, or API key was created. Billing was not changed.

## What the source connects

The blockchain service can build Alchemy RPC URLs for six networks when `ALCHEMY_API_KEY` or a per-chain URL is set:

1. Ethereum
2. Polygon
3. BNB Smart Chain
4. Solana
5. Tron
6. Bitcoin

That list is `ALCHEMY_SUPPORTED_CHAINS` in `services/blockchain/src/infrastructure/providers/alchemy/alchemy-rpc.config.ts`. Polygon is the sixth network, not an extra one. No seventh Alchemy network is named in that configuration.

The mobile price provider also knows the symbols BTC, ETH, SOL, BNB, TRX, POL, AVAX, USDC, and USDT. AVAX, USDC, and USDT are price symbols. They are not additional Alchemy networks. The asset registry still has preview entries for USDC, USDT, and AVAX with placeholder contract values such as `preview-usdt`. Those placeholders are not verified contracts and are not sendable.

## Where Alchemy is used

| Function                                                    | Where                                                         | Status from this checkout                                                                     |
| ----------------------------------------------------------- | ------------------------------------------------------------- | --------------------------------------------------------------------------------------------- |
| EVM, Solana, Tron, and Bitcoin RPC                          | `services/blockchain` Alchemy providers                       | Configured in source. Not called. Railway, which would hold the server key, is offline.       |
| Native balances, fees, history, and broadcast on the server | Those same providers                                          | Code exists. No live request was made.                                                        |
| Token metadata and token balances                           | Not found as a working Alchemy Token API client               | Missing. The phone does not read token balances from Alchemy.                                 |
| Prices                                                      | `AlchemyPricesMarketDataProvider` after CoinGecko and CoinCap | The provider returns immediately when the dart-define key is empty. It is not a chart source. |
| Historical charts                                           | CoinGecko and CoinCap paths                                   | Alchemy is not the chart provider.                                                            |
| NFT style provider                                          | `services/nft` `AlchemyNftStyleProvider`                      | Simulator-style code. Not evidence of a live NFT API.                                         |
| Health                                                      | Blockchain health reports `alchemyConfigured` as a boolean    | A true value would only mean a URL could be built. It was not observed on a running server.   |

The phone keeps using public RPC endpoints and CoinGecko, then CoinCap, then the Alchemy price provider, then seeded prices. Seeded prices stay marked stale. The phone is not pointed at the Nest market-data service. `https://api.auvorawallet.com` was not changed.

Wallet creation, import, and local key storage do not call Alchemy.

## Account access

No `.env`, `.env.local`, `.env.production`, or mobile `.env` is present in this checkout. The example files contain empty or `<secret>` placeholders. Tracked Alchemy URLs in tests use fixtures such as `test-key-123` and `super-secret`. Observability tests use `alch_demo_key_123456789`. Those are not live credentials.

The installed v37 APK and the installed QA APK both contain the public host string `g.alchemy.com`. Neither file contains a `/v2/` or `/prices/v1/` URL with a 16-character or longer key segment. The production key was not found baked into those binaries.

No read-only Alchemy call was made. A call needs the existing key, and putting that key into this chat or into the mobile binary is not acceptable. There is no Alchemy MCP server in this Cursor session.

To inspect the existing dashboard, sign in at https://dashboard.alchemy.com/ in a browser you control. Do not paste the password, API key, or authentication code here. After sign-in, the useful read-only facts are the application name, the enabled networks, the plan, and the remaining included usage. This audit cannot confirm those from source alone.

## Classification

| Item                           | Classification                                                                                       |
| ------------------------------ | ---------------------------------------------------------------------------------------------------- |
| Six server RPC networks        | Configured in source. Not tested against the account.                                                |
| Seventh network                | Not found. Not invented.                                                                             |
| Mobile Alchemy prices          | Missing configuration unless a dart-define is supplied. The installed binaries do not contain a key. |
| Token API and Portfolio API    | Missing configuration.                                                                               |
| Railway-hosted Alchemy RPC     | Blocked because Railway is unpaid and offline.                                                       |
| Billing or extra compute units | Not changed. No upgrade is authorized.                                                               |

## Cost and failover

Do not upgrade the Alchemy plan or buy compute units. When a key is later available on the server, keep it there. Cache repeated reads, avoid polling while a screen is idle, and treat HTTP 429, authentication failure, and timeouts as provider failures. A failed balance read must stay unavailable. It must not become a confirmed zero. A failed price read must not be replaced with a fabricated price. Failover must not change the selected network.

Alchemy can remain a server-side RPC and an optional price failover. It does not replace CoinGecko or CoinCap, and it is not required for local wallet recovery.
