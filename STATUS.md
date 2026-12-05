# STATUS — HackDzatai — PayProof Agent (Aevum Builder Challenge #1)

Updated: 2026-12-06 ~02:25 WIB

## Done
- Research: hackathon facts, network (chain 44005, RPC https://rpc-test.qday.info, tUSD8 0x456569838f1d43009A91ebA4263147Afd7233483, Shanghai EVM, legacy txs), judging areas, tracks → PREP.md
- Contracts: `src/PayProofVault.sol` + `src/MockUSD8.sol` (fresh code, MIT)
- Tests: **12/12 Foundry tests pass** (forge test)
- Agent CLI: `agent/payproof.mjs` (hash/verify/pay/check, viem)
- Web verifier: `web/index.html` (real selectors 0x48e68950 / 0x9136d41e)
- Local end-to-end proven on anvil (Shanghai): deploy → allowlist → hash → verify PASS → pay (tx 0xd461671da94974e9607038a813f080a27eac2471903b806f855b0836ef5adb20, local chain) → check MATCH → tamper NO MATCH → payee balance 2.5 mock tUSD8
- Aevum testnet sanity: RPC live (chain 0xabe5), tUSD8 decimals=6 symbol="tUSD8" verified via cast
- Demo video: `demo-video.mp4` (82s, 1920×1080, H.264 30fps, faceless, captioned) + public Drive: https://drive.google.com/file/d/1xYYsx-XXqDlvC_vMhm54kzdBdqG3Enid/view?usp=drivesdk
- GitHub public: https://github.com/dzatm/aevum-payproof (commits 5c884fa, 114bf90, + brand spelling; no .env/keys — verified; forge-std vendored)
- Fresh testnet-only wallet: `0xe988C8C30FA840161D79b215Eba91cA552B2B479` (key ~/workspace/user/aevum-testnet/private-key.txt mode 600)

## Blocked — needs Aa/parent
1. **Faucet:** web faucet requires Ethereum-mainnet balance (~0.0001 ETH/1 USDT/1 USDC) + Turnstile — fresh testnet wallet cannot claim. **Discord faucet is the path:** Aa (Discord dzatm) joins QDay Discord → #verify ✅ → `/faucet` with `0xe988C8C30FA840161D79b215Eba91cA552B2B479` → 1 tQDAY + 5 tUSD8. Wallet balance on Aevum currently 0.
2. **Deploy to Aevum testnet** — one command once funded (see SUBMISSION-DRAFT.md checklist). Then: fund vault ~3 tUSD8, allowlist a payee, run one live pay + check, record tx hashes in README.
3. **BUIDL submission on DoraHacks** — needs live browser sign-in as dzatm (parent). Paste-ready text in SUBMISSION-DRAFT.md. Deadline **11 Dec 2026 15:00 WIB**.

## Honesty notes
- Local tx hashes above are from anvil (chain 31337), NOT Aevum testnet — labeled as such everywhere.
- README carries a status note explaining the faucet blocker; no fake on-chain claims.
