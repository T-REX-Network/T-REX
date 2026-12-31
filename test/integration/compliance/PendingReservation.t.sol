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

import { Vm } from "@forge-std/Vm.sol";

import { IERC3643Compliance } from "contracts/ERC-3643/IERC3643Compliance.sol";
import { IComplianceLedger } from "contracts/compliance/modular/IComplianceLedger.sol";
import { ITickets } from "contracts/compliance/modular/ITickets.sol";
import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { IModule } from "contracts/compliance/modular/modules/IModule.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { MessageTypesLib } from "contracts/libraries/MessageTypesLib.sol";
import { Token } from "contracts/token/Token.sol";
import { InteropSuiteTest } from "test/integration/helpers/InteropSuiteTest.sol";
import { TokenLedgerHarness } from "test/integration/helpers/TokenLedgerHarness.sol";
import { CappedRecipientModule, RecordingModule, RuleOnlyModule } from "test/integration/mocks/CapabilityModules.sol";
import { ERC7786GatewayMock } from "test/integration/mocks/ERC7786GatewayMock.sol";

/// @dev Why reservations exist: two tickets issued against one cap cannot jointly breach it, because the
///      first is counted at its worst case until it settles or is discarded.
///
///      The compliance keeps those pending amounts itself, per identity, so a rule reads them instead of
///      keeping its own copy. That is what closes the two issuance bugs this suite pins: a ticket can no
///      longer be counted against nobody, and moving tokens between two wallets of one identity no longer eats
///      that identity's own room.
contract PendingReservationTest is InteropSuiteTest {

    uint256 internal constant CAP = 100;
    uint256 internal constant BALANCE = 1000;

    bytes internal aliceSat;
    bytes internal bobSat;
    CappedRecipientModule internal cappedRule;

    function setUp() public override {
        super.setUp();
        // Running: a paused token refuses every request (TokenPaused).
        vm.prank(agent);
        token.unpause();
        _openEvmChain(token, POLYGON, address(_newReceiptBridge(POLYGON)));
        aliceSat = _fundSatelliteWallet(aliceIdentity, alice, POLYGON, makeAccount("aliceOnPolygon"), BALANCE);
        bobSat = _linkSatelliteWallet(bobIdentity, POLYGON, makeAccount("bobOnPolygon"));

        cappedRule = CappedRecipientModule(
            address(
                new ModuleProxy(address(new CappedRecipientModule()), abi.encodeCall(RecordingModule.initialize, ()))
            )
        );
        vm.startPrank(deployer);
        boundCompliance.addModule(address(cappedRule));
        boundCompliance.callModuleFunction(abi.encodeCall(CappedRecipientModule.setCap, (CAP)), address(cappedRule));
        vm.stopPrank();
    }

    // ==== reservation Tests ====

    /// @notice The first ticket is counted against the recipient at its worst case.
    function test_askToMove_Success_WhenTheFirstTicketReservesItsMaximum() public {
        bytes32 id = _issue(10, 60);

        assertEq(boundCompliance.ticketOf(id).fromIdentity, address(aliceIdentity));
        assertEq(_max(id), 60);
        assertEq(_pendingIn(), 60, "counted at the maximum it may execute");
        assertEq(_pendingOut(address(aliceIdentity)), 60, "and against the sender too");
    }

    /// @notice The second ticket is narrowed by what the first one already promised.
    function test_askToMove_Success_WhenTheSecondTicketIsNarrowedByTheFirst() public {
        _issue(10, 60);

        bytes32 id = _issue(10, 60);

        assertEq(_max(id), 40, "only the remainder of the cap is left");
        assertEq(_pendingIn(), CAP);
    }

    /// @notice With the cap fully promised, a third ticket is refused before any write.
    function test_askToMove_RevertWhen_TheCapIsFullyReserved() public {
        _issue(10, 60);
        _issue(10, 60);

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.EmptyAmountRange.selector, 1, 0));
        boundCompliance.askToMove(aliceSat, bobSat, 1, 1, "", _salt());

        _assertNothingRecorded(aliceSat, bobSat, "", 1, 1);
    }

    /// @notice A rule that keeps no counter of its own is never told about a reservation: the compliance
    ///         records it, and the rule simply reads it on the next question.
    function test_askToMove_Success_WhenAPlainRuleIsUntouched() public {
        RuleOnlyModule plain = RuleOnlyModule(
            address(new ModuleProxy(address(new RuleOnlyModule()), abi.encodeCall(RecordingModule.initialize, ())))
        );
        vm.prank(deployer);
        boundCompliance.addModule(address(plain));

        _issue(10, 60);

        assertEq(plain.totalHookCalls(), 0, "no action hook on an issuance");
        assertEq(_pendingIn(), 60);
    }

    /// @notice Issue #81, second bug: moving tokens between two wallets of one identity changes no position,
    ///         so it must not consume that identity's own room. Before the fix the reservation was written
    ///         unconditionally and a relocation blocked a legitimate purchase.
    function test_askToMove_Success_WhenARelocationReservesNothing() public {
        bytes memory aliceOther = _linkSatelliteWallet(aliceIdentity, POLYGON, makeAccount("aliceOtherOnPolygon"));

        vm.prank(address(aliceIdentity));
        bytes32 id = boundCompliance.askToMove(aliceSat, aliceOther, 10, CAP, "", _salt());

        assertTrue(boundCompliance.ticketOf(id).relocation, "no reservation against the identity");
        assertEq(_pendingIn(address(aliceIdentity)), 0, "alice's own room is untouched");
        assertEq(_pendingOut(address(aliceIdentity)), 0);
        assertEq(_max(_issue(10, CAP)), CAP, "a third party can still acquire the whole cap");
    }

    // ==== release Tests ====

    /// @notice A receipt releases the whole reservation and applies what was executed, so the room the
    ///         ticket did not use comes back.
    function test_receiveReceipt_Success_WhenSettlingBelowTheReservation() public {
        ERC7786GatewayMock gateway = ERC7786GatewayMock(token.receiptBridgeFor(polygon));
        bytes32 first = _issue(10, 60);
        _issue(10, 40);
        assertEq(_pendingIn(), CAP);

        gateway.relay(_liteSendsReceipt(gateway, token, _receipt(first, aliceSat, bobSat, 50)));

        assertEq(_pendingIn(), 40, "the settled reservation is gone");
        assertEq(_position(), 50, "and the executed amount became a position");
    }

    /// @notice A cancel releases the reservation, so the next ticket gets the full cap.
    function test_cancelTickets_Success_WhenReissuingAfterACancel() public {
        bytes32 id = _issue(10, CAP);
        assertEq(_pendingIn(), CAP);

        _discard(id);

        assertEq(_pendingIn(), 0, "the reservation is released");
        assertEq(_max(_issue(10, CAP)), CAP);
    }

    /// @notice A late receipt is applied anyway, as it happened, and home says it breaks the cap now: asks keep
    ///         going, and only the rules refuse what no longer fits.
    function test_receiveReceipt_Success_WhenALateReceiptBreachesTheCap() public {
        ERC7786GatewayMock gateway = ERC7786GatewayMock(token.receiptBridgeFor(polygon));
        bytes32 late = _issue(10, CAP);
        _discard(late);
        bytes32 fresh = _issue(10, CAP);
        assertEq(_pendingIn(), CAP, "the fresh ticket now holds the whole cap");

        uint256 lateReceipt = _liteSendsReceipt(gateway, token, _receipt(late, aliceSat, bobSat, CAP));
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.MoveBreachedRule(late, polygon, CAP);
        gateway.relay(lateReceipt);

        assertEq(_position(), CAP, "the late receipt is applied regardless");
        assertEq(_pendingIn(), CAP, "the fresh reservation still stands");
        assertEq(
            uint8(boundCompliance.statusOf(fresh)),
            uint8(ITickets.TicketStatus.Open),
            "the fresh ticket is still holding its reservation"
        );
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "nor blocks the away chain");

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.EmptyAmountRange.selector, 1, 0));
        boundCompliance.askToMove(aliceSat, bobSat, 1, 1, "", _salt());
    }

    // ==== rebinding Tests ====

    /// @notice A token with no supply cannot leave its compliance while a ticket it issued is still open.
    ///         Once it left, discarding that ticket would call a token that is no longer bound and revert,
    ///         so the pending amount would stay forever and refuse every later bind.
    function test_setCompliance_RevertWhen_ATicketIsPending() public {
        _issue(10, 60);
        _recallAndBurnTheWholeSupply();
        ModularCompliance fresh = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.StillWaitingForTickets.selector);
        token.setCompliance(address(fresh));

        assertEq(boundCompliance.getTokenBound(), address(token), "the token stays bound");
        assertEq(_pendingIn(), 60, "and its ticket can still be settled or discarded");
    }

    /// @notice A relocation between two wallets of one identity promises nothing to the identities, but the token
    ///         still holds the sending wallet's reservation for it. It keeps the compliance bound like any other
    ///         open ticket, else that reservation could never be released.
    function test_setCompliance_RevertWhen_ARelocationTicketIsPending() public {
        bytes memory aliceOtherSat = _linkSatelliteWallet(aliceIdentity, POLYGON, makeAccount("aliceOnPolygonToo"));
        bytes32 id = _requestTicket(address(aliceIdentity), aliceSat, aliceOtherSat, 10, 60);
        assertTrue(boundCompliance.ticketOf(id).relocation);
        assertEq(_pendingIn(address(aliceIdentity)), 0, "nothing promised to the identity");
        _recallAndBurnTheWholeSupply();
        ModularCompliance fresh = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.StillWaitingForTickets.selector);
        token.setCompliance(address(fresh));

        assertEq(boundCompliance.getTokenBound(), address(token), "the token stays bound");
        assertEq(token.reservedOf(aliceSat), 60, "and the wallet's reservation can still be released");
    }

    /// @notice Once the relocation is discarded, nothing is promised any more and the token may leave.
    function test_setCompliance_Success_WhenThePendingRelocationWasDiscarded() public {
        bytes memory aliceOtherSat = _linkSatelliteWallet(aliceIdentity, POLYGON, makeAccount("aliceOnPolygonToo"));
        bytes32 id = _requestTicket(address(aliceIdentity), aliceSat, aliceOtherSat, 10, 60);
        _recallAndBurnTheWholeSupply();
        _discard(id);
        _waitUntilHomeStopsWaitingFor(id);
        ModularCompliance fresh = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        token.setCompliance(address(fresh));

        assertEq(address(token.compliance()), address(fresh));
        assertEq(token.reservedOf(aliceSat), 0, "the discard released the wallet before the token left");
    }

    /// @notice The owner cannot bind another token over one whose ticket is still open: the next token's
    ///         holders would see that pending amount, and the ticket would release on the wrong token.
    function test_bindToken_RevertWhen_TheOwnerBindsAnotherTokenOverAPendingTicket() public {
        _issue(10, 60);
        _recallAndBurnTheWholeSupply();
        Token nextToken = _deployToken("next", "Next Token", "NXT");

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.StillWaitingForTickets.selector);
        boundCompliance.bindToken(address(nextToken));
    }

    /// @notice Once the previous token's tickets are over, nothing it promised is left and the compliance
    ///         can serve another token.
    function test_bindToken_Success_WhenThePreviousTokensTicketsWereDiscarded() public {
        bytes32 id = _issue(10, 60);
        _discard(id);
        _waitUntilHomeStopsWaitingFor(id);
        _moveTokenToAFreshCompliance();
        Token nextToken = _deployToken("next", "Next Token", "NXT");

        vm.prank(deployer);
        boundCompliance.bindToken(address(nextToken));

        assertEq(boundCompliance.getTokenBound(), address(nextToken));
        assertEq(_pendingIn(), 0);
    }

    /// @notice A token replaced on the compliance never called `unbindToken`, so the bind itself reports that it left.
    function test_bindToken_EmitsTokenUnbound_ForTheTokenItReplaces() public {
        Token firstToken = _deployToken("first", "First Token", "FST");
        Token nextToken = _deployToken("next", "Next Token", "NXT");
        ModularCompliance firstCompliance = ModularCompliance(address(firstToken.compliance()));

        vm.expectEmit(address(firstCompliance));
        emit IERC3643Compliance.TokenUnbound(address(firstToken));
        vm.expectEmit(address(firstCompliance));
        emit IERC3643Compliance.TokenBound(address(nextToken));
        vm.prank(deployer);
        firstCompliance.bindToken(address(nextToken));

        assertEq(firstCompliance.getTokenBound(), address(nextToken));
    }

    /// @notice Binding the token the compliance already serves replaces nobody, so nothing is reported as leaving.
    function test_bindToken_EmitsNoTokenUnbound_WhenTheSameTokenIsBoundAgain() public {
        Token firstToken = _deployToken("first", "First Token", "FST");
        ModularCompliance firstCompliance = ModularCompliance(address(firstToken.compliance()));

        vm.recordLogs();
        vm.prank(deployer);
        firstCompliance.bindToken(address(firstToken));

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1, "only the bind is reported");
        assertEq(logs[0].topics[0], IERC3643Compliance.TokenBound.selector);
    }

    /// @dev Brings alice's away chain tokens home and burns them, since the token leaves its compliance only at zero
    ///  supply. A bring home is bounded by what tickets do not reserve, so the ledger's own transition stands in for
    ///  one that burned the whole position: what these tests are about is the binding, not the bring home.
    function _recallAndBurnTheWholeSupply() private {
        vm.startPrank(agent);
        TokenLedgerHarness(address(token)).ledgerBringHome(aliceSat, alice, BALANCE);
        token.burn(alice, BALANCE);
        vm.stopPrank();
        assertEq(token.totalSupply(), 0, "no supply left");
    }

    function _moveTokenToAFreshCompliance() private {
        _recallAndBurnTheWholeSupply();
        ModularCompliance fresh = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        vm.prank(deployer);
        token.setCompliance(address(fresh));
        assertEq(boundCompliance.getTokenBound(), address(0), "the old compliance is free");
    }

    function _issue(uint256 requestedMin, uint256 requestedMax) private returns (bytes32) {
        return _requestTicket(address(aliceIdentity), aliceSat, bobSat, requestedMin, requestedMax);
    }

    function _discard(bytes32 id) private {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(id);
        bytes memory to = bobSat;
        if (ticket.relocation) to = _aliceOtherSat();
        _cancelUnanswered(id, to, "");
    }

    function _aliceOtherSat() private returns (bytes memory) {
        return _satelliteEnvelope(POLYGON, makeAccount("aliceOnPolygonToo").addr);
    }

    /// @dev The token leaves its compliance only once home stopped waiting for every ticket it wrote: four waiting
    ///  times after the ticket's valid until.
    function _waitUntilHomeStopsWaitingFor(bytes32 id) private {
        uint64 stopWaitingAt = boundCompliance.ticketOf(id).stopWaitingAt;
        if (block.timestamp < stopWaitingAt) vm.warp(stopWaitingAt);
    }

    function _max(bytes32 id) private view returns (uint256) {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(id);
        return ticket.amountMax;
    }

    function _ledger() private view returns (IComplianceLedger) {
        return IComplianceLedger(address(boundCompliance));
    }

    function _pendingIn() private view returns (uint256) {
        return _pendingIn(address(bobIdentity));
    }

    function _pendingIn(address identity) private view returns (uint256) {
        return _ledger().pendingInOf(identity);
    }

    function _pendingOut(address identity) private view returns (uint256) {
        return _ledger().pendingOutOf(identity);
    }

    function _position() private view returns (uint256) {
        return _ledger().positionOf(address(bobIdentity));
    }

}
