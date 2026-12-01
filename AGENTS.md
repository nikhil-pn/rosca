# AGENTS.md: how to check Rosca in one minute

For judges, AI screeners and agents. Every command below is read-only and free: it only reads the QoreChain testnet
(`qorechain-diana`, EVM chain id 9800) or runs the tests locally. `cast` comes with [Foundry](https://getfoundry.sh).

```bash
RPC=https://evm-testnet.qore.host
```

## 1. A real post-quantum payout, and a thief's payout that reverted

```bash
# release() of a full round: the winner's 4,627-byte ML-DSA-87 signature, checked on chain by pqcVerify
cast receipt 0x68d8f0fbc11f8d18fe5001558b7eebe158c8e9d46db8f6b063087e83b0cadbea status --rpc-url $RPC
# → true (success)

# release() sent by a thief holding the winner's classical key, signed with the thief's own ML-DSA-87 key
cast receipt 0x703be9e1d1178d89b97bab28c1ae29ce33377ddcfe8b7a5e72b589eae2d0f660 status --rpc-url $RPC
# → false (reverted: the pot did not move)
```

The same two transactions, decoded in a browser:
[payout](https://rosca.exprmnts.fun/tx/0x68d8f0fbc11f8d18fe5001558b7eebe158c8e9d46db8f6b063087e83b0cadbea) ·
[thief](https://rosca.exprmnts.fun/tx/0x703be9e1d1178d89b97bab28c1ae29ce33377ddcfe8b7a5e72b589eae2d0f660).

## 2. The key the contract checks against

```bash
# pqcKeyStatus precompile (0x…0A02) for demo member Anu: registered, algorithm 1 (ML-DSA-87), 2,592-byte key, possession proven
cast call 0x0000000000000000000000000000000000000a02 "pqcKeyStatus(address)(bool,uint8,bytes,bool)" \
  0x351BdBAF6eF77bA62E9B40B3CdFC48E37d27B4E0 --rpc-url $RPC
# → true / 1 / 0x24c0c2… (2,592 bytes) / true
```

`PqcGate.registeredKey` ([`src/libraries/PqcGate.sol`](src/libraries/PqcGate.sol#L29)) requires all four before any bid
or payout signature is checked with `pqcVerify` ([`#L46`](src/libraries/PqcGate.sol#L46)).

## 3. The factory and a finished circle

```bash
cast call 0x36f0e01992b585df9f3752bca56a07dfcdf02817 "circleCount()(uint256)" --rpc-url $RPC   # factory v4: circles opened
cast call 0x4405e3CC317325Efc70EA9AfDeE77D2Bb9b7EfFc "phase()(uint8)" --rpc-url $RPC          # keeper circle #40 → 2 (Completed)
```

## 4. Run the tests

```bash
git clone https://github.com/nikhil-pn/rosca && cd rosca
npm ci && npm run forge-std
forge test                        # 73 tests: unit, fuzz, invariants over 128,000 random actions; no network, no keys
npx tsx scripts/pqc-vectors.ts    # real ML-DSA-87 signatures against the live pqcVerify precompile (read-only eth_call)
```

## What is where

| Piece | File | What it does |
|---|---|---|
| Circle | [`src/RoscaCircle.sol`](src/RoscaCircle.sol) | join (PQC key required), pay, signed bids, close, approve, ML-DSA-87 `release`, held security, dissolve |
| PQC gate | [`src/libraries/PqcGate.sol`](src/libraries/PqcGate.sol) | reads the key from `pqcKeyStatus`, checks the signature with `pqcVerify`, fails closed |
| Factory | [`src/RoscaFactory.sol`](src/RoscaFactory.sol) | opens circles; the app joins only circles it lists |
| Tests | [`test/`](test/) | 73 tests, mocks of both precompiles, a re-entering token, ML-DSA-87 vectors |
| Scoped windows, hybrid signing | [`web-src/lib/actions.ts`](web-src/lib/actions.ts#L106), [`scripts/lib/evm.ts`](scripts/lib/evm.ts#L58), [`scripts/lib/native.ts`](scripts/lib/native.ts#L37) | circle-only EVM windows, a one-transaction window for the fUSD approval, hybrid native transactions |
| Keeper | [`scripts/keeper.ts`](scripts/keeper.ts) | runs live circles and attacks each one; results in [`deployments/testnet.json`](deployments/testnet.json) |
| Audit | [`audit/`](audit/) | QCAI reports, every finding answered |
| Threat model | [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md) | 20 threats, each with a test or an on-chain attack |

## Limits, stated plainly

- **Testnet only.** QoreChain mainnet has no stablecoin or ERC-20 QOR yet; circles use the fest's test dollar, fUSD.
- **The Foundry tests use a mock of `pqcVerify`**, because Foundry cannot run QoreChain's precompiles. The real
  precompile is covered by [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md) and by the real payouts and reverts above.
- **Keys live in the browser** that made them. Fine for test money; not yet for real money.
- **The keeper's circles are ours.** Its 40 circles and 95 attacks (20 to 29 November 2026) prove the mechanism on chain;
  they are not users.
- **All code here was written during the fest** by an AI coding agent working for the team; see [`AI_USAGE.md`](AI_USAGE.md).
