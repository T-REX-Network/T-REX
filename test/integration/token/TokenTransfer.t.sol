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

pragma solidity 0.8.31;

import { ERC3643Upgradeable } from "@openzeppelin/contracts-upgradeable/token/ERC3643/ERC3643Upgradeable.sol";
import { PausableUpgradeable } from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IERC3643 } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { IERC20Errors } from "@openzeppelin/contracts/interfaces/IERC6093.sol";
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";

import { RecordingModule, SpenderOnlyModule } from "../mocks/CapabilityModules.sol";
import { TestModule } from "../mocks/TestModule.sol";
import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

contract TokenTransferTest is TREXSuiteTest {

    TREXRegistry public identityRegistry;

    function setUp() public override {
        super.setUp();

        identityRegistry = TREXRegistry(address(token.identityRegistry()));

        vm.startPrank(agent);
        token.mint(alice, 1000);
        token.mint(bob, 500);
        token.unpause();
        vm.stopPrank();
    }

    /// @notice Helper to deploy TestModule + ModularCompliance setup for compliance tests
    function _deployComplianceSetup() internal returns (ModularCompliance, TestModule) {
        // Deploy TestModule
        TestModule testModuleImplementation = new TestModule();
        bytes memory moduleInitData = abi.encodeCall(TestModule.initialize, ());
        ModuleProxy testModuleProxy = new ModuleProxy(address(testModuleImplementation), moduleInitData);
        TestModule testModule = TestModule(address(testModuleProxy));

        // Bound to the token's own compliance: a token with supply keeps its compliance, so the way to make
        // it break is a module on the compliance it has.
        ModularCompliance compliance = ModularCompliance(address(token.compliance()));
        vm.prank(deployer);
        compliance.addModule(address(testModule));

        return (compliance, testModule);
    }

    // ============ approve() Tests ============

    /// @notice Should approve a contract to spend a certain amount of tokens
    function test_approve_Success() public {
        vm.prank(alice);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Approval(alice, another, 100);
        token.approve(another, 100);

        assertEq(token.allowance(alice, another), 100);
    }

    // ============ transfer() Tests ============

    /// @notice Should revert when token is paused
    function test_transfer_RevertWhen_Paused() public {
        vm.prank(agent);
        token.pause();

        vm.prank(alice);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        token.transfer(bob, 100);
    }

    /// @notice Should revert when recipient balance is frozen
    function test_transfer_RevertWhen_RecipientFrozen() public {
        vm.prank(agent);
        token.setAddressFrozen(bob, true);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, bob));
        token.transfer(bob, 100);
    }

    /// @notice Should revert when sender balance is frozen
    function test_transfer_RevertWhen_SenderFrozen() public {
        vm.prank(agent);
        token.setAddressFrozen(alice, true);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, alice));
        token.transfer(bob, 100);
    }

    /// @notice Should revert when sender has not enough balance
    function test_transfer_RevertWhen_InsufficientBalance() public {
        uint256 balance = token.balanceOf(alice);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, balance, balance + 1000)
        );
        token.transfer(bob, balance + 1000);
    }

    /// @notice Should revert when sender has not enough balance unfrozen
    function test_transfer_RevertWhen_InsufficientUnfrozenBalance() public {
        uint256 balance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, balance - 100);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(ERC3643Upgradeable.ERC3643InsufficientUnfrozenBalance.selector, alice, balance, 100)
        );
        token.transfer(bob, balance);
    }

    /// @notice Should revert when recipient identity is not verified
    function test_transfer_RevertWhen_RecipientNotVerified() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, another));
        token.transfer(another, 100);
    }

    /// @notice Should revert when transfer breaks compliance rules (covers AND condition: isVerified=true, canTransfer=false)
    function test_transfer_RevertWhen_ComplianceBreaks() public {
        (ModularCompliance compliance, TestModule testModule) = _deployComplianceSetup();

        // Block transfers in module
        bytes memory blockModuleCall = abi.encodeWithSignature("blockModule(bool)", true);
        vm.prank(deployer);
        compliance.callModuleFunction(blockModuleCall, address(testModule));

        // bob is verified but compliance blocks transfer (covers isVerified=true && canTransfer=false branch)
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643ComplianceViolation.selector, alice, bob, 100));
        token.transfer(bob, 100);
    }

    /// @notice Should transfer tokens when transfer is compliant
    function test_transfer_Success() public {
        vm.prank(alice);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 100);
        token.transfer(bob, 100);
    }

    // ============ batchTransfer() Tests ============

    /// @notice Should transfer tokens
    function test_batchTransfer_Success() public {
        address[] memory toList = new address[](2);
        toList[0] = bob;
        toList[1] = bob;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 100;
        amounts[1] = 200;

        vm.prank(alice);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 100);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 200);
        token.batchTransfer(toList, amounts);
    }

    // ============ transferFrom() Tests ============

    /// @notice Should revert when token is paused
    function test_transferFrom_RevertWhen_Paused() public {
        // Approve before pausing so allowance check passes when transferFrom runs.
        vm.prank(alice);
        token.approve(alice, 100);

        vm.prank(agent);
        token.pause();

        vm.prank(alice);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        token.transferFrom(alice, bob, 100);
    }

    /// @notice Should revert when sender address is frozen
    function test_transferFrom_RevertWhen_SenderFrozen() public {
        vm.prank(alice);
        token.approve(alice, 100);

        vm.prank(agent);
        token.setAddressFrozen(alice, true);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, alice));
        token.transferFrom(alice, bob, 100);
    }

    /// @notice Should revert when recipient address is frozen
    function test_transferFrom_RevertWhen_RecipientFrozen() public {
        vm.prank(alice);
        token.approve(alice, 100);

        vm.prank(agent);
        token.setAddressFrozen(bob, true);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, bob));
        token.transferFrom(alice, bob, 100);
    }

    /// @notice Should revert when sender has not enough balance
    function test_transferFrom_RevertWhen_InsufficientBalance() public {
        uint256 balance = token.balanceOf(alice);

        // Approve the excessive amount so allowance check passes; balance check fires inside _update.
        vm.prank(alice);
        token.approve(alice, balance + 1000);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, balance, balance + 1000)
        );
        token.transferFrom(alice, bob, balance + 1000);
    }

    /// @notice Should revert when sender has not enough balance unfrozen
    function test_transferFrom_RevertWhen_InsufficientUnfrozenBalance() public {
        uint256 balance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, balance - 100);

        // Approve the attempted amount so allowance check passes; free-balance check fires inside _update.
        vm.prank(alice);
        token.approve(alice, balance);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(ERC3643Upgradeable.ERC3643InsufficientUnfrozenBalance.selector, alice, balance, 100)
        );
        token.transferFrom(alice, bob, balance);
    }

    /// @notice Should revert when recipient identity is not verified
    function test_transferFrom_RevertWhen_RecipientNotVerified() public {
        vm.prank(alice);
        token.approve(alice, 100);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, another));
        token.transferFrom(alice, another, 100);
    }

    /// @notice Should revert when transfer breaks compliance rules (covers AND condition: isVerified=true, canTransfer=false)
    function test_transferFrom_RevertWhen_ComplianceBreaks() public {
        (ModularCompliance compliance, TestModule testModule) = _deployComplianceSetup();

        // Block transfers in module
        bytes memory blockModuleCall = abi.encodeWithSignature("blockModule(bool)", true);
        vm.prank(deployer);
        compliance.callModuleFunction(blockModuleCall, address(testModule));

        vm.prank(alice);
        token.approve(alice, 100);

        // bob is verified but compliance blocks transfer (covers isVerified=true && canTransfer=false branch)
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643ComplianceViolation.selector, alice, bob, 100));
        token.transferFrom(alice, bob, 100);
    }

    /// @notice Should transfer tokens and reduce allowance of transferred value
    function test_transferFrom_Success() public {
        vm.prank(alice);
        token.approve(another, 100);

        vm.prank(another);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 100);
        token.transferFrom(alice, bob, 100);

        assertEq(token.allowance(alice, another), 0);
    }

    /// @notice Should decrease allowance when default allowance is NOT enabled (first part of OR condition)
    function test_transferFrom_DecreasesAllowance_WhenDefaultAllowanceNotEnabled() public {
        // Ensure default allowance is NOT enabled for another
        vm.prank(alice);
        token.approve(another, 200);

        vm.prank(another);
        token.transferFrom(alice, bob, 100);

        // Allowance should be decreased
        assertEq(token.allowance(alice, another), 100);
    }

    // ============ Spender compliance check Tests ============

    /// @notice Should let the spender through when no bound module vets spenders
    function test_transferFrom_Success_WhenNoModuleDeclaresTheSpenderCheck() public {
        vm.prank(alice);
        token.approve(another, 100);

        vm.prank(another);
        token.transferFrom(alice, bob, 100);

        assertEq(token.balanceOf(bob), 600);
    }

    /// @notice Should revert when a bound module refuses the spender
    function test_transferFrom_RevertWhen_ModuleRefusesTheSpender() public {
        _bindRefusingSpenderModule();

        vm.prank(alice);
        token.approve(another, 100);

        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.SpenderNotAllowed.selector, another, alice, bob, 100));
        token.transferFrom(alice, bob, 100);

        assertEq(token.allowance(alice, another), 100);
        assertEq(token.balanceOf(bob), 500);
    }

    /// @notice Should leave a direct transfer alone: the holder is not a spender
    function test_transfer_Success_WhenModuleRefusesEverySpender() public {
        _bindRefusingSpenderModule();

        vm.prank(alice);
        token.transfer(bob, 100);

        assertEq(token.balanceOf(bob), 600);
    }

    /// @notice Should let a holder send their own tokens even once their identity is gone:
    ///         eligibility is checked on the receiver, never on the caller
    function test_transfer_Success_WhenHolderIdentityDeleted() public {
        vm.prank(agent);
        identityRegistry.deleteIdentity(alice);
        // Deleting revokes the local binding: the holder keeps its identity but is no longer verified. A
        // transfer verifies only the recipient, so the holder can still send what it holds.
        assertFalse(identityRegistry.isLocallyRegistered(alice));
        assertFalse(identityRegistry.isVerified(alice));
        assertTrue(identityRegistry.contains(alice));

        vm.prank(alice);
        token.transfer(bob, 100);

        assertEq(token.balanceOf(bob), 600);
    }

    /// @notice Should leave the agent paths alone: they are gated by roles, not by spender compliance
    function test_agentPaths_Success_WhenModuleRefusesEverySpender() public {
        _bindRefusingSpenderModule();

        vm.startPrank(agent);
        token.mint(alice, 100);
        token.burn(alice, 50);
        token.forcedTransfer(alice, bob, 100);
        vm.stopPrank();

        assertEq(token.balanceOf(bob), 600);
    }

    /// @notice Should re-open transferFrom once the refusing module is unbound
    function test_transferFrom_Success_AfterRefusingModuleUnbound() public {
        SpenderOnlyModule spenderCheck = _bindRefusingSpenderModule();

        vm.prank(deployer);
        ModularCompliance(address(token.compliance())).removeModule(address(spenderCheck));

        vm.prank(alice);
        token.approve(another, 100);

        vm.prank(another);
        token.transferFrom(alice, bob, 100);

        assertEq(token.balanceOf(bob), 600);
    }

    /// @dev Binds a SPENDER module that refuses every spender.
    function _bindRefusingSpenderModule() internal returns (SpenderOnlyModule) {
        SpenderOnlyModule spenderCheck = SpenderOnlyModule(
            address(new ModuleProxy(address(new SpenderOnlyModule()), abi.encodeCall(RecordingModule.initialize, ())))
        );

        vm.prank(deployer);
        ModularCompliance(address(token.compliance())).addModule(address(spenderCheck));
        spenderCheck.setAllow(false);

        return spenderCheck;
    }

    // ============ forcedTransfer() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_forcedTransfer_RevertWhen_NotAgent() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        token.forcedTransfer(alice, bob, 100);
    }

    /// @notice Should revert when source wallet has not enough balance
    function test_forcedTransfer_RevertWhen_InsufficientBalance() public {
        uint256 balance = token.balanceOf(alice);

        vm.prank(agent);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, balance, balance + 1000)
        );
        token.forcedTransfer(alice, bob, balance + 1000);
    }

    /// @notice Should revert when recipient identity is not verified
    function test_forcedTransfer_RevertWhen_RecipientNotVerified() public {
        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, another));
        token.forcedTransfer(alice, another, 100);
    }

    /// @notice The registry check runs before the zero-address guard, so the real registry names the cause
    function test_forcedTransfer_RevertWhen_TheReceiverIsTheZeroAddress() public {
        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, address(0)));
        token.forcedTransfer(alice, address(0), 100);
    }

    /// @notice Should still transfer tokens when transfer breaks compliance rules
    function test_forcedTransfer_Success_WhenComplianceBreaks() public {
        (ModularCompliance compliance, TestModule testModule) = _deployComplianceSetup();

        // Block transfers in module
        bytes memory blockModuleCall = abi.encodeWithSignature("blockModule(bool)", true);
        vm.prank(deployer);
        compliance.callModuleFunction(blockModuleCall, address(testModule));

        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 100);
        token.forcedTransfer(alice, bob, 100);
    }

    /// @notice Should unfreeze tokens when amount is greater than unfrozen balance
    function test_forcedTransfer_Success_UnfreezesTokens() public {
        uint256 balance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, balance - 100);

        uint256 transferAmount = balance - 50;
        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, transferAmount);
        token.forcedTransfer(alice, bob, transferAmount);

        // Check unfrozen tokens separately (event order may vary)
        assertEq(token.getFrozenTokens(alice), 50);
    }

    /// @notice Should transfer without unfreezing when amount is less than or equal to free balance
    function test_forcedTransfer_Success_NoUnfreezing() public {
        uint256 balance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, 200);

        // Transfer amount less than free balance (no unfreezing needed)
        uint256 transferAmount = balance - 300;
        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, transferAmount);
        token.forcedTransfer(alice, bob, transferAmount);

        // Frozen tokens should remain unchanged
        assertEq(token.getFrozenTokens(alice), 200);
    }

    // ============ mint() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_mint_RevertWhen_NotAgent() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        token.mint(alice, 100);
    }

    /// @notice Should revert when sender holds only the umbrella AGENT role (mint requires AGENT_MINTER)
    function test_mint_RevertWhen_CallerHoldsOnlyUmbrellaAgentRole() public {
        address umbrellaAgent = makeAddr("umbrellaAgent");
        _grantAgentRole(umbrellaAgent);

        vm.prank(umbrellaAgent);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, umbrellaAgent));
        token.mint(alice, 100);
    }

    /// @notice Should revert when recipient identity is not verified
    function test_mint_RevertWhen_RecipientNotVerified() public {
        vm.prank(agent);
        vm.expectRevert();
        token.mint(another, 100);
    }

    /// @notice Should revert when the mint breaks compliance rules
    function test_mint_RevertWhen_ComplianceBreaks() public {
        (ModularCompliance compliance, TestModule testModule) = _deployComplianceSetup();

        // Block transfers in module
        bytes memory blockModuleCall = abi.encodeWithSignature("blockModule(bool)", true);
        vm.prank(deployer);
        compliance.callModuleFunction(blockModuleCall, address(testModule));

        vm.prank(agent);
        vm.expectRevert();
        token.mint(alice, 100);
    }

    // ============ burn() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_burn_RevertWhen_NotAgent() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        token.burn(alice, 100);
    }

    /// @notice Should revert when source wallet has not enough balance
    function test_burn_RevertWhen_InsufficientBalance() public {
        uint256 balance = token.balanceOf(alice);

        vm.prank(agent);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, balance, balance + 1000)
        );
        token.burn(alice, balance + 1000);
    }

    /// @notice Should burn and decrease frozen balance when amount to burn is greater than unfrozen balance
    function test_burn_Success_DecreasesFrozenBalance() public {
        uint256 balance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, balance - 100);

        uint256 burnAmount = balance - 50;
        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, address(0), burnAmount);
        token.burn(alice, burnAmount);

        // Check frozen tokens (event order may vary)
        assertEq(token.getFrozenTokens(alice), 50);
    }

    // ============ freezePartialTokens() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_freezePartialTokens_RevertWhen_NotAgent() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        token.freezePartialTokens(alice, 100);
    }

    // ============ unfreezePartialTokens() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_unfreezePartialTokens_RevertWhen_NotAgent() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        token.unfreezePartialTokens(alice, 100);
    }

    /// @notice Should revert when amount exceeds frozen tokens
    function test_unfreezePartialTokens_RevertWhen_AmountExceedsFrozen() public {
        vm.prank(agent);
        token.freezePartialTokens(alice, 200);

        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AmountAboveFrozenTokens.selector, 5000, 200));
        token.unfreezePartialTokens(alice, 5000);
    }

    /// @notice Should unfreeze when freeze amount does not exceed the balance
    function test_unfreezePartialTokens_Success() public {
        vm.prank(agent);
        token.freezePartialTokens(alice, 200);

        vm.prank(agent);
        vm.expectEmit(true, false, false, false, address(token));
        emit IERC3643.TokensUnfrozen(alice, 100);
        token.unfreezePartialTokens(alice, 100);
    }

    // ============ batchForcedTransfer() Tests ============

    /// @notice Should perform batch forced transfers
    function test_batchForcedTransfer_Success() public {
        address[] memory fromList = new address[](2);
        fromList[0] = alice;
        fromList[1] = alice;
        address[] memory toList = new address[](2);
        toList[0] = bob;
        toList[1] = bob;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 100;
        amounts[1] = 200;

        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 100);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, bob, 200);
        token.batchForcedTransfer(fromList, toList, amounts);

        assertEq(token.balanceOf(bob), 500 + 300);
    }

    // ============ batchMint() Tests ============

    /// @notice Should perform batch minting
    function test_batchMint_Success() public {
        address[] memory toList = new address[](2);
        toList[0] = alice;
        toList[1] = bob;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 100;
        amounts[1] = 200;

        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(address(0), alice, 100);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(address(0), bob, 200);
        token.batchMint(toList, amounts);

        assertEq(token.balanceOf(alice), 1000 + 100);
        assertEq(token.balanceOf(bob), 500 + 200);
    }

    // ============ batchBurn() Tests ============

    /// @notice Should perform batch burning
    function test_batchBurn_Success() public {
        address[] memory userAddresses = new address[](2);
        userAddresses[0] = alice;
        userAddresses[1] = bob;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 100;
        amounts[1] = 200;

        vm.prank(agent);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(alice, address(0), 100);
        vm.expectEmit(true, true, false, false, address(token));
        emit IERC20.Transfer(bob, address(0), 200);
        token.batchBurn(userAddresses, amounts);

        assertEq(token.balanceOf(alice), 1000 - 100);
        assertEq(token.balanceOf(bob), 500 - 200);
    }

    // ============ Zero Address Checks (via internal functions) ============

    /// @notice Should revert when trying to approve zero address (tests _approve internal)
    function test_approve_RevertWhen_ZeroSpender() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSpender.selector, address(0)));
        token.approve(address(0), 100);
    }

}
