// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IQorePQC} from "../interfaces/IQorePQC.sol";

/// @title PqcGate
/// @notice Reads an account's registered ML-DSA-87 key and checks signatures against it, using
/// QoreChain's post-quantum precompiles. Every check fails closed: if a precompile is missing, answers
/// in a shape it should never use, or accepts a signature it must reject, the call reverts and no money moves.
/// @dev The precompile addresses are fixed by the QoreChain protocol, the way `ecrecover` lives at 0x01 on
/// every EVM chain. They are constants on purpose: an address that could be changed later would let whoever
/// changes it choose which verifier a circle trusts.
library PqcGate {
    /// @dev pqcVerify precompile.
    address internal constant VERIFY = 0x0000000000000000000000000000000000000a01;
    /// @dev pqcKeyStatus precompile.
    address internal constant KEY_STATUS = 0x0000000000000000000000000000000000000a02;

    /// @dev Algorithm id of ML-DSA-87 in the key registry.
    uint8 internal constant ML_DSA_87 = 1;
    /// @dev Sizes of ML-DSA-87 keys and signatures (FIPS 204).
    uint256 internal constant PUBKEY_LENGTH = 2592;
    uint256 internal constant SIGNATURE_LENGTH = 4627;
    /// @dev Prefix of the canary message (see `requireSignature`).
    bytes32 internal constant CANARY_TAG = keccak256("ROSCA-PQC-CANARY-V1");

    error BadSignatureLength(uint256 length);
    error BadPqcSignature(address account);
    /// @notice The public key given is not the ML-DSA-87 key the circle pinned for the account.
    error NotPinnedKey(address account);
    /// @notice A precompile did not answer (missing, or returned no or short data).
    error PqcUnavailable(address precompile);
    /// @notice A precompile answered something no correct verifier answers.
    error PqcMalfunction(address precompile);

    // ---------------------------------------------------------------- raw precompile calls

    /// @notice The key registry's record for `account`.
    /// @dev A precompile address that is not active "succeeds" with empty data, so the answer's length is
    /// checked before it is decoded, and then its whole layout (see `_requireKeyStatusLayout`).
    function keyStatus(address account)
        internal
        view
        returns (bool registered, uint8 algorithmId, bytes memory pubkey, bool possessionProven)
    {
        (bool ok, bytes memory ret) = KEY_STATUS.staticcall(abi.encodeCall(IQorePQC.pqcKeyStatus, (account)));
        // Four head words (bool, uint8, offset, bool) plus the key's length word.
        if (!ok || ret.length < 160) revert PqcUnavailable(KEY_STATUS);
        _requireKeyStatusLayout(ret);
        return abi.decode(ret, (bool, uint8, bytes, bool));
    }

    /// @dev Checks that a pqcKeyStatus answer has exactly the ABI layout of (bool, uint8, bytes, bool) before
    /// it is decoded: both bools are 0 or 1, the id fits a uint8, the key starts right after the head, is no
    /// longer than an ML-DSA-87 key, and the answer is exactly as long as that key padded to whole words.
    /// Anything else is a fault in the registry, reported as PqcMalfunction instead of a bare decode error.
    function _requireKeyStatusLayout(bytes memory ret) private pure {
        uint256 registered;
        uint256 algorithmId;
        uint256 offset;
        uint256 proven;
        uint256 keyLength;
        assembly {
            registered := mload(add(ret, 0x20))
            algorithmId := mload(add(ret, 0x40))
            offset := mload(add(ret, 0x60))
            proven := mload(add(ret, 0x80))
            keyLength := mload(add(ret, 0xa0))
        }
        if (
            registered > 1 || proven > 1 || algorithmId > type(uint8).max || offset != 0x80
                || keyLength > PUBKEY_LENGTH || ret.length != 160 + ((keyLength + 31) / 32) * 32
        ) revert PqcMalfunction(KEY_STATUS);
    }

    /// @notice The verifier's answer for one (key, signature, message).
    /// @dev Exactly one ABI word, and only 0 or 1, is accepted. Anything else reverts.
    function verify(bytes memory pubkey, bytes calldata signature, bytes memory message) internal view returns (bool) {
        (bool ok, bytes memory ret) =
            VERIFY.staticcall(abi.encodeWithSelector(IQorePQC.pqcVerify.selector, pubkey, signature, message));
        if (!ok || ret.length != 32) revert PqcUnavailable(VERIFY);
        uint256 word = abi.decode(ret, (uint256));
        if (word > 1) revert PqcMalfunction(VERIFY);
        return word == 1;
    }

    // ---------------------------------------------------------------- keys

    /// @notice keccak256 of the account's usable ML-DSA-87 key (registered, ML-DSA-87, right length,
    /// possession proven), or zero if it has none.
    function usableKeyHash(address account) internal view returns (bytes32) {
        (bool registered, uint8 algorithmId, bytes memory key, bool possessionProven) = keyStatus(account);
        if (!registered || !possessionProven || algorithmId != ML_DSA_87 || key.length != PUBKEY_LENGTH) {
            return bytes32(0);
        }
        return keccak256(key);
    }

    // ---------------------------------------------------------------- signatures

    /// @notice Reverts unless `signature` is a valid ML-DSA-87 signature by `pubkey` over `message`.
    /// @dev Canary: after a signature verifies, the same signature must NOT verify a different message.
    /// ML-DSA-87 is unforgeable, so a correct verifier always says no to it. A verifier that says yes to
    /// everything (a fault or a bad upgrade) fails this check, so even then no forged signature gets through.
    function requireSignature(address account, bytes memory pubkey, bytes memory message, bytes calldata signature)
        internal
        view
    {
        if (signature.length != SIGNATURE_LENGTH) revert BadSignatureLength(signature.length);
        if (!verify(pubkey, signature, message)) revert BadPqcSignature(account);
        if (verify(pubkey, signature, abi.encodePacked(CANARY_TAG, message))) revert PqcMalfunction(VERIFY);
    }

    /// @notice Reverts unless `signature` is `account`'s ML-DSA-87 signature over `message`, made with the
    /// key the circle pinned for that account. The caller passes the public key itself; the circle stores only
    /// its hash (`pinnedKeyHash`), so a key that is not the pinned one is refused before any verifier call.
    /// @dev After join, a circle never asks the key registry again. Registering a different post-quantum key
    /// for the account (for example with a stolen classical key) therefore changes nothing for the circle:
    /// it can neither sign for the member nor stop the member from signing.
    function requireSignedBy(
        address account,
        bytes32 pinnedKeyHash,
        bytes calldata pubkey,
        bytes memory message,
        bytes calldata signature
    ) internal view {
        if (keccak256(pubkey) != pinnedKeyHash) revert NotPinnedKey(account);
        requireSignature(account, pubkey, message, signature);
    }
}
