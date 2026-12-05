# SUBMISSION DRAFT — Aevum Builder Challenge #1 (DoraHacks)

Submit at: https://dorahacks.io/hackathon/qday → Submit Build (account dzatm, team **HackDzatai**)
Deadline: **11 Dec 2026 08:00 UTC = 15:00 WIB**

## Build name
HackDzatai — PayProof Agent

## Tagline / brief description
An AI payment agent that verifies invoice evidence bundles off-chain, pays them in tUSD8 through a capped, allowlisted vault on Aevum Testnet, and anchors the evidence hash on-chain — so every agent payment is provable by anyone.

## Description (paste-ready)
PayProof Agent is an AI stablecoin payment agent with verifiable evidence, built for Aevum Testnet (QDay).

**Problem:** AI agents can move stablecoins, but nobody can prove what an agent verified before the money moved — which invoice, which evidence, whether amount and payee matched.

**Solution — one flow, end to end:**
1. **Bundle** — invoice + evidence items + verification checks as one JSON document.
2. **Verify** — the agent canonicalizes the JSON, hashes it (SHA-256), runs rule checks, and mirrors the vault's on-chain pre-checks (payee allowlist, caps, pause, not already paid, vault funded).
3. **Pay** — `PayProofVault.payWithProof(invoiceId, payee, amount, evidenceHash)` pays tUSD8 to the payee and anchors the evidence hash in the same transaction.
4. **Prove** — anyone recomputes the bundle hash and checks the vault (`verifyPayment` / `verifyEvidence`, CLI or web verifier). Any edit to the bundle breaks the match.

**Safety & controls (owner-set, contract-enforced):** payee allowlist, per-payment cap, rolling daily cap, one payment per invoice id (replay-proof), pause switch, separate agent key, owner withdraw.

**Tech:** Solidity 0.8.24 (Shanghai EVM) + Foundry (12/12 tests), agent CLI in Node/viem, static web verifier. tUSD8 (6 decimals) on Aevum Testnet chain 44005.

**Status:** full flow proven end-to-end locally (anvil Shanghai + mock tUSD8): hash → verify PASS → pay tx success → check MATCH → tamper test NO MATCH. Aevum testnet deployment is scripted and ready; it waits only on the Discord faucet claim for the project's fresh testnet wallet (web faucet requires an Ethereum-mainnet balance). Contract addresses + tx hashes will be added to the repo README as soon as the deploy lands.

## Links
- GitHub: https://github.com/dzatm/aevum-payproof
- Demo video: https://drive.google.com/file/d/1xYYsx-XXqDlvC_vMhm54kzdBdqG3Enid/view?usp=drivesdk
- Track: Native AI Assistants
- Team: HackDzatai (dzatm, solo) — Telegram @dzatmax · Discord dzatm

## After faucet claim (deploy checklist)
1. Aa claims QDay Discord `/faucet` for `0xe988C8C30FA840161D79b215Eba91cA552B2B479` → 1 tQDAY + 5 tUSD8.
2. `PRIVATE_KEY=$(cat ~/workspace/user/aevum-testnet/private-key.txt) forge script script/Deploy.s.sol --rpc-url https://rpc-test.qday.info --broadcast --legacy`
3. Transfer ~3 tUSD8 to the vault; `setPayeeAllowed(demoPayee, true)`.
4. Run agent: `RPC_URL=https://rpc-test.qday.info CHAIN_ID=44005 VAULT=<addr> AGENT_KEY=... node agent/payproof.mjs pay <bundle>`; then `check`.
5. Add vault address + tx hashes to README + this draft, push, then submit BUIDL.
