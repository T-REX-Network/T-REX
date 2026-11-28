// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.30;

import { ITickets } from "contracts/compliance/modular/ITickets.sol";

import { InteropSuiteTest } from "test/integration/helpers/InteropSuiteTest.sol";
import { SeedInteropHarness } from "test/integration/helpers/SeedInteropHarness.sol";

/// @dev The interop seed is written to be run again: it sets only what was never set, and keeps what an operator chose.
contract SeedInteropTest is InteropSuiteTest {

    /// @notice A zero ask window is a setting the compliance stores (no count of asks per window). Running the seed
    ///         again keeps the operator's ask limits: only limits with no open ticket allowed were never set.
    function test_ensureWindows_keepsTheOperatorsAskLimits_whenTheAskWindowIsZero() public {
        ITickets.AskLimits memory operatorsLimits = ITickets.AskLimits({
            openTicketsPerIdentity: 50, asksPerIdentityPerWindow: 5, askWindow: 0, smallestAmount: 10
        });
        vm.prank(deployer);
        boundCompliance.setAskLimits(operatorsLimits);
        SeedInteropHarness seed = new SeedInteropHarness();

        seed.ensureWindows(boundCompliance, polygon);

        ITickets.AskLimits memory limitsAfterTheSeed = boundCompliance.askLimits();
        assertEq(limitsAfterTheSeed.openTicketsPerIdentity, 50, "the operator's open tickets kept");
        assertEq(limitsAfterTheSeed.asksPerIdentityPerWindow, 5, "the operator's asks per window kept");
        assertEq(limitsAfterTheSeed.askWindow, 0, "the operator's zero ask window kept");
        assertEq(limitsAfterTheSeed.smallestAmount, 10, "the operator's smallest amount kept");
    }

}
