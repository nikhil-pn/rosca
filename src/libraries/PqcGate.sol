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

    error NoPqcKey(address account);
    error NotMlDsa87(address account, uint8 algorithmId);
    error PossessionNotProven(address account);
    error BadSignatureLength(uint256 length);
    error BadPqcSignature(address account);
    /// @notice The account's registered ML-DSA-87 key is not the key the circle pinned for it.
    error KeyChanged(address account);
    /// @notice A precompile did not answer (missing, or returned no or short data).
    error PqcUnavailable(address precompile);
    /// @notice A precompile answered something no correct verifier answers.
    error PqcMalfunction(address precompile);

    // ---------------------------------------------------------------- raw precompile calls

    /// @notice The key registry's record for `account`.
    /// @dev A precompile address that is not active "succeeds" with empty data, so the answer's length is
    /// checked before it is decoded. The decoder itself rejects a malformed bool or uint8.
    function keyStatus(address account)
        internal
        view
        returns (bool registered, uint8 algorithmId, bytes memory pubkey, bool possessionProven)
    {
        (bool ok, bytes memory ret) = KEY_STATUS.staticcall(abi.encodeCall(IQorePQC.pqcKeyStatus, (account)));
        // Four head words (bool, uint8, offset, bool) plus the key's length word.
        if (!ok || ret.length < 160) revert PqcUnavailable(KEY_STATUS);
        return abi.decode(ret, (bool, uint8, bytes, bool));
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

    /// @notice The account's registered ML-DSA-87 public key. Reverts unless the key is registered,
    /// is ML-DSA-87, has the ML-DSA-87 length and was registered with a proof of possession.
    function registeredKey(address account) internal view returns (bytes memory pubkey) {
        (bool registered, uint8 algorithmId, bytes memory key, bool possessionProven) = keyStatus(account);
        if (!registered || key.length != PUBKEY_LENGTH) revert NoPqcKey(account);
        if (algorithmId != ML_DSA_87) revert NotMlDsa87(account, algorithmId);
        if (!possessionProven) revert PossessionNotProven(account);
        return key;
    }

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
    /// key whose hash the circle pinned for that account (`pinnedKeyHash`).
    /// @dev A stolen classical key could register a fresh post-quantum key for the account; the pin makes
    /// that worthless, because the circle only accepts the key the member joined with.
    function requireSignedBy(address account, bytes32 pinnedKeyHash, bytes memory message, bytes calldata signature)
        internal
        view
    {
        if (signature.length != SIGNATURE_LENGTH) revert BadSignatureLength(signature.length);
        bytes memory pubkey = registeredKey(account);
        if (keccak256(pubkey) != pinnedKeyHash) revert KeyChanged(account);
        requireSignature(account, pubkey, message, signature);
    }
}
