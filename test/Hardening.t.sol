// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {RoscaBase} from "./RoscaBase.t.sol";
import {RoscaCircle} from "../src/RoscaCircle.sol";
import {PqcGate} from "../src/libraries/PqcGate.sol";
import {ReentrantToken} from "./mocks/ReentrantToken.sol";
import {
    AcceptsEverythingVerifier,
    BadWordVerifier,
    ShortAnswerVerifier,
    FeeOnTransferToken,
    MalformedKeyStatus,
    OversizedKeyStatus
} from "./mocks/FaultyPqc.sol";

/// @notice Factory v5: pinned ML-DSA-87 keys, hybrid release, a verifier that fails closed, balance-checked
/// payments, one lock on every state-changing function, explicit dissolve accounting, upper bounds.
contract HardeningTest is RoscaBase {
    address internal winner;

    /// Everyone joined and paid round 1, people[2] bid and won, a majority approved. Ready to release.
    function readyToRelease() internal {
        fill();
        payAll();
        bidAs(people[2], 100e18);
        endBidding();
        vm.prank(people[0]);
        circle.closeAuction();
        approveBy(3);
        winner = people[2];
    }

    function keyFor(string memory label) internal returns (bytes memory) {
        return pubkeyOf(makeAddr(label));
    }

    // ------------------------------------------------------------ the key is pinned at join

    function test_join_pinsTheRegisteredKey() public {
        vm.expectEmit(true, false, false, true, address(circle));
        emit RoscaCircle.KeyPinned(people[0], keccak256(pubkeyOf(people[0])));
        vm.prank(people[0]);
        circle.join();
        assertEq(circle.pinnedKey(people[0]), keccak256(pubkeyOf(people[0])));
    }

    /// A thief with the winner's classical key registers a fresh ML-DSA-87 key of their own for the
    /// winner's account and signs with it. The circle only accepts the key it pinned at join.
    function test_keySwap_stolenClassicalKeyCannotReleaseWithANewPqcKey() public {
        readyToRelease();
        bytes memory thiefKey = keyFor("thief-pqc-key");
        keys.setKey(winner, true, 1, thiefKey, true);
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = keys.mockSign(thiefKey, circle.payoutMessage(1, winner, deadline));
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.NotPinnedKey.selector, winner));
        circle.release(winner, deadline, thiefKey, sig);
    }

    function test_keySwap_stolenClassicalKeyCannotBidWithANewPqcKey() public {
        fill();
        payAll();
        bytes memory thiefKey = keyFor("thief-pqc-key");
        keys.setKey(people[1], true, 1, thiefKey, true);
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = keys.mockSign(thiefKey, circle.bidMessage(1, people[1], 50e18, deadline));
        vm.prank(people[1]);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.NotPinnedKey.selector, people[1]));
        circle.bid(50e18, deadline, thiefKey, sig);
    }

    /// The same key swap cannot stall the member either: after join the circle never reads the registry,
    /// so the member still bids and collects with the pinned key.
    function test_keySwap_cannotStallTheMember() public {
        readyToRelease();
        keys.setKey(winner, true, 1, keyFor("thief-pqc-key"), true);
        keys.setKey(people[1], false, 0, "", false); // or the registry forgets a member altogether
        (uint256 payout,,,) = circle.quotePayout(1);
        uint256 before = fusd.balanceOf(winner);
        releaseTo(winner);
        assertEq(fusd.balanceOf(winner), before + payout);
        payAll();
        bidAs(people[1], 10e18);
        assertEq(circle.getRound(2).bestBidder, people[1]);
    }

    // ------------------------------------------------------------ key rotation needs both keys

    function rotationSigs(address m, bytes memory newKey, bytes memory signOld, bytes memory signNew)
        internal
        view
        returns (uint256 deadline, bytes memory byOld, bytes memory byNew)
    {
        deadline = block.timestamp + 1 hours;
        bytes memory message = circle.keyRotationMessage(m, keccak256(newKey), deadline);
        byOld = keys.mockSign(signOld, message);
        byNew = keys.mockSign(signNew, message);
    }

    function rotate(address m, bytes memory oldKey, bytes memory newKey, bytes memory signOld, bytes memory signNew)
        internal
    {
        (uint256 deadline, bytes memory byOld, bytes memory byNew) = rotationSigs(m, newKey, signOld, signNew);
        vm.prank(m);
        circle.rotateKey(oldKey, newKey, deadline, byOld, byNew);
    }

    function test_rotateKey_bothKeysSign_thenOnlyTheNewKeyWorks() public {
        fill();
        payAll();
        address m = people[1];
        bytes memory oldKey = pubkeyOf(m);
        bytes memory newKey = keyFor("anu-new-key");
        keys.setKey(m, true, 1, newKey, true); // the member registers the new key on chain first

        vm.expectEmit(true, false, false, true, address(circle));
        emit RoscaCircle.KeyRotated(m, keccak256(oldKey), keccak256(newKey));
        rotate(m, oldKey, newKey, oldKey, newKey);
        assertEq(circle.pinnedKey(m), keccak256(newKey));
        assertEq(circle.keyNonce(m), 1);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory byOld = keys.mockSign(oldKey, circle.bidMessage(1, m, 50e18, deadline));
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.NotPinnedKey.selector, m));
        circle.bid(50e18, deadline, oldKey, byOld);

        bytes memory byNew = keys.mockSign(newKey, circle.bidMessage(1, m, 50e18, deadline));
        vm.prank(m);
        circle.bid(50e18, deadline, newKey, byNew);
        assertEq(circle.getRound(1).bestBidder, m);
    }

    /// A thief holding the classical key and a key of their own cannot move the pin without the old key.
    function test_rotateKey_refusedWithoutTheOldKeysSignature() public {
        fill();
        address m = people[1];
        bytes memory thiefKey = keyFor("attacker-key");
        bytes memory oldKey = pubkeyOf(m);
        keys.setKey(m, true, 1, thiefKey, true); // the classical key can register a new key on chain
        (uint256 dl, bytes memory byOld, bytes memory byNew) = rotationSigs(m, thiefKey, thiefKey, thiefKey);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, m));
        circle.rotateKey(oldKey, thiefKey, dl, byOld, byNew);
    }

    /// The new key must sign too (proof of possession), so nobody can pin a key they do not hold.
    function test_rotateKey_refusedWithoutTheNewKeysSignature() public {
        fill();
        address m = people[1];
        bytes memory oldKey = pubkeyOf(m);
        bytes memory otherKey = keyFor("someone-elses-key");
        keys.setKey(m, true, 1, otherKey, true);
        (uint256 dl, bytes memory byOld, bytes memory byNew) = rotationSigs(m, otherKey, oldKey, oldKey);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, m));
        circle.rotateKey(oldKey, otherKey, dl, byOld, byNew);
    }

    /// A rotation signature works once: the nonce moves on, so replaying it (even after rotating back) fails.
    function test_rotateKey_signatureCannotBeReplayed() public {
        fill();
        address m = people[1];
        bytes memory a = pubkeyOf(m);
        bytes memory b = keyFor("anu-key-b");
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory message = circle.keyRotationMessage(m, keccak256(b), deadline);
        bytes memory byA = keys.mockSign(a, message);
        bytes memory byB = keys.mockSign(b, message);
        keys.setKey(m, true, 1, b, true);
        vm.prank(m);
        circle.rotateKey(a, b, deadline, byA, byB);
        keys.setKey(m, true, 1, a, true);
        rotate(m, b, a, b, a); // back to A
        keys.setKey(m, true, 1, b, true);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, m));
        circle.rotateKey(a, b, deadline, byA, byB);
    }

    function test_rotateKey_refusesExpiredWrongOldSameKeyAndBadLength() public {
        fill();
        address m = people[1];
        bytes memory oldKey = pubkeyOf(m);
        bytes memory sig = new bytes(4627);

        uint256 past = block.timestamp - 1;
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.Expired.selector, past));
        circle.rotateKey(oldKey, keyFor("x"), past, sig, sig);

        uint256 dl = block.timestamp + 1 hours;
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.OldKeyMismatch.selector, m));
        circle.rotateKey(keyFor("x"), keyFor("y"), dl, sig, sig);

        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.SameKey.selector, m));
        circle.rotateKey(oldKey, oldKey, dl, sig, sig);

        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.BadPubkeyLength.selector, 32));
        circle.rotateKey(oldKey, new bytes(32), dl, sig, sig);
    }

    /// The new key must be the one the chain holds for the account, registered with a proof of possession.
    function test_rotateKey_newKeyMustBeRegisteredOnChain() public {
        fill();
        address m = people[1];
        bytes memory oldKey = pubkeyOf(m);
        bytes memory newKey = keyFor("not-registered");
        (uint256 dl, bytes memory byOld, bytes memory byNew) = rotationSigs(m, newKey, oldKey, newKey);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.NewKeyNotRegistered.selector, m));
        circle.rotateKey(oldKey, newKey, dl, byOld, byNew);

        keys.setKey(m, true, 1, newKey, false); // registered, but without a proof of possession
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.NewKeyNotRegistered.selector, m));
        circle.rotateKey(oldKey, newKey, dl, byOld, byNew);
    }

    function test_rotateKey_onlyMembers() public {
        address stranger = makeAddr("stranger");
        bytes memory k = pubkeyOf(stranger);
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.NotMember.selector, stranger));
        circle.rotateKey(k, k, block.timestamp, new bytes(4627), new bytes(4627));
    }

    // ------------------------------------------------------------ fees are credited, not pushed

    function test_fees_creditedThenWithdrawnByTheOrganiserOnly() public {
        readyToRelease();
        (, uint256 fee,,) = circle.quotePayout(1);
        releaseTo(winner);
        assertEq(circle.feesOwed(), fee);
        assertEq(fusd.balanceOf(organiser), 0, "nothing pushed to the organiser");

        vm.prank(people[0]);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.NotOrganiser.selector, people[0]));
        circle.withdrawFees();

        vm.prank(organiser);
        circle.withdrawFees();
        assertEq(fusd.balanceOf(organiser), fee);
        assertEq(circle.feesOwed(), 0);
        vm.prank(organiser);
        vm.expectRevert(RoscaCircle.NothingToWithdraw.selector);
        circle.withdrawFees();
    }

    /// Fees owed are kept out of the refund pool when a circle is dissolved.
    function test_fees_stayOwedAfterDissolve() public {
        fill();
        runRound(people[1], 100e18);
        uint256 fee = circle.feesOwed();
        assertGt(fee, 0);
        vm.warp(circle.getRound(2).bidEnd + GRACE + 1);
        vm.prank(people[0]);
        circle.dissolve();
        assertEq(circle.refundPool(), fusd.balanceOf(address(circle)) - circle.totalClaimable() - fee);
        vm.prank(organiser);
        circle.withdrawFees();
        assertEq(fusd.balanceOf(organiser), fee);
    }

    // ------------------------------------------------------------ the verifier fails closed

    /// A verifier that says "valid" to everything cannot let a forged signature through: the canary
    /// (the same signature over a different message) catches it.
    function test_verifierThatAcceptsEverything_failsClosed() public {
        readyToRelease();
        vm.etch(PQC_VERIFY, address(new AcceptsEverythingVerifier()).code);
        uint256 deadline = block.timestamp + 1 hours;
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcMalfunction.selector, PQC_VERIFY));
        circle.release(winner, deadline, pubkeyOf(winner), new bytes(4627));
    }

    function test_verifierWithAMalformedAnswer_failsClosed() public {
        readyToRelease();
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = signPayout(winner, 1, winner, deadline);

        vm.etch(PQC_VERIFY, address(new BadWordVerifier()).code);
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcMalfunction.selector, PQC_VERIFY));
        circle.release(winner, deadline, pubkeyOf(winner), sig);

        vm.etch(PQC_VERIFY, address(new ShortAnswerVerifier()).code);
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcUnavailable.selector, PQC_VERIFY));
        circle.release(winner, deadline, pubkeyOf(winner), sig);
    }

    /// The verifier disappears mid-circle: releases stop, and the money still comes back through
    /// dissolve, which needs no post-quantum call.
    function test_verifierDown_releaseStops_andDissolveReturnsEveryonesMoney() public {
        readyToRelease();
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = signPayout(winner, 1, winner, deadline);
        vm.etch(PQC_VERIFY, "");
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcUnavailable.selector, PQC_VERIFY));
        circle.release(winner, deadline, pubkeyOf(winner), sig);

        vm.warp(block.timestamp + GRACE + 1);
        assertTrue(circle.isStalled());
        vm.prank(people[0]);
        circle.dissolve();
        for (uint256 i; i < people.length; ++i) {
            vm.prank(people[i]);
            circle.withdraw();
            assertEq(fusd.balanceOf(people[i]), 10_000e18, "everyone gets their share back");
        }
        assertEq(fusd.balanceOf(address(circle)), 0);
    }

    /// A registry answer that breaks the ABI layout is reported as a malfunction, never decoded loosely.
    function test_keyRegistryWithAMalformedAnswer_failsClosed() public {
        vm.etch(PQC_KEY_STATUS, address(new MalformedKeyStatus()).code);
        vm.prank(people[0]);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcMalfunction.selector, PQC_KEY_STATUS));
        circle.join();

        vm.etch(PQC_KEY_STATUS, address(new OversizedKeyStatus()).code);
        vm.prank(people[0]);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcMalfunction.selector, PQC_KEY_STATUS));
        circle.join();
    }

    function test_keyRegistryDown_joinFailsClosed() public {
        vm.etch(PQC_KEY_STATUS, "");
        vm.prank(people[0]);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcUnavailable.selector, PQC_KEY_STATUS));
        circle.join();
    }

    // ------------------------------------------------------------ money in is money received

    function test_pay_feeOnTransferTokenCannotOverstateThePot() public {
        FeeOnTransferToken feeToken = new FeeOnTransferToken();
        RoscaCircle.Params memory p = defaultParams();
        p.token = address(feeToken);
        circle = openCircle(p);
        for (uint256 i; i < people.length; ++i) {
            feeToken.mint(people[i], 10_000e18);
            vm.prank(people[i]);
            feeToken.approve(address(circle), type(uint256).max);
        }
        fill();
        vm.prank(people[0]);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.AmountNotReceived.selector, SHARE, SHARE - SHARE / 100));
        circle.pay();
    }

    // ------------------------------------------------------------ upper bounds

    function test_params_rejectAHugeShare() public {
        RoscaCircle.Params memory p = defaultParams();
        p.share = circle.MAX_SHARE() + 1;
        vm.prank(organiser);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.BadParams.selector, "share"));
        factory.createCircle(p);
    }

    function test_params_rejectRoundsAndGraceLongerThanAYear() public {
        RoscaCircle.Params memory p = defaultParams();
        p.roundLength = 367 days;
        vm.prank(organiser);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.BadParams.selector, "roundLength"));
        factory.createCircle(p);

        p = defaultParams();
        p.graceLength = 9 minutes;
        vm.prank(organiser);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.BadParams.selector, "graceLength"));
        factory.createCircle(p);

        p = defaultParams();
        p.graceLength = 367 days;
        vm.prank(organiser);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.BadParams.selector, "graceLength"));
        factory.createCircle(p);
    }

    function test_params_acceptTheLargestAllowedValues() public {
        RoscaCircle.Params memory p = defaultParams();
        p.share = circle.MAX_SHARE();
        p.size = circle.MAX_MEMBERS();
        p.roundLength = circle.MAX_ROUND_LENGTH();
        p.graceLength = circle.MAX_GRACE_LENGTH();
        RoscaCircle c = openCircle(p);
        assertEq(c.chitAmount(), p.share * p.size);
    }

    // ------------------------------------------------------------ one lock for every state change

    /// While the circle sends a dividend, the token tries to call back into five different functions.
    /// Each attempt meets the shared lock first.
    function test_reentry_everyStateChangingFunctionSharesTheLock() public {
        ReentrantToken evil = new ReentrantToken();
        RoscaCircle.Params memory p = defaultParams();
        p.token = address(evil);
        circle = openCircle(p);
        for (uint256 i; i < people.length; ++i) {
            evil.mint(people[i], 10_000e18);
            vm.prank(people[i]);
            evil.approve(address(circle), type(uint256).max);
        }
        fill();
        runRound(people[1], 100e18);

        bytes[5] memory payloads = [
            abi.encodeCall(RoscaCircle.approveRelease, ()),
            abi.encodeCall(RoscaCircle.closeAuction, ()),
            abi.encodeCall(RoscaCircle.dissolve, ()),
            abi.encodeCall(RoscaCircle.pay, ()),
            abi.encodeCall(RoscaCircle.withdraw, ())
        ];
        for (uint256 i; i < payloads.length; ++i) {
            evil.arm(address(circle), payloads[i]);
            vm.prank(people[i]);
            circle.withdraw();
            assertTrue(evil.tried());
            assertFalse(evil.reentrySucceeded());
            assertEq(bytes4(evil.reentryRevert()), RoscaCircle.Reentrant.selector, "stopped by the lock");
        }
    }

    // ------------------------------------------------------------ dissolve accounts for every unit of security

    function test_dissolve_poolsAllHeldSecurity_whichCanNeverBeSpentAgain() public {
        fill();
        runRound(people[1], 100e18);
        uint256 held = circle.totalSecurity();
        assertGt(held, 0);
        assertEq(circle.security(people[1]), held);

        // Round 2 stalls: nobody pays or bids, and the grace period runs out.
        vm.warp(circle.getRound(2).bidEnd + GRACE + 1);
        vm.expectEmit(true, false, false, true, address(circle));
        emit RoscaCircle.SecurityReturnedToPool(2, held);
        vm.prank(people[0]);
        circle.dissolve();

        assertEq(circle.totalSecurity(), 0);
        assertEq(circle.security(people[1]), 0);
        vm.prank(people[0]);
        vm.expectRevert(
            abi.encodeWithSelector(RoscaCircle.WrongPhase.selector, RoscaCircle.Phase.Running, RoscaCircle.Phase.Dissolved)
        );
        circle.closeAuction();

        uint256 paidOutToMembers;
        for (uint256 i; i < people.length; ++i) {
            uint256 owed = circle.withdrawable(people[i]);
            if (owed == 0) continue;
            paidOutToMembers += owed;
            vm.prank(people[i]);
            circle.withdraw();
        }
        vm.prank(organiser);
        circle.withdrawFees(); // the organiser's earned fee is owed, not refunded
        assertLe(fusd.balanceOf(address(circle)), people.length, "at most rounding dust is left");
        assertGt(paidOutToMembers, 0);
    }
}
