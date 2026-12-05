# Hackdzatai — PayProof Agent

**AI stablecoin payments with verifiable evidence — built for the Aevum Builder Challenge #1 (QDay).**

An AI payment agent that verifies an invoice evidence bundle off-chain, pays it in **tUSD8** through a capped, allowlisted vault on **Aevum Testnet (chain 44005)**, and anchors the bundle's SHA-256 hash on-chain in the same transaction. Anyone can later recompute the hash and prove exactly what was paid, to whom, and on the basis of which evidence.

## Why

AI agents can already move stablecoins. What they can't do today is *prove* what they verified before the money moved. PayProof closes that gap: every payment carries its evidence hash on-chain, and the vault enforces hard owner-set controls (payee allowlist, per-payment cap, rolling daily cap, one payment per invoice, pause switch) so the agent is useful without being trusted blindly.

## How it works

1. **Bundle** — an invoice + evidence items + verification checks as one JSON document (`examples/invoice-bundle.json`).
2. **Verify** — the agent canonicalizes the JSON (sorted keys), hashes it with SHA-256, runs rule checks (fields, amount > 0, currency, evidence present, amount/payee match the evidence), and mirrors the vault's on-chain pre-checks (allowlist, caps, pause, not already paid, vault funded).
3. **Pay** — `PayProofVault.payWithProof(invoiceId, payee, amount, evidenceHash)` transfers tUSD8 to the payee and anchors the evidence hash, emitting `PaymentExecuted` + `EvidenceAnchored`.
4. **Prove** — anyone recomputes the bundle hash and calls `verifyPayment` / `verifyEvidence` (CLI `check` command or the web verifier in `web/`). Any edit to the bundle breaks the match — tamper-evident by construction.

## Components

| Piece | Path | Notes |
|---|---|---|
| Vault contract | `src/PayProofVault.sol` | Solidity 0.8.24, Shanghai EVM (Aevum), owner/agent split |
| Mock token | `src/MockUSD8.sol` | Local tests only — real tUSD8 already deployed |
| Tests | `test/PayProofVault.t.sol` | 12 Foundry tests: happy path, caps, rollover, replay, pause, roles |
| Deploy script | `script/Deploy.s.sol` | Aevum testnet (real tUSD8) or local (`MOCK=1`) |
| Agent CLI | `agent/payproof.mjs` | Node + viem: `hash` / `verify` / `pay` / `check` |
| Web verifier | `web/index.html` | Static page; recomputes SHA-256 in-browser, reads Aevum RPC |
| Example bundle | `examples/invoice-bundle.json` | Sample invoice + evidence + checks |

## Network facts (Aevum Testnet)

- Chain ID `44005`, RPC `https://rpc-test.qday.info`, explorer `https://explorer-test.qday.info`
- Gas token tQDAY; EVM version **Shanghai**; legacy (type 0) transactions
- tUSD8: `0x456569838f1d43009A91ebA4263147Afd7233483` (6 decimals)

## Run it locally (5 minutes, no funds)

```bash
export PATH="$HOME/.foundry/bin:$PATH"
forge test                                   # 12/12
npm install
anvil --hardfork shanghai --port 8555 &
# anvil account 0 is a public test key — local only, never use on testnet
MOCK=1 PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
  forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8555 --broadcast
```

Then allowlist a payee, point the CLI at the vault, and run the flow:

```bash
export RPC_URL=http://127.0.0.1:8555 CHAIN_ID=31337 VAULT=<vault address>
node agent/payproof.mjs hash   examples/invoice-bundle.json
node agent/payproof.mjs verify examples/invoice-bundle.json
AGENT_KEY=<agent test key> node agent/payproof.mjs pay examples/invoice-bundle.json
node agent/payproof.mjs check  examples/invoice-bundle.json   # → MATCH
```

## Deploy to Aevum Testnet

1. Fund a fresh testnet-only wallet via the QDay Discord faucet (`/faucet` → 1 tQDAY + 5 tUSD8). The web faucet requires an Ethereum-mainnet balance, so the Discord route is the one that works for fresh wallets.
2. Deploy (owner = deployer key; `AGENT` defaults to deployer — use a separate agent key in real use):

```bash
PRIVATE_KEY=<testnet-only key> forge script script/Deploy.s.sol \
  --rpc-url https://rpc-test.qday.info --broadcast --legacy
```

3. Fund the vault with tUSD8 (plain ERC-20 transfer), allowlist payees with `setPayeeAllowed`, set caps if needed.
4. Run the agent with `RPC_URL=https://rpc-test.qday.info CHAIN_ID=44005 VAULT=<address>`.

> **Status note (honest):** the full flow is proven end-to-end locally (anvil, Shanghai hardfork, mock tUSD8) and all 12 contract tests pass. The Aevum testnet deployment is one command away and waits only on the Discord faucet claim for the project's fresh testnet wallet (the web faucet's mainnet-balance check blocks fresh wallets by design). Contract addresses + tx hashes will be added here the moment the deploy lands. Explorer contract verification is not available on Aevum yet (per QDay docs), so this repo + the exact commit serve as the source reference.

## Demo

`demo-video.mp4` — 82s faceless walkthrough: hash → verify → pay → prove → tamper test, with real outputs from the local run.

## License

MIT. Network facts from the official Aevum starter-kit docs (MIT). All project code written fresh during the build window (16 Nov – 11 Dec 2026).

## Team

Hackdzatai (dzatm, solo) — Telegram @dzatmax · Discord dzatm
