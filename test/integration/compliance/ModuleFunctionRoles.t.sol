// SPDX-License-Identifier: GPL-3.0
//
//                                             :+#####%%%%%%%%%%%%%%+
//                                         .-*@@@%+.:+%@@@@@%%#***%@@%=
//                                     :=*%@@@#=.      :#@@%       *@@@%=
//                       .-+*%@%*-.:+%@@@@@@+.     -*+:  .=#.       :%@@@%-
//                   :=*@@@@%%@@@@@@@@@%@@@-   .=#@@@%@%=             =@@@@#.
//             -=+#%@@%#*=:.  :%@@@@%.   -*@@#*@@@@@@@#=:-              *@@@@+
//            =@@%=:.     :=:   *@@@@@%#-   =%*%@@@@#+-.        =+       :%@@@%-
//           -@@%.     .+@@@     =+=-.         @@#-           +@@@%-       =@@@@%:
//          :@@@.    .+@@#%:                   :    .=*=-::.-%@@@+*@@=       +@@@@#.
//          %@@:    +@%%*                         =%@@@@@@@@@@@#.  .*@%-       +@@@@*.
//         #@@=                                .+@@@@%:=*@@@@@-      :%@%:      .*@@@@+
//        *@@*                                +@@@#-@@%-:%@@*          +@@#.      :%@@@@-
//       -@@%           .:-=++*##%%%@@@@@@@@@@@@*. :@+.@@@%:            .#@@+       =@@@@#:
//      .@@@*-+*#%%%@@@@@@@@@@@@@@@@%%#**@@%@@@.   *@=*@@#                :#@%=      .#@@@@#-
//      -%@@@@@@@@@@@@@@@*+==-:-@@@=    *@# .#@*-=*@@@@%=                 -%@@@*       =@@@@@%-
//         -+%@@@#.   %@%%=   -@@:+@: -@@*    *@@*-::                   -%@@%=.         .*@@@@@#
//            *@@@*  +@* *@@##@@-  #@*@@+    -@@=          .         :+@@@#:           .-+@@@%+-
//             +@@@%*@@:..=@@@@*   .@@@*   .#@#.       .=+-       .=%@@@*.         :+#@@@@*=:
//              =@@@@%@@@@@@@@@@@@@@@@@@@@@@%-      :+#*.       :*@@@%=.       .=#@@@@%+:
//               .%@@=                 .....    .=#@@+.       .#@@@*:       -*%@@@@%+.
//                 +@@#+===---:::...         .=%@@*-         +@@@+.      -*@@@@@%+.
//                  -@@@@@@@@@@@@@@@@@@@@@@%@@@@=          -@@@+      -#@@@@@#=.
//                    ..:::---===+++***###%%%@@@#-       .#@@+     -*@@@@@#=.
//                                           @@@@@@+.   +@@*.   .+@@@@@%=.
//                                          -@@@@@=   =@@%:   -#@@@@%+.
//                                          +@@@@@. =@@@=  .+@@@@@*:
//                                          #@@@@#:%@@#. :*@@@@#-
//                                          @@@@@%@@@= :#@@@@+.
//                                         :@@@@@@@#.:#@@@%-
//                                         +@@@@@@-.*@@@*:
//                                         #@@@@#.=@@@+.
//                                         @@@@+-%@%=
//                                        :@@@#%@%=
//                                        +@@@@%-
//                                        :#%%=
//

pragma solidity 0.8.30;

import { MulticallUpgradeable } from "@openzeppelin/contracts-upgradeable/utils/MulticallUpgradeable.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IAccessManager } from "@openzeppelin/contracts/access/manager/IAccessManager.sol";

import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";
import { TestModule } from "test/integration/mocks/TestModule.sol";

/// @notice One module function opened to a role of its own on one compliance, next to the OWNER.
contract ModuleFunctionRolesTest is TREXSuiteTest {

    uint256 internal constant NEW_SETTING = 42;

    ModularCompliance internal compliance;
    TestModule internal module;

    uint64 internal settingRole = RolesLib.forDomain(DOMAIN, bytes32("SETTING_MANAGER"));
    address internal settingManager = makeAddr("settingManager");
    bytes internal changeSetting = abi.encodeCall(TestModule.doSomething, (NEW_SETTING));

    function setUp() public override {
        super.setUp();
        compliance = ModularCompliance(address(token.compliance()));
        module = TestModule(
            address(new ModuleProxy(address(new TestModule()), abi.encodeCall(TestModule.initialize, ())))
        );
        vm.prank(deployer);
        compliance.addModule(address(module));
    }

    function test_callModuleFunction_Success_WhenCallerHoldsTheFunctionRole() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);

        vm.expectEmit(address(compliance));
        emit EventsLib.ModuleInteraction(address(module), changeSetting);
        vm.prank(settingManager);
        compliance.callModuleFunction(changeSetting, address(module));

        assertEq(module.getComplianceData(address(compliance)), NEW_SETTING, "the setting was not changed");
    }

    function test_callModuleFunction_Success_WhenOwnerCallsAFunctionThatHasARole() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);

        vm.prank(deployer);
        compliance.callModuleFunction(changeSetting, address(module));

        assertEq(module.getComplianceData(address(compliance)), NEW_SETTING, "the owner lost the function");
    }

    /// @dev The function has a role the owner does not hold, so the owner's own delay must still apply.
    function test_callModuleFunction_Success_WhenScheduledByDelayedOwner() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);
        address delayedOwner = makeAddr("delayedOwner");
        suiteManager.grantRole(_role(RolesLib.Role.OWNER), delayedOwner, 1 days);
        bytes memory scheduledCall =
            abi.encodeCall(ModularCompliance.callModuleFunction, (changeSetting, address(module)));
        bytes32 operationId = suiteManager.hashOperation(delayedOwner, address(compliance), scheduledCall);

        vm.expectRevert(abi.encodeWithSelector(IAccessManager.AccessManagerNotScheduled.selector, operationId));
        vm.prank(delayedOwner);
        compliance.callModuleFunction(changeSetting, address(module));

        vm.prank(delayedOwner);
        suiteManager.schedule(address(compliance), scheduledCall, 0);
        vm.warp(block.timestamp + 1 days);
        vm.prank(delayedOwner);
        compliance.callModuleFunction(changeSetting, address(module));

        assertEq(module.getComplianceData(address(compliance)), NEW_SETTING, "the scheduled call did not run");
        assertEq(suiteManager.getSchedule(operationId), 0, "the schedule was not consumed");
    }

    function test_callModuleFunction_RevertWhen_TheComplianceIsClosed() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);
        suiteManager.setTargetClosed(address(compliance), true);

        _expectRefused(settingManager, changeSetting);
    }

    function test_callModuleFunction_RevertWhen_HolderCallsAnotherFunctionOfTheModule() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);

        _expectRefused(settingManager, abi.encodeCall(TestModule.blockModule, (true)));
    }

    function test_callModuleFunction_RevertWhen_HolderWrapsAnotherFunctionInTheModuleMulticall() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);
        bytes[] memory moduleCalls = new bytes[](1);
        moduleCalls[0] = abi.encodeCall(TestModule.blockModule, (true));

        _expectRefused(settingManager, abi.encodeCall(MulticallUpgradeable.multicall, (moduleCalls)));
    }

    function test_callModuleFunction_RevertWhen_CallerDoesNotHoldTheFunctionRole() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);

        _expectRefused(another, changeSetting);
    }

    function test_callModuleFunction_RevertWhen_HolderHasAnExecutionDelay() public {
        _openSettingTo(settingManager, 1 days);

        _expectRefused(settingManager, changeSetting);
    }

    function test_callModuleFunction_RevertWhen_ManagerAdminCallsAFunctionWithNoRole() public {
        address managerAdmin = makeAddr("managerAdmin");
        suiteManager.grantRole(suiteManager.ADMIN_ROLE(), managerAdmin, NO_EXECUTION_DELAY);

        _expectRefused(managerAdmin, changeSetting);
    }

    function test_callModuleFunction_RevertWhen_RoleWasGivenOnAnotherComplianceOfTheSameManager() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);
        ModularCompliance otherCompliance =
            ModularCompliance(address(_deployToken("other", "Other", "OTH").compliance()));
        assertEq(otherCompliance.authority(), compliance.authority(), "the two suites must share a manager");
        vm.prank(deployer);
        otherCompliance.addModule(address(module));

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, settingManager));
        vm.prank(settingManager);
        otherCompliance.callModuleFunction(changeSetting, address(module));
    }

    function test_removeModule_RevertWhen_CalledByAFunctionRoleHolder() public {
        _openSettingTo(settingManager, NO_EXECUTION_DELAY);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, settingManager));
        vm.prank(settingManager);
        compliance.removeModule(address(module));
    }

    /// @dev Gives `doSomething` a role on `compliance` and grants it to `account`.
    function _openSettingTo(address account, uint32 executionDelay) private {
        bytes4[] memory moduleFunctions = new bytes4[](1);
        moduleFunctions[0] = TestModule.doSomething.selector;
        suiteManager.setTargetFunctionRole(address(compliance), moduleFunctions, settingRole);
        suiteManager.grantRole(settingRole, account, executionDelay);
    }

    function _expectRefused(address caller, bytes memory moduleCall) private {
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        compliance.callModuleFunction(moduleCall, address(module));
    }

}
