# Audit and post-quantum design

The two-stage QCAI audit, with every finding mapped to what we did, and where Rosca calls QoreChain's post-quantum
precompiles. All reports (PDF, each dated inside and in the table below) are in [`docs/audit/`](audit/); the same files
are also in [`audit/`](../audit/).

## Where Rosca calls the PQC precompiles, what each call protects, and the tests

| Call | Where | What it protects | Tests |
| --- | --- | --- | --- |
| `pqcKeyStatus` (0x…0A02) | [`PqcGate.keyStatus`](../src/libraries/PqcGate.sol) via `usableKeyHash`, called by `RoscaCircle.join` and `RoscaCircle.rotateKey` | Only an account with a registered ML-DSA-87 key and proof of possession can join; the key's hash is pinned in the circle. A rotation must move to the key the chain holds for the account. The answer's ABI layout is checked field by field (fails closed as `PqcMalfunction`). | `test_join_refusesOtherAlgorithm`, `test_join_refusesKeyWithoutProofOfPossession`, `test_join_pinsTheRegisteredKey`, `test_rotateKey_newKeyMustBeRegisteredOnChain`, `test_keyRegistryWithAMalformedAnswer_failsClosed`, `test_keyRegistryDown_joinFailsClosed` |
| `pqcVerify` (0x…0A01) | [`PqcGate.verify` / `requireSignature` / `requireSignedBy`](../src/libraries/PqcGate.sol), called by `RoscaCircle.bid`, `RoscaCircle.release` and `RoscaCircle.rotateKey` | A bid and a payout need the member's ML-DSA-87 signature by the **pinned** key over a message that binds chain id, circle, round, member, amount or recipient and a deadline; `release` must also be sent by the winner (hybrid: a stolen classical key alone, or a fault in the verifier alone, moves nothing). Answers must be exactly 0 or 1, and a canary check refuses a verifier that accepts everything. | `test_release_leakedClassicalKeyCannotRedirectPot`, `test_release_signatureBoundToRecipient`, `test_release_winnersPqcSignatureAloneIsNotEnough`, `test_bid_stolenClassicalKeyCannotBid`, `test_keySwap_stolenClassicalKeyCannotReleaseWithANewPqcKey`, `test_verifierThatAcceptsEverything_failsClosed`, `test_verifierDown_releaseStops_andDissolveReturnsEveryonesMoney`, and 5 tests with real ML-DSA-87 keys and signatures in [`test/real/`](../test/real/) (`npm run test:pqc`) |

The live precompile answers the same as the Foundry suite on real vectors: [`docs/PQC_VECTORS.md`](PQC_VECTORS.md).

## Stages, reports and findings


The Post-Quantum dApp category asks for a two-stage audit with QoreChain's AI auditor (QCAIA): a report on the code
as written, then a second report after the findings are fixed.

| Stage | Date | Code | Auditor setting | Score | Risk | Quantum readiness | Report |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1, before fixes | 21 Nov 2026 | first factory, `src/` flattened | auto-detect (read as Ethereum) | 72 / 100 | High | not scored | [`stage-1-qcai-report.pdf`](audit/stage-1-qcai-report.pdf) |
| 2, after fixes | 22 Nov 2026 | factory v3, same command | auto-detect (read as Ethereum) | 72 / 100 | High | not scored | [`stage-2-qcai-report.pdf`](audit/stage-2-qcai-report.pdf) |
| **2, after fixes** | 22 Nov 2026 | factory v3, same code | **QoreChain (PQC)** | **78 / 100** | **Medium** | **Quantum-safe** | [`stage-2-qcai-report-qorechain.pdf`](audit/stage-2-qcai-report-qorechain.pdf) |
| **3, factory v4** | 23 Nov 2026 | factory v4 (signed bids, paid-every-round rule) | **QoreChain (PQC)** | **78 / 100** | **Medium** | **Quantum-safe** | [`stage-3-v4-qcai-report-qorechain.pdf`](audit/stage-3-v4-qcai-report-qorechain.pdf) |
| 4, factory v4 re-run | 1 Dec 2026 | factory v4, same code as stage 3 | QoreChain (CosmWasm + PQC) | 78 / 100 | Medium | Quantum-safe | [summary](audit/stage-4-2026-12-01-summary.png), [findings](audit/stage-4-2026-12-01-findings.png) |
| **5, v5** | 1 Dec 2026 | v5 before the stage 5 fixes (tag `audit-82-v5`, commit `8f0f72d`) | **QoreChain (CosmWasm + PQC)** | **82 / 100** | **Medium** | **Quantum-safe** | [`stage-5-v5-qcai-report-qorechain.pdf`](audit/stage-5-v5-qcai-report-qorechain.pdf), [summary](audit/stage-5-v5-2026-12-01-summary.png), [findings](audit/stage-5-v5-2026-12-01-findings.png) |
| 6, final v5 (deployed) | 1 Dec 2026 | v5 with the stage 5 fixes (`1e0896f`) | QoreChain (CosmWasm + PQC) | **82 / 100** | **Medium** | **Quantum-safe** | [`stage-6-v5-final-qcai-report-qorechain.pdf`](audit/stage-6-v5-final-qcai-report-qorechain.pdf) |

Every run pastes `forge flatten src/RoscaFactory.sol` into dashboard.qorechain.io → AI Audit on the testnet. The first
two runs used the default "auto-detect" setting, which read the Solidity as Ethereum code and skipped the
post-quantum checks. The third run, on the same code, chose QoreChain: the auditor then checks the ML-DSA-87 path
and rates the contract quantum-safe. We list all of them so the numbers can be compared fairly.

How to read the scores:

- **72 to 78 came from the setting, not from code.** Stage 2 ran the same code twice: 72 on auto-detect, 78 on the
  QoreChain setting. The fixes between stage 1 and stage 2 did not move the auto-detect score.
- **78 to 82 came from code.** Stages 4 and 5 ran on the same day with the same setting (QoreChain (CosmWasm + PQC),
  which the dashboard labels "Framework: CosmWasm + PQC"). Stage 4 is the v4 code again and gave 78, as on 23 Nov.
  Stage 5 is the v5 code and gave 82.
- **An AI auditor is not a proof.** Its findings are worded generally and can repeat across runs. We answer each one
  against the code and a test, below.

## Stage 1 findings and what we do about each

| # | Finding (QCAI severity) | Our assessment | Action |
| --- | --- | --- | --- |
| 1 | Potential reentrancy in `release` and `withdraw` (High) | Both are `nonReentrant` and finish every state change before the token transfer, so a reentrant call reverts. | Add a test with a malicious token that tries to re-enter, and comment the order. |
| 2 | Missing access control on `closeAuction`, `approveRelease`, `dissolve` (High) | `approveRelease` and `dissolve` are already members-only, and `dissolve` also needs a stalled round. `closeAuction` is open to anyone on purpose, so a round can't be blocked; it only works after bidding ends and picks the winner by fixed rules. | Restrict `closeAuction` to members as well: same liveness, smaller surface. |
| 3 | Potential overflow in the security calculation (Medium) | Solidity 0.8 reverts on overflow, and `testFuzz_quoteAlwaysAddsUpToThePot` covers the maths. | No code change; note it in the report. |
| 4 | Unchecked return values from token calls (Medium) | `_pull` and `_push` check both the call result and the returned bool. One real gap: a call to an address with no code also "succeeds". | Require the token to be a contract when a circle is created. |
| 5 | Front-running in bidding (Low) | Bids are public; a front-runner can only win by offering a bigger discount, which costs them. Listed in the threat model. | Keep; sealed bids are future work. |
| 6 | Unbounded loop in `closeAuction` (Low) | The loop runs over members, capped at 50 by the contract (12 in the app). | Keep the cap; note the gas bound. |

## Fixes made (21 Nov 2026)

- **Finding 2:** `closeAuction` is members-only. Test: `test_close_strangerCannotClose`.
- **Finding 4:** a circle's token must be a contract (`BadParams("token")`). Test: `test_params_rejectTokenWithoutCode`.
- **Finding 1:** a token that re-enters the circle while it pays out cannot take money twice. Tests:
  `test_release_reentryDuringPayoutFails`, `test_withdraw_reentryDuringWithdrawFails` (mock `test/mocks/ReentrantToken.sol`).
- **Findings 3, 5, 6:** documented in the code (`quotePayout`, `closeAuction`) and in `docs/THREAT_MODEL.md`.

## Found in our own second review (21 Nov 2026)

- **Dissolve gave held security back to winners.** Security is held from a winner's payout to cover the shares they
  still owe. When a stalled circle was dissolved, that security went back to the winner, so members who had paid in
  and never taken a pot lost money while the winners kept the whole pot. Now the security joins the refund pool and
  is shared by what each member put in minus what each took out. Tests: `test_dissolve_heldSecurityGoesToMembersNotYetPaid`,
  `test_dissolve_winnersDoNotGetSecurityBack` (both fail on the old code).

All 67 tests pass. The fixed contracts are deployed as **factory v3**
[`0x8197d7a6345b0b087976e5412629514719ccbd2f`](https://explore.qore.network/address/0x8197d7a6345b0b087976e5412629514719ccbd2f)
(tx [`0x8001ccb6…`](https://rosca.exprmnts.fun/tx/0x8001ccb6b4378b9011748b8bbe34ceaf4a08a4061c518b1a50767d01c5ac1c69)).

The audit fixes were first deployed as **factory v2**
[`0x29053772f08c30c682e0fbb5db3a3d86ac84afef`](https://explore.qore.network/address/0x29053772f08c30c682e0fbb5db3a3d86ac84afef)
(tx [`0x38abe4b4…`](https://rosca.exprmnts.fun/tx/0x38abe4b41a22d1254b4b60df24c458cea7affe81002ccda60884ae44978e1f4e)).
Earlier factories stay live so circles opened on them can finish. The site and the app open new circles on v3.

## Stage 2 findings (QoreChain setting) and what we found

| # | Finding (QCAI severity) | Our assessment |
| --- | --- | --- |
| 1 | ML-DSA-87 key registration bypass: check the algorithm id and key length (High) | Already enforced. `PqcGate.registeredKey` reverts unless the key is registered, `algorithmId == 1` (ML-DSA-87), the key is 2592 bytes and possession was proven. Tests: `test_join_refusesOtherAlgorithm`, `test_join_refusesKeyWithoutProofOfPossession`, `test_release_needsWinnersKeyStillRegistered` (in v5 the key is pinned at join, and this test became `test_release_needsTheWinnersPinnedKey`). |
| 2 | Reentrancy in token transfers (Medium) | Same as stage 1, finding 1: `pay`, `release` and `withdraw` are `nonReentrant` and change state before the transfer. Tests with a re-entering token: `test_release_reentryDuringPayoutFails`, `test_withdraw_reentryDuringWithdrawFails`. |
| 3 | Security deposits could be applied twice at auction close (Medium) | Cannot happen: a share is taken from security only for a past winner whose `paid` flag is false, and the flag is set in the same step. `invariant_moneyIsConserved` and `invariant_potCoversWhatItOwes` hold over 128,000 random actions. Test: `test_securityCoversAPastWinnerWhoStopsPaying`. |
| 4 | Signature length not validated (Low) | Already enforced: `requireSignedBy` reverts with `BadSignatureLength` unless the signature is 4627 bytes, before the precompile is called. |
| 5 | Precompile addresses are fixed (Info) | By design: `0x…0A01` and `0x…0A02` are part of QoreChain, like the EVM's own precompiles. |

No stage 2 finding needed a code change; every point is covered by code and tests that were already in place. The
stage 1 fixes, and the dissolve fix from our own second review, are what stage 2 audited.

## After stage 2: factory v4 (23 Nov 2026)

Two fresh review agents, briefed only with the fest's rules and acting as judges, found issues neither QCAI run raised.
They are fixed in factory v4 [`0x36f0e01992b585df9f3752bca56a07dfcdf02817`](https://explore.qore.network/address/0x36f0e01992b585df9f3752bca56a07dfcdf02817):

| Issue | Fix | Tests and evidence |
| --- | --- | --- |
| A member could skip shares, pay one round and still take that pot | Only members who paid every round so far (`roundsPaid`) can bid or be picked; the discount goes only to the round's payers | `test_skipper_cannotBidInALaterRound`, `test_skipper_isNeverPickedByDefault`, `test_dividend_onlyToMembersWhoPaid` |
| A stolen classical key could bid a member into a costly discount | Bids carry the bidder's ML-DSA-87 signature, checked with `pqcVerify` | `test_bid_stolenClassicalKeyCannotBid`, `test_bid_signatureBoundToBidderAndDiscount`, `test_bid_expiredSignatureReverts` |
| Member windows also allowed fUSD, so a stolen classical key could have moved a payout once it landed | Everyday windows reach only the circle; the fUSD approval uses a one-transaction window | The keeper's `fusd-transfer` and `classical-send` attempts, refused by the chain ([security page](https://rosca.exprmnts.fun/security)) |
| The tests used a mock of the precompile | Real ML-DSA-87 vectors against the live `pqcVerify` | [`docs/PQC_VECTORS.md`](../docs/PQC_VECTORS.md) |

73 tests pass. The v4 code was run through the auditor on the QoreChain setting: **78/100, medium, quantum-safe** (stage 3
in the table). Its findings and our answers:

| # | Finding (QCAI severity) | Our assessment |
| --- | --- | --- |
| 1 | Relying on the ML-DSA-87 precompile; add a fallback if it fails (High) | `PqcGate` fails closed: it uses typed calls, which revert if the precompile is missing or returns nothing, and `requireSignedBy` reverts unless the result is `true`. A failed precompile can only stop a bid or a payout, never let one through. A software fallback verifier would add attack surface for no gain. |
| 2 | Re-entrancy in token transfers (Medium) | As in stage 2: `nonReentrant`, state before transfers, malicious-token tests. |
| 3 | Security handling at auction close (Medium) | As in stage 2: a share is taken from security only for a past winner who has not paid, and `security`, `totalSecurity`, `paid`, `paidIn` and `roundsPaid` change together. The invariants check it over 128,000 random actions. |
| 4 | Bounds on parameters such as share and size (Low) | Size is capped at 50 members (`MAX_MEMBERS`); Solidity 0.8 reverts on overflow, and `testFuzz_quoteAlwaysAddsUpToThePot` covers the maths. |
| 5 | ML-DSA-87 key required to join (Info) | Noted by the auditor as a positive feature. |

## v5 (1 Dec 2026)

v5 is a hardening release. It came from the stage 4 findings (the v4 re-run), an independent review by a fresh agent, and
then the stage 5 findings. Tests: 98 Foundry tests pass with plain `forge test` (invariants over 128,000 random
actions), plus 5 tests with real ML-DSA-87 keys and signatures (`npm run test:pqc`, below).

### A weakness in v4, found by the independent review

In v4, `release` checked the winner's signature against the key the chain's registry held for the winner **at the time
of the release**, and anyone could submit the release. So if the chain ever let a classical key register a new
post-quantum key for its account, a thief with the winner's classical key could have registered a key of their own,
signed a payout to themselves and redirected the pot. We have no evidence that QoreChain allows such a re-registration;
the point is that v4's safety depended on it not doing so. v5 closes it in two ways:

- **Pinned keys.** `join` stores keccak256 of the member's registered ML-DSA-87 key (`pinnedKey`). `bid` and `release` take
  the signer's public key as a parameter and refuse any key whose hash is not the pin (`NotPinnedKey`), before the verifier
  is called. After join the circle never reads the registry again, so a new key registered for the account can neither
  sign for the member nor stop the member from signing.
- **Hybrid release.** `release` must be sent by the winner (`msg.sender == winner`, else `NotWinner`), and carry the
  winner's signature by the pinned key. One broken layer moves nothing: a stolen classical key lacks the ML-DSA-87
  signature, and a fault in the verifier alone does not give anyone the winner's classical key.

Tests: `test_keySwap_stolenClassicalKeyCannotReleaseWithANewPqcKey`, `test_keySwap_stolenClassicalKeyCannotBidWithANewPqcKey`,
`test_keySwap_cannotStallTheMember`, `test_release_winnersPqcSignatureAloneIsNotEnough`, `test_release_organiserCannotTakePot`,
`test_release_needsTheWinnersPinnedKey`, and with real keys `test_thiefWithWinnersClassicalKey_cannotRelease`.

The same review also led to:

| Issue in v4 | Change in v5 | Tests |
| --- | --- | --- |
| A member could not change their post-quantum key safely | `rotateKey(oldPubkey, newPubkey, deadline, sigByOld, sigByNew)`: both keys sign `keyRotationMessage`, which names the chain, circle, member, current pin, new key, a deadline and a per-member nonce (`keyNonce`), so a rotation signature works once. The new key must also be the one registered on chain with proof of possession (`NewKeyNotRegistered`, added after stage 5) | `test_rotateKey_bothKeysSign_thenOnlyTheNewKeyWorks`, `test_rotateKey_refusedWithoutTheOldKeysSignature`, `test_rotateKey_refusedWithoutTheNewKeysSignature`, `test_rotateKey_signatureCannotBeReplayed`, `test_rotateKey_refusesExpiredWrongOldSameKeyAndBadLength`, `test_rotateKey_newKeyMustBeRegisteredOnChain`, `test_rotateKey_onlyMembers`, `test_rotateKey_realOldKeySigns_thenOnlyTheNewKeyBids` |
| The organiser's fee was pushed to the organiser inside `release`, so an organiser address that could not receive the token would block every payout | The fee is credited (`feesOwed`) and the organiser withdraws it (`withdrawFees`); `dissolve` keeps it out of the refund pool | `test_fees_creditedThenWithdrawnByTheOrganiserOnly`, `test_fees_stayOwedAfterDissolve` |
| The grace period could be 60 seconds, so a member could dissolve a circle before the approvals and the winner's release landed | `MIN_GRACE_LENGTH` = 10 minutes | `test_params_rejectRoundsAndGraceLongerThanAYear` (refuses 9 minutes) |

### Stage 4 (v4 re-run) findings and what v5 changed

| # | Finding (QCAI severity) | What v5 does | Tests |
| --- | --- | --- | --- |
| 1 | Potential ML-DSA-87 signature verification failure if the precompiles malfunction (High) | `PqcGate` fails closed. Raw `staticcall`s with exact length checks (`PqcUnavailable`); the verifier's answer must be one word, 0 or 1 (`PqcMalfunction`). A canary: after a signature verifies, the same signature must **not** verify the message prefixed with `CANARY_TAG`, so a verifier that says yes to everything cannot let a forgery through. If the verifier is down, payouts stop and `dissolve`, which needs no post-quantum call, returns everyone's money | `test_verifierThatAcceptsEverything_failsClosed`, `test_verifierWithAMalformedAnswer_failsClosed`, `test_verifierDown_releaseStops_andDissolveReturnsEveryonesMoney`, `test_keyRegistryDown_joinFailsClosed`, `test_realVerifier_neverTripsTheCanary` |
| 2 | Reentrancy risk in token transfers (Medium) | One shared lock on every state-changing function (in v4 only `pay`, `release` and `withdraw` had it). `release` makes every state change first and calls the token last. `_pull` checks the balance the circle actually received, so a fee-on-transfer token is refused (`AmountNotReceived`) | `test_reentry_everyStateChangingFunctionSharesTheLock`, `test_pay_feeOnTransferTokenCannotOverstateThePot`, `test_release_reentryDuringPayoutFails`, `test_withdraw_reentryDuringWithdrawFails` |
| 3 | Incomplete security handling during dissolution (Medium) | Dissolved is final, and security is spent only in `closeAuction` (while Running) and `withdraw` (once Completed), so cleared security can never be spent again. `dissolve` now sums the security it pools and reports it (`SecurityReturnedToPool`) | `test_dissolve_poolsAllHeldSecurity_whichCanNeverBeSpentAgain`, `invariant_securityBooksBalance` |
| 4 | Missing input validation for large values (Low) | `MAX_SHARE` = 1e36, rounds and grace at most 366 days, grace at least 10 minutes; one rule set, `RoscaRules`, checked by the factory and by the circle's constructor | `test_params_rejectAHugeShare`, `test_params_rejectRoundsAndGraceLongerThanAYear`, `test_params_acceptTheLargestAllowedValues` |
| 5 | Hard-coded precompile addresses (Info) | Kept on purpose: `0x…0A01` and `0x…0A02` are part of QoreChain, like `ecrecover` at `0x01`. An address that could be changed later would let whoever changes it pick the verifier a circle trusts | |

### Stage 5 (v5) findings and our responses

Stage 5 audited the v5 code tagged `audit-82-v5`. Three of its findings led to changes after the run (commit `1e0896f`);
that final code is what stage 6 audits.

| # | Finding (QCAI severity) | Response | Tests |
| --- | --- | --- | --- |
| 1 | Validate precompile responses beyond length checks; consider a fallback or logging (High) | **Changed after the run.** `PqcGate` now checks the whole ABI layout of a `pqcKeyStatus` answer before decoding it: both bools 0 or 1, the id fits a uint8, the key offset is `0x80`, the key is no longer than 2,592 bytes and the answer is exactly as long as that key padded to whole words; anything else is `PqcMalfunction`. We checked the layout against the live testnet precompile: a registered member's answer (2,752 bytes) and an unknown account's (160 bytes) both pass. The `pqcVerify` answer was already checked to be one word, 0 or 1. No fallback verifier: it would add attack surface, and `dissolve` already returns the money if the verifier is down. The revert names the faulty precompile | `test_keyRegistryWithAMalformedAnswer_failsClosed`, `test_keyRegistryDown_joinFailsClosed`, `test_verifierWithAMalformedAnswer_failsClosed` |
| 2 | Reentrancy risk in token transfers; use checks-effects-interactions more rigorously (Medium) | Already in the audited code: the shared lock, state changes before every token call (`release` settles first, then pays), and the balance check in `_pull`. No change | as stage 4, finding 2 |
| 3 | Key rotation does not check that the new key is registered with proof of possession (Medium) | **Fixed after the run.** `rotateKey` reverts with `NewKeyNotRegistered` unless the new key is the account's key in `pqcKeyStatus`, registered with proof of possession, so the circle and the chain agree on the member's key | `test_rotateKey_newKeyMustBeRegisteredOnChain` |
| 4 | Input validation for public functions in the factory (Low) | **Fixed after the run.** `RoscaFactory.createCircle` runs `RoscaRules.check` before it deploys anything, and the circle's constructor runs it again | `test_params_*` tests, all through `factory.createCircle` |
| 5 | Static calls for precompiles (Info) | Noted by the auditor as a positive: every precompile call is a `staticcall` | |

### Real ML-DSA-87 in Foundry

The 98 tests use a keccak mock of `pqcVerify`. Five more tests (`test/real/RealMlDsa87.t.sol`) replace it with a verifier
that answers every `pqcVerify` call, canary included, by real ML-DSA-87 (FIPS 204) verification through `vm.ffi`
(`test/ffi/mldsa87.mjs`). They replay the vector the live precompile answered ([`docs/PQC_VECTORS.md`](../docs/PQC_VECTORS.md)),
run a full round with real keys, try the thief with the winner's classical key, check that a real verifier never trips
the canary, and rotate a real key. Run them with `npm run test:pqc`; plain `forge test` skips them.

## Stage 6 findings (final v5) and our answers

The final code scored the same 82 as stage 5. The auditor's text changed, but its points are now general ones:

| # | Finding (QCAI severity) | Our assessment |
| --- | --- | --- |
| 1 | Precompile failure: add a fallback or another way to verify (High) | Deliberately none. Any fallback verifier is a second way in. If the precompile is down, payouts stop (never pass unchecked) and `dissolve` returns every member's money without any post-quantum call. Tests: `test_verifierDown_releaseStops_andDissolveReturnsEveryonesMoney`, `test_verifierThatAcceptsEverything_failsClosed`. |
| 2 | Reentrancy in token operations; trust the token (Medium) | One lock on every state-changing function, the token call last, and `_pull` counts what actually arrived. Tests: `test_reentry_everyStateChangingFunctionSharesTheLock`, `test_pay_feeOnTransferTokenCannotOverstateThePot`. |
| 3 | Validate precompile answers beyond length (Medium) | Done in v5: the verifier answer must be exactly one word of 0 or 1, and a key-registry answer must have the exact ABI layout, checked field by field against the live testnet answer. Tests: `test_verifierWithAMalformedAnswer_failsClosed`, `test_keyRegistryWithAMalformedAnswer_failsClosed`. |
| 4 | Overflow in dividend sharing (Low) | Solidity 0.8 reverts on overflow, `MAX_SHARE` bounds every product, and `testFuzz_quoteAlwaysAddsUpToThePot` covers the maths. |
| 5 | More events for key rotation (Info) | `KeyPinned` and `KeyRotated(member, oldKeyHash, newKeyHash)` are emitted. |
