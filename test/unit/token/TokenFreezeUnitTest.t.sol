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

import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IERC20Errors } from "@openzeppelin/contracts/interfaces/IERC6093.sol";

import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";

import { TokenBaseUnitTest } from "./TokenBaseUnitTest.t.sol";
import { IERC3643 } from "@openzeppelin/contracts/interfaces/IERC3643.sol";

contract TokenFreezeUnitTest is TokenBaseUnitTest {

    address user = makeAddr("User");
    uint256 mintAmount = 1000;
    uint256 freezeAmount = 500;

    function setUp() public override {
        super.setUp();

        vm.startPrank(agent);
        token.unpause();
        token.mint(user, mintAmount);
        vm.stopPrank();
    }

    function testTokenFreezePartialTokensRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.freezePartialTokens(user, freezeAmount);
    }

    function testTokenFreezePartialTokensRevertsWhenCallerOnlyAddressFreezer() public {
        address addressFreezer = makeAddr("AddressFreezer");
        suiteManager.grantRole(RolesLib.forDomain(1, RolesLib.Role.AGENT_ADDRESS_FREEZER), addressFreezer, 0);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, addressFreezer));
        vm.prank(addressFreezer);
        token.freezePartialTokens(user, freezeAmount);
    }

    function testTokenFreezePartialTokensRevertsWhenInsufficientBalance() public {
        uint256 excessiveAmount = mintAmount + 1;

        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, user, mintAmount, excessiveAmount)
        );
        vm.prank(agent);
        token.freezePartialTokens(user, excessiveAmount);
    }

    /// @notice An amount whose sum with the frozen part overflows still reports the missing balance, not a panic.
    function testTokenFreezePartialTokensRevertsWhenAmountOverflowsTheFrozenPart() public {
        vm.prank(agent);
        token.freezePartialTokens(user, freezeAmount);
        uint256 hugeAmount = type(uint256).max;

        vm.expectRevert(
            abi.encodeWithSelector(
                IERC20Errors.ERC20InsufficientBalance.selector, user, mintAmount - freezeAmount, hugeAmount
            )
        );
        vm.prank(agent);
        token.freezePartialTokens(user, hugeAmount);
    }

    function testTokenFreezePartialTokensNominal() public {
        vm.expectEmit(true, true, true, true);
        emit IERC3643.TokensFrozen(user, freezeAmount);

        vm.prank(agent);
        token.freezePartialTokens(user, freezeAmount);

        assertEq(token.getFrozenTokens(user), freezeAmount);
    }

    function testTokenUnfreezePartialTokensRevertsWhenNotAgent(address caller) public {
        // First freeze some tokens
        vm.prank(agent);
        token.freezePartialTokens(user, freezeAmount);

        vm.assume(caller != agent);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.unfreezePartialTokens(user, freezeAmount);
    }

    function testTokenUnfreezePartialTokensRevertsWhenAmountAboveFrozen() public {
        uint256 unfreezeAmount = freezeAmount + 1;

        // First freeze some tokens
        vm.prank(agent);
        token.freezePartialTokens(user, freezeAmount);

        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.AmountAboveFrozenTokens.selector, unfreezeAmount, freezeAmount)
        );
        vm.prank(agent);
        token.unfreezePartialTokens(user, unfreezeAmount);
    }

    function testTokenUnfreezePartialTokensNominal() public {
        // First freeze some tokens
        vm.prank(agent);
        token.freezePartialTokens(user, freezeAmount);

        uint256 unfreezeAmount = 200;

        vm.expectEmit(true, true, true, true);
        emit IERC3643.TokensUnfrozen(user, unfreezeAmount);

        vm.prank(agent);
        token.unfreezePartialTokens(user, unfreezeAmount);

        assertEq(token.getFrozenTokens(user), freezeAmount - unfreezeAmount);
    }

    function testTokenSetAddressFrozenRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.setAddressFrozen(user, true);
    }

    function testTokenSetAddressFrozenRevertsWhenCallerOnlyPartialFreezer() public {
        address partialFreezer = makeAddr("PartialFreezer");
        suiteManager.grantRole(RolesLib.forDomain(1, RolesLib.Role.AGENT_PARTIAL_FREEZER), partialFreezer, 0);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, partialFreezer));
        vm.prank(partialFreezer);
        token.setAddressFrozen(user, true);
    }

    function testTokenSetAddressFrozenNominal() public {
        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.AddressFrozen(user, true, agent);
        vm.prank(agent);
        token.setAddressFrozen(user, true);

        assertTrue(token.isFrozen(user));
    }

    function testTokenSetAddressFrozenToFalse() public {
        // First freeze the address
        vm.prank(agent);
        token.setAddressFrozen(user, true);

        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.AddressFrozen(user, false, agent);
        vm.prank(agent);
        token.setAddressFrozen(user, false);

        assertFalse(token.isFrozen(user));
    }

    function testTokenBatchFreezePartialTokensRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        address[] memory users = new address[](1);
        users[0] = user;

        uint256[] memory amounts = new uint256[](1);
        amounts[0] = freezeAmount;

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.batchFreezePartialTokens(users, amounts);
    }

    function testTokenBatchFreezePartialTokensNominal() public {
        address user1 = makeAddr("User1");
        address user2 = makeAddr("User2");
        uint256 amount1 = 1000;
        uint256 amount2 = 500;
        uint256 freezeAmount1 = 300;
        uint256 freezeAmount2 = 200;

        // Mint tokens
        vm.startPrank(agent);
        token.mint(user1, amount1);
        token.mint(user2, amount2);

        address[] memory users = new address[](2);
        users[0] = user1;
        users[1] = user2;

        uint256[] memory amounts = new uint256[](2);
        amounts[0] = freezeAmount1;
        amounts[1] = freezeAmount2;

        token.batchFreezePartialTokens(users, amounts);
        vm.stopPrank();

        assertEq(token.getFrozenTokens(user1), freezeAmount1);
        assertEq(token.getFrozenTokens(user2), freezeAmount2);
    }

    function testTokenBatchUnfreezePartialTokensRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        address[] memory users = new address[](1);
        users[0] = user;

        uint256[] memory amounts = new uint256[](1);
        amounts[0] = freezeAmount;

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.batchUnfreezePartialTokens(users, amounts);
    }

    function testTokenBatchUnfreezePartialTokensNominal() public {
        address user1 = makeAddr("User1");
        address user2 = makeAddr("User2");
        uint256 amount1 = 1000;
        uint256 amount2 = 500;
        uint256 freezeAmount1 = 300;
        uint256 freezeAmount2 = 200;
        uint256 unfreezeAmount1 = 100;
        uint256 unfreezeAmount2 = 50;

        // Mint tokens
        vm.startPrank(agent);
        token.mint(user1, amount1);
        token.mint(user2, amount2);

        // Freeze tokens
        token.freezePartialTokens(user1, freezeAmount1);
        token.freezePartialTokens(user2, freezeAmount2);

        address[] memory users = new address[](2);
        users[0] = user1;
        users[1] = user2;

        uint256[] memory amounts = new uint256[](2);
        amounts[0] = unfreezeAmount1;
        amounts[1] = unfreezeAmount2;

        token.batchUnfreezePartialTokens(users, amounts);
        vm.stopPrank();

        assertEq(token.getFrozenTokens(user1), freezeAmount1 - unfreezeAmount1);
        assertEq(token.getFrozenTokens(user2), freezeAmount2 - unfreezeAmount2);
    }

    function testTokenBatchSetAddressFrozenRevertsWhenNotAgent(address caller) public {
        vm.assume(caller != agent);

        address[] memory users = new address[](1);
        users[0] = user;

        bool[] memory freezes = new bool[](1);
        freezes[0] = true;

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.batchSetAddressFrozen(users, freezes);
    }

    function testTokenBatchSetAddressFrozenNominal() public {
        address user1 = makeAddr("User1");
        address user2 = makeAddr("User2");

        address[] memory users = new address[](2);
        users[0] = user1;
        users[1] = user2;

        bool[] memory freezes = new bool[](2);
        freezes[0] = true;
        freezes[1] = false;

        vm.prank(agent);
        token.batchSetAddressFrozen(users, freezes);

        assertTrue(token.isFrozen(user1));
        assertFalse(token.isFrozen(user2));
    }

}

