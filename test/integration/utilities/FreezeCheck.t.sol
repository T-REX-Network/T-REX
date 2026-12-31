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

import { UtilityChecker } from "contracts/utils/UtilityChecker.sol";
import { UtilityCheckerProxy } from "contracts/utils/UtilityCheckerProxy.sol";

import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

contract FreezeCheckTest is TREXSuiteTest {

    UtilityChecker public utilityChecker;

    function setUp() public override {
        super.setUp();

        vm.startPrank(agent);
        token.mint(alice, 1000);
        token.unpause();
        vm.stopPrank();

        // Deploy UtilityChecker via proxy
        UtilityChecker utilityCheckerImpl = new UtilityChecker();
        bytes memory utilityCheckerInitData = abi.encodeCall(UtilityChecker.initialize, (address(suiteManager)));
        UtilityCheckerProxy utilityCheckerProxy =
            new UtilityCheckerProxy(address(utilityCheckerImpl), utilityCheckerInitData);
        utilityChecker = UtilityChecker(address(utilityCheckerProxy));
    }

    // ============ getFreezeStatus() Tests ============

    /// @notice Should return true when sender is frozen
    function test_getFreezeStatus_ReturnsTrue_WhenSenderIsFrozen() public {
        vm.prank(agent);
        token.setAddressFrozen(alice, true);

        (bool success, uint256 balance) = utilityChecker.getFreezeStatus(address(token), alice, bob, 100);
        assertTrue(success);
        assertEq(balance, 0);
    }

    /// @notice Should return true when recipient is frozen
    function test_getFreezeStatus_ReturnsTrue_WhenRecipientIsFrozen() public {
        vm.prank(agent);
        token.setAddressFrozen(bob, true);

        (bool success, uint256 balance) = utilityChecker.getFreezeStatus(address(token), alice, bob, 100);
        assertTrue(success);
        assertEq(balance, 0);
    }

    /// @notice Should return true when unfrozen balance is insufficient
    function test_getFreezeStatus_ReturnsTrue_WhenUnfrozenBalanceInsufficient() public {
        uint256 initialBalance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, initialBalance - 10);

        (bool success, uint256 balance) = utilityChecker.getFreezeStatus(address(token), alice, bob, 100);
        assertTrue(success);
        assertEq(balance, 10);
    }

    /// @notice A mint takes from no wallet, so no balance or freeze limits it
    function test_getFreezeStatus_ReturnsFalse_ForAMintToAFrozenWallet() public {
        vm.prank(agent);
        token.setAddressFrozen(bob, true);

        (bool frozen, uint256 availableBalance) = utilityChecker.getFreezeStatus(address(token), address(0), bob, 100);
        assertFalse(frozen, "a freeze does not stop a mint");
        assertEq(availableBalance, type(uint256).max, "a mint has no balance to run out of");
    }

    /// @notice Only the whole balance limits a burn, frozen tokens included
    function test_getFreezeStatus_LimitsABurnByTheWholeBalance() public {
        uint256 wholeBalance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, wholeBalance);

        (bool refused, uint256 availableBalance) =
            utilityChecker.getFreezeStatus(address(token), alice, address(0), wholeBalance);
        assertFalse(refused, "frozen tokens can be burned");
        assertEq(availableBalance, wholeBalance);

        (refused,) = utilityChecker.getFreezeStatus(address(token), alice, address(0), wholeBalance + 1);
        assertTrue(refused, "more than the balance cannot be burned");
    }

    /// @notice Should return false in normal case
    function test_getFreezeStatus_ReturnsFalse_WhenNormalCase() public view {
        uint256 initialBalance = token.balanceOf(alice);

        (bool success, uint256 balance) = utilityChecker.getFreezeStatus(address(token), alice, bob, 100);
        assertFalse(success);
        assertEq(balance, initialBalance);
    }

}
