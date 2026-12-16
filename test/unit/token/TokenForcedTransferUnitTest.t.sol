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

import { Vm } from "@forge-std/Vm.sol";
import { ERC3643Upgradeable } from "@openzeppelin/contracts-upgradeable/token/ERC3643/ERC3643Upgradeable.sol";
import { PausableUpgradeable } from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IERC20Errors } from "@openzeppelin/contracts/interfaces/IERC6093.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import { IERC3643, IERC3643IdentityRegistry } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";

import { TokenBaseUnitTest } from "./TokenBaseUnitTest.t.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";

contract TokenTransferUnitTest is TokenBaseUnitTest {

    address from = makeAddr("From");
    address to = makeAddr("To");
    address spender = makeAddr("Spender");
    uint256 mintAmount = 1000;
    uint256 transferAmount = 500;
    uint256 frozenAmount = 300;

    function setUp() public override {
        super.setUp();

        vm.startPrank(agent);
        token.unpause();
        token.mint(from, mintAmount);
        vm.stopPrank();
    }

    function testTokenForcedTransferRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.forcedTransfer(from, to, transferAmount);
    }

    function testTokenForcedTransferRevertsWhenCallerOnlyMinter() public {
        address minter = makeAddr("Minter");
        suiteManager.grantRole(RolesLib.forDomain(1, RolesLib.Role.AGENT_MINTER), minter, 0);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, minter));
        vm.prank(minter);
        token.forcedTransfer(from, to, transferAmount);
    }

    function testTokenForcedTransferUnfreezesTokensWhenNeeded() public {
        uint256 forcedAmount = mintAmount - frozenAmount + 100; // More than free balance

        // Freeze some tokens
        vm.prank(agent);
        token.freezePartialTokens(from, frozenAmount);

        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.TokensUnfrozen(from, forcedAmount - (mintAmount - frozenAmount));

        vm.prank(agent);
        token.forcedTransfer(from, to, forcedAmount);

        assertEq(token.balanceOf(from), mintAmount - forcedAmount);
        assertEq(token.balanceOf(to), forcedAmount);
    }

    function test_forcedTransfer_RevertWhen_TheSenderIsTheZeroAddress() public {
        uint256 supplyBefore = token.totalSupply();

        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSender.selector, address(0)));
        vm.prank(agent);
        token.forcedTransfer(address(0), to, transferAmount);

        assertEq(token.totalSupply(), supplyBefore);
        assertEq(token.balanceOf(to), 0);
    }

    function test_forcedTransfer_RevertWhen_TheSenderIsTheZeroAddressAndTheAmountIsZero() public {
        uint256 zeroAmount = 0;

        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSender.selector, address(0)));
        vm.prank(agent);
        token.forcedTransfer(address(0), to, zeroAmount);
    }

    function test_forcedTransfer_RevertWhen_TheReceiverIsTheZeroAddressAndTheRegistryVerifiesIt() public {
        uint256 supplyBefore = token.totalSupply();

        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        vm.prank(agent);
        token.forcedTransfer(from, address(0), transferAmount);

        assertEq(token.totalSupply(), supplyBefore);
        assertEq(token.balanceOf(from), mintAmount);
    }

    function testTokenForcedTransferRevertsWhenReceiverNotVerified() public {
        vm.mockCall(
            identityRegistry,
            abi.encodeWithSelector(IERC3643IdentityRegistry.isVerified.selector, to),
            abi.encode(false)
        );

        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, to));
        vm.prank(agent);
        token.forcedTransfer(from, to, transferAmount);
    }

    function testTokenForcedTransferRevertsWhenPausedAndSucceedsAfterUnpause() public {
        vm.prank(agent);
        token.pause();

        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        vm.prank(agent);
        token.forcedTransfer(from, to, transferAmount);
        assertEq(token.balanceOf(from), mintAmount);
        assertEq(token.balanceOf(to), 0);

        vm.startPrank(agent);
        token.unpause();
        token.forcedTransfer(from, to, transferAmount);
        vm.stopPrank();
        assertEq(token.balanceOf(from), mintAmount - transferAmount);
        assertEq(token.balanceOf(to), transferAmount);
    }

    function testTokenBatchForcedTransferRevertsWhenPausedAndSucceedsAfterUnpause() public {
        address[] memory froms = new address[](1);
        address[] memory tos = new address[](1);
        uint256[] memory amounts = new uint256[](1);
        froms[0] = from;
        tos[0] = to;
        amounts[0] = transferAmount;
        vm.prank(agent);
        token.pause();

        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        vm.prank(agent);
        token.batchForcedTransfer(froms, tos, amounts);
        assertEq(token.balanceOf(to), 0);

        vm.startPrank(agent);
        token.unpause();
        token.batchForcedTransfer(froms, tos, amounts);
        vm.stopPrank();
        assertEq(token.balanceOf(to), transferAmount);
    }

    function testTokenForcedTransferNominal() public {
        vm.expectEmit(true, true, true, true, address(token));
        emit EventsLib.ForcedTransfer(agent);
        vm.prank(agent);
        bool success = token.forcedTransfer(from, to, transferAmount);

        assertTrue(success);
        assertEq(token.balanceOf(from), mintAmount - transferAmount);
        assertEq(token.balanceOf(to), transferAmount);
    }

    function testTokenForcedTransferEventFollowsTransferImmediately() public {
        vm.recordLogs();
        vm.prank(agent);
        token.forcedTransfer(from, to, transferAmount);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        uint256 forcedIndex = type(uint256).max;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == address(token) && logs[i].topics[0] == EventsLib.ForcedTransfer.selector) {
                forcedIndex = i;
            }
        }
        assertTrue(forcedIndex != type(uint256).max && forcedIndex > 0, "ForcedTransfer not emitted");
        assertEq(address(uint160(uint256(logs[forcedIndex].topics[1]))), agent);

        Vm.Log memory previous = logs[forcedIndex - 1];
        assertEq(previous.emitter, address(token));
        assertEq(previous.topics[0], IERC20.Transfer.selector);
        assertEq(address(uint160(uint256(previous.topics[1]))), from);
        assertEq(address(uint160(uint256(previous.topics[2]))), to);
        assertEq(abi.decode(previous.data, (uint256)), transferAmount);
    }

    function testTokenBatchForcedTransferRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        address[] memory froms = new address[](1);
        froms[0] = from;

        address[] memory tos = new address[](1);
        tos[0] = to;

        uint256[] memory amounts = new uint256[](1);
        amounts[0] = transferAmount;

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.batchForcedTransfer(froms, tos, amounts);
    }

    function testTokenBatchForcedTransferNominal() public {
        address from1 = makeAddr("From1");
        address from2 = makeAddr("From2");
        address to1 = makeAddr("To1");
        address to2 = makeAddr("To2");
        uint256 mintAmount1 = 1000;
        uint256 mintAmount2 = 500;
        uint256 transferAmount1 = 300;
        uint256 transferAmount2 = 200;

        // Mint tokens
        vm.prank(agent);
        token.mint(from1, mintAmount1);
        vm.prank(agent);
        token.mint(from2, mintAmount2);

        address[] memory froms = new address[](2);
        froms[0] = from1;
        froms[1] = from2;

        address[] memory tos = new address[](2);
        tos[0] = to1;
        tos[1] = to2;

        uint256[] memory amounts = new uint256[](2);
        amounts[0] = transferAmount1;
        amounts[1] = transferAmount2;

        vm.expectEmit(true, true, true, true, address(token));
        emit EventsLib.ForcedTransfer(agent);
        vm.expectEmit(true, true, true, true, address(token));
        emit EventsLib.ForcedTransfer(agent);
        vm.prank(agent);
        token.batchForcedTransfer(froms, tos, amounts);

        assertEq(token.balanceOf(from1), mintAmount1 - transferAmount1);
        assertEq(token.balanceOf(from2), mintAmount2 - transferAmount2);
        assertEq(token.balanceOf(to1), transferAmount1);
        assertEq(token.balanceOf(to2), transferAmount2);
    }

}

