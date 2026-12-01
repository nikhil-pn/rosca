/**
 * Everything a visitor does on chain, signed in their browser with keys that never leave it.
 *
 * Native lane (key registration, EVM windows) goes through `/api/rest`. EVM calls go straight to the
 * testnet JSON-RPC. Each EVM call runs inside a window opened with the visitor's ML-DSA-87 key.
 */
import {
  buildRegisterPqcKeyMsg,
  fetchPqcStatus,
  isRegisteredPqcKey,
  openEvmWindowMsg,
  pqcSign,
  signProofOfPossession,
  type UnifiedAccount,
} from "@qorechain/sdk";
import { evmWindowCost, evmWindowStatus } from "@qorechain/evm";
import {
  bytesToHex,
  createPublicClient,
  createWalletClient,
  defineChain,
  hexToBytes,
  http,
  maxUint256,
  type Abi,
  type Address,
  type Hex,
} from "viem";
import { generatePrivateKey, privateKeyToAccount } from "viem/accounts";
import { fromHex, toBech32 } from "@cosmjs/encoding";
import { circleAbi, factoryAbi } from "./abi.ts";
import { NET, balances, broadcastAs, convertCoinMsg } from "./qore.ts";

export const REST = (typeof location !== "undefined" ? location.origin : "") + "/api/rest";
const UNIT = 10n ** BigInt(NET.fusdDecimals);

const chain = defineChain({
  id: NET.evmChainId,
  name: "QoreChain Testnet",
  nativeCurrency: { name: "QOR", symbol: "QOR", decimals: 18 },
  rpcUrls: { default: { http: [NET.evmRpc] } },
});
export const pub = createPublicClient({ chain, transport: http(NET.evmRpc) });

const ERC20 = [
  { type: "function", name: "balanceOf", stateMutability: "view", inputs: [{ name: "a", type: "address" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "allowance", stateMutability: "view", inputs: [{ name: "o", type: "address" }, { name: "s", type: "address" }], outputs: [{ type: "uint256" }] },
  { type: "function", name: "approve", stateMutability: "nonpayable", inputs: [{ name: "s", type: "address" }, { name: "a", type: "uint256" }], outputs: [{ type: "bool" }] },
  { type: "function", name: "transfer", stateMutability: "nonpayable", inputs: [{ name: "to", type: "address" }, { name: "v", type: "uint256" }], outputs: [{ type: "bool" }] },
] as const;

// ---------------------------------------------------------------- reads

export const read = <T>(circle: Address, functionName: string, args: readonly unknown[] = []) =>
  pub.readContract({ address: circle, abi: circleAbi as Abi, functionName, args }) as Promise<T>;

export async function fusdBalance(addr: Address): Promise<bigint> {
  return (await pub.readContract({ address: NET.fusd, abi: ERC20, functionName: "balanceOf", args: [addr] })) as bigint;
}

export const qorBalance = (addr: Address) => pub.getBalance({ address: addr });

export async function pqcRegistered(acc: UnifiedAccount): Promise<boolean> {
  const s = await fetchPqcStatus({ rest: REST, address: acc.cosmos });
  return Boolean(s.registered && isRegisteredPqcKey(s, acc.pqc.publicKey));
}

export interface RoundView {
  start: bigint;
  bidEnd: bigint;
  closedAt: bigint;
  bestBidder: Address;
  bestDiscount: bigint;
  collected: bigint;
  winner: Address;
  discount: bigint;
  approvals: number;
  closed: boolean;
  released: boolean;
}

// ---------------------------------------------------------------- the faucet

export async function faucet(acc: UnifiedAccount): Promise<string> {
  const res = await fetch("/api/faucet", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ address: acc.evm }),
  });
  const body = (await res.json()) as { tx?: string; error?: string };
  if (!res.ok || !body.tx) throw new Error(body.error ?? `faucet: HTTP ${res.status}`);
  return body.tx;
}

// ---------------------------------------------------------------- native lane

/** Register the ML-DSA-87 key with a proof of possession (the one native message signed classically). */
export async function registerKey(acc: UnifiedAccount): Promise<string> {
  const proofOfPossession = signProofOfPossession({ chainId: NET.chainId, account: acc.cosmos, keypair: acc.pqc });
  const msg = buildRegisterPqcKeyMsg(acc.cosmos, { pqcKeypair: acc.pqc, proofOfPossession });
  return broadcastAs(REST, acc, "classical", [msg]);
}

/** Make sure a live window covers exactly `targets`; otherwise open one, signed hybrid (ML-DSA-87 + secp256k1).
 * The classical key alone can never open a window, and the chain refuses any EVM call outside it. */
export async function ensureWindow(
  acc: UnifiedAccount,
  targets: Address[],
  minTxs = 3n,
  limits: { maxTxs?: bigint; blocks?: bigint } = {},
): Promise<string | null> {
  const w = await evmWindowStatus({ rest: REST, address: acc.cosmos });
  const want = targets.map((t) => t.toLowerCase()).sort().join(",");
  const have = (w.allowedTargets ?? []).map((t: string) => t.toLowerCase()).sort().join(",");
  if (w.found && w.live && BigInt(w.remainingTxs) >= minTxs && want === have) return null;
  const maxTxs = limits.maxTxs ?? 20n;
  const perTx = evmWindowCost({ gas: 3_000_000n, maxFeePerGas: 250_000_000_000n });
  const msg = openEvmWindowMsg({ sender: acc.cosmos, blocks: limits.blocks ?? 3000n, maxTxs, maxValue: perTx * maxTxs, allowedTargets: targets });
  const hash = await broadcastAs(REST, acc, "hybrid", [msg]);
  for (let i = 0; i < 30; i++) {
    const s = await evmWindowStatus({ rest: REST, address: acc.cosmos });
    if (s.found && s.live) return hash;
    await new Promise((r) => setTimeout(r, 2000));
  }
  throw new Error("the window did not go live");
}

// ---------------------------------------------------------------- EVM lane

function wallet(acc: UnifiedAccount) {
  return createWalletClient({ account: privateKeyToAccount(acc.privateKey as Hex), chain, transport: http(NET.evmRpc) });
}

/** Estimate, add 30% (the testnet bills half the gas limit), send, wait. Throws if it reverts. */
async function send(acc: UnifiedAccount, to: Address, abi: Abi, functionName: string, args: readonly unknown[], cap: bigint): Promise<Hex> {
  let gas = cap;
  try {
    const est = await pub.estimateContractGas({ address: to, abi, functionName, args, account: acc.evm as Address });
    gas = (est * 13n) / 10n < cap ? (est * 13n) / 10n : cap;
  } catch (e) {
    throw new Error(reason(e));
  }
  const hash = await wallet(acc).writeContract({ address: to, abi, functionName, args, gas, chain });
  const receipt = await pub.waitForTransactionReceipt({ hash });
  if (receipt.status !== "success") throw new Error(`${functionName} reverted: ${hash}`);
  return hash;
}

/** The contract's own error name, e.g. "TooEarly", from a viem error. */
export function reason(e: unknown): string {
  const m = String((e as { shortMessage?: string })?.shortMessage ?? e);
  const named = m.match(/reverted with the following reason:\s*\n?\s*(.+)|Error: (\w+\(.*?\))/);
  return named ? (named[1] ?? named[2]).trim() : m.split("\n")[0];
}

/** A member's everyday window reaches their circle and nothing else: not even fUSD, so a stolen classical
 * key cannot move the member's money. The one fUSD call (approving the circle) gets its own window. */
export const scope = (circle: Address): Address[] => [circle];

export interface NewCircle {
  name: string;
  /** fUSD per member per round, in whole dollars (cents allowed). */
  share: number;
  size: number;
  roundSeconds: number;
  maxDiscountBps: number;
  feeBps: number;
}

/** Grace after a round's deadline before members may dissolve: a quarter of the round, 2 min to 3 days. */
// v5 circles need at least 10 minutes of grace, so a release has time to land before anyone can dissolve.
export const graceFor = (roundSeconds: number) => Math.min(Math.max(Math.round(roundSeconds / 4), 600), 3 * 86400);

export async function createCircle(acc: UnifiedAccount, c: NewCircle): Promise<{ address: Address; tx: Hex }> {
  await ensureWindow(acc, [NET.factory]);
  const params = {
    token: NET.fusd,
    share: BigInt(Math.round(c.share * 100)) * (UNIT / 100n),
    size: c.size,
    roundLength: c.roundSeconds,
    graceLength: graceFor(c.roundSeconds),
    maxDiscountBps: c.maxDiscountBps,
    feeBps: c.feeBps,
    quorumBps: 5001,
    securityBps: 5000,
    name: c.name,
  };
  const tx = await send(acc, NET.factory, factoryAbi as Abi, "createCircle", [params], 4_000_000n);
  const mine = (await pub.readContract({ address: NET.factory, abi: factoryAbi as Abi, functionName: "circlesOf", args: [acc.evm] })) as Address[];
  return { address: mine[mine.length - 1], tx };
}

export async function join(acc: UnifiedAccount, circle: Address): Promise<Hex> {
  const allowance = (await pub.readContract({ address: NET.fusd, abi: ERC20, functionName: "allowance", args: [acc.evm as Address, circle] })) as bigint;
  if (allowance === 0n) {
    // One transaction, a few minutes, fUSD only: the approval uses it up.
    await ensureWindow(acc, [NET.fusd], 1n, { maxTxs: 1n, blocks: 300n });
    await send(acc, NET.fusd, ERC20 as Abi, "approve", [circle, maxUint256], 200_000n);
  }
  await ensureWindow(acc, scope(circle), 6n);
  return send(acc, circle, circleAbi as Abi, "join", [], 600_000n);
}

const act = (fn: string, cap: bigint) => async (acc: UnifiedAccount, circle: Address, args: readonly unknown[] = []) => {
  await ensureWindow(acc, scope(circle));
  return send(acc, circle, circleAbi as Abi, fn, args, cap);
};
export const pay = act("pay", 400_000n);
const LEGACY_BID_ABI = [{ type: "function", name: "bid", inputs: [{ name: "discount", type: "uint256" }], outputs: [], stateMutability: "nonpayable" }] as const satisfies Abi;
/** bid and release as factory v4 circles take them (signature only, no public key). */
const V4_ABI = [
  { type: "function", name: "bid", inputs: [{ name: "discount", type: "uint256" }, { name: "deadline", type: "uint256" }, { name: "signature", type: "bytes" }], outputs: [], stateMutability: "nonpayable" },
  { type: "function", name: "release", inputs: [{ name: "recipient", type: "address" }, { name: "deadline", type: "uint256" }, { name: "signature", type: "bytes" }], outputs: [], stateMutability: "nonpayable" },
] as const satisfies Abi;
/** Circles from factory v5 on pin each member's ML-DSA-87 key and take the public key with every signature. */
export const pinsKeys = (circle: Address) =>
  read<Hex>(circle, "pinnedKey", ["0x0000000000000000000000000000000000000000"]).then(() => true, () => false);

/** Bid a discount, signed with the member's ML-DSA-87 key in the browser; the circle checks it with pqcVerify. */
export async function bid(acc: UnifiedAccount, circle: Address, [discount]: readonly [bigint]): Promise<Hex> {
  await ensureWindow(acc, scope(circle));
  const round = await read<bigint>(circle, "currentRound");
  // Circles opened by earlier factories take an unsigned bid.
  const v4 = await read<boolean>(circle, "isEligible", [acc.evm, round]).then(() => true, () => false);
  if (!v4) return send(acc, circle, LEGACY_BID_ABI, "bid", [discount], 300_000n);
  const deadline = BigInt(Math.floor(Date.now() / 1000) + 3600);
  const message = await read<Hex>(circle, "bidMessage", [round, acc.evm, discount, deadline]);
  const signature = bytesToHex(pqcSign(acc.pqc.secretKey, hexToBytes(message)));
  if (!(await pinsKeys(circle))) return send(acc, circle, V4_ABI, "bid", [discount, deadline, signature], 2_500_000n);
  return send(acc, circle, circleAbi as Abi, "bid", [discount, deadline, bytesToHex(acc.pqc.publicKey), signature], 2_500_000n);
}
export const closeAuction = act("closeAuction", 1_500_000n);
export const approve = act("approveRelease", 300_000n);
/** Withdraw what the circle owes you; an organiser of a v5 circle also takes their credited fees. */
export async function withdraw(acc: UnifiedAccount, circle: Address): Promise<Hex> {
  await ensureWindow(acc, scope(circle));
  let tx: Hex | undefined;
  if ((await read<bigint>(circle, "withdrawable", [acc.evm])) > 0n) tx = await send(acc, circle, circleAbi as Abi, "withdraw", [], 300_000n);
  const organiser = await read<Address>(circle, "organiser");
  const fees = await read<bigint>(circle, "feesOwed").catch(() => 0n);
  if (organiser.toLowerCase() === acc.evm.toLowerCase() && fees > 0n) tx = await send(acc, circle, circleAbi as Abi, "withdrawFees", [], 300_000n);
  if (!tx) throw new Error("NothingToWithdraw");
  return tx;
}
export const dissolve = act("dissolve", 600_000n);

/** Sign the exact payout bytes with ML-DSA-87, in the browser. */
export async function signPayout(acc: UnifiedAccount, circle: Address, round: bigint, recipient: Address, deadline: bigint): Promise<Hex> {
  const message = await read<Hex>(circle, "payoutMessage", [round, recipient, deadline]);
  return bytesToHex(pqcSign(acc.pqc.secretKey, hexToBytes(message)));
}

export async function release(acc: UnifiedAccount, circle: Address): Promise<{ tx: Hex; sigBytes: number }> {
  await ensureWindow(acc, scope(circle));
  const round = await read<bigint>(circle, "currentRound");
  const deadline = BigInt(Math.floor(Date.now() / 1000) + 3600);
  const signature = await signPayout(acc, circle, round, acc.evm as Address, deadline);
  const tx = (await pinsKeys(circle))
    ? await send(acc, circle, circleAbi as Abi, "release", [acc.evm, deadline, bytesToHex(acc.pqc.publicKey), signature], 2_500_000n)
    : await send(acc, circle, V4_ABI, "release", [acc.evm, deadline, signature], 2_500_000n);
  return { tx, sigBytes: (signature.length - 2) / 2 };
}

/**
 * Play the thief: send the pot to a stranger, reusing your genuine signature (which names you as the
 * recipient). Sent with a fixed gas limit and no estimate, so it lands on chain and reverts there.
 */
export async function steal(acc: UnifiedAccount, circle: Address): Promise<{ tx: Hex; status: string; stranger: Address }> {
  await ensureWindow(acc, scope(circle));
  const round = await read<bigint>(circle, "currentRound");
  const deadline = BigInt(Math.floor(Date.now() / 1000) + 3600);
  const signature = await signPayout(acc, circle, round, acc.evm as Address, deadline);
  const stranger = privateKeyToAccount(generatePrivateKey()).address;
  const v5 = await pinsKeys(circle);
  const tx = await wallet(acc).writeContract({
    address: circle,
    abi: v5 ? (circleAbi as Abi) : V4_ABI,
    functionName: "release",
    args: v5 ? [stranger, deadline, bytesToHex(acc.pqc.publicKey), signature] : [stranger, deadline, signature],
    gas: 900_000n,
    chain,
  });
  const receipt = await pub.waitForTransactionReceipt({ hash: tx });
  return { tx, status: receipt.status, stranger };
}

/**
 * The thief's second move, after the payout lands: holding only the classical key, send the wallet's fUSD to a
 * stranger (EVM), then send QOR natively with a classical-only signature. The chain refuses both before they reach a
 * block; this returns its own words for each. (The member's window reaches only the circle.)
 */
export async function stealFromWallet(acc: UnifiedAccount, circle: Address): Promise<{ evm: string; native: string; amount: bigint }> {
  await ensureWindow(acc, scope(circle), 1n);
  const stranger = privateKeyToAccount(generatePrivateKey()).address;
  const amount = await fusdBalance(acc.evm as Address);
  const words = (e: unknown) => {
    const x = e as { details?: string; shortMessage?: string; message?: string };
    return String(x.details ?? x.shortMessage ?? x.message ?? e).replace(/^failed to broadcast transaction: /, "").replace(/\s*\[cosmossdk[^\]]*\]/g, "").split("\n")[0];
  };
  let evm = "", native = "";
  try {
    const h = await wallet(acc).writeContract({ address: NET.fusd, abi: ERC20, functionName: "transfer", args: [stranger, amount], gas: 100_000n, chain });
    evm = `admitted?! ${h}`;
  } catch (e) {
    evm = words(e).replace(/: EVM authorisation window exhausted.*$/, "");
  }
  try {
    const h = await broadcastAs(REST, acc, "classical", [
      { typeUrl: "/cosmos.bank.v1beta1.MsgSend", value: { fromAddress: acc.cosmos, toAddress: toBech32("qor", fromHex(stranger.slice(2))), amount: [{ denom: "uqor", amount: "1000000" }] } },
    ]);
    native = `admitted?! ${h}`;
  } catch (e) {
    native = words(e).replace(/^tx \S+ failed \(code \d+\): /, "").replace(/ \(account qor1.*$/, "");
  }
  return { evm, native, amount };
}

// ---------------------------------------------------------------- live mode: real funding, real circles

/** Bank balances on the native side: test QOR (uqor) and fUSD that a faucet sent as a bank coin. */
export async function bankBalances(acc: UnifiedAccount): Promise<{ uqor: bigint; fusd: bigint }> {
  const b = await balances(REST, acc.cosmos);
  return { uqor: b.uqor ?? 0n, fusd: b[NET.fusdDenom] ?? 0n };
}

/** Faucets send fUSD as a bank coin. Move it to this wallet's EVM address as ERC-20 (signed with both keys). */
export async function convertFusd(acc: UnifiedAccount, amount: bigint): Promise<string> {
  return broadcastAs(REST, acc, "hybrid", [convertCoinMsg(acc.cosmos, acc.evm, amount)]);
}

export interface CircleInfo {
  address: Address;
  name: string;
  share: bigint;
  size: number;
  roundLength: number;
  maxDiscountBps: number;
  feeBps: number;
  organiser: Address;
  memberCount: number;
  phase: number;
}

export async function circleInfo(c: Address): Promise<CircleInfo> {
  const [name, share, size, roundLength, maxDiscountBps, feeBps, organiser, memberCount, phase] = await Promise.all([
    read<string>(c, "name"),
    read<bigint>(c, "share"),
    read<number>(c, "size"),
    read<number>(c, "roundLength"),
    read<number>(c, "maxDiscountBps"),
    read<number>(c, "feeBps"),
    read<Address>(c, "organiser"),
    read<bigint>(c, "memberCount"),
    read<number>(c, "phase"),
  ]);
  return { address: c, name, share, size: Number(size), roundLength: Number(roundLength), maxDiscountBps: Number(maxDiscountBps), feeBps: Number(feeBps), organiser, memberCount: Number(memberCount), phase: Number(phase) };
}

/** True only for circles a Rosca factory opened, so an invite link can't point at some other contract. */
export async function isRoscaCircle(c: string): Promise<boolean> {
  if (!/^0x[0-9a-fA-F]{40}$/.test(c)) return false;
  const lists = await Promise.all(
    [NET.factory, ...NET.olderFactories].map((f) => pub.readContract({ address: f, abi: factoryAbi as Abi, functionName: "circles" }) as Promise<Address[]>),
  );
  return lists.flat().some((a) => a.toLowerCase() === c.toLowerCase());
}
