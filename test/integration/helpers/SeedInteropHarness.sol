// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.30;

import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";

import { SeedInterop } from "scripts/SeedInterop.s.sol";

/// @dev Runs one step of the interop seed against a compliance a test built, without the environment the script
///      reads. The calls leave from this contract, which holds no role: any setting the step writes reverts.
contract SeedInteropHarness is SeedInterop {

    /// @dev The windows and limits step of the seed, for the away chain `_chainKey`.
    function ensureWindows(ModularCompliance _compliance, bytes32 _chainKey) external {
        compliance = _compliance;
        chainKey = _chainKey;
        _ensureWindows();
    }

}
