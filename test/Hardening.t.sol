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
    FeeOnTransferToken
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
    /// winner's account and signs with it. The circle only accepts the pinned key.
    function test_keySwap_stolenClassicalKeyCannotReleaseWithANewPqcKey() public {
        readyToRelease();
        bytes memory thiefKey = keyFor("thief-pqc-key");
        keys.setKey(winner, true, 1, thiefKey, true);
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = keys.mockSign(thiefKey, circle.payoutMessage(1, winner, deadline));
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.KeyChanged.selector, winner));
        circle.release(winner, deadline, sig);
    }

    function test_keySwap_stolenClassicalKeyCannotBidWithANewPqcKey() public {
        fill();
        payAll();
        bytes memory thiefKey = keyFor("thief-pqc-key");
        keys.setKey(people[1], true, 1, thiefKey, true);
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = keys.mockSign(thiefKey, circle.bidMessage(1, people[1], 50e18, deadline));
        vm.prank(people[1]);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.KeyChanged.selector, people[1]));
        circle.bid(50e18, deadline, sig);
    }

    // ------------------------------------------------------------ key rotation needs the old key

    function rotationSig(address member, bytes memory oldKey, bytes memory newKey) internal view returns (bytes memory) {
        return keys.mockSign(oldKey, circle.keyRotationMessage(member, keccak256(newKey)));
    }

    function test_rotateKey_withOldKeySignature_thenOnlyTheNewKeyWorks() public {
        fill();
        payAll();
        address m = people[1];
        bytes memory oldKey = pubkeyOf(m);
        bytes memory newKey = keyFor("anu-new-key");
        keys.setKey(m, true, 1, newKey, true);
        bytes memory sig = rotationSig(m, oldKey, newKey);

        vm.expectEmit(true, false, false, true, address(circle));
        emit RoscaCircle.KeyRotated(m, keccak256(oldKey), keccak256(newKey));
        vm.prank(m);
        circle.rotateKey(oldKey, sig);
        assertEq(circle.pinnedKey(m), keccak256(newKey));

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory bidByNewKey = keys.mockSign(newKey, circle.bidMessage(1, m, 50e18, deadline));
        vm.prank(m);
        circle.bid(50e18, deadline, bidByNewKey);
        assertEq(circle.getRound(1).bestBidder, m);
    }

    function test_rotateKey_refusedWithoutTheOldKeysSignature() public {
        fill();
        address m = people[1];
        bytes memory newKey = keyFor("attacker-key");
        keys.setKey(m, true, 1, newKey, true);
        // Signed by the new key (what a thief holding only the classical key could make), not the pinned one.
        bytes memory sig = rotationSig(m, newKey, newKey);
        bytes memory oldKey = pubkeyOf(m);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.BadPqcSignature.selector, m));
        circle.rotateKey(oldKey, sig);
    }

    function test_rotateKey_refusesAWrongOldKey() public {
        fill();
        address m = people[1];
        bytes memory newKey = keyFor("attacker-key");
        keys.setKey(m, true, 1, newKey, true);
        bytes memory sig = rotationSig(m, newKey, newKey);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.OldKeyMismatch.selector, m));
        circle.rotateKey(newKey, sig);
    }

    function test_rotateKey_refusesTheSameKeyAndAnUnusableKey() public {
        fill();
        address m = people[1];
        bytes memory oldKey = pubkeyOf(m);
        bytes memory sig = rotationSig(m, oldKey, oldKey);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.SameKey.selector, m));
        circle.rotateKey(oldKey, sig);

        keys.setKey(m, true, 1, keyFor("unproven"), false);
        vm.prank(m);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.NeedsPqcKey.selector, m));
        circle.rotateKey(oldKey, sig);
    }

    function test_rotateKey_onlyMembers() public {
        address stranger = makeAddr("stranger");
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(RoscaCircle.NotMember.selector, stranger));
        circle.rotateKey(pubkeyOf(stranger), new bytes(4627));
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
        circle.release(winner, deadline, new bytes(4627));
    }

    function test_verifierWithAMalformedAnswer_failsClosed() public {
        readyToRelease();
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = signPayout(winner, 1, winner, deadline);

        vm.etch(PQC_VERIFY, address(new BadWordVerifier()).code);
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcMalfunction.selector, PQC_VERIFY));
        circle.release(winner, deadline, sig);

        vm.etch(PQC_VERIFY, address(new ShortAnswerVerifier()).code);
        vm.prank(winner);
        vm.expectRevert(abi.encodeWithSelector(PqcGate.PqcUnavailable.selector, PQC_VERIFY));
        circle.release(winner, deadline, sig);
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
        circle.release(winner, deadline, sig);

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
        assertLe(fusd.balanceOf(address(circle)), people.length, "at most rounding dust is left");
        assertGt(paidOutToMembers, 0);
    }
}
