#!/usr/bin/env node
// Real ML-DSA-87 (FIPS 204) for Foundry tests, called through vm.ffi. No network, no randomness.
//
//   node test/ffi/mldsa87.mjs keygen  <seed32Hex>                        -> abi.encode(bytes publicKey, bytes secretKey)
//   node test/ffi/mldsa87.mjs sign    <secretKeyHex> <messageHex>        -> abi.encode(bytes signature)
//   node test/ffi/mldsa87.mjs verify  <publicKeyHex> <signatureHex> <messageHex> -> abi.encode(bool valid)
//   node test/ffi/mldsa87.mjs vectors                                    -> abi.encode(bytes pubkey, bytes otherPubkey,
//                                                                            bytes message, bytes signature, bytes otherSignature)
//
// Every answer is printed as 0x-hex, which vm.ffi turns into bytes for abi.decode.
//
// The maths is @noble/post-quantum's ml_dsa87, the same code @qorechain/sdk's pqcSign runs (through @qorechain/pqc):
// pure ML-DSA with an empty context over the raw message bytes, deterministic signing (extraEntropy: false), which is
// @qorechain/pqc's default. `verify` follows @qorechain/pqc too: a wrong-length key or signature is simply invalid.
//
// Needs Node >= 20.19 (what @noble/post-quantum 0.7 declares). Foundry runs the binary named by ROSCA_NODE
// (default `node` on PATH); `npm run test:pqc` sets it to the node running npm.
import { readFileSync } from "node:fs";
import { ml_dsa87 } from "@noble/post-quantum/ml-dsa.js";

const [major, minor] = process.versions.node.split(".").map(Number);
if (major < 20 || (major === 20 && minor < 19)) {
  console.error(`mldsa87.mjs needs Node >= 20.19, got ${process.version}. Set ROSCA_NODE=/path/to/node.`);
  process.exit(1);
}

const PUBLIC_KEY_LENGTH = 2592;
const SIGNATURE_LENGTH = 4627;

const fromHex = (h) => Uint8Array.from(Buffer.from(h.replace(/^0x/, ""), "hex"));
const toHex = (b) => Buffer.from(b).toString("hex");
const word = (n) => n.toString(16).padStart(64, "0");

// Minimal ABI encoder for what the tests need: a tuple of `bytes` values, or one bool.
function encodeBytes(...values) {
  let head = "";
  let tail = "";
  for (const v of values) {
    head += word(values.length * 32 + tail.length / 2);
    tail += word(v.length) + toHex(v).padEnd(Math.ceil(v.length / 32) * 64, "0");
  }
  return head + tail;
}
const encodeBool = (b) => word(b ? 1 : 0);

function verify(publicKey, signature, message) {
  if (publicKey.length !== PUBLIC_KEY_LENGTH || signature.length !== SIGNATURE_LENGTH) return false;
  try {
    return ml_dsa87.verify(signature, message, publicKey) === true;
  } catch {
    return false;
  }
}

const [cmd, ...args] = process.argv.slice(2);
let out;
switch (cmd) {
  case "keygen": {
    const seed = fromHex(args[0]);
    if (seed.length !== 32) throw new Error(`seed must be 32 bytes, got ${seed.length}`);
    const { publicKey, secretKey } = ml_dsa87.keygen(seed);
    out = encodeBytes(publicKey, secretKey);
    break;
  }
  case "sign":
    out = encodeBytes(ml_dsa87.sign(fromHex(args[1]), fromHex(args[0]), { extraEntropy: false }));
    break;
  case "verify":
    out = encodeBool(verify(fromHex(args[0]), fromHex(args[1]), fromHex(args[2])));
    break;
  case "vectors": {
    // Signed with @qorechain/sdk and checked against the live precompile by scripts/pqc-vectors.ts.
    const v = JSON.parse(readFileSync(new URL("../vectors/mldsa87.json", import.meta.url), "utf8"));
    out = encodeBytes(...[v.pubkey, v.otherPubkey, v.message, v.signature, v.otherSignature].map(fromHex));
    break;
  }
  default:
    console.error("usage: mldsa87.mjs keygen <seed> | sign <secretKey> <message> | verify <pubkey> <sig> <message> | vectors");
    process.exit(2);
}
process.stdout.write("0x" + out);
