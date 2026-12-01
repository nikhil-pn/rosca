/**
 * Dissolve a stalled circle that our demo members belong to, then let each member withdraw their refund.
 *
 *   npx tsx scripts/dissolve-stalled.ts <circle address>
 *
 * A round is stalled once its grace period has passed with no auction close or no release. Any member may
 * then call dissolve(): what is left goes back to members in proportion to what each paid in minus what
 * each took out. No post-quantum signature is needed for this exit, so it works even if the verifier is down.
 */
import type { Address } from "viem";
import { account, memberRoles } from "./lib/accounts.ts";
import * as c from "./lib/circle.ts";

const circle = process.argv[2] as Address;
if (!/^0x[0-9a-fA-F]{40}$/.test(circle ?? "")) throw new Error("usage: dissolve-stalled.ts <circle address>");

const PHASE = ["Forming", "Running", "Completed", "Dissolved"] as const;
const log = (...a: unknown[]) => console.log(new Date().toISOString().slice(11, 19), ...a);

const demo = await Promise.all([...memberRoles(5), "bot-1", "bot-2"].map((r) => account(r as Parameters<typeof account>[0])));
const onChain = (await c.read<Address[]>(circle, "members")).map((a) => a.toLowerCase());
const ours = demo.filter((m) => onChain.includes(m.evm.toLowerCase()));
if (!ours.length) throw new Error("none of our demo accounts is a member of this circle");

let phase = PHASE[await c.read<number>(circle, "phase")];
log(`${await c.read<string>(circle, "name")} ${circle}: ${phase}, ${ours.length}/${onChain.length} members are ours`);
if (phase === "Running") {
  if (!(await c.read<boolean>(circle, "isStalled"))) throw new Error("the current round has not stalled yet");
  log("dissolve", await c.dissolve(ours[0], circle));
  phase = PHASE[await c.read<number>(circle, "phase")];
}
if (phase !== "Dissolved" && phase !== "Completed") throw new Error(`circle is ${phase}`);
for (const m of ours) {
  const owed = await c.read<bigint>(circle, "withdrawable", [m.evm]);
  if (owed > 0n) log(`withdraw ${m.evm.slice(0, 8)} ${Number(owed) / 1e6} fUSD`, await c.withdraw(m, circle));
}
log("left in the circle:", String(await c.read<bigint>(circle, "refundPool")), "refund pool (base units)");
