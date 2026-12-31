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

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import { IERC3643Compliance } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";

import { TokenLedgerBaseUnitTest } from "./TokenLedgerBaseUnitTest.t.sol";

contract TokenMoveToAwayWalletUnitTest is TokenLedgerBaseUnitTest {

    bytes32 internal constant TICKET_ID = bytes32(uint256(7));

    function setUp() public override {
        super.setUp();
        vm.startPrank(agent);
        token.mint(user1, 100);
        ledger.ledgerMoveOut(user1, satellite1, 60);
        vm.stopPrank();
    }

    function test_moveToAwayWallet_MovesThePositionBetweenSatellites() public {
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 30, TICKET_ID);

        assertEq(token.awayBalanceOf(satellite1), 30);
        assertEq(token.awayBalanceOf(satellite2), 30);
        assertEq(token.totalAwayBalance(), 60);
        assertEq(token.totalSupply(), 100);
        _assertPartition();
    }

    function test_moveToAwayWallet_EmitsTheFullEnvelopesAndTheTicketId() public {
        vm.expectEmit(true, true, true, true, address(token));
        emit EventsLib.MovedToAwayWallet(
            keccak256(satellite1), keccak256(satellite2), TICKET_ID, satellite1, satellite2, 30
        );
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 30, TICKET_ID);
    }

    /// @dev The native ledger is not involved: no `Transfer`, no compliance hook, `balanceOf` untouched.
    function test_moveToAwayWallet_LeavesTheNativeLedgerAlone() public {
        vm.expectCall(compliance, abi.encodeWithSelector(IERC3643Compliance.transferred.selector), 0);
        vm.recordLogs();
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 30, TICKET_ID);

        assertEq(vm.getRecordedLogs().length, 1, "only MovedToAwayWallet is emitted");
        assertEq(token.balanceOf(user1), 40);
        assertEq(token.totalSupply(), 100);
    }

    function test_moveToAwayWallet_AcrossChainsIsOneAtomicTouch() public {
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite3, 60, TICKET_ID);

        assertEq(token.awayBalanceOf(satellite1), 0);
        assertEq(token.awayBalanceOf(satellite3), 60);
        assertEq(token.totalAwayBalance(), 60);
        _assertPartition();
    }

    function test_moveToAwayWallet_ChainsThroughAnIntermediateSatellite() public {
        vm.startPrank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 30, TICKET_ID);
        ledger.moveToAwayWallet(satellite2, satellite3, 10, bytes32(uint256(TICKET_ID) + 1));
        vm.stopPrank();

        assertEq(token.awayBalanceOf(satellite1), 30);
        assertEq(token.awayBalanceOf(satellite2), 20);
        assertEq(token.awayBalanceOf(satellite3), 10);
        _assertPartition();
    }

    function test_moveToAwayWallet_ToSelfIsANoOp() public {
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite1, 30, TICKET_ID);

        assertEq(token.awayBalanceOf(satellite1), 60);
        _assertPartition();
    }

    function test_moveToAwayWallet_ZeroAmountSucceeds() public {
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 0, TICKET_ID);

        assertEq(token.awayBalanceOf(satellite1), 60);
        assertEq(token.awayBalanceOf(satellite2), 0);
    }

    function test_moveToAwayWallet_ThenBringHomeFromTheReceiver() public {
        vm.startPrank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 30, TICKET_ID);
        ledger.ledgerBringHome(satellite2, user2, 30);
        vm.stopPrank();

        assertEq(token.balanceOf(user2), 30);
        assertEq(token.awayBalanceOf(satellite2), 0);
        assertEq(token.totalAwayBalance(), 30);
        _assertPartition();
    }

    function test_moveToAwayWallet_RevertWhen_AmountAboveTheSourcePosition() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InsufficientAwayBalance.selector, satellite1, 60, 61));
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, satellite2, 61, TICKET_ID);
    }

    function test_moveToAwayWallet_RevertWhen_SourceHoldsNoPosition() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InsufficientAwayBalance.selector, satellite2, 0, 1));
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite2, satellite1, 1, TICKET_ID);
    }

    /// @dev One receipt path for every receiver: a native receiver is not a bridged transfer but a credit on
    ///  this chain, as {TokenMoveToHomeWalletUnitTest} covers in full.
    function test_moveToAwayWallet_ToAReceiverOnTheHomeChainSettlesToNative() public {
        bytes memory native = satelliteEnvelope(block.chainid, user2);
        vm.expectEmit(true, true, true, true, address(token));
        emit IERC20.Transfer(address(0), user2, 10);
        vm.expectEmit(true, true, true, true, address(token));
        emit EventsLib.MovedToHomeWallet(keccak256(satellite1), user2, TICKET_ID, satellite1, 10);

        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, native, 10, TICKET_ID);

        assertEq(token.awayBalanceOf(satellite1), 50);
        assertEq(token.balanceOf(user2), 10);
        assertEq(token.totalSupply(), 100, "the supply never moves on a receipt");
        _assertPartition();
    }

    /// @notice A home wallet holds no away balance: outside a hold of its own move out, the ledger has nothing to
    ///         take from it.
    function test_moveToAwayWallet_RevertWhen_SourceIsOnTheHomeChain() public {
        bytes memory native = satelliteEnvelope(block.chainid, user1);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InsufficientAwayBalance.selector, native, 0, 1));
        vm.prank(agent);
        ledger.moveToAwayWallet(native, satellite2, 1, TICKET_ID);
    }

    function test_moveToAwayWallet_RevertWhen_SourceEnvelopeIsNotCanonical() public {
        bytes memory padded = abi.encodePacked(satellite1, hex"00");
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.NonCanonicalInteroperableAddress.selector, padded));
        vm.prank(agent);
        ledger.moveToAwayWallet(padded, satellite2, 10, TICKET_ID);
    }

    function test_moveToAwayWallet_RevertWhen_ReceiverEnvelopeIsNotCanonical() public {
        bytes memory padded = abi.encodePacked(satellite2, hex"00");
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.NonCanonicalInteroperableAddress.selector, padded));
        vm.prank(agent);
        ledger.moveToAwayWallet(satellite1, padded, 10, TICKET_ID);
    }

}
