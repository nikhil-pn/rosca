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

# release() sent from the winner's own account by a thief holding the winner's classical key,
# signed with the thief's own ML-DSA-87 key
cast receipt 0x703be9e1d1178d89b97bab28c1ae29ce33377ddcfe8b7a5e72b589eae2d0f660 status --rpc-url $RPC
# → false (reverted: the pot did not move)

# the same on factory v5 (1 Dec): the winner's real signature replayed to the thief, sent from the winner's account
cast receipt 0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48 status --rpc-url $RPC
# → false; re-run it as eth_call at the block before to see the reason: BadPqcSignature(winner)
```

The same two transactions, decoded in a browser:
[payout](https://rosca.exprmnts.fun/tx/0x68d8f0fbc11f8d18fe5001558b7eebe158c8e9d46db8f6b063087e83b0cadbea) ·
[thief](https://rosca.exprmnts.fun/tx/0x703be9e1d1178d89b97bab28c1ae29ce33377ddcfe8b7a5e72b589eae2d0f660) ·
[thief on v5](https://rosca.exprmnts.fun/tx/0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48).

## 2. The key the contract checks against

```bash
# pqcKeyStatus precompile (0x…0A02) for demo member Anu: registered, algorithm 1 (ML-DSA-87), 2,592-byte key, possession proven
cast call 0x0000000000000000000000000000000000000a02 "pqcKeyStatus(address)(bool,uint8,bytes,bool)" \
  0x351BdBAF6eF77bA62E9B40B3CdFC48E37d27B4E0 --rpc-url $RPC
# → true / 1 / 0x24c0c2… (2,592 bytes) / true
```

`PqcGate.usableKeyHash` ([`src/libraries/PqcGate.sol`](src/libraries/PqcGate.sol#L91)) requires all four, after checking the
answer's whole ABI layout ([`#L57`](src/libraries/PqcGate.sol#L57)). From v5 on, `join` pins the hash of that key, and every
bid and payout signature is checked against the pin and then with `pqcVerify`
([`requireSignedBy`, `#L120`](src/libraries/PqcGate.sol#L120)). The circle never reads the registry again after join.

## 3. The factory and a finished circle

```bash
cast call 0x929d302aeb86d12a87fde490b8658066e69f7448 "circleCount()(uint256)" --rpc-url $RPC                         # factory v5: circles opened
cast call 0x36f0e01992b585df9f3752bca56a07dfcdf02817 "circleCount()(uint256)" --rpc-url $RPC   # factory v4 (retired)
cast call 0x4405e3CC317325Efc70EA9AfDeE77D2Bb9b7EfFc "phase()(uint8)" --rpc-url $RPC          # keeper circle #40 → 2 (Completed)
```

## 4. Run the tests

```bash
git clone https://github.com/nikhil-pn/rosca && cd rosca
npm ci && npm run forge-std
forge test                        # 98 tests: unit, fuzz, invariants over 128,000 random actions; no network, no keys
npm run test:pqc                  # 5 more with real ML-DSA-87 keys and signatures through vm.ffi (needs Node)
npx tsx scripts/pqc-vectors.ts    # real ML-DSA-87 signatures against the live pqcVerify precompile (read-only eth_call)
```

## The circle's API (v5)

| Call | Who | What it needs |
|---|---|---|
| `join()` | anyone with a usable ML-DSA-87 key | pins keccak256 of the key registered for the sender |
| `bid(discount, deadline, pubkey, signature)` | the member, from their own account | `pubkey` must hash to the pin; ML-DSA-87 signature over `bidMessage(round, bidder, discount, deadline)` |
| `release(recipient, deadline, pubkey, signature)` | the winner, from their own account (`NotWinner` otherwise) | a majority of approvals; `pubkey` must hash to the winner's pin; ML-DSA-87 signature over `payoutMessage(round, recipient, deadline)` |
| `rotateKey(oldPubkey, newPubkey, deadline, sigByOld, sigByNew)` | a member | both keys sign `keyRotationMessage` (names the pin, the new key, a deadline and a nonce); the new key must be registered on chain with proof of possession |
| `withdrawFees()` | the organiser | takes the fees credited to them (`feesOwed`); works in every phase |
| `pay`, `closeAuction`, `approveRelease`, `withdraw`, `dissolve` | members | as in v4; `dissolve` needs a round stalled for the grace period (at least 10 minutes) and no post-quantum call |

Circles from factories v1 to v4 keep their older call shapes (`bid(discount, deadline, signature)` and
`release(recipient, deadline, signature)` in v4); the app and the keeper pick the right one per circle.

## What is where

| Piece | File | What it does |
|---|---|---|
| Circle | [`src/RoscaCircle.sol`](src/RoscaCircle.sol) | join (PQC key required and pinned), pay, signed bids, close, approve, hybrid ML-DSA-87 `release`, `rotateKey`, held security, credited fees, dissolve |
| PQC gate | [`src/libraries/PqcGate.sol`](src/libraries/PqcGate.sol) | reads the key from `pqcKeyStatus`, checks signatures against the pinned key with `pqcVerify`, fails closed (exact lengths, 0 or 1 answers, layout check, canary) |
| Rules | [`src/libraries/RoscaRules.sol`](src/libraries/RoscaRules.sol) | the settings limits, checked by the factory and by each circle |
| Factory | [`src/RoscaFactory.sol`](src/RoscaFactory.sol) | opens circles; the app joins only circles it lists |
| Tests | [`test/`](test/) | 98 tests, mocks of both precompiles, faulty verifiers, a re-entering token and a fee-on-transfer token; [`test/real/`](test/real/): 5 tests with real ML-DSA-87 |
| Scoped windows, hybrid signing | [`web-src/lib/actions.ts`](web-src/lib/actions.ts#L106), [`scripts/lib/evm.ts`](scripts/lib/evm.ts#L58), [`scripts/lib/native.ts`](scripts/lib/native.ts#L37) | circle-only EVM windows, a one-transaction window for the fUSD approval, hybrid native transactions |
| Keeper | [`scripts/keeper.ts`](scripts/keeper.ts) | runs live circles and attacks each one; results in [`deployments/testnet.json`](deployments/testnet.json) |
| Audit | [`audit/`](audit/) | QCAI reports, every finding answered |
| Threat model | [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md) | 29 threats, each with a test or an on-chain attack |

## Limits, stated plainly

- **Testnet only.** QoreChain mainnet has no stablecoin or ERC-20 QOR yet; circles use the fest's test dollar, fUSD.
- **The 98 Foundry tests use a mock of `pqcVerify`**, because Foundry cannot run QoreChain's precompiles. Real ML-DSA-87 is
  covered by `npm run test:pqc` (5 tests, verification through `vm.ffi`), by [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md)
  against the live precompile, and by the real payouts and reverts above. The key registry stays a mock in all tests.
- **Keys live in the browser** that made them. Fine for test money; not yet for real money.
- **The keeper's circles are ours.** Its circles and 101 attacks (20 November to 2 December 2026, factories v1 to v5) prove the mechanism on chain;
  they are not users.
- **All code here was written during the fest** by an AI coding agent working for the team; see [`AI_USAGE.md`](AI_USAGE.md).
