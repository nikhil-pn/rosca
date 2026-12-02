<div align="center">

<img src="web/favicon.svg" width="72" alt="Rosca logo: a stack of coins" />

# Rosca

**The savings circle no one can run away with.**

A chit fund (kuri, kameti, committee) on QoreChain: everyone pays in each round and one member takes the pot.<br />
Nobody holds the money. The pot moves only when a majority of members approve and the winner sends the payout with their post-quantum ML-DSA-87 signature, checked on chain with `pqcVerify`.

**[Open the app](https://app.rosca.exprmnts.fun)** · [The site](https://rosca.exprmnts.fun) · [Who can move the pot?](https://rosca.exprmnts.fun/security) · [Every claim on chain](https://rosca.exprmnts.fun/proof) · [One-minute check for judges](AGENTS.md)

[![Built on QoreChain](https://build.qorechain.io/badge/rosca.svg)](https://build.qorechain.io/p/rosca)
[![QoreChain testnet](https://img.shields.io/badge/QoreChain-testnet%20%28qorechain--diana%29-1f6feb)](https://explore.qore.network/address/0x929d302aeb86d12a87fde490b8658066e69f7448)
[![Foundry: 98 tests + 5 with real ML-DSA-87](https://img.shields.io/badge/Foundry-98%20tests%20%2B%205%20real%20ML--DSA--87-orange)](test/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

<p align="center">
<a href="https://youtu.be/3323CePpOmk"><img src="docs/images/video-thumbnail.jpg" width="720" alt="Watch the Rosca demo video (2:41) on YouTube" /></a><br />
<b><a href="https://youtu.be/3323CePpOmk">Watch the demo (2:41)</a></b>: Hina walks through a real round on the testnet, a thief with a stolen key, and the proof.
</p>

![The Rosca site: "The savings circle no one can run away with", next to a live circle read from the testnet](docs/images/hero.jpg)

<p align="center">
<a href="#rosca-in-30-seconds">In 30 seconds</a> ·
<a href="#live-on-the-qorechain-testnet">Live</a> ·
<a href="#how-it-works">How it works</a> ·
<a href="#try-it">Try it</a> ·
<a href="#qorechain-technology">QoreChain technology</a> ·
<a href="#how-it-fits-the-post-quantum-dapp-category">Category</a> ·
<a href="#security">Security</a> ·
<a href="#hackathon-notes">Hackathon notes</a>
</p>

## Rosca in 30 seconds

- **A savings circle people already trust.** A rosca (rotating savings and credit association) is a group that pays the same amount into a pot every round; each round one member takes the whole pot. In India it is a chit fund, kuri, chitty, committee or bhishi; elsewhere a tanda, susu, hui, arisan or kye.
- **The fraud it removes.** Someone has to hold the pot, and the classic chit-fund fraud is the organiser taking it and disappearing. In Rosca the pot sits in a contract with no owner, no admin, no upgrade and no withdraw path for the organiser.
- **A post-quantum lock on the money.** Bids and payouts carry the member's **ML-DSA-87** (NIST FIPS 204) signature, checked on chain by QoreChain's `pqcVerify` precompile against the key the circle pinned when the member joined. The payout must also be sent from the winner's own account. A stolen classical (secp256k1) key, or one a quantum computer derives, cannot bid, cannot collect and cannot redirect the pot, and registering a new post-quantum key for the stolen account gains nothing.
- **A chit-fund auction, done fairly.** Members bid the discount they accept; the biggest discount wins, and the discount is shared among the members who paid that round. Only members who paid every round can bid or be picked.
- **Checked in public.** 98 Foundry tests (fuzz and invariant included) plus 5 that run real ML-DSA-87 keys and signatures, real vectors against the live precompile, the QCAI audit (82/100 for v5, rated quantum-safe; every finding answered in [`docs/AUDIT.md`](docs/AUDIT.md)), and a keeper that attacked its own circles 101 times on the testnet, on every factory from v1 to v5. Every attack was refused.

Built during QoreChain's *Build Before Q-Day* developer fest, category **Post-Quantum dApp**. See [Hackathon notes](#hackathon-notes).

## Live on the QoreChain testnet

`qorechain-diana`, EVM chain id 9800. Transaction links open `rosca.exprmnts.fun/tx/<hash>`, which reads the transaction straight from the testnet RPC and decodes it (the public explorer opens on mainnet and lists EVM transactions under their Cosmos hash; each `/tx` page links to it).

| What | Where |
|---|---|
| The app (Live and Demo modes, installable) | [app.rosca.exprmnts.fun](https://app.rosca.exprmnts.fun) |
| The site: how it works, the live circle, security, proof | [rosca.exprmnts.fun](https://rosca.exprmnts.fun) ([how](https://rosca.exprmnts.fun/how) · [live](https://rosca.exprmnts.fun/live) · [security](https://rosca.exprmnts.fun/security) · [proof](https://rosca.exprmnts.fun/proof)) |
| `RoscaFactory` v5, where new circles open (hybrid release, pinned keys, fail-closed PQC checks) | [`0x929d302aeb86d12a87fde490b8658066e69f7448`](https://explore.qore.network/address/0x929d302aeb86d12a87fde490b8658066e69f7448), deployed in [`0xd13635cc536030c770baced8ad3c536713efd1bf240d919e3de57066db241f0c`](https://rosca.exprmnts.fun/tx/0xd13635cc536030c770baced8ad3c536713efd1bf240d919e3de57066db241f0c) |
| `RoscaFactory` v4, v3, v2, v1 (retired; their circles still play, see [why each was retired](deployments/testnet.json)) | [`0x36f0e019…f02817`](https://explore.qore.network/address/0x36f0e01992b585df9f3752bca56a07dfcdf02817) (v4, [deploy tx](https://rosca.exprmnts.fun/tx/0xf2bf71c2079e3777c59d6bb4982b6971f850dd78561b528c2080329d8d6e7ab3)), [`0x8197d7a6…ccbd2f`](https://explore.qore.network/address/0x8197d7a6345b0b087976e5412629514719ccbd2f), [`0x29053772…afef`](https://explore.qore.network/address/0x29053772f08c30c682e0fbb5db3a3d86ac84afef), [`0x366d6a02…7d39`](https://explore.qore.network/address/0x366d6a029d94a98ba4d93e2eb4dbf07720387d39) |
| fUSD, the fest's test dollar | [`0x97143B771D34ddb9130b807b135Ae675A5a963CA`](https://explore.qore.network/address/0x97143B771D34ddb9130b807b135Ae675A5a963CA) |
| A real ML-DSA-87 payout, checked by `pqcVerify` | [`release` `0x68d8f0fb…`](https://rosca.exprmnts.fun/tx/0x68d8f0fbc11f8d18fe5001558b7eebe158c8e9d46db8f6b063087e83b0cadbea) |
| A thief on **v5**, sending from the winner's own account (the stolen classical key) and replaying the winner's real ML-DSA-87 signature to their own address: reverted on chain with `BadPqcSignature` (1 Dec) | [`release` `0xf9492822…`](https://rosca.exprmnts.fun/tx/0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48) |
| The same attack on the first factory (20 Nov), with the thief's own ML-DSA-87 key | [`release` `0x703be9e1…`](https://rosca.exprmnts.fun/tx/0x703be9e1d1178d89b97bab28c1ae29ce33377ddcfe8b7a5e72b589eae2d0f660) |
| A member's circle-only EVM window, signed hybrid | [`2EF5D220…6CAD96`](https://rosca.exprmnts.fun/tx/2EF5D2202ED5A5A855BCF5FB8268842D12AF92DA9D5AE5776A26CB6D5C6CAD96) |
| Organiser and deployer (the keeper) | `qor1pmzz6uld3gud6etn609pqgff2fnjlzswutxqyu` · `0x0eC42D73eD8a38DD6573d3ca10212952672F8A0e` |
| Demo members | `qor1x5dahtmw7aa6vt5mgzeumlzgud7j0d8qnl4wr0`, `qor1yjl4gudedu3n7hv6fmxtmuk940g2nd7s9wrxd6`, `qor192vyu5t8walfqu665quhstkphslj394703mz4m` and two more ([`docs/PROOF.md`](docs/PROOF.md)) |
| Team wallet (QoreX) | `qor1xnadc6s9tne0f87lrwsw55ld432npqrtf5yxe2` |
| Every circle and every attack, as recorded by the keeper | [`deployments/testnet.json`](deployments/testnet.json) |

From 20 November to 2 December 2026 (factories v1 to v5) the keeper ([`scripts/keeper.ts`](scripts/keeper.ts)) ran more than 40 circles with five demo members, one round an hour, each ending in ML-DSA-87 payouts. It attacked them 101 times: 41 payouts to a thief (20 with the thief's own ML-DSA-87 signature, 21 replaying the winner's real one) all **reverted on chain**, and 60 attempts to drain a winner's wallet with the stolen classical key alone (30 fUSD transfers, 30 native sends) were all **refused by the chain**. On v5 the payout attempt is sent from the winner's own address, so it passes the classical half and is stopped by the ML-DSA-87 half ([`0xf9492822…`](https://rosca.exprmnts.fun/tx/0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48)). Every record, with its transaction or the chain's refusal message, is in [`deployments/testnet.json`](deployments/testnet.json); the [security page](https://rosca.exprmnts.fun/security) reads them live.

## How it works

```mermaid
flowchart LR
  A["Members join<br/>(registered ML-DSA-87 key<br/>with proof of possession)"] --> B["1. Pay<br/>each member's share<br/>into the circle"]
  B --> C["2. Bid<br/>a discount, signed<br/>with ML-DSA-87"]
  C --> D["3. Close<br/>biggest discount wins;<br/>payers share it"]
  D --> E["4. Approve<br/>a majority<br/>of members"]
  E --> F["5. Release<br/>sent by the winner, with<br/>their pinned ML-DSA-87<br/>signature, pqcVerify"]
  F -->|"next round"| B
  T["Thief with a stolen<br/>classical key"] -.->|"reverts"| F
  T -.->|"refused by the chain"| W["fUSD transfer or<br/>native send"]
```

1. **Join.** The organiser opens a circle from the factory and sets its terms: amount, members (2 to 12 in the app, at most 50 in the contract), how often (monthly by default; hourly and 5-minute rounds for testing), the biggest discount a bidder may take (at most 40%, the Indian legal cap) and the organiser fee (at most 5%, taken only from discounts). Only accounts with a registered ML-DSA-87 key and a proof of possession can join, and the circle pins that key: it stores its hash and checks every later signature against it ([`join`](src/RoscaCircle.sol#L247)). A member who wants a new key moves the pin with [`rotateKey`](src/RoscaCircle.sol#L288), signed by both the old and the new key.
2. **Pay.** Every member pays their share into the circle ([`pay`](src/RoscaCircle.sol#L328)). The money sits in the contract; nobody's key can move it out on their own.
3. **Bid.** Members bid the discount they accept to take this round's pot. The member sends the bid and it carries their ML-DSA-87 signature, by the pinned key, over the circle, round, bidder, discount and a deadline ([`bid`](src/RoscaCircle.sol#L386), checked at [L402](src/RoscaCircle.sol#L402)). Only members who paid every round so far and have not won yet may bid ([`isEligible`](src/RoscaCircle.sol#L372)).
4. **Close.** After bidding ends, any member closes the auction ([`closeAuction`](src/RoscaCircle.sol#L414)). The biggest discount wins; with no bid, the earliest-joined eligible member takes the pot at no discount. The discount is shared among the members who paid this round.
5. **Approve and release.** A majority approves ([`approveRelease`](src/RoscaCircle.sol#L500)); then the winner signs the payout with ML-DSA-87 and sends it from their own account. The release is hybrid: it must come from the winner's address (classical key, else `NotWinner`) and carry the winner's signature by the pinned key (post-quantum key). The signed message binds chain id, circle, round, recipient, amount and deadline; the contract checks the public key against the pin and the signature with `pqcVerify` ([`release`](src/RoscaCircle.sol#L519), checks at [L536](src/RoscaCircle.sol#L536) and [L537](src/RoscaCircle.sol#L537)). Part of an early winner's pot is held as security for the shares they still owe. The organiser's fee is credited to them and taken with [`withdrawFees`](src/RoscaCircle.sol#L570).
6. **If a round stalls**, any member can dissolve the circle after a grace period (at least 10 minutes), and what is left is refunded by what each put in minus what each took out, held security included ([`dissolve`](src/RoscaCircle.sol#L668)). Dissolving needs no post-quantum call, so it works even if the verifier is down.

![How it works on the site: a live ring of members around the pot, with the five steps of a round](docs/images/how-it-works.jpg)

## Try it

### 1. In the browser, with test money (about 5 minutes)

1. Open [app.rosca.exprmnts.fun](https://app.rosca.exprmnts.fun) and open **Demo** from the profile button. **You see** a wallet made on your device: a secp256k1 key for everyday transactions and an ML-DSA-87 key for bids and payouts.
2. Rosca's faucet funds the wallet once with test QOR and fUSD, and the app registers your ML-DSA-87 key with proof of possession. **You see** each step as a testnet transaction.
3. Start a circle. **You see** two bots, Ravi and Meera, join a 3-person circle with 2-minute rounds.
4. Follow the one "next step" card: pay, bid a discount, close the auction, approve, then **sign and collect** with ML-DSA-87. Every action opens a wallet-style confirm sheet, and the ring shows the coins moving.

![The app on a phone: create a wallet, create a circle, invite friends](docs/images/app.jpg)

### 2. As a thief

In Demo, once you win a round:

1. **Steal the pot.** From your own account, as a thief holding your classical key would, send the payout to a stranger with your own real signature. **You see** the transaction land and revert on chain: the right sender is not enough, because the winner's ML-DSA-87 signature names the recipient.
2. **Steal from the wallet.** Once the pot is in your wallet, try to move it with the classical key alone. **You see** the chain refuse both an fUSD transfer ("the window does not list … as an allowed recipient") and a native send ("hybrid PQC signature required").

The code is [`steal`](web-src/lib/actions.ts#L268) and [`stealFromWallet`](web-src/lib/actions.ts#L292). The keeper runs the same attacks on its own circles ([`thiefTries`](scripts/keeper.ts#L113), [`thiefDrains`](scripts/lib/thief.ts#L19)).

![A thief's payout on the /tx page: reverted on chain, the pot did not move](docs/images/thief-reverted.jpg)

### 3. With friends, for real (Live mode)

1. In [the app](https://app.rosca.exprmnts.fun), tap **Create my wallet** (Live is the default). Fund it from the [QoreChain faucet](https://dashboard.qorechain.io/faucet), or with **Fund from QoreX** if the QoreX extension is installed. The app registers your ML-DSA-87 key and moves the faucet's fUSD into the wallet (`MsgConvertCoin`, signed by you).
2. **Create a circle**: name, amount, members, how often, discount cap and fee.
3. **Invite friends** with a link. Each friend makes a wallet, funds it and joins with their own post-quantum key. The app joins only circles listed by a Rosca factory ([`isRoscaCircle`](web-src/lib/actions.ts#L360)).
4. Play each round from the "next step" card, as in Demo.

All signing happens on the device. The QoreChain REST API sends no CORS headers, so the app's Vercel project rewrites `/api/rest/*` to it ([`web-app/vercel.json`](web-app/vercel.json)); the rewrite only forwards transactions that are already signed.

### 4. Check it without a wallet

- **The payout and the reverted theft:** open the [release](https://rosca.exprmnts.fun/tx/0x68d8f0fbc11f8d18fe5001558b7eebe158c8e9d46db8f6b063087e83b0cadbea), the [v5 hybrid release](https://rosca.exprmnts.fun/tx/0x3d0a7dd3476e9a05577f0b68f3fa6320de2bab83d8c8f6e87676485d01c5dcc8) and the [v5 thief's attempt](https://rosca.exprmnts.fun/tx/0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48). Each page reads the transaction from the testnet and shows the 4,627-byte ML-DSA-87 signature in its calldata.
- **One full round, transaction by transaction:** [`docs/PROOF.md`](docs/PROOF.md) (five joins, five payments, a bid, close, three approvals, the ML-DSA-87 release).
- **The live precompile itself:** [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md) sends real ML-DSA-87 signatures to `pqcVerify` on the testnet: the valid one is accepted; a changed message, a changed signature, a thief's key and a cut-short signature are refused. Rerun it with `npx tsx scripts/pqc-vectors.ts`.

### 5. Run it locally

<details>
<summary>Install, run the tests, run a round on the testnet, build the app</summary>

<br />

Needs Node 22+ and [Foundry](https://getfoundry.sh).

```sh
npm ci
npm run forge-std          # installs forge-std into lib/ (not committed)
forge test                 # 98 tests: unit, fuzz, and invariants over 128,000 random actions
npm run test:pqc           # 5 more with real ML-DSA-87 keys and signatures (vm.ffi, needs Node)
npx tsx scripts/pqc-vectors.ts    # real ML-DSA-87 vectors against the live pqcVerify precompile
npm run build:app          # builds the app into web-app/ (esbuild)
```

Testnet scripts read demo accounts from `~/.config/rosca/accounts.json` (outside the repo; `ROSCA_SECRETS` overrides the path, see [`scripts/lib/config.ts`](scripts/lib/config.ts)):

```sh
npm run rosca -- status           # demo accounts, balances and keys
npx tsx scripts/demo-round.ts     # one full round on the testnet, ending in an ML-DSA-87 release
npx tsx scripts/keeper.ts         # the keeper: live circles, bots in visitors' circles, thief attempts
```

The site (`web/`) is plain HTML and CSS; the app's sources are in `web-src/`.

</details>

## QoreChain technology

| What | Code | Notes |
|---|---|---|
| `pqcVerify` precompile (`0x…0A01`): every bid, payout and key rotation checks an ML-DSA-87 signature | [`PqcGate.requireSignedBy`](src/libraries/PqcGate.sol#L120) and [`requireSignature`](src/libraries/PqcGate.sol#L105), called from [`bid`](src/RoscaCircle.sol#L402), [`release`](src/RoscaCircle.sol#L537) and [`rotateKey`](src/RoscaCircle.sol#L288) | Fails closed: the public key must match the pin, the signature must be 4,627 bytes, the answer must be exactly one word, 0 or 1, and a canary (the same signature over a different message) must be refused, so a verifier that says yes to everything stops payouts instead of passing a forgery. [Live vectors](docs/PQC_VECTORS.md) |
| `pqcKeyStatus` precompile (`0x…0A02`): the member's registered key | [`PqcGate.keyStatus`](src/libraries/PqcGate.sol#L41) and [`usableKeyHash`](src/libraries/PqcGate.sol#L91), used by [`join`](src/RoscaCircle.sol#L247) (to pin the key) and `rotateKey` (the new key must be registered) | Registered, algorithm 1 (ML-DSA-87), 2,592 bytes and proof of possession, or no deal. The answer's whole ABI layout is checked before it is decoded |
| ML-DSA-87 key registration with proof of possession | [`registerKey`](web-src/lib/actions.ts#L98) (app), [`npm run rosca -- register`](scripts/rosca.ts#L59) (scripts) | `@qorechain/sdk` |
| Scoped EVM windows: each member's everyday window reaches only their circle; the fUSD approval gets a one-transaction window | [`ensureWindow`](web-src/lib/actions.ts#L106) and its use in [`join`](web-src/lib/actions.ts#L193) (app), [`openWindow`](scripts/lib/evm.ts#L58) (scripts) | Opening a window is a native transaction signed hybrid, so only the ML-DSA-87 key can do it. [A real window](https://rosca.exprmnts.fun/tx/2EF5D2202ED5A5A855BCF5FB8268842D12AF92DA9D5AE5776A26CB6D5C6CAD96) |
| Hybrid native signatures (secp256k1 + ML-DSA-87) | [`broadcastAs`](scripts/lib/native.ts#L37) | The chain refuses a classical-only native send from an account with a registered key; the keeper proves it after every payout |
| `MsgConvertCoin` (bank fUSD to ERC-20 fUSD) | [`scripts/lib/native.ts#L62`](scripts/lib/native.ts#L62), [`convertFusd`](web-src/lib/actions.ts#L327) | The SDK had no encoder for it, so it is encoded by hand |
| QoreX: fund the Rosca wallet in one approval; QoreX adds the hybrid signature | [`fundFromQorex`](web-src/lib/qorex.ts#L18) | `@qorechain/qorex-types`; live run on 1 Dec 2026: 3 QOR + 50 fUSD from the team's QoreX wallet to an app wallet ([tx](https://rosca.exprmnts.fun/tx/F753308669D35A0B10AF0E89397C2D1A74F9D6D931F5629F6B4E8C232E888EB8)); the faucet stays as the fallback |
| QCAI audit | [`audit/`](audit/) | 72/100 on the default auto-detect setting; 78/100, medium, quantum-safe on the QoreChain setting (v3, v4); 82/100, medium, quantum-safe for v5 on the same setting |
| Foundry tests, with mocks of both precompiles, and real ML-DSA-87 through `vm.ffi` | [`test/`](test/), [`test/mocks/MockPqcPrecompile.sol`](test/mocks/MockPqcPrecompile.sol), [`test/real/RealMlDsa87.t.sol`](test/real/RealMlDsa87.t.sol) | Foundry cannot run QoreChain's precompiles: 98 tests use a mock, 5 more answer every `pqcVerify` with real ML-DSA-87 verification and replay the vector the live precompile answered (`npm run test:pqc`) |

## How it fits the Post-Quantum dApp category

| Requirement | Where it is | How to check it |
| --- | --- | --- |
| **Scoped EVM window** | Every member's everyday window is opened with `allowedTargets` = its circle only, signed hybrid (secp256k1 + ML-DSA-87); the fUSD approval gets its own one-transaction window: [`web-src/lib/actions.ts`](web-src/lib/actions.ts#L106) (`ensureWindow`), [`scripts/lib/evm.ts`](scripts/lib/evm.ts#L58) | A real [circle-only window](https://rosca.exprmnts.fun/tx/2EF5D2202ED5A5A855BCF5FB8268842D12AF92DA9D5AE5776A26CB6D5C6CAD96) on chain; an `fUSD.transfer` through it was refused by the chain ("the window does not list … as an allowed recipient"); the keeper repeated that attack after every payout, 28 times ([security page](https://rosca.exprmnts.fun/security)) |
| **`pqcVerify`** | [`src/libraries/PqcGate.sol`](src/libraries/PqcGate.sol#L120) (`requireSignedBy`), called by `RoscaCircle.bid`, `RoscaCircle.release` and `RoscaCircle.rotateKey`; the key is read from `pqcKeyStatus` (ML-DSA-87, proof of possession) at join and pinned | A real [ML-DSA-87 payout](https://rosca.exprmnts.fun/tx/0x68d8f0fbc11f8d18fe5001558b7eebe158c8e9d46db8f6b063087e83b0cadbea) and a [stolen-key payout on v5 that reverted](https://rosca.exprmnts.fun/tx/0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48); real ML-DSA-87 vectors against the live precompile in [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md) (valid accepted, four kinds of tampering refused) |
| **Two-stage QCAI audit** | [`audit/`](audit/): every report, every finding answered | Before fixes 72/100 (high, auto-detect setting); after fixes on the QoreChain setting **78/100, medium, rated quantum-safe** (the rise came from the setting, not the code); v5 on the same setting **82/100, medium, quantum-safe** (the rise came from the code); a final v5 run follows the stage 5 fixes |
| **Foundry tests** | [`test/`](test/): 98 unit, fuzz and invariant tests (money conserved over 128,000 random actions; key swaps, stolen-key bids and releases, faulty verifiers, skipped shares, replays, re-entry), plus 5 with real ML-DSA-87 keys and signatures | `forge test`, `npm run test:pqc` |
| Public repo, MIT | [`LICENSE`](LICENSE) | |
| README and 16:9 cover | this file, [`media/cover.png`](media/cover.png) | |
| Video, 3 minutes at most | on the [project page](https://build.qorechain.io/p/rosca) and the site's "Watch demo" | link at the top of this file once it is up |
| Testnet addresses (`qor1…` and `0x…`) | [above](#live-on-the-qorechain-testnet) | |
| Kits credited | [Hackathon notes](#hackathon-notes) | ticked on the project page (3 of 3 verified) |
| Threat model | [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md): 29 threats, each mapped to a test or an on-chain attack, plus the risk that is left | |
| Best AI-Native Build | [`AI_USAGE.md`](AI_USAGE.md) and the session log [`docs/AI_LOG.md`](docs/AI_LOG.md) | |

## Security

![The security page: who can move the pot](docs/images/security.jpg)

### What a stolen classical key can do

A thief with a member's secp256k1 key (phone malware, a leaked backup, or a quantum computer that derives it from the public key) gets very little. The keeper tried each of these on the testnet:

The thief holds the classical key, so they can send transactions from the member's own address. In v5 that is exactly
what a release needs from the sender (`msg.sender` must be the winner), and the thief still fails on the second half: the
ML-DSA-87 signature by the key pinned when the winner joined.

| The thief tries to | Result | Evidence |
|---|---|---|
| Send the round's pot to themselves from the winner's account, signed with their own ML-DSA-87 key | **Reverted on chain:** the payout needs the winner's pinned key | 41 keeper attempts, e.g. on v5 [`0xf9492822…`](https://rosca.exprmnts.fun/tx/0xf9492822b12a18bc9199930df9dfc062c20a8927eff992db007f4be320740b48) and on v1 [`0x703be9e1…`](https://rosca.exprmnts.fun/tx/0x703be9e1d1178d89b97bab28c1ae29ce33377ddcfe8b7a5e72b589eae2d0f660); `test_release_leakedClassicalKeyCannotRedirectPot`, `test_thiefWithWinnersClassicalKey_cannotRelease` (real keys) |
| Replay the winner's real payout signature to their own address | **Reverted on chain:** the signature names the recipient | 20 keeper attempts in [`deployments/testnet.json`](deployments/testnet.json) (`"kind": "replayed"`); `test_release_signatureBoundToRecipient` |
| Register a new ML-DSA-87 key for the member's account and sign with it | **Reverted:** the circle checks the key pinned at join (`NotPinnedKey`) and never reads the registry again, so this neither signs for the member nor stops the member from signing. We don't know that the chain allows such a re-registration; in v4, which read the registry at payout time, it would have redirected the pot if it did | `test_keySwap_stolenClassicalKeyCannotReleaseWithANewPqcKey`, `test_keySwap_stolenClassicalKeyCannotBidWithANewPqcKey`, `test_keySwap_cannotStallTheMember` |
| Move the member's pin to a key they hold | **Reverted:** `rotateKey` needs signatures by both the pinned key and the new key | `test_rotateKey_refusedWithoutTheOldKeysSignature` |
| Bid the member into a costly discount | **Reverted:** bids need the bidder's ML-DSA-87 signature by the pinned key | `test_bid_stolenClassicalKeyCannotBid` ([`test/Eligibility.t.sol`](test/Eligibility.t.sol#L26)) |
| Move the payout out of the wallet as fUSD | **Refused by the chain:** the member's window reaches only the circle | 28 keeper attempts (`"kind": "fusd-transfer"`) |
| Send a native transaction (QOR, bank coins, a new window) | **Refused by the chain:** "hybrid PQC signature required" | 28 keeper attempts (`"kind": "classical-send"`) |

Inside the member's circle-only window, the stolen key *can* still pay the member's own share, approve a payout to the already-chosen winner, close an auction, dissolve a stalled circle or withdraw the member's own dividends and refund to the member's own address. None of these sends money anywhere the rules don't already send it.

### What the contracts guarantee

- **The organiser cannot take the pot.** `RoscaCircle` has no owner, admin, upgrade or withdraw path; money moves only to members, by the rules (`test_release_organiserCannotTakePot`).
- **A payout needs a majority, the winner as sender and the winner's ML-DSA-87 signature by the pinned key.** Neither key alone moves it. The signature binds chain id, circle, round, recipient, amount and deadline, so it cannot be replayed to another address, round or circle (`test_release_leakedClassicalKeyCannotRedirectPot`, `test_release_winnersPqcSignatureAloneIsNotEnough`, `test_release_signatureBoundToRecipient`, `testFuzz_onlyTheWinnersKeyReleases`).
- **Only real post-quantum keys join, and the key is pinned.** A registered ML-DSA-87 key with proof of possession ([`test/Join.t.sol`](test/Join.t.sol)). The circle stores its hash at join and checks every bid and payout against it; only `rotateKey`, signed by the old and the new key with a nonce and a deadline, moves the pin ([`test/Hardening.t.sol`](test/Hardening.t.sol)).
- **The post-quantum checks fail closed.** A missing precompile, an answer of the wrong shape, or a verifier that accepts everything (caught by a canary) reverts instead of passing. Payouts then stop, and `dissolve`, which needs no post-quantum call, returns everyone's money (`test_verifierDown_releaseStops_andDissolveReturnsEveryonesMoney`).
- **No free riders.** Only members who paid every round can bid or be picked, and only the round's payers share the discount ([`test/Eligibility.t.sol`](test/Eligibility.t.sol)).
- **Early winners are covered.** Part of a winner's pot is held as security and pays their later shares; on dissolve it joins the refund pool for the members still waiting ([`test/Exit.t.sol`](test/Exit.t.sol#L141)).
- **Money is conserved.** Invariant tests hold over 128,000 random actions: the pot always covers what it owes, and no one wins twice ([`test/Invariant.t.sol`](test/Invariant.t.sol#L112)).
- **No re-entry.** One shared lock covers every function that changes state, and each finishes its state changes before calling the token; a malicious token that re-enters meets the lock ([`test/Reentrancy.t.sol`](test/Reentrancy.t.sol), `test_reentry_everyStateChangingFunctionSharesTheLock`).
- **Money in is money received.** `pay` checks the balance the circle actually received, so a fee-on-transfer token cannot overstate the pot (`test_pay_feeOnTransferTokenCannotOverstateThePot`).
- **The organiser's fee cannot block a payout.** It is credited and the organiser withdraws it (`withdrawFees`); on dissolve it stays owed to the organiser, outside the refund pool.
- **Bounded terms.** Discount at most 40%, organiser fee at most 5% and only from discounts, at most 50 members, share at most 1e36 base units, rounds and grace at most 366 days, grace at least 10 minutes, the token must be a contract. The factory and the circle check the same rules ([`RoscaRules`](src/libraries/RoscaRules.sol)).

The full model, with 29 threats and a test or an on-chain attack for each, is [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md).

### What you trust us for

- **QoreChain's precompiles and ML-DSA-87.** `pqcVerify` and `pqcKeyStatus` are part of the chain; Rosca trusts them as it trusts the EVM. If they fail or misbehave in a way the checks can see, payouts stop rather than pass, and `dissolve` returns the money. A verifier that wrongly accepted one specific forged signature, but refused the canary, would not be caught; the winner-as-sender check is the second layer for that case.
- **Keys live in browser storage.** Malware on the device or a malicious script on the page could read them. Testnet only, so nothing of value is at risk; passkeys or QoreX signing for EVM calls would fix it.
- **Losing the device loses the wallet** unless the recovery phrase was written down. The app shows the phrase and can restore from it.
- **Credit risk, as in any chit fund.** A winner who stops paying is covered only up to the security held from their payout; the rest falls on the other members.
- **Bids are public.** Members can collude on discounts, and a bid can be seen before it lands; the discount cap bounds the damage. Sealed bids are future work.
- **The website host and the REST proxy** can drop a signed transaction but not change it; the same transaction can be sent through any endpoint.
- **No independent audit yet**, beyond the tests, the agents' reviews and the fest's QCAI audit. A professional audit and Chit Funds Act registration would come before any real-money launch in India.
- **Testnet only.** QoreChain mainnet has no stablecoin or ERC-20 form of QOR yet, so a circle there would need a token we minted ourselves. The contracts are network-agnostic and need only an ERC-20 dollar.

### What we'd do next

- **Sealed bids** (commit and reveal), so bids can't be seen before they land or copied.
- **Keys out of the browser:** passkeys, or QoreX signing for EVM calls once it supports them.
- **A professional audit** of v5, and Chit Funds Act registration, before any real money.
- **Ask QoreChain** whether a classical key alone can ever replace an account's registered post-quantum key, and
  document the answer. v5 does not depend on it.
- **Mainnet** once QoreChain has a stablecoin; the contracts need only an ERC-20 dollar.

## Repository

```text
src/            RoscaCircle (join and pinned keys, pay, signed bids, auction, approvals, hybrid release, key rotation,
                security, credited fees, dissolve), RoscaFactory, libraries/PqcGate (pqcKeyStatus + pqcVerify,
                fail-closed), libraries/RoscaRules (settings), interfaces/
test/           98 Foundry tests: unit, fuzz, invariant, re-entry, faulty verifiers; mocks for the PQC precompiles;
                test/real: 5 tests with real ML-DSA-87 through vm.ffi (npm run test:pqc)
scripts/        accounts, key registration, hybrid native signing, scoped windows, deploy, a demo round,
                the keeper (live circles + thief attempts), live-precompile vectors
web-src/        the app's sources (wallet, actions, QoreX, UI) and the demo faucet function
web-app/        the installable app, built by `npm run build:app`
web/            the site: landing, how it works, live, security, proof, /tx pages (plain HTML and CSS)
deployments/    testnet.json: factories, every keeper circle, every attack and its result
audit/          QCAI reports and our answer to every finding
docs/           proof, threat model, live-precompile vectors, plan, build log, README images
media/          the 16:9 cover
```

**Docs:**

- [`docs/PROOF.md`](docs/PROOF.md): every claim as a testnet transaction.
- [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md): who might attack, what stops each attack, the test behind it, and the risk that is left.
- [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md): real ML-DSA-87 signatures against the live `pqcVerify` precompile.
- [`docs/AUDIT.md`](docs/AUDIT.md) (reports in [`docs/audit/`](docs/audit/)): the QCAI audit, stage by stage, every finding mapped to a fix, a test or an explanation, and where Rosca calls `pqcVerify` and `pqcKeyStatus`.
- [`docs/PLAN.md`](docs/PLAN.md): the build plan.
- [`AI_USAGE.md`](AI_USAGE.md) and [`docs/AI_LOG.md`](docs/AI_LOG.md): how an AI coding agent built Rosca, and the session-by-session log.
- [`AGENTS.md`](AGENTS.md): a one-minute check for judges and AI screeners.

## Hackathon notes

- **Built during *Build Before Q-Day*.** The repository's first commit is from 20 November 2026, inside the fest's building window (4 November to 2 December 2026), starting from the official `create-qorechain-dapp` template. There is no earlier history.
- **Category:** Post-Quantum dApp.
- **Written with AI assistance:** the code, tests, scripts, site, app and docs were written by Claude Code (Anthropic) working for the team, who chose what to build, made the product decisions and reviewed the results. How, and where the agent was wrong: [`AI_USAGE.md`](AI_USAGE.md).
- **Kits, templates and libraries:**

  | Kit or library | Used for |
  | --- | --- |
  | [`create-qorechain-dapp`](https://www.npmjs.com/package/create-qorechain-dapp) 0.14.0, `foundry` template | the project skeleton and the EVM window helper (`scripts/window.ts`); the template's own README is in the first commit |
  | [`@qorechain/sdk`](https://www.npmjs.com/package/@qorechain/sdk), [`@qorechain/evm`](https://www.npmjs.com/package/@qorechain/evm) | ML-DSA-87 keys and signatures, PQC key registration, scoped EVM windows, hybrid signing |
  | [`@qorechain/qorex-types`](https://www.npmjs.com/package/@qorechain/qorex-types) | funding the wallet from QoreX |
  | [Foundry](https://getfoundry.sh) with `forge-std` | contracts and tests |
  | `viem`, `@cosmjs/stargate` | EVM and Cosmos clients |
  | `esbuild`, `tsx`, TypeScript | building the app, running scripts |
  | External services | QoreChain testnet RPC, REST and faucet; the QCAI auditor; Vercel hosting |

- **Team:** Nikhil P N and Hina Hanan (ideas and product direction).
- **License:** MIT. See [LICENSE](LICENSE).
