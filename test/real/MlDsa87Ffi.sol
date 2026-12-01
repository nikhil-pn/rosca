// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Vm} from "forge-std/Vm.sol";

/// @notice Real ML-DSA-87 (FIPS 204) keys, signatures and verification for Foundry, through vm.ffi to
/// test/ffi/mldsa87.mjs (noble post-quantum, the same code the QoreChain SDK's pqcSign runs). Needs `forge test --ffi`.
/// @dev The node binary is ROSCA_NODE (default `node` on PATH); it must be Node >= 20.19.
library MlDsa87Ffi {
    Vm private constant VM = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    string private constant SCRIPT = "test/ffi/mldsa87.mjs";

    function run(string memory cmd, bytes memory a, bytes memory b, bytes memory c, uint256 argc)
        private
        returns (bytes memory)
    {
        string[] memory argv = new string[](3 + argc);
        argv[0] = VM.envOr("ROSCA_NODE", string("node"));
        argv[1] = SCRIPT;
        argv[2] = cmd;
        if (argc > 0) argv[3] = VM.toString(a);
        if (argc > 1) argv[4] = VM.toString(b);
        if (argc > 2) argv[5] = VM.toString(c);
        return VM.ffi(argv);
    }

    /// @notice Deterministic key pair from a 32-byte seed (ML-DSA.KeyGen with xi = seed).
    function keygen(bytes32 seed) internal returns (bytes memory publicKey, bytes memory secretKey) {
        return abi.decode(run("keygen", abi.encodePacked(seed), "", "", 1), (bytes, bytes));
    }

    /// @notice ML-DSA-87 signature over the raw message bytes (deterministic variant, empty context).
    function sign(bytes memory secretKey, bytes memory message) internal returns (bytes memory signature) {
        return abi.decode(run("sign", secretKey, message, "", 2), (bytes));
    }

    function verify(bytes memory publicKey, bytes memory signature, bytes memory message) internal returns (bool) {
        return abi.decode(run("verify", publicKey, signature, message, 3), (bool));
    }

    /// @notice The triple (plus a second key and its signature) that QoreChain's live pqcVerify precompile
    /// was asked about by scripts/pqc-vectors.ts, from test/vectors/mldsa87.json.
    function chainVectors()
        internal
        returns (
            bytes memory pubkey,
            bytes memory otherPubkey,
            bytes memory message,
            bytes memory signature,
            bytes memory otherSignature
        )
    {
        return abi.decode(run("vectors", "", "", "", 0), (bytes, bytes, bytes, bytes, bytes));
    }
}

/// @notice A real ML-DSA-87 verifier for 0x…0A01. Tests place its code there with vm.etch, in place of the
/// keccak mock. Every pqcVerify answer comes from the real FIPS 204 verification in test/ffi/mldsa87.mjs.
/// @dev PqcGate reaches it with STATICCALL. The vm.ffi cheatcode is answered by Foundry itself, before the
/// EVM's static-context rules apply, so it works from inside the static frame (pinned by a test).
/// No storage: vm.etch copies code only.
contract FfiMlDsa87Verifier {
    function pqcVerify(bytes calldata pubkey, bytes calldata signature, bytes calldata message)
        external
        returns (bool)
    {
        return MlDsa87Ffi.verify(pubkey, signature, message);
    }
}
