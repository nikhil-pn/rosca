// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {RoscaBase} from "../RoscaBase.t.sol";
import {RoscaCircle} from "../../src/RoscaCircle.sol";
import {PqcGate} from "../../src/libraries/PqcGate.sol";
import {IQorePQC} from "../../src/interfaces/IQorePQC.sol";
import {MlDsa87Ffi, FfiMlDsa87Verifier} from "./MlDsa87Ffi.sol";

/// @notice Runs the whole PqcGate check (length, verify, canary) on one triple.
contract PqcGateHarness {
    function requireSignature(bytes memory pubkey, bytes memory message, bytes calldata signature) external view {
        PqcGate.requireSignature(address(this), pubkey, message, signature);
    }
}

/// @notice A Rosca circle run with REAL ML-DSA-87 (FIPS 204) keys and signatures instead of the keccak mock.
/// The verifier at 0x…0A01 is FfiMlDsa87Verifier: every pqcVerify the circle makes (through PqcGate's
/// STATICCALL, canary included) is answered by real ML-DSA-87 verification in test/ffi/mldsa87.mjs.
/// The key registry at 0x…0A02 stays the mock, holding each member's real 2,592-byte public key.
///
///   npm run test:pqc        # ROSCA_REAL_PQC=1 forge test --ffi --match-path 'test/real/*'
///
/// Skipped unless ROSCA_REAL_PQC=1, so plain `forge test` (no --ffi) still passes.
contract RealMlDsa87Test is RoscaBase {
    struct Key {
        bytes pub;
        bytes secret;
    }

    mapping(address => Key) internal realKey;
    PqcGateHarness internal gate;

    function setUp() public override {
        string memory flag = vm.envOr("ROSCA_REAL_PQC", string(""));
        bool on = keccak256(bytes(flag)) == keccak256("1") || keccak256(bytes(flag)) == keccak256("true");
        vm.skip(!on, "set ROSCA_REAL_PQC=1 and pass --ffi (npm run test:pqc)");

        super.setUp();
        vm.etch(PQC_VERIFY, address(new FfiMlDsa87Verifier()).code);
        gate = new PqcGateHarness();

        // A fresh circle of three. Each member has a real ML-DSA-87 key pair, registered with proof of possession.
        RoscaCircle.Params memory p = defaultParams();
        p.size = 3;
        p.name = "Real ML-DSA-87 kuri";
        circle = openCircle(p);
        delete people;
        string[3] memory names = ["ammu", "binu", "chacko"];
        for (uint256 i; i < names.length; ++i) {
            address a = makeAddr(names[i]);
            Key memory k = newKey(names[i]);
            realKey[a] = k;
            keys.setKey(a, true, 1, k.pub, true);
            fusd.mint(a, 10_000e18);
            vm.prank(a);
            fusd.approve(address(circle), type(uint256).max);
            people.push(a);
        }
    }

    // ------------------------------------------------------------ helpers

    function newKey(string memory label) internal returns (Key memory k) {
        (k.pub, k.secret) = MlDsa87Ffi.keygen(keccak256(abi.encode("rosca-real-mldsa87", label)));
    }

    /// @dev Signatures are made before any vm.prank: computing the message is a call that would use up the prank.
    function signBid(Key memory k, address bidder, uint256 discount, uint256 deadline) internal returns (bytes memory) {
        return MlDsa87Ffi.sign(k.secret, circle.bidMessage(circle.currentRound(), bidder, discount, deadline));
    }

    function signPayout(Key memory k, uint256 r, address recipient, uint256 deadline) internal returns (bytes memory) {
        return MlDsa87Ffi.sign(k.secret, circle.payoutMessage(r, recipient, deadline));
    }

    function realBid(address bidder, uint256 discount) internal {
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = signBid(realKey[bidder], bidder, discount, deadline);
        vm.prank(bidder);
        circle.bid(discount, deadline, realKey[bidder].pub, sig);
    }

    /// Everyone joined and paid round 1, people[1] bid with a real signature and won, a majority approved.
    function readyToRelease() internal returns (address winner) {
        fill();
        payAll();
        realBid(people[1], 30e18);
        endBidding();
        vm.prank(people[0]);
        circle.closeAuction();
        approveBy(circle.quorumNeeded());
        winner = circle.getRound(1).winner;
        assertEq(winner, people[1]);
    }

    function flipped(bytes memory b, uint256 i) internal pure returns (bytes memory c) {
        c = bytes.concat(b);
        c[i] ^= bytes1(0x01);
    }

    function cutShort(bytes memory b) internal pure returns (bytes memory c) {
        c = bytes.concat(b);
        assembly {
            mstore(c, sub(mload(c), 1))
        }
    }

    function verifier() internal pure returns (IQorePQC) {
        return IQorePQC(PQC_VERIFY);
    }

    // ------------------------------------------------------------ a. the Foundry verifier agrees with the chain

    /// The vectors scripts/pqc-vectors.ts sent to the LIVE precompile on qorechain-diana (docs/PQC_VECTORS.md).
    /// Each case gives the answer the chain gave. The calls go through STATICCALL, as PqcGate makes them.
    function test_chainVector_ffiVerifierAgreesWithTheLivePrecompile() public {
        (bytes memory pk, bytes memory otherPk, bytes memory message, bytes memory sig, bytes memory otherSig) =
            MlDsa87Ffi.chainVectors();
        assertEq(pk.length, PqcGate.PUBKEY_LENGTH);
        assertEq(sig.length, PqcGate.SIGNATURE_LENGTH);

        // The five cases the live precompile answered.
        assertTrue(verifier().pqcVerify(pk, sig, message), "valid signature (chain: true)");
        assertFalse(
            verifier().pqcVerify(pk, sig, flipped(message, message.length - 40)), "message bit flipped (chain: false)"
        );
        assertFalse(verifier().pqcVerify(pk, flipped(sig, 100), message), "signature bit flipped (chain: false)");
        assertFalse(verifier().pqcVerify(pk, otherSig, message), "someone else's key signed it (chain: false)");
        assertFalse(verifier().pqcVerify(pk, cutShort(sig), message), "signature cut short (chain: false)");

        // The same signature checked against the other key fails; the other key's own signature verifies.
        assertFalse(verifier().pqcVerify(otherPk, sig, message), "checked against the other key");
        assertTrue(verifier().pqcVerify(otherPk, otherSig, message), "other key, its own signature");
    }

    // ------------------------------------------------------------ b. a full round with real keys

    function test_fullRound_realKeys_realBid_realRelease() public {
        fill();
        for (uint256 i; i < people.length; ++i) {
            assertEq(circle.pinnedKey(people[i]), keccak256(realKey[people[i]].pub), "real key pinned at join");
        }
        assertEq(uint8(circle.phase()), uint8(RoscaCircle.Phase.Running));
        payAll();

        address bidder = people[1];
        realBid(bidder, 30e18);
        assertEq(circle.getRound(1).bestBidder, bidder);

        endBidding();
        vm.prank(people[0]);
        circle.closeAuction();
        assertEq(circle.getRound(1).winner, bidder);
        approveBy(circle.quorumNeeded());

        (uint256 payout, uint256 fee,,) = circle.quotePayout(1);
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = signPayout(realKey[bidder], 1, bidder, deadline);
        uint256 winnerBefore = fusd.balanceOf(bidder);
        uint256 feesBefore = circle.feesOwed();

        vm.prank(bidder);
        circle.release(bidder, deadline, realKey[bidder].pub, sig);

        assertGt(payout, 0);
        assertEq(fusd.balanceOf(bidder) - winnerBefore, payout, "payout arrived");
        assertEq(circle.feesOwed() - feesBefore, fee, "organiser fee credited");
        assertTrue(circle.getRound(1).released);
        assertEq(circle.currentRound(), 2, "next round started");
    }

    // ------------------------------------------------------------ c. a thief with the winner's classical key

    function test_thiefWithWinnersClassicalKey_cannotRelease() public {
        address winner = readyToRelease();
        address thief = makeAddr("thief");
        Key memory thiefKey = newKey("thief");
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory thiefSig = signPayout(thiefKey, 1, thief, deadline);
        bytes memory winnerSig = signPayout(realKey[winner], 1, winner, deadline);

        // The thief sends as the winner and names the winner's (public) pinned key, but signs with their own
        // real ML-DSA-87 key.
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, winner));
        circle.release(thief, deadline, realKey[winner].pub, thiefSig);

        // Naming the thief's own key instead is refused before the verifier is asked.
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.NotPinnedKey.selector, winner));
        circle.release(thief, deadline, thiefKey.pub, thiefSig);

        // The winner's real signature (to themselves) replayed to another recipient.
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, winner));
        circle.release(thief, deadline, realKey[winner].pub, winnerSig);

        assertEq(fusd.balanceOf(thief), 0);
        assertFalse(circle.getRound(1).released);

        // The signature still releases exactly what it signed.
        vm.prank(winner);
        circle.release(winner, deadline, realKey[winner].pub, winnerSig);
        assertTrue(circle.getRound(1).released);
    }

    // ------------------------------------------------------------ d. a real verifier never trips the canary

    function test_realVerifier_neverTripsTheCanary() public {
        // The signature the live chain accepted passes the whole gate: length, verify, then the canary,
        // which a real verifier refuses (otherwise this would revert with PqcMalfunction).
        (bytes memory pk,, bytes memory message, bytes memory sig,) = MlDsa87Ffi.chainVectors();
        assertFalse(verifier().pqcVerify(pk, sig, abi.encodePacked(PqcGate.CANARY_TAG, message)), "canary refused");
        gate.requireSignature(pk, message, sig);

        // Inside the circle: a real bid makes the canary call exactly once, gets "no", and goes through.
        fill();
        payAll();
        address bidder = people[2];
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory bidMsg = circle.bidMessage(1, bidder, 10e18, deadline);
        bytes memory bidSig = MlDsa87Ffi.sign(realKey[bidder].secret, bidMsg);
        bytes memory canary = abi.encodePacked(PqcGate.CANARY_TAG, bidMsg);
        vm.expectCall(PQC_VERIFY, abi.encodeCall(IQorePQC.pqcVerify, (realKey[bidder].pub, bidSig, canary)), 1);
        vm.prank(bidder);
        circle.bid(10e18, deadline, realKey[bidder].pub, bidSig);
        assertEq(circle.getRound(1).bestBidder, bidder);
    }

    // ------------------------------------------------------------ e. key rotation with real keys

    function test_rotateKey_realOldKeySigns_thenOnlyTheNewKeyBids() public {
        fill();
        payAll();
        address m = people[1];
        Key memory oldKey = realKey[m];
        Key memory freshKey = newKey("binu-new-key");
        keys.setKey(m, true, 1, freshKey.pub, true); // the member registers the new key on chain first

        uint256 discount = 20e18;
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory byNew = signBid(freshKey, m, discount, deadline);
        bytes memory byOld = signBid(oldKey, m, discount, deadline);
        bytes memory rotationMsg = circle.keyRotationMessage(m, keccak256(freshKey.pub), deadline);
        bytes memory rotationByOld = MlDsa87Ffi.sign(oldKey.secret, rotationMsg);
        bytes memory rotationByNew = MlDsa87Ffi.sign(freshKey.secret, rotationMsg);

        // Before the rotation the pin is still the old key: the new key is refused outright.
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.NotPinnedKey.selector, m));
        circle.bid(discount, deadline, freshKey.pub, byNew);

        // A rotation signed only by the new key (all a thief with the classical key could make) is refused.
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, m));
        circle.rotateKey(oldKey.pub, freshKey.pub, deadline, rotationByNew, rotationByNew);

        // Both real keys sign the hand-over: the old one authorises it, the new one proves possession.
        vm.expectEmit(true, false, false, true, address(circle));
        emit RoscaCircle.KeyRotated(m, keccak256(oldKey.pub), keccak256(freshKey.pub));
        vm.prank(m);
        circle.rotateKey(oldKey.pub, freshKey.pub, deadline, rotationByOld, rotationByNew);
        assertEq(circle.pinnedKey(m), keccak256(freshKey.pub));

        // Now the old key is refused and the same bid by the new key goes through.
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.NotPinnedKey.selector, m));
        circle.bid(discount, deadline, oldKey.pub, byOld);

        vm.prank(m);
        circle.bid(discount, deadline, freshKey.pub, byNew);
        assertEq(circle.getRound(1).bestBidder, m);
        assertEq(circle.getRound(1).bestDiscount, discount);
    }
}
