# Alchemy integration audit

**Date:** 2026-12-09  
**Checkout:** `E:\AuvoraPortable\QA\hotfix-audit-enum`  
**Branch:** `development/v36`  
**Dashboard:** not opened in a browser. Official Agent Skills were already installed and were not reinstalled. The hosted MCP server remains configured, and its callback was not retried. Account access for this pass is the official CLI device sign-in. No new Alchemy account, application, or API key was created. Billing was not changed. No API key, password, device code, or token is recorded here.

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

## Agent Skills and MCP

`npx skills add alchemyplatform/skills --yes` installed the official skills into `.agents/skills` from commit `add94e5059c39edc9917bb5a4585cc1a1cefeed2`: `alchemy-api`, `alchemy-mcp`, `alchemy-cli`, `agentic-gateway`, `allium`, and `opensea`. The wallet and x402 path in `agentic-gateway` is not in use. No agent wallet was created and no USDC was purchased. `@alchemy/cli` 0.22.0 was already installed at the existing npm prefix `C:\Users\kwasi\AppData\Roaming\npm`. The npm cache is `D:\AuvoraDevCache\npm-cache`. It was not installed again. `alchemy team` is not a command in this version.

The first MCP entry used Alchemy's documented `streamable-http` URL, `https://mcp.alchemy.com/mcp`. Cursor registered the server and opened `https://auth.alchemy.com/oauth/authorize`. The page returned `invalid_request` / `redirect_uri not allowed` before any Alchemy login form. That means Alchemy's OAuth client rejected the callback Cursor sent. The project JSON was not the cause. The same URL and transport are what Alchemy documents for Cursor.

Cursor's desktop sign-in can send a `cursor://` callback or `http://localhost:8787/callback`, while its cloud sign-in uses `https://www.cursor.com/agents/mcp/oauth/callback`. A standards-compliant server rejects the authorize step when the callback it receives was not one it stored. This session did not retry that same authorize link.

The project file `.cursor/mcp.json` and the user file `C:\Users\kwasi\.cursor\mcp.json` now match the official Cursor Alchemy plugin:

```json
{
  "mcpServers": {
    "alchemy": {
      "type": "http",
      "url": "https://mcp.alchemy.com/mcp",
      "placement": "server"
    }
  }
}
```

`placement: server` asks Grok to use the hosted callback instead of the desktop loopback. No other MCP server was removed. The file contains no credential.

Do not click the rejected MCP link again. If a later session tries MCP, use Cursor Settings, then MCP, reload Alchemy, and click Connect once. If the page still says `redirect_uri not allowed`, stop.

## CLI device sign-in

`alchemy auth status` first reported an expired session. `alchemy auth login --device-code` completed with `authenticated: true`. The saved session expires `2027-03-09T19:18:19.170Z`. The CLI stored that session in its own user config, outside this repository. `--reveal` was not used.

The account has two applications:

| Application            | Created    | Network records | Used for this check                     |
| ---------------------- | ---------- | --------------- | --------------------------------------- |
| Auvora Wallet          | 2026-08-02 | 22              | Yes. Selected as the local CLI default. |
| kwasi joel's First App | 2026-07-26 | 148             | No. Left unchanged.                     |

No team name was returned, because this CLI has no team command.

### Auvora Wallet networks

The six chains in the repository are enabled, with these extra endpoints on the same chains:

- Bitcoin: mainnet, signet, testnet, and testnet4.
- Ethereum: mainnet, Sepolia, Hoodi, plus the mainnet, Sepolia, and Hoodi beacon endpoints.
- Polygon: mainnet and Amoy.
- BNB Smart Chain: mainnet and testnet.
- Solana: mainnet and devnet.
- Tron: mainnet and testnet.

Two further chain families are enabled on this same application. They are not in `ALCHEMY_SUPPORTED_CHAINS`:

- Base mainnet and Base Sepolia.
- opBNB mainnet and opBNB testnet.

Those are the additional networks on the Auvora application. Base is one, and opBNB is another. This audit does not collapse them into a single guessed seventh cryptocurrency. Beacon endpoints and testnets are not extra cryptocurrencies.

Address, origin, and IP allowlists are empty. The application lists these products: node API, token API, transfers API, prices API, trace API, debug API, transaction receipts API, webhooks, smart websockets, block timestamp API, gRPC, bundler API, gas-manager API, and embedded accounts. No gas policy was created or changed. Gas sponsorship was not turned on.

The usage summary does not include the plan name or the included monthly compute-unit allowance, so the remaining allowance cannot be calculated. Before the read-only checks the December 2026 period showed 0 compute units and $0.00. After those checks it showed 200 compute units and $0.00. No plan was upgraded and no compute units were purchased.

### Read-only checks

These calls used the selected Auvora Wallet application. Nothing was broadcast.

| Check                                                                                         | Result                                                                                                                                                       |
| --------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Ethereum `eth_chainId`                                                                        | `0x1`                                                                                                                                                        |
| Ethereum latest block                                                                         | `0x195cd80`                                                                                                                                                  |
| Ethereum gas price                                                                            | A live hex price was returned.                                                                                                                               |
| Ethereum balance of the public reference address `0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045` | A live wei balance was returned.                                                                                                                             |
| Polygon `eth_chainId`                                                                         | `0x89` (137)                                                                                                                                                 |
| BNB Smart Chain `eth_chainId`                                                                 | `0x38` (56)                                                                                                                                                  |
| Tron endpoint `eth_chainId`                                                                   | `0x2b6653dc`, which is the Tron mainnet chain id 728126428. This identifies the endpoint. It is not a TRC20 balance.                                         |
| Bitcoin `eth_chainId`                                                                         | Rejected. `eth_chainId` is not available on Bitcoin mainnet. The CLI has no Bitcoin command group.                                                           |
| Solana `getVersion`                                                                           | `4.5.0-rc.1`                                                                                                                                                 |
| Solana `getGenesisHash`                                                                       | `5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d`, the public mainnet genesis.                                                                                  |
| Spot price by symbol                                                                          | USDT was `0.99969` USD at `2026-12-09T19:24:43.947Z`. USDC was in the same response. Its number was truncated in the local summary and is not repeated here. |

Token metadata from Alchemy, matched to the recorded contracts:

| Contract                                     | Network         | Name returned    | Symbol | Decimals |
| -------------------------------------------- | --------------- | ---------------- | ------ | -------- |
| `0xdAC17F958D2ee523a2206206994597C13D831ec7` | Ethereum        | Tether USDt      | USDT   | 6        |
| `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48` | Ethereum        | USDC             | USDC   | 6        |
| `0x55d398326f99059fF775485246999027B3197955` | BNB Smart Chain | Tether USD       | USDT   | 18       |
| `0xc2132D05D31c914a87C6611C10748AEb04B58e8F` | Polygon         | Tether USDt      | USDT   | 6        |
| `0x3c499c542cEF5E3811e1192ce70d8cC03d5c3359` | Polygon         | USDC             | USDC   | 6        |
| `0x2791Bca1f2de4661ED88A30C99A7a9449Aa84174` | Polygon         | USD Coin Bridged | USDCE  | 6        |

The BNB contract remains the pegged USDT entry. Alchemy's display name does not make it the Ethereum Tether contract. The bridged Polygon contract's on-chain symbol from Alchemy is `USDCE`, not `USDC`.

Solana mint-supply calls were not completed. The local shell quoting failed before Alchemy returned a result, and they were not retried. TRC20 `balanceOf`, token balance lists, transfer history, transaction receipts, and historical price series were not requested. The CLI can express those EVM and Solana calls. Tron token reads and Bitcoin reads still need chain-specific methods, not `eth_chainId`.

The phone and the Railway services were not given this CLI session. The key stays out of the mobile binaries. The included allowance was still not returned after this account read, so later implementation did not make more Alchemy requests. ERC-20 and BEP-20 `balanceOf` in the mobile adapter uses the existing public RPC list and checks the chain id before trusting a balance. Tron and Solana token balances stay unavailable until a chain-specific read succeeds. Base and opBNB stay off the customer asset list.

## Classification

| Item                           | Classification                                                                                                |
| ------------------------------ | ------------------------------------------------------------------------------------------------------------- |
| Six repository chains          | Enabled on the Auvora Wallet application, including the listed mainnet and testnet endpoints.                 |
| Additional account networks    | Base and opBNB are also enabled on that application. They are not wired in the repository.                    |
| Mobile Alchemy prices          | Missing configuration unless a dart-define is supplied. The installed binaries do not contain a key.          |
| Token API and prices API       | Enabled on the Auvora application. EVM metadata and a spot price were read. The phone does not call them.     |
| Railway-hosted Alchemy RPC     | Blocked because Railway is unpaid and offline.                                                                |
| Billing or extra compute units | Not changed. Usage after the checks was 200 compute units and $0.00. The included allowance was not returned. |

## Cost and failover

Do not upgrade the Alchemy plan or buy compute units. When a key is later available on the server, keep it there. Cache repeated reads, avoid polling while a screen is idle, and treat HTTP 429, authentication failure, and timeouts as provider failures. A failed balance read must stay unavailable. It must not become a confirmed zero. A failed price read must not be replaced with a fabricated price. Failover must not change the selected network.

Alchemy can remain a server-side RPC and an optional price failover. It does not replace CoinGecko or CoinCap, and it is not required for local wallet recovery.
