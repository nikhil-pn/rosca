// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {RoscaCircle} from "../RoscaCircle.sol";

/// @title RoscaRules
/// @notice The rules every circle's settings must follow. The factory checks them before it deploys a
/// circle, and the circle checks them again in its constructor, so no path can open a circle that breaks them.
library RoscaRules {
    /// @dev At most 50 members, so every per-member loop stays cheap.
    uint8 internal constant MAX_MEMBERS = 50;
    /// @dev The Chit Funds Act 1982 caps the discount at 40% of the chit amount.
    uint16 internal constant MAX_DISCOUNT_CAP_BPS = 4000;
    /// @dev The Act allows the foreman up to 7%; Rosca caps the organiser's fee at 5%.
    uint16 internal constant MAX_FEE_BPS = 500;
    /// @dev Keeps share × size × 10 000 (the largest product in the payout maths) far below 2^256.
    uint256 internal constant MAX_SHARE = 1e36;
    /// @dev Money is never parked for years behind a round that will not move.
    uint32 internal constant MAX_ROUND_LENGTH = 366 days;
    uint32 internal constant MAX_GRACE_LENGTH = 366 days;
    /// @dev Time for approvals and the winner's signed release before anyone can call a round stalled.
    uint32 internal constant MIN_GRACE_LENGTH = 10 minutes;

    /// @notice Reverts with `RoscaCircle.BadParams(<field>)` unless every setting is within its limits.
    function check(RoscaCircle.Params memory p) internal view {
        // A call to an address with no code "succeeds" with empty return data, so a token that is not a
        // contract would let pay() record money that never arrived.
        if (p.token == address(0) || p.token.code.length == 0) revert RoscaCircle.BadParams("token");
        if (p.share == 0 || p.share > MAX_SHARE) revert RoscaCircle.BadParams("share");
        if (p.size < 2 || p.size > MAX_MEMBERS) revert RoscaCircle.BadParams("size");
        if (p.roundLength < 60 || p.roundLength > MAX_ROUND_LENGTH) revert RoscaCircle.BadParams("roundLength");
        if (p.graceLength < MIN_GRACE_LENGTH || p.graceLength > MAX_GRACE_LENGTH) {
            revert RoscaCircle.BadParams("graceLength");
        }
        if (p.maxDiscountBps > MAX_DISCOUNT_CAP_BPS) revert RoscaCircle.BadParams("maxDiscountBps");
        if (p.feeBps > MAX_FEE_BPS) revert RoscaCircle.BadParams("feeBps");
        // A strict majority at least, so a minority can never release a pot.
        if (p.quorumBps <= 5000 || p.quorumBps > 10000) revert RoscaCircle.BadParams("quorumBps");
        if (p.securityBps > 10000) revert RoscaCircle.BadParams("securityBps");
        uint256 nameLength = bytes(p.name).length;
        if (nameLength == 0 || nameLength > 64) revert RoscaCircle.BadParams("name");
    }
}
