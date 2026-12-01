// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {MockERC20} from "./MockERC20.sol";

/// @notice A broken pqcVerify that says "valid" to every signature (a fault or a bad upgrade).
contract AcceptsEverythingVerifier {
    function pqcVerify(bytes calldata, bytes calldata, bytes calldata) external pure returns (bool) {
        return true;
    }
}

/// @notice A broken pqcVerify that answers a word no correct verifier uses (2 is neither true nor false).
contract BadWordVerifier {
    fallback(bytes calldata) external returns (bytes memory) {
        return abi.encode(uint256(2));
    }
}

/// @notice A broken pqcVerify that answers too few bytes.
contract ShortAnswerVerifier {
    fallback(bytes calldata) external returns (bytes memory) {
        return hex"01";
    }
}

/// @notice An ERC-20 that keeps 1% of every transferFrom (a fee-on-transfer token).
contract FeeOnTransferToken is MockERC20 {
    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) allowance[from][msg.sender] = allowed - amount;
        uint256 fee = amount / 100;
        balanceOf[from] -= amount;
        balanceOf[to] += amount - fee;
        totalSupply -= fee;
        return true;
    }
}
