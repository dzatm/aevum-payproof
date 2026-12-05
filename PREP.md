# Aevum Builder Challenge #1 — PREP (researched 2026-12-06)

## Hackathon facts (verified from qday.io/builder-challenge + starter-kit docs)
- Submit at: https://dorahacks.io/hackathon/qday (organizer QDay / PQA Labs)
- Prize pool $1,500 USDT: 1st $800 / 2nd $500 / 3rd $200. Top 5 present live Demo Day 15 Dec 06:00 UTC.
- Build window: 16 Nov – 11 Dec 2026. **Submissions close 11 Dec 2026 08:00 UTC = 15:00 WIB.**
- Judging 12–14 Dec. Judging areas: UX/presentation 15, demo 10, docs 10, innovation 20, technical quality + platform integration 15, real-world utility 15, safety/trust/controls 15.
- Solo OK. Free. All settlement/tx traffic MUST be on Aevum Testnet. Core building during build window; boilerplate/libs allowed with license credit.
- Submission package: public GitHub repo (MIT/Apache), Aevum integration evidence (contract addresses + explorer links + exact commit + tx hashes), live deployment/demo, documentation, demo video (DoraHacks requires GitHub link + Demo Video).

## Tracks
Invoice Payments · Payroll and Vesting · Crowdfunding · Confirmation of Payee · Decentralized Payments · Digital Ownership · **Native AI Assistants** · Other business payment tools.
→ Our entry: **Native AI Assistants** (AI payment agent with verifiable evidence) — also fits Invoice Payments.

## Network (verified live from this VM 2026-12-06)
- QDay Aevum Testnet, chain ID **44005** (0xabe5)
- RPC: https://rpc-test.qday.info (HTTPS only, no WS; eth_getLogs max 1,000 blocks)
- Explorer: https://explorer-test.qday.info (contract verification NOT working yet — share addresses + commit)
- Gas token tQDAY (18 dec, ~1 gwei). EVM version: **Shanghai** (no Cancun opcodes — set evm_version="shanghai"; anvil needs --hardfork shanghai)
- Legacy (type 0) transactions used by QDay tooling
- tUSD8: `0x456569838f1d43009A91ebA4263147Afd7233483`, 6 decimals, USDC-style (EIP-2612 permit, EIP-3009, EIP-712 domain name "tUSD8" version "2")
- Multicall3: 0xcA11bde05977b3631167028862bE2a173976CA11
- Faucet contract: 0xE5074CBbd046AFb491EB8692abD6cF7ECCC6dEE5 (source not verified on explorer)

## Faucet — BLOCKER for autonomous deploy
- Web faucet (faucet.qday.info): 5 tQDAY/24h, BUT requires recipient to hold ~0.0001 ETH / 1 USDT / 1 USDC on Ethereum **mainnet** + Turnstile bot check. A fresh testnet-only wallet fails by design.
- **Discord faucet (recommended for participants):** join QDay Discord → #verify react ✅ → `/faucet` with address → **1 tQDAY + 5 tUSD8**, once per Discord account + once per address, NO mainnet check. Needs Aa's Discord account (dzatm) — parent/Aa step.
- Fresh testnet-only wallet for this entry: `0xe988C8C30FA840161D79b215Eba91cA552B2B479` (key ~/workspace/user/aevum-testnet/private-key.txt, mode 600).
- Plan: build + test everything locally (anvil Shanghai + MockUSD8, plus fork tests against real tUSD8 via RPC fork), one-command deploy script ready; once Aa claims Discord faucet for the address above, deploy + run live payment + anchor in minutes.

## Starter kit
- Docs: https://aevum-starter-kit.vercel.app/docs · Repo: github.com/qday-io/aevum-starter-kit (MIT)
- We write our own contracts fresh (no code copied); network facts above are from official docs.

## Our entry: "PayProof Agent"
AI payment agent that (1) verifies an invoice/claim bundle off-chain (canonical JSON hash + rule checks), (2) executes the tUSD8 payment on Aevum testnet through a capped, allowlisted agent vault, (3) anchors the evidence-bundle hash on-chain in the same flow, (4) anyone can re-verify: recompute hash → check anchor + payment on-chain.
Safety/controls (15 pts judging area): per-payment cap, daily cap, payee allowlist, owner pause, agent-key separation, no custody beyond vault balance.
