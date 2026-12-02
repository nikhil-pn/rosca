/**
 * POST /api/faucet  { "address": "0x…" }
 *
 * Gives a brand-new visitor wallet enough test QOR for gas and 30 fUSD to play one circle, in one hybrid
 * transaction from Rosca's throwaway faucet account (testnet only; its mnemonic is the Vercel env var
 * ROSCA_FAUCET_MNEMONIC). Only wallets that do not exist on chain yet are served, a few per IP per hour, and at most
 * GLOBAL_PER_HOUR in total. The IP comes from the header Vercel's edge sets (a visitor cannot forge it), and the global
 * cap is counted on chain from the faucet's own recent transactions, so it holds across instances and restarts.
 */
import { deriveUnifiedAccount, evmToQor } from "@qorechain/sdk";
import { broadcastAs, balances, convertCoinMsg, NET } from "../lib/qore.ts";

const REST = "https://api-testnet.qore.host";
const QOR = 2_500_000n; // 2.5 test QOR, in uqor: a v5 circle costs up to ~1 QOR of gas to open, a full try about 1.6
const FUSD = 30n * 10n ** BigInt(NET.fusdDecimals); // three $10 shares
const PER_IP_PER_HOUR = 4;
const GLOBAL_PER_HOUR = 30;

const hits = new Map<string, number[]>();

function limited(ip: string): boolean {
  const now = Date.now();
  const recent = (hits.get(ip) ?? []).filter((t) => now - t < 3_600_000);
  if (recent.length >= PER_IP_PER_HOUR) return true;
  hits.set(ip, [...recent, now]);
  return false;
}

/** The visitor's IP as Vercel's edge saw it. x-vercel-forwarded-for and x-real-ip are set by Vercel, not the client. */
function clientIp(headers: Req["headers"]): string {
  const h = (k: string) => String(headers[k] ?? "").split(",")[0].trim();
  return h("x-vercel-forwarded-for") || h("x-real-ip") || h("x-forwarded-for") || "unknown";
}

/** True if the faucet already sent GLOBAL_PER_HOUR wallets' worth in the last hour, read from the chain itself. */
async function globallyBusy(faucet: string): Promise<boolean> {
  try {
    const q = encodeURIComponent(`message.sender='${faucet}'`);
    const r = await fetch(`${REST}/cosmos/tx/v1beta1/txs?query=${q}&order_by=ORDER_BY_DESC&pagination.limit=${GLOBAL_PER_HOUR + 5}`);
    const d = (await r.json()) as { tx_responses?: { timestamp?: string }[] };
    const hourAgo = Date.now() - 3_600_000;
    return (d.tx_responses ?? []).filter((t) => Date.parse(t.timestamp ?? "") > hourAgo).length >= GLOBAL_PER_HOUR;
  } catch {
    return false; // the chain search is down: keep serving under the per-IP limit rather than block every visitor
  }
}

interface Req {
  method?: string;
  headers: Record<string, string | string[] | undefined>;
  body?: unknown;
}
interface Res {
  status(code: number): Res;
  json(body: unknown): void;
  setHeader(name: string, value: string): void;
}

export default async function handler(req: Req, res: Res) {
  res.setHeader("cache-control", "no-store");
  if (req.method !== "POST") return res.status(405).json({ error: "POST only" });
  const body = (typeof req.body === "string" ? JSON.parse(req.body || "{}") : req.body ?? {}) as { address?: string };
  const evm = String(body.address ?? "");
  if (!/^0x[0-9a-fA-F]{40}$/.test(evm)) return res.status(400).json({ error: "send { address: 0x… }" });

  const ip = clientIp(req.headers);
  if (limited(ip)) return res.status(429).json({ error: "Too many wallets from here this hour. Try again later." });

  const mnemonic = process.env.ROSCA_FAUCET_MNEMONIC?.trim();
  if (!mnemonic) return res.status(503).json({ error: "faucet not configured" });

  try {
    const to = evmToQor(evm);
    const have = await balances(REST, to);
    if ((have.uqor ?? 0n) > 0n) return res.status(409).json({ error: "This wallet already has test QOR." });

    const faucet = await deriveUnifiedAccount(mnemonic, 0);
    if (await globallyBusy(faucet.cosmos)) {
      return res.status(429).json({ error: "Too many new wallets this hour. Try again later." });
    }
    const pool = await balances(REST, faucet.cosmos);
    if ((pool.uqor ?? 0n) < QOR + 500_000n || (pool[NET.fusdDenom] ?? 0n) < FUSD) {
      return res.status(503).json({ error: "The faucet is empty right now. Please tell the Rosca team." });
    }
    const msgs = [
      { typeUrl: "/cosmos.bank.v1beta1.MsgSend", value: { fromAddress: faucet.cosmos, toAddress: to, amount: [{ denom: "uqor", amount: QOR.toString() }] } },
      convertCoinMsg(faucet.cosmos, evm, FUSD),
    ];
    let tx: string;
    try {
      tx = await broadcastAs(REST, faucet, "hybrid", msgs);
    } catch (e) {
      // Two visitors at the same moment race for the sequence number: wait and try once more.
      if (!String(e).includes("sequence")) throw e;
      await new Promise((r) => setTimeout(r, 4000));
      tx = await broadcastAs(REST, faucet, "hybrid", msgs);
    }
    return res.status(200).json({ tx, qor: "2.5", fusd: "30", cosmos: to });
  } catch (e) {
    return res.status(500).json({ error: e instanceof Error ? e.message.slice(0, 300) : "faucet failed" });
  }
}
