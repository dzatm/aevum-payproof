#!/usr/bin/env node
/**
 * PayProof Agent — verifies an invoice evidence bundle off-chain, then pays
 * it in tUSD8 through the PayProofVault on Aevum testnet, anchoring the
 * bundle's SHA-256 hash on-chain in the same transaction.
 *
 * Commands:
 *   hash <bundle.json>          Print canonical JSON + sha256 evidence hash + invoice id
 *   verify <bundle.json>        Run off-chain checks + on-chain pre-checks (no tx)
 *   pay <bundle.json>           Verify, then execute payWithProof (agent key)
 *   check <bundle.json>         Recompute hash, compare against the on-chain record
 *
 * Env:
 *   RPC_URL      default https://rpc-test.qday.info
 *   VAULT        PayProofVault address (required for verify/pay/check)
 *   AGENT_KEY    agent private key (pay only; testnet-only key)
 *   CHAIN_ID     default 44005
 */
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import {
  createPublicClient,
  createWalletClient,
  http,
  defineChain,
  parseAbi,
  isAddress,
} from 'viem';
import { privateKeyToAccount } from 'viem/accounts';

const RPC_URL = process.env.RPC_URL || 'https://rpc-test.qday.info';
const CHAIN_ID = Number(process.env.CHAIN_ID || 44005);
const VAULT = process.env.VAULT;

const chain = defineChain({
  id: CHAIN_ID,
  name: 'QDay Aevum Testnet',
  nativeCurrency: { name: 'tQDAY', symbol: 'tQDAY', decimals: 18 },
  rpcUrls: { default: { http: [RPC_URL] } },
});

const VAULT_ABI = parseAbi([
  'function payWithProof(bytes32 invoiceId, address payee, uint256 amount, bytes32 evidenceHash)',
  'function verifyPayment(bytes32 invoiceId) view returns (address payee, uint256 amount, bytes32 evidenceHash, uint64 timestamp, bool paid)',
  'function verifyEvidence(bytes32 evidenceHash) view returns (bytes32 invoiceId, bool anchored)',
  'function payeeAllowed(address payee) view returns (bool)',
  'function perPaymentCap() view returns (uint256)',
  'function remainingToday() view returns (uint256)',
  'function paused() view returns (bool)',
  'function token() view returns (address)',
]);
const ERC20_ABI = parseAbi([
  'function balanceOf(address account) view returns (uint256)',
  'function decimals() view returns (uint8)',
]);

/** Canonical JSON: sorted keys, no whitespace — stable across machines. */
export function canonicalize(value) {
  if (value === null || typeof value !== 'object') return JSON.stringify(value);
  if (Array.isArray(value)) return '[' + value.map(canonicalize).join(',') + ']';
  const keys = Object.keys(value).sort();
  return '{' + keys.map((k) => JSON.stringify(k) + ':' + canonicalize(value[k])).join(',') + '}';
}

export function sha256Hex(text) {
  return '0x' + createHash('sha256').update(text, 'utf8').digest('hex');
}

export function loadBundle(path) {
  const bundle = JSON.parse(readFileSync(path, 'utf8'));
  const canonical = canonicalize(bundle);
  return {
    bundle,
    canonical,
    evidenceHash: sha256Hex(canonical),
    invoiceId: sha256Hex('invoice:' + bundle.invoice.number),
  };
}

/** Off-chain rule checks. Returns list of problems (empty = pass). */
export function checkBundle(bundle) {
  const problems = [];
  const inv = bundle.invoice || {};
  if (!inv.number) problems.push('invoice.number missing');
  if (!inv.payee || !isAddress(inv.payee)) problems.push('invoice.payee is not a valid address');
  if (!(Number(inv.amount) > 0)) problems.push('invoice.amount must be > 0');
  if (inv.currency !== 'tUSD8') problems.push('invoice.currency must be tUSD8');
  if (!inv.dueDate) problems.push('invoice.dueDate missing');
  if (!Array.isArray(bundle.evidence) || bundle.evidence.length === 0)
    problems.push('evidence[] must contain at least one item');
  for (const [i, ev] of (bundle.evidence || []).entries()) {
    if (!ev.type || !ev.source || !ev.date) problems.push(`evidence[${i}] needs type, source, date`);
  }
  if (!bundle.checks || bundle.checks.amountMatchesEvidence !== true)
    problems.push('checks.amountMatchesEvidence must be true');
  if (!bundle.checks || bundle.checks.payeeMatchesEvidence !== true)
    problems.push('checks.payeeMatchesEvidence must be true');
  return problems;
}

function publicClient() {
  return createPublicClient({ chain, transport: http(RPC_URL) });
}

function requireVault() {
  if (!VAULT || !isAddress(VAULT)) throw new Error('Set VAULT env to the PayProofVault address');
  return VAULT;
}

/** On-chain pre-checks mirroring the vault's rules. Returns problems list. */
async function checkOnChain(bundle, invoiceId) {
  const client = publicClient();
  const vault = requireVault();
  const problems = [];
  const amount = BigInt(Math.round(Number(bundle.invoice.amount) * 1e6));
  const [allowed, cap, remaining, paused, record, tokenAddr] = await Promise.all([
    client.readContract({ address: vault, abi: VAULT_ABI, functionName: 'payeeAllowed', args: [bundle.invoice.payee] }),
    client.readContract({ address: vault, abi: VAULT_ABI, functionName: 'perPaymentCap' }),
    client.readContract({ address: vault, abi: VAULT_ABI, functionName: 'remainingToday' }),
    client.readContract({ address: vault, abi: VAULT_ABI, functionName: 'paused' }),
    client.readContract({ address: vault, abi: VAULT_ABI, functionName: 'verifyPayment', args: [invoiceId] }),
    client.readContract({ address: vault, abi: VAULT_ABI, functionName: 'token' }),
  ]);
  const vaultBalance = await client.readContract({
    address: tokenAddr, abi: ERC20_ABI, functionName: 'balanceOf', args: [vault],
  });
  if (!allowed) problems.push('payee is not on the vault allowlist');
  if (amount > cap) problems.push(`amount ${amount} exceeds per-payment cap ${cap}`);
  if (amount > remaining) problems.push(`amount ${amount} exceeds remaining daily budget ${remaining}`);
  if (paused) problems.push('vault is paused');
  if (record[4]) problems.push('invoice already paid on-chain');
  if (amount > vaultBalance) problems.push(`vault balance ${vaultBalance} < amount ${amount}`);
  return problems;
}

async function main() {
  const [cmd, file] = process.argv.slice(2);
  if (!cmd || !file) {
    console.error('Usage: payproof.mjs <hash|verify|pay|check> <bundle.json>');
    process.exit(1);
  }
  const { bundle, canonical, evidenceHash, invoiceId } = loadBundle(file);

  if (cmd === 'hash') {
    console.log(JSON.stringify({ canonical, evidenceHash, invoiceId }, null, 2));
    return;
  }

  if (cmd === 'verify') {
    const off = checkBundle(bundle);
    const on = off.length === 0 ? await checkOnChain(bundle, invoiceId) : [];
    const problems = [...off, ...on];
    console.log(JSON.stringify({
      verdict: problems.length === 0 ? 'PASS — safe to pay' : 'FAIL',
      problems, evidenceHash, invoiceId,
      payee: bundle.invoice.payee, amount: bundle.invoice.amount,
    }, null, 2));
    process.exit(problems.length === 0 ? 0 : 2);
  }

  if (cmd === 'pay') {
    const problems = [...checkBundle(bundle), ...(await checkOnChain(bundle, invoiceId))];
    if (problems.length) {
      console.error('Refusing to pay:\n- ' + problems.join('\n- '));
      process.exit(2);
    }
    if (!process.env.AGENT_KEY) throw new Error('Set AGENT_KEY env (testnet-only agent key)');
    const account = privateKeyToAccount(process.env.AGENT_KEY);
    const wallet = createWalletClient({ account, chain, transport: http(RPC_URL) });
    const amount = BigInt(Math.round(Number(bundle.invoice.amount) * 1e6));
    const txHash = await wallet.writeContract({
      address: requireVault(), abi: VAULT_ABI, functionName: 'payWithProof',
      args: [invoiceId, bundle.invoice.payee, amount, evidenceHash],
      type: 'legacy',
    });
    console.log(JSON.stringify({ txHash, evidenceHash, invoiceId, amount: amount.toString() }, null, 2));
    const receipt = await publicClient().waitForTransactionReceipt({ hash: txHash });
    console.log(JSON.stringify({ status: receipt.status, blockNumber: receipt.blockNumber.toString(), gasUsed: receipt.gasUsed.toString() }, null, 2));
    return;
  }

  if (cmd === 'check') {
    const client = publicClient();
    const record = await client.readContract({
      address: requireVault(), abi: VAULT_ABI, functionName: 'verifyPayment', args: [invoiceId],
    });
    const [payee, amount, onChainHash, timestamp, paid] = record;
    const match = paid && onChainHash.toLowerCase() === evidenceHash.toLowerCase();
    console.log(JSON.stringify({
      invoiceId, localEvidenceHash: evidenceHash, onChainEvidenceHash: onChainHash,
      paid, payee, amount: amount.toString(),
      timestamp: Number(timestamp), verdict: match ? 'MATCH — payment proven' : 'NO MATCH',
    }, null, 2));
    process.exit(match ? 0 : 2);
  }

  console.error('Unknown command: ' + cmd);
  process.exit(1);
}

main().catch((e) => { console.error(e.shortMessage || e.message); process.exit(1); });
