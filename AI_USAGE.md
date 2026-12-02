# How AI built Rosca

Rosca was built by a two-person team working with an AI coding agent, [Claude Code](https://claude.com/claude-code)
(Anthropic), running in a terminal on our own always-on Linux machine and driven from a phone.

- **Written by the agent:** all of the code, tests, scripts, the site, the app and the docs in this repository, starting
  from the official `create-qorechain-dapp` Foundry template.
- **Done by the humans:** choosing what to build, the product and design decisions, reviewing every version on a phone and
  a laptop, and every step only a person can do: signing in, typing SMS codes, and approving anything that could cost money.
- **Commits:** made by the agent in small, one-concern steps during the fest (113 on 20 Nov, 30 on 21 Nov, 24 on 22 Nov,
  30 on 23 Nov, then docs, and the v5 hardening branch on 1 Dec), under the owner's git name with a `Co-Authored-By` line.

The session-by-session log, with each brief, what the agent did, what the humans decided and the commits that show it, is
[`docs/AI_LOG.md`](docs/AI_LOG.md). This file covers what the Best AI-Native Build award asks for: **the workflow**, **the
generated work** and **the human contribution**, plus how each part was checked and where the agent was wrong.

## 1. The workflow

Every feature went through the same loop:

1. **Brief.** The owner asks in plain words, often voice-typed from a phone: "make it app-first", "a demo mode and a live
   mode", "is a 3-minute round really a savings circle?".
2. **Research before building.** The agent reads the fest rules, the QoreChain SDK source in `node_modules`, the chain itself
   (`cast`, REST queries) and the web, and reports what it found, with sources, before writing code. Before choosing round
   lengths it checked how real chit funds work and the limits in India's Chit Funds Act (discount cap 40%, organiser
   commission up to 7%), then made monthly the default and kept short rounds for testing and the demo.
3. **Small commits.** One concern per commit (a contract function, a test, a CSS block, a doc section), pushed as it goes.
4. **Prove it on chain.** Nothing counts as done until it has worked on the QoreChain testnet: a deploy, a real round, a
   reverted attack, or a full app flow clicked through in a headless browser.
5. **Look at it.** For anything visual the agent takes screenshots at phone and desktop sizes, reads them and fixes what
   looks wrong before showing the owner.
6. **Owner review.** The owner tries it and sends feedback with screenshots. The agent pushes back when it disagrees (it
   kept the organiser fee cap at 5% though the law allows 7%, to protect members) and otherwise builds what was asked.
7. **Notes.** At the end of each session the agent writes what it did, learned and left, so the next session continues
   without redoing research.

The agent had a terminal, a browser it could drive, the testnet, GitHub (`gh`) and Vercel. Outward or costly actions needed
the owner (section 7).

## 2. The generated work

| Area | What the agent produced | Where |
| --- | --- | --- |
| Research | Read the fest's project pages and rules, compared ideas, recommended a chit fund for the Post-Quantum dApp category; researched rosca cadence and the Chit Funds Act | [`docs/PLAN.md`](docs/PLAN.md) |
| Contracts | `RoscaCircle` (join with a pinned key, pay, signed bids, auction, approvals, hybrid ML-DSA-87 release via `pqcVerify`, two-key rotation, held security, credited fees, dissolve and refunds), `RoscaFactory`, `PqcGate` (fail-closed), `RoscaRules` | [`src/`](src/) |
| Tests | 98 Foundry tests: unit, fuzz, invariants over 128,000 random actions, re-entry with a malicious token, faulty verifiers; mocks of both PQC precompiles. Plus 5 tests that run real ML-DSA-87 keys and signatures through `vm.ffi` | [`test/`](test/), [`test/real/`](test/real/) |
| Live-precompile vectors | Real ML-DSA-87 keys and signatures sent to `pqcVerify` on the testnet, compared with the SDK's verifier | [`scripts/pqc-vectors.ts`](scripts/pqc-vectors.ts), [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md) |
| Chain scripts | Accounts, funding, key registration with proof of possession, circle-only EVM windows signed hybrid, a hand-encoded `MsgConvertCoin` (the SDK had none), deploy, a full demo round | [`scripts/`](scripts/) |
| The keeper | A service that runs demo circles, plays bots in visitors' circles, attacks every circle as a thief and records the chain's answer | [`scripts/keeper.ts`](scripts/keeper.ts), [`deployments/testnet.json`](deployments/testnet.json) |
| The app | Installable web app: wallet made on the device, Live and Demo modes, circle creator, invite links, confirm sheets, the money ring, the thief demo, funding from QoreX | [`web-src/`](web-src/), [`web-app/`](web-app/) |
| The site | Landing, How it works, Live, Security, Proof, and `/tx/<hash>` pages that read the testnet directly | [`web/`](web/) |
| Audit triage | Drove the QCAI dashboard, saved each report, answered every finding against the code and tests | [`audit/`](audit/) |
| Docs | README, proof, threat model, build log, this file | [`README.md`](README.md), [`docs/`](docs/) |

## 3. The human contribution

**Nikhil P N** (builder, registered on the fest):

- chose the idea from a shortlist, and the name Rosca so organisers recognise it;
- set the bar: a clean "safe money" design from a reference screenshot he sent, app-first, glass, simple;
- made the product calls: Live and Demo modes, the organiser sets the terms, one main button, monthly as the default, the
  order in which the review findings were fixed, and recording the video last;
- tested every version on his phone and laptop and sent screenshots of what was wrong;
- did what only a person can: signing in to Google, GitHub and the domain registrar, typing SMS codes, approving anything
  that could cost money;
- asked the questions that changed the design ("is a 3-minute round really a savings circle?", "what would mainnet cost?").

**Hina Hanan:** ideas and product direction.

The agent decided the technical details (contract design, security model, test strategy, gas tuning, the site and app
architecture). The owner reviewed results rather than every line of code, which is why the checks below matter.

## 4. How each part was checked

| Part | How it was checked | Where |
| --- | --- | --- |
| Contract rules | 98 Foundry tests; each threat in the threat model names its test; the fairness fix, the v4 rules and the v5 changes each came with tests that fail on the old code | `forge test`, [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md) |
| Money accounting | Invariants over 128,000 random actions: money conserved, the pot covers what it owes, no one wins twice | [`test/Invariant.t.sol`](test/Invariant.t.sol) |
| The real `pqcVerify` | The tests mock the precompile, so real ML-DSA-87 vectors were sent to the live one: the valid signature accepted, four kinds of tampering refused, every result matching the SDK. Since 1 Dec, 5 Foundry tests also run real ML-DSA-87 through `vm.ffi` and replay the vector the live precompile answered | [`docs/PQC_VECTORS.md`](docs/PQC_VECTORS.md), `npm run test:pqc` |
| On chain | A full round with a real ML-DSA-87 release; more than 40 keeper circles on factories v1 to v5; 101 thief attempts, every one reverted or refused | [`docs/PROOF.md`](docs/PROOF.md), [`deployments/testnet.json`](deployments/testnet.json) |
| Chain-level claims | "A stolen classical key cannot move fUSD or send a native transaction" was proven by sending those transactions and recording the chain's refusal, not assumed from docs | keeper `fusd-transfer` and `classical-send` records |
| The app, end to end | Headless-browser scripts clicked through Demo (wallet, test money, key, circle with bots, pay, bid, close, approve, steal, collect) at phone and desktop sizes, and Live with **two separate users** (organiser and invited friend) to a signed payout | run against the live app |
| Looks | Every screen checked by screenshot at phone and desktop sizes | |
| Independent review | Fresh agents, given only the fest's rules and the links, judged Rosca as a jury would: read the code, ran the tests, checked the chain; on 1 Dec a fresh reviewer read v4 and the first v5 draft | their findings became factory v4 and v5 |
| The auditor | QoreChain's QCAI, five runs so far, a sixth on the final v5; every finding answered | [`audit/README.md`](audit/README.md) |

## 5. Where the agent was wrong, and what caught it

| When | Mistake | Caught by | Fix |
| --- | --- | --- | --- |
| 20 Nov | Gas limits left loose; the testnet bills half the limit, not the gas used | the agent measuring receipts | estimate and add 30%; a payout fell from 0.14 to 0.055 QOR |
| 20 Nov | Guessed a function selector for `organiser()` | an on-chain call before shipping | the real selector from `cast sig` |
| 20 Nov | A bot ran out of test dollars in parallel circles, stalling two circles and burning gas on calls that could only revert | the agent reading the keeper's logs | bots top up, stalled circles are dissolved, and no call is sent if the chain says it will revert |
| 20 Nov | A glass highlight was drawn over text and greyed it out | screenshot review | moved beneath the content |
| 20 Nov | The app's offline cache read a response twice | code review | clone before caching |
| 20 Nov | The landing page showed a test circle a person had made | the owner's screenshot | the site shows only the keeper's circles |
| 21 Nov | `closeAuction` was open to anyone, and a circle's token could be an address with no code | QCAI stage 1 | members-only close, token must be a contract, tests for both (factory v2) |
| 21 Nov | On dissolve, a winner's held security went back to the winner, so members who never won lost money; the old test only checked that the pot emptied | the agent's own second review of the contract | security joins the refund pool; two tests that fail on the old code; factory v3 |
| 22 Nov | The home page could be dragged sideways on phones (a glow sat 18% past the screen edge) | the owner's phone screenshot | the page never scrolls sideways, whatever a decoration does |
| 22 Nov | A page load made about 170 chain requests, and the live note stayed on "Reading…" forever | the agent measuring a page load | batched JSON-RPC: under 12 requests |
| 22 Nov | Every explorer link in the docs opened a page that could not show it (the explorer opens on mainnet and only knows Cosmos hashes) | the agent opening its own proof links in a fresh browser | `/tx/<hash>` pages that read the testnet directly |
| 23 Nov | A member could skip shares, pay one round and still take that pot; bids needed only the classical key | two fresh review agents acting as judges | factory v4: signed bids, paid-every-round rule, six new tests |
| 23 Nov | "A leaked classical key moves nothing" was too strong: member windows also allowed fUSD, so the classical key could have moved a payout once it landed | the same review | circle-only windows, a one-transaction window for the fUSD approval, and a keeper attack after every payout that the chain refuses |
| 23 Nov | The tests proved the contract only against a mock of `pqcVerify` | the same review | real ML-DSA-87 vectors against the live precompile |
| 1 Dec | In v4, `release` checked the winner's signature against the registry's **current** key and anyone could submit it, so if the chain ever let a classical key re-register a post-quantum key, a thief with the winner's classical key could have redirected a pot. We have no evidence the chain allows it | an independent reviewer agent | v5: the key is pinned at join, `bid` and `release` take the public key and check it against the pin, and the winner must send the release |
| 1 Dec | The organiser's fee was pushed inside `release` (an organiser address that can't receive would block payouts), and a grace period could be 60 seconds | the same review | credited fees with `withdrawFees`; a 10-minute minimum grace |
| 1 Dec | Precompile answers were checked for length but not for layout; `rotateKey` did not check that the new key was registered; the factory did not check settings itself | QCAI stage 5 (v5, 82/100) | full ABI layout check of `pqcKeyStatus` answers, `NewKeyNotRegistered`, `RoscaRules` in the factory and the circle |
| 1 Dec | "Fund from QoreX" sent its two coins unsorted, which the chain refuses as `invalid coins`; built on 23 Nov but never run end to end because the QoreX wallet was locked | the first live run in the team's QoreX wallet (tx code 10) | sort the coin list by denom; the retry passed ([tx](https://rosca.exprmnts.fun/tx/F753308669D35A0B10AF0E89397C2D1A74F9D6D931F5629F6B4E8C232E888EB8)) |

## 6. Things that did not work, left in on purpose

- **The audit's default setting.** QCAI's "auto-detect" read the Solidity as Ethereum code: 72/100, high risk, quantum
  readiness not scored, on both the first and the fixed code. Only the QoreChain setting checks the ML-DSA-87 path (78,
  medium, quantum-safe). The rise from 72 to 78 came from the setting, not from code; the rise from 78 to 82 (v5) came from
  code, on the same setting. All runs are listed in [`audit/`](audit/) so the numbers compare fairly.
- **Mainnet.** QoreChain mainnet has no stablecoin and no ERC-20 form of QOR yet, so a savings circle there would need a
  token we minted ourselves. Rosca stays on the testnet with the fest's fUSD.
- **Keys in the browser.** The app keeps both keys in the browser that made them. Moving signing into QoreX would be better;
  QoreX is used today to fund the wallet in one approval.
- **An automatic git-push timer** was refused by the machine's safety checks, and the owner did not want one either: every
  push was made by the agent as it worked.

## 7. Guardrails

- **Testnet only.** Every key the agent created is a throwaway testnet key kept outside the repository.
- **Money needs a person.** The agent stops and asks before anything that could cost money. Test tokens came from the public
  QoreChain faucet.
- **Outward actions need a person.** Posting, creating accounts and DNS changes happen only when the owner asks; sign-ins and
  SMS codes are typed by the owner.
- **No AI at run time.** Rosca itself uses no model: the contracts and the app are deterministic, so nothing a model says can
  move a pot.

## 8. 1 Dec 2026: v5, made with AI

**Brief.** Harden the contracts for a final audit run, on a safe branch, without touching the live service.

**How the agents worked.**

- **An independent reviewer agent** (a fresh Claude Code agent, given the code and not our conclusions) found the v4
  weakness above: `release` used the registry's current key and anyone could submit it. It then reviewed the first v5
  draft and suggested passing the signer's public key into `bid` and `release` so the circle never reads the registry
  after join, crediting the organiser's fee instead of pushing it, two-key rotation with a nonce and a deadline, and a
  longer minimum grace period (commit `f8157d4`).
- **The agent** wrote the v5 contracts: hybrid release (winner sends it, pinned ML-DSA-87 key signs it), pinned keys,
  a fail-closed `PqcGate` with a canary, one shared lock, a balance check on every pull, and the tests for each
  (`21559f7`, `df61872`, `91d5d2a`, `2305bc3`). It updated the app and the keeper to the new call shape (`ce85ecc`).
- **A helper agent** built the real ML-DSA-87 suite: a Foundry verifier that answers `pqcVerify` through `vm.ffi` with real
  FIPS 204 verification, five tests with real keys and signatures, and a replay of the vector the live precompile
  answered (`199a62b`).
- **QCAI's findings** drove the last fixes: it scored the v5 code 82/100 and three of its five findings led to changes
  (`1e0896f`). The agent checked the new `pqcKeyStatus` layout rule against the live testnet precompile before relying on it.

**What the humans decided.**

- The owner asked for v5 on a separate branch and worktree, so the live keeper and site kept running on v4 untouched.
- The owner set the bar for shipping it: deploy v5 only if the audit score rose. It rose from 78 (v4, re-run the same
  day) to 82 on the same auditor setting; the final v5 code is audited once more before deployment.

**Also on 1 Dec.** The stalled "Test run" circle from 20 Nov was dissolved and all five members withdrew
([`scripts/dissolve-stalled.ts`](scripts/dissolve-stalled.ts),
[tx](https://rosca.exprmnts.fun/tx/0x69d68aa37a9f0c71d70d91c317f7c9f2f4cd33d388c2fdd119efeec199e64e2f)); the dissolve
path needs no post-quantum call.

## Reproduce

```bash
npm ci && npm run forge-std
forge test                          # 98 tests
npm run test:pqc                    # 5 more with real ML-DSA-87 keys and signatures (vm.ffi)
npx tsx scripts/pqc-vectors.ts      # live-precompile vectors (read-only)
npm run build:app                   # build the app into web-app/
npx tsx scripts/demo-round.ts       # one full round on the testnet (needs demo accounts, see README)
```
