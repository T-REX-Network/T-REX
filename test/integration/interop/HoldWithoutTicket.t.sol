// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.30;

import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { ITickets } from "contracts/compliance/modular/ITickets.sol";
import { AsyncApprovalModule } from "contracts/compliance/modular/modules/AsyncApprovalModule.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { MessageTypesLib } from "contracts/libraries/MessageTypesLib.sol";
import { WalletKeyLib } from "contracts/libraries/WalletKeyLib.sol";

import { HoldsSuiteTest } from "test/integration/helpers/HoldsSuiteTest.sol";
import { TokenLedgerHarness } from "test/integration/helpers/TokenLedgerHarness.sol";
import { Utils } from "test/unit/helpers/Utils.sol";

/// @dev A receipt no ticket home sent answers: an id home has no record of, after a home reorg dropped the ask, or a
///      ticket home wrote and never sent. Home blocks nobody for it: the amount goes on hold under the sender with no
///      destination, a receiver on the same away chain gets uncounted credit, and the hash is written so the same
///      receipt again changes nothing. The same ask mined again takes the money; four waiting times later anyone
///      cancels it, last in, first out.
contract HoldWithoutTicketTest is HoldsSuiteTest {

    uint256 internal constant FOUR = 4;
    uint256 internal constant TWO = 2;
    /// @dev An ERC-7930 chain type that is not EVM, whose envelopes this library cannot rebuild.
    bytes2 internal constant OTHER_CHAIN_TYPE = 0x0002;
    address internal approver = makeAddr("approver");

    /* ----- The booking ----- */

    function test_receiveReceipt_booksOnHoldWithNoDestination_whenTheTicketIsUnknown() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        uint64 bookedAt = uint64(block.timestamp);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(ticketId, polygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        ITickets.Ticket memory held = boundCompliance.ticketOf(ticketId);
        assertEq(token.onHoldOf(ticketId), FOUR, "the amount is on hold");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - FOUR, "it left alice's wallet");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), FOUR, "bob holds it, uncounted");
        assertEq(token.awayBalanceOf(bobSat), 0, "never counted for bob");
        assertEq(uint8(held.status), uint8(ITickets.TicketStatus.OnHold), "on hold");
        assertFalse(held.written, "no ticket home sent answers it");
        assertEq(held.stopWaitingAt, bookedAt + 4 * POLYGON_WINDOW, "four waiting times of the sender's chain");
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "nobody is blocked");
        assertFalse(token.paused(), "the token runs");
    }

    /// @notice One holder's dropped ticket blocks nobody: the same away chain still takes new asks and lands their
    ///         honest receipts.
    function test_receiveReceipt_doesNotBlockTheAwayChain_whenTheTicketIsUnknown() public {
        (,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        uint256 honestAmount = 3;
        bytes32 honestId = _requestTicket(address(aliceIdentity), aliceSat, charlieSat, honestAmount, honestAmount);
        _relayAll(polygonGateway);
        vm.prank(aliceOnPolygon.addr);
        polygonLite.execute(honestId, honestAmount);
        _relayAll(polygonGateway);

        _assertStatus(honestId, ITickets.TicketStatus.Done, "the honest receipt is applied");
        assertEq(token.awayBalanceOf(charlieSat), honestAmount);
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "the away chain stays open");
    }

    function test_resendReceipt_changesNothing_afterAReceiptWithNoTicketWasBooked() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        vm.warp(block.timestamp + polygonLite.receiptResendWait());
        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), ticketId);
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptDuplicate(ticketId, polygon);
        polygonGateway.relay(polygonGateway.queueLength() - 1);

        assertEq(token.onHoldOf(ticketId), FOUR, "booked once");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), FOUR, "credited once");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - FOUR);
        assertFalse(boundCompliance.isAwayChainBlocked(polygon));
    }

    /// @notice A second reorg drops the same ask mined again: the away token answers the second copy with its stored
    ///         receipt, which home already counted.
    function test_receiveReceipt_countsTheReceiptOnce_whenASecondReorgDropsTheAskAgain() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        _deliverToTheAwayToken(polygonGateway, polygonLite, _droppedCopy(aliceSat, bobSat, FOUR, salt));
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptDuplicate(ticketId, polygon);
        _relayAll(polygonGateway);

        assertEq(token.onHoldOf(ticketId), FOUR, "counted once");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), FOUR);
        assertFalse(boundCompliance.isAwayChainBlocked(polygon));
    }

    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesASenderOnAnotherAwayChain() public {
        bytes32 inventedId = _unknownIdOf(optimism, "an id the optimism away token invents");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(inventedId, aliceSat, bobSat, FOUR);
        uint256 index = _awayTokenSends(optimismGateway, optimismLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            inventedId, optimism, FOUR, receipt.askBlockHash, ITickets.ReceiptRefusal.WrongChain
        );
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.AwayChainBlockSet(optimism, true);
        optimismGateway.relay(index);

        assertEq(boundCompliance.ticketOf(inventedId).fromIdentity, address(0), "nothing booked");
        assertEq(token.onHoldOf(inventedId), 0);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice's tokens never moved");
        assertTrue(boundCompliance.isAwayChainBlocked(optimism), "the chain that sent it is blocked");
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "the chain that holds alice is not");
    }

    /// @notice A sender that names no wallet is on no chain: the receipt is refused and the chain that sent it is
    ///         blocked, the delivery does not revert.
    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesNoSender() public {
        bytes32 inventedId = _unknownIdOf(optimism, "an id with an empty sender");
        bytes memory noSender = "";
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(inventedId, noSender, bobSat, FOUR);
        uint256 index = _awayTokenSends(optimismGateway, optimismLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            inventedId, optimism, FOUR, receipt.askBlockHash, ITickets.ReceiptRefusal.WrongChain
        );
        optimismGateway.relay(index);

        assertEq(token.onHoldOf(inventedId), 0, "nothing booked");
        assertTrue(boundCompliance.isAwayChainBlocked(optimism), "the chain that sent it is blocked");
    }

    /// @notice A sender written with a trailing byte is not the wallet of the chain that sent it, even when the
    ///         wallet it starts with is: refused, and the chain blocked.
    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesASenderWithATrailingByte() public {
        bytes32 inventedId = _unknownIdOf(polygon, "an id with a padded sender");
        bytes memory paddedSender = bytes.concat(aliceSat, hex"00");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(inventedId, paddedSender, bobSat, FOUR);
        uint256 index = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            inventedId, polygon, FOUR, receipt.askBlockHash, ITickets.ReceiptRefusal.WrongChain
        );
        polygonGateway.relay(index);

        assertEq(token.onHoldOf(inventedId), 0, "nothing booked");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice's tokens never moved");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that sent it is blocked");
    }

    /// @notice A receiver written with a trailing byte names no wallet: the receipt is refused and the chain that
    ///         sent it is blocked, the delivery does not revert.
    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesAReceiverWithATrailingByte() public {
        _assertAMalformedReceiverIsRefused(
            _unknownIdOf(polygon, "an id with a padded receiver"), bytes.concat(bobSat, hex"00"), FOUR
        );
    }

    /// @notice The same for a zero receipt: it would otherwise end the id, and it reverted the delivery instead.
    function test_receiveReceipt_blocksTheChain_whenAZeroReceiptWithNoTicketNamesAReceiverWithATrailingByte() public {
        _assertAMalformedReceiverIsRefused(
            _unknownIdOf(polygon, "a zero receipt with a padded receiver"), bytes.concat(bobSat, hex"00"), 0
        );
    }

    /// @notice A receiver on another kind of chain with no chain reference names no wallet: refused and the chain
    ///         blocked, never a delivery that reverts on the receiver's chain.
    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesAReceiverWithNoChainReference() public {
        bytes memory noChainReference = InteroperableAddress.formatV1(OTHER_CHAIN_TYPE, "", hex"aa");
        _assertAMalformedReceiverIsRefused(
            _unknownIdOf(polygon, "an id with a receiver on no chain"), noChainReference, FOUR
        );
    }

    /// @notice A receiver on another kind of chain with no address names no wallet either.
    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesAReceiverWithNoAddress() public {
        bytes memory noAddress = InteroperableAddress.formatV1(OTHER_CHAIN_TYPE, hex"01", "");
        _assertAMalformedReceiverIsRefused(
            _unknownIdOf(polygon, "an id with a receiver of no address"), noAddress, FOUR
        );
    }

    /// @notice A sender on another kind of chain with no chain reference is on no chain: refused and the chain that
    ///         sent it blocked, the delivery does not revert.
    function test_receiveReceipt_blocksTheChain_whenAReceiptWithNoTicketNamesASenderWithNoChainReference() public {
        bytes32 inventedId = _unknownIdOf(polygon, "an id with a sender on no chain");
        bytes memory noChainReference = InteroperableAddress.formatV1(OTHER_CHAIN_TYPE, "", hex"aa");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(inventedId, noChainReference, bobSat, FOUR);
        uint256 index = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            inventedId, polygon, FOUR, receipt.askBlockHash, ITickets.ReceiptRefusal.WrongChain
        );
        polygonGateway.relay(index);

        assertEq(token.onHoldOf(inventedId), 0, "nothing booked");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that sent it is blocked");
    }

    /// @notice A cancel of a ticket waiting for approval is refused while a receipt for its first half waits and can
    ///         now be placed: whoever wants the ticket to move on applies the receipt first.
    function test_cancelTickets_reverts_when_aReceiptForATicketWaitingForApprovalCanNowBePlaced() public {
        _bindApprovalModule(approver);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _askAgain(aliceSat, bobSat, FOUR, salt);
        _blockPolygon();
        polygonGateway.relay(receiptIndex);
        _unblockPolygon();
        vm.warp(boundCompliance.ticketOf(ticketId).validUntil);
        bytes32[] memory ids = new bytes32[](1);
        ids[0] = ticketId;

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ApplyWaitingReceiptFirst.selector, ticketId, polygon));
        boundCompliance.cancelTickets(ids);

        _assertStatus(ticketId, ITickets.TicketStatus.WaitingForApproval, "not cancelled");
    }

    /// @notice The same when the sender's away balance alone no longer covers the waiting receipt, but the uncounted
    ///         credit it may carry does: the receipt can be booked now, so the cancel is refused as the apply judges it.
    function test_cancelTickets_reverts_when_aWaitingReceiptCanBeBookedWithTheCreditItCarries() public {
        uint256 drained = 8;
        uint256 credited = FOUR;
        uint256 ticketAmount = 6;
        _fundBobOnPolygon(credited);
        _bindApprovalModule(approver);
        (,, uint256 drainReceipt) = _droppedAsk(aliceOnPolygon, aliceSat, charlieSat, drained);
        (,, uint256 creditReceipt) = _droppedAsk(bobOnPolygon, bobSat, aliceSat, credited);
        (bytes32 ticketId, bytes32 salt, uint256 ticketReceipt) =
            _droppedAsk(aliceOnPolygon, aliceSat, bobSat, ticketAmount);
        _askAgain(aliceSat, bobSat, ticketAmount, salt);
        _assertStatus(ticketId, ITickets.TicketStatus.WaitingForApproval, "written, never sent");
        polygonGateway.relay(drainReceipt);
        polygonGateway.relay(creditReceipt);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - drained, "alice's away balance alone is 2");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(aliceSat)), credited, "and 4 of credit to carry");
        _blockPolygon();
        polygonGateway.relay(ticketReceipt);
        _unblockPolygon();
        vm.warp(boundCompliance.ticketOf(ticketId).validUntil);
        bytes32[] memory ids = new bytes32[](1);
        ids[0] = ticketId;

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ApplyWaitingReceiptFirst.selector, ticketId, polygon));
        boundCompliance.cancelTickets(ids);

        boundCompliance.applyWaitingReceipt(
            MessageTypesLib.halfKeyOf(ticketId, 0), _receiptAt(polygonGateway, ticketReceipt)
        );
        _assertStatus(ticketId, ITickets.TicketStatus.OnHold, "the receipt is booked on hold instead");
    }

    /// @notice Taking money on hold is an ask: it counts in the identity's asks per window, so the next ask in the
    ///         window is refused once the take used the last one.
    function test_askToMove_countsATakeOfMoneyOnHold_inTheIdentitysAsksPerWindow() public {
        _setAsksPerWindow(1);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        _askAgain(aliceSat, bobSat, FOUR, salt);
        assertTrue(boundCompliance.ticketOf(ticketId).written, "the ask took the money on hold");

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AskLimitReached.selector, address(aliceIdentity)));
        boundCompliance.askToMove(aliceSat, bobSat, 1, 1, "", _salt());
    }

    /// @notice A take over the identity's asks per window is refused before anything moves.
    function test_askToMove_reverts_when_aTakeOfMoneyOnHoldIsOverTheAskLimit() public {
        _setAsksPerWindow(1);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        _requestTicket(address(aliceIdentity), aliceSat, charlieSat, 1, 1);

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AskLimitReached.selector, address(aliceIdentity)));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);

        assertFalse(boundCompliance.ticketOf(ticketId).written, "the money is still on hold, not taken");
    }

    /// @notice A ticket home wrote and never sent waited for approval, so home's own copy is its only honest one: a
    ///         receipt on any other copy breaks its terms and blocks the chain, and is still booked on hold.
    function test_receiveReceipt_putsTheReceiptOnHoldAndBlocksTheChain_whenTheTicketNeverLeft() public {
        _bindApprovalModule(approver);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _askAgain(aliceSat, bobSat, FOUR, salt);
        _assertStatus(ticketId, ITickets.TicketStatus.WaitingForApproval, "written, never sent");
        assertEq(token.reservedOf(aliceSat), FOUR, "the ask reserved it");

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(ticketId, polygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        ITickets.Ticket memory held = boundCompliance.ticketOf(ticketId);
        assertEq(uint8(held.status), uint8(ITickets.TicketStatus.OnHold), "booked on hold");
        assertFalse(held.written, "no copy home sent was executed");
        assertEq(token.reservedOf(aliceSat), 0, "the ask's reservation is given back");
        assertEq(token.onHoldOf(ticketId), FOUR);
        assertEq(token.awayBalanceOf(bobSat), 0, "never applied as the ticket's move");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the receipt breaks the terms of the ticket");
        _assertPositionsAreTheSupply();
    }

    /// @notice A receipt that arrives before the approver's answer is booked on hold: the approver can no longer open
    ///         the ticket, so the receipt is never applied as the move home allowed.
    function test_answerApproval_doesNotApplyAReceiptThatCameBeforeTheAnswer() public {
        AsyncApprovalModule module = _bindApprovalModule(approver);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _askAgain(aliceSat, bobSat, FOUR, salt);
        polygonGateway.relay(receiptIndex);

        vm.prank(approver);
        module.approveTicket(address(boundCompliance), ticketId, FOUR);
        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.NotWaitingForApproval.selector, ticketId, uint8(ITickets.TicketStatus.OnHold)
            )
        );
        module.finalize(address(boundCompliance), ticketId);

        assertEq(token.awayBalanceOf(bobSat), 0, "bob is not credited");
        _assertPositionsAreTheSupply();
    }

    /// @notice The ask mined again goes out even while the receipt of its dropped copy waits at home: the away token
    ///         answers the new copy with the receipt it stored.
    function test_askToMove_sendsTheTicket_whileTheReceiptOfItsDroppedCopyWaits() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _blockPolygon();
        polygonGateway.relay(receiptIndex);
        bytes32 halfKey = MessageTypesLib.halfKeyOf(ticketId, 0);
        assertTrue(boundCompliance.waitingReceiptOf(halfKey).bodyHash != bytes32(0), "the receipt waits");
        _unblockPolygon();
        uint256 sentSoFar = polygonGateway.queueLength();

        _askAgain(aliceSat, bobSat, FOUR, salt);

        assertEq(polygonGateway.queueLength(), sentSoFar + 1, "the ticket left");
        assertTrue(boundCompliance.ticketOf(ticketId).sent, "sent");
    }

    /// @notice The same, while the chain is blocked: the receipt waits and the approver still answers. The first send
    ///         is refused over the waiting receipt, which is booked on hold once applied.
    function test_answerApproval_answers_whenAReceiptWithNoTicketWaitsUnderABlock() public {
        AsyncApprovalModule module = _bindApprovalModule(approver);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _askAgain(aliceSat, bobSat, FOUR, salt);
        MessageTypesLib.ReceiptMessage memory receipt = _receiptAt(polygonGateway, receiptIndex);
        _blockPolygon();
        polygonGateway.relay(receiptIndex);
        bytes32 halfKey = MessageTypesLib.halfKeyOf(ticketId, 0);
        assertTrue(boundCompliance.waitingReceiptOf(halfKey).bodyHash != bytes32(0), "the receipt waits");

        vm.prank(approver);
        module.approveTicket(address(boundCompliance), ticketId, FOUR);
        module.finalize(address(boundCompliance), ticketId);
        _assertStatus(ticketId, ITickets.TicketStatus.Open, "opened by the answer");

        _unblockPolygon();
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ApplyWaitingReceiptFirst.selector, ticketId, polygon));
        boundCompliance.sendTicket(ticketId, bobSat, "");

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(ticketId, polygon, aliceSat, bobSat, FOUR);
        boundCompliance.applyWaitingReceipt(halfKey, receipt);

        _assertStatus(ticketId, ITickets.TicketStatus.OnHold, "booked on hold");
        assertEq(token.onHoldOf(ticketId), FOUR);
        assertEq(token.reservedOf(aliceSat), 0);
    }

    /* ----- The take ----- */

    function test_askToMove_takesTheMoneyOnHold_whenTheSameAskIsMinedAgain() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        uint256 movesToldBefore = rules.transferActionCalls();

        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.HoldTaken(ticketId);
        bytes32 takenId = _askAgain(aliceSat, bobSat, FOUR, salt);

        assertEq(takenId, ticketId, "the same id");
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the move is finished");
        assertEq(token.awayBalanceOf(bobSat), FOUR, "counted for bob");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0, "no credit left");
        assertEq(token.onHoldOf(ticketId), 0);
        assertEq(boundCompliance.positionOf(address(aliceIdentity)), ALICE_AWAY_BALANCE - FOUR, "alice's position");
        assertEq(boundCompliance.positionOf(address(bobIdentity)), FOUR, "bob's position");
        assertEq(rules.transferActionCalls(), movesToldBefore + 1, "the tracker is told once");
        _assertHomeAgreesWithPolygon();
    }

    function test_askToMove_takesTheMoney_evenWhenTheSenderHasNothingFreeLeft() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) =
            _droppedAsk(aliceOnPolygon, aliceSat, bobSat, ALICE_AWAY_BALANCE);
        polygonGateway.relay(receiptIndex);
        assertEq(token.awayBalanceOf(aliceSat), 0, "alice has nothing free");

        _askAgain(aliceSat, bobSat, ALICE_AWAY_BALANCE, salt);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "taken");
        assertEq(token.awayBalanceOf(bobSat), ALICE_AWAY_BALANCE);
        _assertHomeAgreesWithPolygon();
    }

    /// @notice A dropped copy above the away chain's per-ticket cap was executed all the same: the ask mined again
    ///         takes it as it happened, and the chain that made it is blocked. Nothing reverts.
    function test_askToMove_takesTheHeldReceiptAndBlocksTheChain_whenItPassesThePerTicketCap() public {
        uint256 perTicketCap = 1;
        vm.prank(deployer);
        boundCompliance.setTicketLimits(polygon, perTicketCap, perTicketCap);
        // The cap it was lowered from is out of use.
        vm.warp(block.timestamp + 1 days + 4 * POLYGON_WINDOW);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, TWO);
        polygonGateway.relay(receiptIndex);

        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.HoldTaken(ticketId);
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.AwayChainBlockSet(polygon, true);
        _askAgain(aliceSat, bobSat, TWO, salt);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "taken as it happened");
        assertEq(token.awayBalanceOf(bobSat), TWO, "counted for bob");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that made the move is blocked");
        _assertHomeAgreesWithPolygon();
    }

    /// @notice The cap is lowered below money already on hold: the ask mined again takes it under the former cap, and
    ///         the honest chain is not blocked.
    function test_askToMove_takesTheHeldReceiptAndBlocksNobody_whenTheCapWasLoweredSince() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, TWO);
        polygonGateway.relay(receiptIndex);
        uint256 perTicketCap = 1;
        vm.prank(deployer);
        boundCompliance.setTicketLimits(polygon, perTicketCap, perTicketCap);

        _askAgain(aliceSat, bobSat, TWO, salt);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "taken");
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "an honest chain is not blocked");
    }

    /// @notice A reorg dropped Alice's polygon ask, so its id is public and home has no record of it. A hostile
    ///         optimism reports that id for a wallet that holds nothing: refused at once, never kept waiting. Polygon's
    ///         honest receipt is then booked and Alice's ask takes her move.
    function test_receiveReceipt_blocksOnlyTheLyingChain_whenItUsesAnotherChainsId_andItsSenderHoldsNothing() public {
        _assertOptimismCannotUseADroppedPolygonId();
    }

    /// @notice The same when the wallet optimism names holds the amount: its receipt is not booked under polygon's id.
    function test_receiveReceipt_blocksOnlyTheLyingChain_whenItUsesAnotherChainsId_andItsSenderHoldsTheAmount() public {
        vm.startPrank(agent);
        token.mint(bob, 1);
        TokenLedgerHarness(address(token)).ledgerMoveOut(bob, bobOptimismSat, 1);
        vm.stopPrank();

        _assertOptimismCannotUseADroppedPolygonId();

        assertEq(token.awayBalanceOf(bobOptimismSat), 1, "the wallet optimism named keeps its token");
    }

    /// @notice An agent knows of money on hold with no ticket from the away token alone, so it gives that money no
    ///         destination: only the holder's identity takes it.
    function test_askToMove_reverts_when_anAgentTakesMoneyOnHold() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.NotAuthorizedForWallet.selector, agent, aliceSat));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);

        _assertStatus(ticketId, ITickets.TicketStatus.OnHold, "the money waits for alice or for its cancel");
    }

    /// @notice Taking the earlier hold makes the carried part the later sender's own money, so the later hold names
    ///         the identity that sender has now.
    function test_askToMove_writesTheLaterSendersIdentity_whenTheEarlierHoldIsTaken() public {
        (, bytes32 laterId, bytes memory laterWallet) = _bookTwoDroppedAsksThroughAWalletLinkedLate(charlieSat);
        assertEq(boundCompliance.ticketOf(laterId).fromIdentity, address(0), "booked with no sender identity");

        _askAgain(aliceSat, laterWallet, TWO, _lastAliceSalt);

        assertEq(boundCompliance.ticketOf(laterId).fromIdentity, address(bobIdentity));
    }

    /// @notice A hostile away token books another holder's money under Bob's own request id. Bob's ask must not take
    ///         it: the held receipt names Alice's wallet, not Bob's.
    function test_askToMove_reverts_when_theHeldReceiptNamesOtherWallets() public {
        bytes32 salt = _salt();
        bytes32 bobsId = _ticketId(bobSat, bobHome, "", FOUR, FOUR, salt);
        MessageTypesLib.ReceiptMessage memory aliceAsSender = _receiptWithNoTicket(bobsId, aliceSat, bobHome, FOUR);
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, aliceAsSender));
        assertEq(token.onHoldOf(bobsId), FOUR, "alice's money is on hold under bob's id");

        vm.prank(address(bobIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.HeldReceiptBreaksItsTerms.selector, bobsId));
        boundCompliance.askToMove(bobSat, bobHome, FOUR, FOUR, "", salt);

        assertEq(token.balanceOf(bob), 0, "bob is minted nothing at home");
        assertEq(token.onHoldOf(bobsId), FOUR, "the money stays on hold for its cancel");
    }

    /// @notice The held receipt names Alice's wallet and another receiver than her ask: her ask must not send the money
    ///         to a wallet the away token never gave it to.
    function test_askToMove_reverts_when_theHeldReceiptNamesAnotherReceiver() public {
        bytes32 salt = _salt();
        bytes32 ticketId = _ticketId(aliceSat, bobSat, "", FOUR, FOUR, salt);
        MessageTypesLib.ReceiptMessage memory toCharlie = _receiptWithNoTicket(ticketId, aliceSat, charlieSat, FOUR);
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, toCharlie));

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.HeldReceiptBreaksItsTerms.selector, ticketId));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);

        assertEq(token.onHoldOf(ticketId), FOUR, "the money stays on hold for its cancel");
    }

    /// @notice A receipt naming Alice's wallet waits under Bob's id, then Bob's ask is mined. The away token sends the
    ///         same receipt again: it is judged against Bob's ticket now, refused, and no longer waits.
    function test_receiveReceipt_refusesAWaitingReceiptSentAgain_onceTheTicketNamesOtherWallets() public {
        vm.startPrank(agent);
        token.mint(bob, FOUR);
        TokenLedgerHarness(address(token)).ledgerMoveOut(bob, bobSat, FOUR);
        vm.stopPrank();
        bytes32 salt = _salt();
        bytes32 bobsId = _ticketId(bobSat, bobHome, "", FOUR, FOUR, salt);
        MessageTypesLib.ReceiptMessage memory aliceAsSender = _receiptWithNoTicket(bobsId, aliceSat, bobHome, FOUR);
        _pauseTheToken();
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, aliceAsSender));
        vm.prank(agent);
        token.unpause();
        _askAgainAs(address(bobIdentity), bobSat, bobHome, FOUR, salt);
        uint256 repeatIndex = _awayTokenSends(polygonGateway, polygonLite, aliceAsSender);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            bobsId, polygon, FOUR, aliceAsSender.askBlockHash, ITickets.ReceiptRefusal.WrongWallets
        );
        polygonGateway.relay(repeatIndex);

        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that sent it is blocked");
        bytes32 halfKey = MessageTypesLib.halfKeyOf(bobsId, 0);
        assertEq(boundCompliance.waitingReceiptOf(halfKey).bodyHash, bytes32(0), "it no longer waits");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice keeps her away balance");
    }

    /// @notice A receipt with no ticket waits; the away token then reports another amount for the same id. The second
    ///         one is refused and the first still waits.
    function test_receiveReceipt_refusesAnotherBody_whileAReceiptWithNoTicketWaits() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _pauseTheToken();
        polygonGateway.relay(receiptIndex);
        MessageTypesLib.ReceiptMessage memory another = _receiptWithNoTicket(ticketId, aliceSat, bobSat, TWO);
        uint256 anotherIndex = _awayTokenSends(polygonGateway, polygonLite, another);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(ticketId, polygon, TWO, another.askBlockHash, ITickets.ReceiptRefusal.AnotherBody);
        polygonGateway.relay(anotherIndex);

        bytes32 halfKey = MessageTypesLib.halfKeyOf(ticketId, 0);
        assertEq(boundCompliance.waitingReceiptOf(halfKey).amount, FOUR, "the first receipt still waits");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "polygon told two stories");
    }

    /// @notice A receipt naming Alice's wallet waits under Bob's request id while the token is stopped; Bob's ask is
    ///         then mined. Applying the waiting receipt judges it again against the ticket: it is refused and blocks
    ///         its chain, and Bob is minted nothing.
    function test_applyWaitingReceipt_refusesAReceiptNamingOtherWallets_onceTheTicketIsWritten() public {
        vm.prank(agent);
        token.mint(bob, FOUR);
        vm.prank(bob);
        boundCompliance.askToMove(bobHome, bobSat, FOUR, FOUR, "", _salt());
        _relayAll(polygonGateway);
        _relayAll(polygonGateway);
        assertEq(token.awayBalanceOf(bobSat), FOUR, "bob holds 4 on Polygon");

        bytes32 salt = _salt();
        bytes32 bobsId = _ticketId(bobSat, bobHome, "", FOUR, FOUR, salt);
        _pauseTheToken();
        MessageTypesLib.ReceiptMessage memory aliceAsSender = _receiptWithNoTicket(bobsId, aliceSat, bobHome, FOUR);
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, aliceAsSender));
        bytes32 halfKey = MessageTypesLib.halfKeyOf(bobsId, 0);
        assertTrue(boundCompliance.waitingReceiptOf(halfKey).bodyHash != bytes32(0), "it waits");
        vm.prank(agent);
        token.unpause();
        vm.prank(address(bobIdentity));
        boundCompliance.askToMove(bobSat, bobHome, FOUR, FOUR, "", salt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            bobsId, polygon, FOUR, aliceAsSender.askBlockHash, ITickets.ReceiptRefusal.WrongWallets
        );
        boundCompliance.applyWaitingReceipt(halfKey, aliceAsSender);

        assertEq(token.balanceOf(bob), 0, "bob is minted nothing at home");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice keeps her away balance");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that sent it is blocked");
        assertEq(boundCompliance.waitingReceiptOf(halfKey).bodyHash, bytes32(0), "it no longer waits");
        _assertStatus(bobsId, ITickets.TicketStatus.Open, "bob's ticket stays open");
    }

    /// @notice A zero receipt ended an id whose sender was linked to no identity. That id is recorded all the same:
    ///         once the wallet is linked, an ask under it is refused, so no ticket is written over an answered id
    ///         whose real receipt would then be refused as another body and block the chain.
    function test_askToMove_reverts_when_aZeroReceiptFromAnUnlinkedWalletEndedTheId() public {
        Account memory daveOnPolygon = makeAccount("daveOnPolygon");
        bytes memory daveSat = InteroperableAddress.formatEvmV1(POLYGON, daveOnPolygon.addr);
        bytes32 salt = _salt();
        bytes32 ticketId = _ticketId(daveSat, bobSat, "", FOUR, FOUR, salt);
        MessageTypesLib.ReceiptMessage memory nothingMoved = _receiptWithNoTicket(ticketId, daveSat, bobSat, 0);
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, nothingMoved));
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the id is ended");

        _linkSatelliteWallet(aliceIdentity, POLYGON, daveOnPolygon);
        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TicketAlreadyWritten.selector, ticketId));
        boundCompliance.askToMove(daveSat, bobSat, FOUR, FOUR, "", salt);
    }

    function test_askToMove_reverts_when_theIdWasAnsweredWithZero() public {
        bytes32 salt = _salt();
        MessageTypesLib.TicketMessage memory droppedCopy = _droppedCopy(aliceSat, bobSat, FOUR, salt);
        bytes32 ticketId = droppedCopy.ticketId;
        _deliverToTheAwayToken(polygonGateway, polygonLite, droppedCopy);
        // Past its valid until, a copy delivered again is answered with a stored zero receipt.
        vm.warp(droppedCopy.validUntil);
        _deliverToTheAwayToken(polygonGateway, polygonLite, droppedCopy);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptApplied(ticketId, polygon, 0);
        _relayAll(polygonGateway);
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "nothing moved");

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TicketAlreadyWritten.selector, ticketId));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    /// @notice An approver never saw the move the away token made: while an approval module is bound, the ask
    ///         mined again cannot take the money on hold. Modules change only while nothing is reserved, so the
    ///         module is bound before the receipt lands.
    function test_askToMove_reverts_when_anApprovalModuleIsBound() public {
        _bindApprovalModule(approver);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TicketAlreadyWritten.selector, ticketId));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    /// @notice A ticket home wrote and never sent was booked on hold by a receipt: an ask wrote that id, so once the
    ///         approval module is gone the same ask mined again still cannot take the money over.
    function test_askToMove_reverts_when_theHoldIsOfATicketHomeWroteAndNeverSent() public {
        AsyncApprovalModule module = _bindApprovalModule(approver);
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _askAgain(aliceSat, bobSat, FOUR, salt);
        polygonGateway.relay(receiptIndex);
        _assertStatus(ticketId, ITickets.TicketStatus.OnHold, "booked on hold");
        // Money on hold keeps the module set as it is; only the owner's forced removal takes the module out.
        vm.startPrank(deployer);
        boundCompliance.setNewTicketsPaused(bytes32(0), true);
        boundCompliance.forceRemoveModule(address(module));
        boundCompliance.setNewTicketsPaused(bytes32(0), false);
        vm.stopPrank();
        _unblockPolygon();

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TicketAlreadyWritten.selector, ticketId));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    function test_askToMove_reverts_when_theTokenIsPausedAtTheTake() public {
        (, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        _pauseTheToken();

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenPaused.selector));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    function test_askToMove_reverts_when_theSendersChainIsBlockedAtTheTake() public {
        (, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        _blockPolygon();

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AwayChainBlocked.selector, polygon));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    function test_askToMove_reverts_when_aHostileChangeRunsAtTheTake() public {
        (, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        _replacePolygonPeerAsHostile();
        uint64 endsAt = token.hostileChangeEndsAt(polygon);

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.HostileChangeNotOver.selector, polygon, endsAt));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    /// @notice The rules refuse the receiver when the same ask is mined again: the hold is cancelled at once, its bring
    ///         home leaving inside the ask, and the money goes back to the sender.
    function test_askToMove_cancelsTheHold_whenTheRulesRefuseTheReceiverAtTheTake() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        rules.setAllow(false);

        vm.expectEmit(true, true, false, false, address(boundCompliance));
        emit EventsLib.SecondHalfSent(ticketId, 1, polygon, bobSat, FOUR, 0);
        _askAgain(aliceSat, bobSat, FOUR, salt);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0, "the bring home takes bob's credit");

        _relayAll(polygonGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the money is back");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        assertEq(token.awayBalanceOf(bobSat), 0);
        _assertHomeAgreesWithPolygon();
    }

    /// @notice The rules refuse the receiver, and the held receipt also passes the per-ticket cap: the hold is
    ///         cancelled, and the chain that made the move is blocked all the same.
    function test_askToMove_cancelsTheHoldAndBlocksTheChain_whenTheReceiverIsRefusedAndTheCapIsPassed() public {
        uint256 perTicketCap = 1;
        vm.prank(deployer);
        boundCompliance.setTicketLimits(polygon, perTicketCap, perTicketCap);
        vm.warp(block.timestamp + 1 days + 4 * POLYGON_WINDOW); // the former cap is out of use
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, TWO);
        polygonGateway.relay(receiptIndex);
        rules.setAllow(false);

        _askAgain(aliceSat, bobSat, TWO, salt);

        _assertStatus(ticketId, ITickets.TicketStatus.OnHold, "its bring home is out");
        assertEq(boundCompliance.ticketOf(ticketId).half, 1, "the cancel's first half left");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that made the move is blocked");
    }

    /// @notice The rules refuse Bob when Alice asks again, but Bob's own dropped move spent what he got from her. Last
    ///         in, first out: her hold is not cancelled before his.
    function test_askToMove_reverts_when_theReceiverIsRefusedAndALaterHoldCarriesTheCredit() public {
        (bytes32 aliceId, bytes32 bobId) = _bookTwoRelatedDroppedAsks();
        rules.setAllow(false);

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.LaterHoldStillCarries.selector, aliceId, bobId));
        boundCompliance.askToMove(aliceSat, bobSat, TWO, TWO, "", _lastAliceSalt);
    }

    /// @notice Alice's cancel started but its bring home did not leave yet when Bob's dropped spend is booked: the
    ///         bring home waits for Bob's hold to be over, since the credit it would take is his now.
    function test_sendSecondHalf_reverts_when_aLaterHoldTookTheCreditSinceTheCancelStarted() public {
        (bytes32 aliceId, uint256 bobsReceiptIndex) = _bookAliceAndLetBobSpend(TWO);
        bytes32 bobId = _receiptAt(polygonGateway, bobsReceiptIndex).ticketId;
        vm.warp(boundCompliance.ticketOf(aliceId).stopWaitingAt);
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.HoldCancelStarted(aliceId);
        boundCompliance.cancelHold(aliceId);
        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), bobId);
        _relayAll(polygonGateway);
        assertEq(boundCompliance.ticketOf(aliceId).carriedBy, bobId, "bob's hold carries alice's credit");

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.LaterHoldStillCarries.selector, aliceId, bobId));
        boundCompliance.sendSecondHalf(aliceId, bobSat);
    }

    function test_sendSecondHalf_reverts_when_theIdIsUnknown() public {
        bytes32 unknownId = _unknownIdOf(polygon, "never booked");
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.UnknownTicket.selector, unknownId));
        boundCompliance.sendSecondHalf(unknownId, bobSat);
    }

    function test_sendTicket_reverts_when_theIdIsUnknown() public {
        bytes32 unknownId = _unknownIdOf(polygon, "never asked");
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.UnknownTicket.selector, unknownId));
        boundCompliance.sendTicket(unknownId, bobSat, "");
    }

    /// @notice A move out of the away chain with no ticket: the take sends its second half inside the ask.
    function test_askToMove_sendsTheMoveOut_whenTheHeldReceiptLeftTheAwayChain() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) =
            _droppedAsk(aliceOnPolygon, aliceSat, bobOptimismSat, FOUR);
        polygonGateway.relay(receiptIndex);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobOptimismSat)), 0, "no credit on another chain");

        _askAgain(aliceSat, bobOptimismSat, FOUR, salt);
        _relayAll(optimismGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "minted on optimism");
        assertEq(token.awayBalanceOf(bobOptimismSat), FOUR);
        assertEq(optimismLite.balanceOf(bobOptimismSat), FOUR);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - FOUR);
    }

    function test_askToMove_returnsTheMoneyToTheSender_whenTheRulesRefuseAReceiverOnAnotherChain() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) =
            _droppedAsk(aliceOnPolygon, aliceSat, bobOptimismSat, FOUR);
        polygonGateway.relay(receiptIndex);
        rules.setAllow(false);

        _askAgain(aliceSat, bobOptimismSat, FOUR, salt);
        _relayAll(polygonGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "back to alice");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        assertEq(token.awayBalanceOf(bobOptimismSat), 0);
        assertEq(optimismLite.balanceOf(bobOptimismSat), 0, "optimism minted nothing");
        _assertHomeAgreesWithPolygon();
    }

    function test_askToMove_mintsAtHome_whenTheHeldReceiptWasForAHomeWallet() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobHome, FOUR);
        polygonGateway.relay(receiptIndex);

        _askAgain(aliceSat, bobHome, FOUR, salt);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "minted at home");
        assertEq(token.balanceOf(bob), FOUR);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - FOUR);
        _assertPositionsAreTheSupply();
    }

    /// @notice The same ask mined again after the cancel of its hold started finds no money to take.
    function test_askToMove_reverts_when_theCancelOfTheHoldWasSentFirst() public {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        boundCompliance.cancelHold(ticketId);

        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TicketAlreadyWritten.selector, ticketId));
        boundCompliance.askToMove(aliceSat, bobSat, FOUR, FOUR, "", salt);
    }

    /// @notice A dropped ask asked again with other terms is another ticket: it is written as any ask, and the money
    ///         on hold under the first id waits for its own cancel.
    function test_askToMove_writesANewTicket_whenTheDroppedAskIsAskedWithOtherTerms() public {
        (bytes32 heldId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);

        uint256 otherAmount = 3;
        bytes32 newId = _askAgain(aliceSat, bobSat, otherAmount, salt);

        assertTrue(newId != heldId, "another id");
        _assertStatus(newId, ITickets.TicketStatus.Open, "written and sent");
        _assertStatus(heldId, ITickets.TicketStatus.OnHold, "the hold is untouched");
        assertEq(token.onHoldOf(heldId), FOUR);
    }

    /* ----- The cancel ----- */

    function test_cancelHold_sendsTheMoneyBack_afterFourWaitingTimes() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        uint64 stopWaitingAt = boundCompliance.ticketOf(ticketId).stopWaitingAt;

        vm.warp(stopWaitingAt - 1);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.CancelNotDue.selector, ticketId, stopWaitingAt));
        boundCompliance.cancelHold(ticketId);

        vm.warp(stopWaitingAt);
        boundCompliance.cancelHold(ticketId);
        vm.expectEmit(true, true, false, false, address(boundCompliance));
        emit EventsLib.SecondHalfSent(ticketId, 1, polygon, bobSat, FOUR, 0);
        boundCompliance.sendSecondHalf(ticketId, bobSat);

        // The bring home burns 4 on bob, the move out mints 4 to alice, and its receipt ends the hold.
        _relayAll(polygonGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the hold is over");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice has her 10 back");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0);
        assertEq(token.onHoldOf(ticketId), 0);
        assertEq(polygonLite.balanceOf(bobSat), 0, "burned on bob");
        _assertHomeAgreesWithPolygon();
        _assertPositionsAreTheSupply();
    }

    /// @notice Two related asks a reorg dropped, Alice to Bob then Bob to Charlie: Bob's receipt is booked carrying
    ///         Alice's credit, and the cancels run last in, first out.
    function test_cancelHold_reversesTheLaterMoveFirst_whenTwoRelatedAsksWereDropped() public {
        (bytes32 aliceId, bytes32 bobId) = _bookTwoRelatedDroppedAsks();

        ITickets.Ticket memory bobsHold = boundCompliance.ticketOf(bobId);
        assertEq(bobsHold.carriedFrom, aliceId, "bob's hold carries alice's credit");
        assertEq(bobsHold.carriedAmount, TWO);
        assertEq(boundCompliance.ticketOf(aliceId).carriedBy, bobId);
        assertEq(token.onHoldOf(bobId), 0, "the carried part stays in alice's hold");
        assertEq(token.onHoldOf(aliceId), TWO);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0, "bob's credit is carried");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(charlieSat)), TWO);

        vm.warp(bobsHold.stopWaitingAt);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.LaterHoldStillCarries.selector, aliceId, bobId));
        boundCompliance.cancelHold(aliceId);

        // Bob's move is undone first: charlie's 2 burn, and come back to bob as alice's credit again.
        _cancelHold(bobId, charlieSat);
        _relayAll(polygonGateway);
        _assertStatus(bobId, ITickets.TicketStatus.Done, "bob's hold is over");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), TWO, "the credit is back on bob");
        assertEq(token.awayBalanceOf(bobSat), 0, "never counted for bob");
        assertEq(boundCompliance.ticketOf(aliceId).carriedBy, bytes32(0), "unlinked");

        _cancelHold(aliceId, bobSat);
        _relayAll(polygonGateway);

        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's hold is over");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice has everything back");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(charlieSat)), 0);
        _assertHomeAgreesWithPolygon();
        _assertPositionsAreTheSupply();
    }

    function test_askToMove_waits_untilTheCarriedCreditIsTheHoldersOwn() public {
        (bytes32 aliceId, bytes32 bobId) = _bookTwoRelatedDroppedAsks();
        bytes32 bobSalt = _lastBobSalt;

        vm.prank(address(bobIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.LaterHoldStillCarries.selector, aliceId, bobId));
        boundCompliance.askToMove(bobSat, charlieSat, TWO, TWO, "", bobSalt);

        _askAgain(aliceSat, bobSat, TWO, _lastAliceSalt);
        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's taken");
        _askAgainAs(address(bobIdentity), bobSat, charlieSat, TWO, bobSalt);

        _assertStatus(bobId, ITickets.TicketStatus.Done, "bob's taken");
        assertEq(token.awayBalanceOf(charlieSat), TWO);
        assertEq(token.awayBalanceOf(bobSat), 0);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - TWO);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(charlieSat)), 0);
        _assertHomeAgreesWithPolygon();
        _assertPositionsAreTheSupply();
    }

    /// @notice A hold whose sender had no identity when its receipt was booked is taken from the identity the sender
    ///         has now: the move inside polygon moves Bob's position, never one of no identity.
    function test_askToMove_takesTheHold_fromTheSendersIdentityOfNow_insideOneAwayChain() public {
        (bytes32 aliceId, bytes32 laterId, bytes memory laterWallet) =
            _bookTwoDroppedAsksThroughAWalletLinkedLate(charlieSat);
        assertEq(boundCompliance.ticketOf(laterId).fromIdentity, address(0), "booked with no sender identity");
        _askAgain(aliceSat, laterWallet, TWO, _lastAliceSalt);

        _askAgainAs(address(bobIdentity), laterWallet, charlieSat, TWO, _lastBobSalt);

        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's taken");
        _assertStatus(laterId, ITickets.TicketStatus.Done, "the later hold is taken");
        assertEq(boundCompliance.ticketOf(laterId).fromIdentity, address(bobIdentity), "the sender's identity of now");
        assertEq(token.awayBalanceOf(charlieSat), TWO);
        assertEq(boundCompliance.positionOf(address(charlieIdentity)), TWO, "counted for charlie");
        _assertPositionsAreTheSupply();
    }

    /// @notice The same for a hold whose tokens left polygon: the move out goes, and its receipt finishes the move
    ///         from Bob's identity instead of reverting on a sender of no identity.
    function test_askToMove_finishesTheHold_fromTheSendersIdentityOfNow_onAnotherAwayChain() public {
        (bytes32 aliceId, bytes32 laterId, bytes memory laterWallet) =
            _bookTwoDroppedAsksThroughAWalletLinkedLate(bobOptimismSat);
        _askAgain(aliceSat, laterWallet, TWO, _lastAliceSalt);

        _askAgainAs(address(bobIdentity), laterWallet, bobOptimismSat, TWO, _lastBobSalt);
        _relayAll(optimismGateway);

        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's taken");
        _assertStatus(laterId, ITickets.TicketStatus.Done, "the move out landed");
        assertEq(optimismLite.balanceOf(bobOptimismSat), TWO, "minted on optimism");
        assertEq(token.awayBalanceOf(bobOptimismSat), TWO, "and counted at home");
        assertEq(boundCompliance.positionOf(address(bobIdentity)), TWO, "bob's position");
        _assertPositionsAreTheSupply();
    }

    /// @notice The carried part is not held a second time: two holds on one wallet's credit reserve in the ledger's
    ///         total only the money actually on hold, and the carried part joins the later hold's reservation when it
    ///         becomes its own.
    function test_receiveReceipt_reservesOnlyTheMoneyOnHold_whenALaterHoldCarriesTheCredit() public {
        (bytes32 aliceId, bytes32 bobId) = _bookTwoRelatedDroppedAsks();
        assertEq(boundCompliance.ticketOf(bobId).carriedAmount, TWO, "bob's hold carries alice's credit");
        assertEq(token.totalOnHold(), TWO, "only alice's hold holds tokens");
        assertEq(_reservedTotal(), token.totalOnHold(), "the reserved total is the money on hold");

        _askAgain(aliceSat, bobSat, TWO, _lastAliceSalt);

        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's hold is taken");
        assertEq(token.onHoldOf(bobId), TWO, "the carried part is bob's own now");
        assertEq(_reservedTotal(), token.totalOnHold(), "and reserved in bob's hold");
    }

    /// @dev The ledger's reserved total, read from its `erc3643.storage.ComplianceLedger` namespace: it has no view.
    function _reservedTotal() private view returns (uint256) {
        bytes32 base = Utils.erc7201("erc3643.storage.ComplianceLedger");
        uint256 pendingTotalField = 4;
        return uint256(vm.load(address(boundCompliance), bytes32(uint256(base) + pendingTotalField)));
    }

    /// @notice Taking the earlier hold adds the carried part to the later hold: the one path by which money on hold
    ///         grows. The same receipts again add nothing.
    function test_askToMove_addsTheCarriedPartToTheLaterHold_whenTheEarlierHoldIsTaken() public {
        (bytes32 aliceId, bytes32 bobId) = _bookTwoRelatedDroppedAsks();
        assertEq(token.onHoldOf(bobId), 0, "nothing of bob's own on hold yet");

        vm.expectEmit(true, true, false, true, address(token));
        emit EventsLib.PutOnHold(keccak256(bobSat), bobId, bobSat, TWO);
        _askAgain(aliceSat, bobSat, TWO, _lastAliceSalt);

        assertEq(token.onHoldOf(bobId), TWO, "the later hold grew by the carried part");
        assertEq(token.onHoldOf(aliceId), 0);
        assertEq(token.awayBalanceOf(bobSat), 0, "bob's counted tokens went straight onto his hold");
        assertEq(token.totalOnHold(), TWO);
        ITickets.Ticket memory bobsHold = boundCompliance.ticketOf(bobId);
        assertEq(bobsHold.carriedFrom, bytes32(0), "no longer carries");
        assertEq(bobsHold.carriedAmount, 0);

        vm.warp(block.timestamp + polygonLite.receiptResendWait());
        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), aliceId);
        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), bobId);
        _relayAll(polygonGateway);
        assertEq(token.onHoldOf(bobId), TWO, "a receipt again adds nothing");
        assertEq(token.totalOnHold(), TWO);
    }

    function test_receiveReceipt_keepsTheMoneyOnHold_whenABringHomeBurnedNothing() public {
        (bytes32 aliceId,) = _bookAliceAndLetBobSpend(TWO);
        uint256 mintsBefore = polygonLite.mints();

        vm.warp(boundCompliance.ticketOf(aliceId).stopWaitingAt);
        _cancelHold(aliceId, bobSat);
        _relayNext(polygonGateway); // the bring home finds nothing to burn on bob
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.CancelHoldShort(aliceId, TWO);
        _relayNext(polygonGateway);
        _relayAll(polygonGateway);

        ITickets.Ticket memory held = boundCompliance.ticketOf(aliceId);
        assertTrue(held.shortCancel, "a short cancel");
        assertEq(uint8(held.status), uint8(ITickets.TicketStatus.OnHold), "still on hold");
        assertEq(polygonLite.mints(), mintsBefore, "no move out left");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), TWO, "the credit is back");
        assertFalse(boundCompliance.isAwayChainBlocked(polygon));

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.SecondHalfNotOwed.selector, aliceId));
        boundCompliance.sendSecondHalf(aliceId, bobSat);
        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.TicketNotCancellable.selector, aliceId, uint8(ITickets.TicketStatus.OnHold)
            )
        );
        boundCompliance.cancelHold(aliceId);
    }

    function test_cancelHold_resumes_whenTheCarriedCreditComesBack() public {
        (bytes32 aliceId, uint256 bobsReceiptIndex) = _bookAliceAndLetBobSpend(TWO);
        bytes32 bobId = _receiptAt(polygonGateway, bobsReceiptIndex).ticketId;
        vm.warp(boundCompliance.ticketOf(aliceId).stopWaitingAt);
        _cancelHold(aliceId, bobSat);
        _relayAll(polygonGateway);
        assertTrue(boundCompliance.ticketOf(aliceId).shortCancel, "alice's cancel came back short");

        // The away token sends Bob's lost receipt again, byte for byte.
        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), bobId);
        _relayAll(polygonGateway);
        assertEq(boundCompliance.ticketOf(bobId).carriedFrom, aliceId, "bob's hold carries from alice's");

        vm.warp(boundCompliance.ticketOf(bobId).stopWaitingAt);
        _cancelHold(bobId, charlieSat);
        _relayAll(polygonGateway);
        ITickets.Ticket memory resumed = boundCompliance.ticketOf(aliceId);
        assertFalse(resumed.shortCancel, "the short cancel resumes");
        assertTrue(resumed.secondHalfOwed, "its next bring home is owed");

        uint8 halfBefore = resumed.half;
        boundCompliance.sendSecondHalf(aliceId, bobSat);
        assertEq(boundCompliance.ticketOf(aliceId).half, halfBefore + 1, "a new bring home");
        _relayAll(polygonGateway);

        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's hold is over");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        _assertHomeAgreesWithPolygon();
    }

    /// @notice Alice's cancel uses all its new halves: three bring homes expire unexecuted and the fourth burns nothing,
    ///         since Bob spent the credit. Once Bob's hold is cancelled and the credit comes back, the cancel resumes
    ///         toward the same wallet with its new halves counted from zero again.
    function test_sendSecondHalf_resumesTheCancel_afterAShortCancelUsedEveryNewHalf() public {
        (bytes32 aliceId, uint256 bobsReceiptIndex) = _bookAliceAndLetBobSpend(TWO);
        bytes32 bobId = _receiptAt(polygonGateway, bobsReceiptIndex).ticketId;
        vm.warp(boundCompliance.ticketOf(aliceId).stopWaitingAt);
        boundCompliance.cancelHold(aliceId);
        uint256 expiredBringHomes = 3;
        for (uint256 i = 0; i < expiredBringHomes; i++) {
            boundCompliance.sendSecondHalf(aliceId, bobSat);
            vm.warp(boundCompliance.ticketOf(aliceId).secondHalfValidUntil);
            _relayAll(polygonGateway);
        }
        boundCompliance.sendSecondHalf(aliceId, bobSat);
        _relayAll(polygonGateway);
        ITickets.Ticket memory shortHold = boundCompliance.ticketOf(aliceId);
        assertTrue(shortHold.shortCancel, "the fourth bring home burned nothing");
        assertEq(shortHold.newHalves, 4, "every new half used");

        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), bobId);
        _relayAll(polygonGateway);
        vm.warp(boundCompliance.ticketOf(bobId).stopWaitingAt);
        _cancelHold(bobId, charlieSat);
        _relayAll(polygonGateway);
        ITickets.Ticket memory resumed = boundCompliance.ticketOf(aliceId);
        assertFalse(resumed.shortCancel, "the short cancel resumes");
        assertEq(resumed.newHalves, 0, "its new halves count from zero again");

        boundCompliance.sendSecondHalf(aliceId, bobSat);
        _relayAll(polygonGateway);

        _assertStatus(aliceId, ITickets.TicketStatus.Done, "alice's hold is over");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        _assertHomeAgreesWithPolygon();
    }

    /// @notice Two dropped asks of Alice pay Bob 2 then 3, both booked, and Bob's dropped spend of 3 on Charlie is
    ///         lost. The cancel of the first hold burns all 2 it asks on Bob and gives no credit back, so Bob's credit
    ///         of 3 is still all the second hold's: Bob's receipt sent again is booked carrying it, not put on wait.
    function test_receiveReceipt_carriesFromTheOtherHold_afterACancelsBringHomeBurnedEverything() public {
        uint256 firstAmount = 2;
        uint256 secondAmount = 3;
        (bytes32 firstId,, uint256 firstReceipt) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, firstAmount);
        (bytes32 secondId,, uint256 secondReceipt) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, secondAmount);
        (bytes32 bobId,, uint256 bobsReceipt) = _droppedAsk(bobOnPolygon, bobSat, charlieSat, secondAmount);
        polygonGateway.relay(firstReceipt);
        polygonGateway.relay(secondReceipt);
        polygonGateway.drop(bobsReceipt);

        vm.warp(boundCompliance.ticketOf(firstId).stopWaitingAt);
        _cancelHold(firstId, bobSat);
        _relayAll(polygonGateway);
        _assertStatus(firstId, ITickets.TicketStatus.Done, "the first hold is over");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), secondAmount, "the second hold's credit");

        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), bobId);
        _relayAll(polygonGateway);

        ITickets.Ticket memory bobsHold = boundCompliance.ticketOf(bobId);
        _assertStatus(bobId, ITickets.TicketStatus.OnHold, "bob's receipt is booked");
        assertEq(bobsHold.carriedFrom, secondId, "carrying the second hold's credit");
        assertEq(bobsHold.carriedAmount, secondAmount);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0, "bob's credit is carried");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(charlieSat)), secondAmount);
    }

    function test_cancelHold_returnsThePartBurned_andKeepsTheRestShort() public {
        (bytes32 aliceId,) = _bookAliceAndLetBobSpend(1);

        vm.warp(boundCompliance.ticketOf(aliceId).stopWaitingAt);
        _cancelHold(aliceId, bobSat);
        _relayNext(polygonGateway); // the bring home burns the 1 bob still holds
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.CancelHoldShort(aliceId, 1);
        _relayNext(polygonGateway);
        _relayAll(polygonGateway);

        ITickets.Ticket memory held = boundCompliance.ticketOf(aliceId);
        assertEq(held.moved, 1, "the rest stays on hold");
        assertTrue(held.shortCancel);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - 1, "the part burned is back");
        assertEq(
            token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 1, "the part not burned is bob's credit again"
        );
    }

    /// @notice Once the cancel started, `cancelHold` is not a second door to its halves: an owed bring home is sent
    ///         with `sendSecondHalf` only.
    function test_cancelHold_reverts_when_theCancelAlreadyStarted() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        _cancelHold(ticketId, bobSat);

        vm.warp(boundCompliance.ticketOf(ticketId).secondHalfValidUntil);
        _relayAll(polygonGateway);
        assertTrue(boundCompliance.ticketOf(ticketId).secondHalfOwed, "owed");

        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.TicketNotCancellable.selector, ticketId, uint8(ITickets.TicketStatus.OnHold)
            )
        );
        boundCompliance.cancelHold(ticketId);
    }

    /// @notice An owed bring home of the cancel is a half like any other: `sendSecondHalf` sends the next one, for
    ///         what the receiver's credit allows now.
    function test_sendSecondHalf_sendsTheCancelsBringHomeAgain_whenItExpiredUnexecuted() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        _cancelHold(ticketId, bobSat);
        vm.warp(boundCompliance.ticketOf(ticketId).secondHalfValidUntil);
        _relayAll(polygonGateway);
        ITickets.Ticket memory held = boundCompliance.ticketOf(ticketId);
        assertTrue(held.secondHalfOwed, "owed");

        vm.prank(makeAddr("anyone"));
        boundCompliance.sendSecondHalf(ticketId, bobSat);

        ITickets.Ticket memory resent = boundCompliance.ticketOf(ticketId);
        assertEq(resent.half, held.half + 1, "a new bring home");
        assertEq(resent.amountMax, FOUR, "for what bob's credit allows now");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0, "the bring home takes bob's credit");
        _relayAll(polygonGateway);
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the hold is over");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
    }

    /// @notice While the cancel's bring home is out, its half burns: a zero answer naming no sender cannot answer it.
    ///         It is refused and blocks polygon, so the honest burn receipt for that half still lands after it.
    /// @notice Money on hold whose tokens left polygon is cancelled by a move out back to Alice: no bring home is ever
    ///         sent for it. A zero answer naming a burned wallet for the cancel's half, sent before that half even
    ///         left, is refused and blocks polygon, so the move out's honest receipt still lands after it.
    function test_receiveReceipt_refusesAnExpiredBurnShapedReceipt_forTheCancelsMoveOutBackToTheSender() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobOptimismSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        boundCompliance.cancelHold(ticketId);
        MessageTypesLib.ReceiptMessage memory burnShaped = _receiptWithNoTicket(ticketId, bobOptimismSat, "", 0);
        burnShaped.half = boundCompliance.ticketOf(ticketId).half;
        burnShaped.answer = MessageTypesLib.ReceiptAnswer.Expired;
        uint256 hostileIndex = _awayTokenSends(polygonGateway, polygonLite, burnShaped);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(ticketId, polygon, 0, burnShaped.askBlockHash, ITickets.ReceiptRefusal.WrongChain);
        polygonGateway.relay(hostileIndex);

        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "polygon is blocked");
        _unblockPolygon();
        boundCompliance.sendSecondHalf(ticketId, aliceSat);
        _relayAll(polygonGateway);
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the honest move out receipt ends the cancel");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        _assertHomeAgreesWithPolygon();
    }

    function test_receiveReceipt_refusesAnExpiredMoveOutShapedReceipt_whileTheCancelsBringHomeIsOut() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        _cancelHold(ticketId, bobSat);
        uint256 burnOrderIndex = _nextUndelivered(polygonGateway);
        MessageTypesLib.ReceiptMessage memory moveOutShaped = _receiptWithNoTicket(ticketId, "", aliceSat, 0);
        moveOutShaped.half = 1;
        moveOutShaped.answer = MessageTypesLib.ReceiptAnswer.Expired;
        uint256 hostileIndex = _awayTokenSends(polygonGateway, polygonLite, moveOutShaped);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            ticketId, polygon, 0, moveOutShaped.askBlockHash, ITickets.ReceiptRefusal.WrongMoveOut
        );
        polygonGateway.relay(hostileIndex);

        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "polygon is blocked");
        assertFalse(boundCompliance.ticketOf(ticketId).secondHalfOwed, "no second bring home is owed");
        _unblockPolygon();
        polygonGateway.relay(burnOrderIndex);
        _relayAll(polygonGateway);
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the honest burn receipt ends the cancel");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        _assertHomeAgreesWithPolygon();
    }

    function test_sendSecondHalf_sendsTheReturnAgain_whenTheMoveOutExpiredUnexecuted() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        _cancelHold(ticketId, bobSat);
        _relayNext(polygonGateway); // the bring home burns on bob
        _relayNext(polygonGateway); // its receipt sends the move out back to alice

        vm.warp(boundCompliance.ticketOf(ticketId).secondHalfValidUntil);
        _relayAll(polygonGateway);
        assertTrue(boundCompliance.ticketOf(ticketId).secondHalfOwed, "the return is owed");

        boundCompliance.sendSecondHalf(ticketId, aliceSat);
        _relayAll(polygonGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the hold is over");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        _assertHomeAgreesWithPolygon();
    }

    /// @notice A wallet that moved to itself is both the cancel's receiver and its sender. Once the bring home burned,
    ///         the cancel's half is the move out back to the sender, by its stage and not by its wallet: when that move
    ///         out expired unexecuted, the next half returns what burned, and is never a second bring home.
    function test_sendSecondHalf_sendsTheReturnAgainAsAMoveOut_whenAWalletMovedToItself() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, aliceSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        _cancelHold(ticketId, aliceSat);
        _relayNext(polygonGateway); // the bring home burns 4 on alice
        _relayNext(polygonGateway); // its receipt sends the move out of 4 back to alice
        assertEq(polygonLite.balanceOf(aliceSat), ALICE_AWAY_BALANCE - FOUR, "polygon burned 4");

        vm.warp(boundCompliance.ticketOf(ticketId).secondHalfValidUntil);
        _relayAll(polygonGateway);
        ITickets.Ticket memory held = boundCompliance.ticketOf(ticketId);
        assertTrue(held.secondHalfOwed, "the return is owed");

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.SecondHalfSent(
            ticketId, held.half + 1, polygon, aliceSat, FOUR, uint64(block.timestamp) + POLYGON_WINDOW
        );
        boundCompliance.sendSecondHalf(ticketId, aliceSat);
        _relayAll(polygonGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "the hold is over");
        assertEq(polygonLite.balanceOf(aliceSat), ALICE_AWAY_BALANCE, "what burned is minted back on polygon");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "and counted at home");
        assertEq(token.onHoldOf(ticketId), 0, "nothing left on hold");
        _assertHomeAgreesWithPolygon();
        _assertPositionsAreTheSupply();
    }

    /// @notice Tokens that left the away chain have no receiver to burn from: the cancel's half is a move out back to
    ///         the sender, sent to her wallet.
    function test_cancelHold_owesTheMoveOutToTheSender_whenTheTokensLeftTheAwayChain() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobOptimismSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);

        _cancelHold(ticketId, aliceSat);
        _relayAll(polygonGateway);

        _assertStatus(ticketId, ITickets.TicketStatus.Done, "back to alice");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE);
        assertEq(optimismLite.balanceOf(bobOptimismSat), 0, "nothing reached optimism");
    }

    function test_sendSecondHalf_reverts_when_theCancelsReceiverIsNotTheOneTheReceiptNamed() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(receiptIndex);
        vm.warp(boundCompliance.ticketOf(ticketId).stopWaitingAt);
        boundCompliance.cancelHold(ticketId);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TicketMismatch.selector, ticketId));
        boundCompliance.sendSecondHalf(ticketId, charlieSat);
    }

    function test_cancelHold_reverts_when_theTicketWasWritten() public {
        bytes32 ticketId = _requestTicket(address(aliceIdentity), aliceSat, bobSat, FOUR, FOUR);

        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.TicketNotCancellable.selector, ticketId, uint8(ITickets.TicketStatus.Open))
        );
        boundCompliance.cancelHold(ticketId);
    }

    function test_cancelHold_reverts_when_theIdIsUnknown() public {
        bytes32 unknownId = keccak256("never booked");
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.UnknownTicket.selector, unknownId));
        boundCompliance.cancelHold(unknownId);
    }

    /// @notice Within the hostile change, the replaced peer sends a receipt under an id home never wrote: the token
    ///         refuses it before the compliance sees it, and nothing is booked.
    function test_cancelHold_recordsNothing_whenTheFormerPeerSendsAnInventedId() public {
        _replacePolygonPeerAsHostile();
        bytes32 inventedId = _unknownIdOf(polygon, "an id the replaced peer invents");
        uint256 index =
            _awayTokenSends(polygonGateway, polygonLite, _receiptWithNoTicket(inventedId, aliceSat, bobSat, FOUR));

        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.SenderNotPeer.selector,
                polygon,
                InteroperableAddress.formatEvmV1(POLYGON, address(polygonLite))
            )
        );
        polygonGateway.relay(index);

        assertEq(boundCompliance.ticketOf(inventedId).fromIdentity, address(0), "nothing booked");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), 0);
    }

    /* ----- Receipts with no ticket, edge cases ----- */

    function test_receiveReceipt_announcesAndBlocksNobody_whenASecondHalfNamesAnUnknownId() public {
        bytes32 unknownId = _unknownIdOf(polygon, "a second half of nothing");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(unknownId, "", bobSat, FOUR);
        receipt.half = 1;
        bytes32 halfKey = MessageTypesLib.halfKeyOf(unknownId, 1);

        uint256 first = _awayTokenSends(polygonGateway, polygonLite, receipt);
        uint256 again = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptUnknown(halfKey, polygon);
        polygonGateway.relay(first);

        // No hash was written: the same receipt again is announced again, not a duplicate.
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptUnknown(halfKey, polygon);
        polygonGateway.relay(again);

        assertFalse(boundCompliance.isAwayChainBlocked(polygon));
        assertEq(boundCompliance.ticketOf(unknownId).fromIdentity, address(0));
    }

    /// @notice The answer mark is not a refusal reason: an expired answer that moved something, with no ticket, is
    ///         booked on hold like any receipt with no ticket and blocks nobody.
    function test_receiveReceipt_booksOnHold_whenAnExpiredAnswerWithNoTicketMovedSomething() public {
        bytes32 unknownId = _unknownIdOf(polygon, "expired yet moved");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(unknownId, aliceSat, bobSat, FOUR);
        receipt.answer = MessageTypesLib.ReceiptAnswer.Expired;

        uint256 index = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(unknownId, polygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(index);

        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "nobody is blocked");
        assertEq(token.onHoldOf(unknownId), FOUR, "the amount is on hold");
        assertEq(uint8(boundCompliance.statusOf(unknownId)), uint8(ITickets.TicketStatus.OnHold), "on hold");
    }

    function test_receiveReceipt_blocksTheChain_whenANeverSentTicketsReceiptNamesOtherWallets() public {
        _bindApprovalModule(approver);
        bytes32 ticketId = _requestTicket(address(aliceIdentity), aliceSat, bobSat, FOUR, FOUR);
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(ticketId, aliceSat, charlieSat, FOUR);

        uint256 index = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            ticketId, polygon, FOUR, receipt.askBlockHash, ITickets.ReceiptRefusal.WrongWallets
        );
        polygonGateway.relay(index);

        assertTrue(boundCompliance.isAwayChainBlocked(polygon));
        _assertStatus(ticketId, ITickets.TicketStatus.WaitingForApproval, "the ticket is untouched");
    }

    /// @notice Only a zero answer moves nothing: a receipt from a wallet to itself is booked like any other, on hold
    ///         under the sender with the same wallet's uncounted credit.
    function test_receiveReceipt_booksOnHold_whenTheReceiptMovedTokensToTheSameWallet() public {
        bytes32 unknownId = _unknownIdOf(polygon, "from a wallet to itself");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(unknownId, aliceSat, aliceSat, FOUR);

        uint256 index = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(unknownId, polygon, aliceSat, aliceSat, FOUR);
        polygonGateway.relay(index);

        _assertStatus(unknownId, ITickets.TicketStatus.OnHold, "booked on hold");
        assertEq(token.onHoldOf(unknownId), FOUR, "the amount is on hold");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - FOUR, "it left alice's away balance");
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(aliceSat)), FOUR, "and came back to her uncounted");
    }

    function test_applyWaitingReceipt_reverts_when_theSenderCannotCoverAReceiptWithNoTicket() public {
        bytes32 unknownId = _unknownIdOf(polygon, "more than alice holds");
        uint256 aboveTheBalance = ALICE_AWAY_BALANCE + 1;
        MessageTypesLib.ReceiptMessage memory receipt =
            _receiptWithNoTicket(unknownId, aliceSat, bobSat, aboveTheBalance);
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, receipt));
        bytes32 halfKey = MessageTypesLib.halfKeyOf(unknownId, 0);
        assertTrue(boundCompliance.waitingReceiptOf(halfKey).bodyHash != bytes32(0), "it waits");

        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.InsufficientAwayBalance.selector, aliceSat, ALICE_AWAY_BALANCE, aboveTheBalance
            )
        );
        boundCompliance.applyWaitingReceipt(halfKey, receipt);
    }

    /// @notice A receipt with no ticket waits only while the token is stopped, its chain blocked, or its amount above
    ///         what the sender may spend: a sender with no identity waits for that last reason alone.
    function test_applyWaitingReceipt_reverts_onTheBalanceAlone_when_theSenderOfAReceiptWithNoTicketHasNoIdentity()
        public
    {
        bytes memory strangerSat = InteroperableAddress.formatEvmV1(POLYGON, makeAddr("strangerOnPolygon"));
        bytes32 unknownId = _unknownIdOf(polygon, "from a wallet nobody linked");
        MessageTypesLib.ReceiptMessage memory receipt = _receiptWithNoTicket(unknownId, strangerSat, bobSat, FOUR);
        polygonGateway.relay(_awayTokenSends(polygonGateway, polygonLite, receipt));
        bytes32 halfKey = MessageTypesLib.halfKeyOf(unknownId, 0);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InsufficientAwayBalance.selector, strangerSat, 0, FOUR));
        boundCompliance.applyWaitingReceipt(halfKey, receipt);
    }

    function test_applyWaitingReceipt_reverts_when_theRouteOfAReceiptWithNoTicketWasClosed() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        MessageTypesLib.ReceiptMessage memory receipt = _receiptAt(polygonGateway, receiptIndex);
        _blockPolygon();
        polygonGateway.relay(receiptIndex);
        _unblockPolygon();
        _closeEvmChain(token, POLYGON);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ChainNotOpen.selector, polygon));
        boundCompliance.applyWaitingReceipt(MessageTypesLib.halfKeyOf(ticketId, 0), receipt);
    }

    function test_applyWaitingReceipt_booksAReceiptWithNoTicket_onceTheChainIsUnblocked() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        MessageTypesLib.ReceiptMessage memory receipt = _receiptAt(polygonGateway, receiptIndex);
        _blockPolygon();
        polygonGateway.relay(receiptIndex);
        _unblockPolygon();

        vm.expectEmit(true, false, false, true, address(token));
        emit EventsLib.UncountedCreditSet(WalletKeyLib.canonicalKey(bobSat), FOUR);
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(ticketId, polygon, aliceSat, bobSat, FOUR);
        boundCompliance.applyWaitingReceipt(MessageTypesLib.halfKeyOf(ticketId, 0), receipt);

        assertEq(token.onHoldOf(ticketId), FOUR);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), FOUR);
    }

    /// @notice A receipt with no ticket waits while its chain is blocked. Once the chain is unblocked, the away token
    ///         sending it again books it on hold, instead of being dropped as a duplicate.
    function test_receiveReceipt_booksAWaitingReceiptWithNoTicket_whenItComesAgain() public {
        (bytes32 ticketId,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        _blockPolygon();
        polygonGateway.relay(receiptIndex);
        assertEq(token.onHoldOf(ticketId), 0, "waits while its chain is blocked");
        _unblockPolygon();
        vm.warp(block.timestamp + polygonLite.receiptResendWait());
        polygonLite.resendReceipt(uint8(MessageTypesLib.Message.TICKET), ticketId);
        uint256 repeatIndex = _nextUndelivered(polygonGateway);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.WaitingReceiptApplied(MessageTypesLib.halfKeyOf(ticketId, 0), polygon);
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWithoutTicket(ticketId, polygon, aliceSat, bobSat, FOUR);
        polygonGateway.relay(repeatIndex);

        _assertStatus(ticketId, ITickets.TicketStatus.OnHold, "booked on hold");
        assertEq(token.onHoldOf(ticketId), FOUR);
        assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(bobSat)), FOUR);
        assertEq(boundCompliance.waitingReceiptOf(ticketId).bodyHash, bytes32(0), "nothing waits anymore");
    }

    /// @notice What one receipt with no ticket costs to deliver: its hash is written before it is booked.
    function test_receiveReceipt_gasOfAReceiptWithNoTicket() public {
        (,, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);

        uint256 gasBefore = gasleft();
        polygonGateway.relay(receiptIndex);
        uint256 gasUsed = gasBefore - gasleft();

        emit log_named_uint("gas to deliver and book a receipt with no ticket", gasUsed);
    }

    function _assertAMalformedReceiverIsRefused(bytes32 inventedId, bytes memory malformedReceiver, uint256 amount)
        private
    {
        MessageTypesLib.ReceiptMessage memory receipt =
            _receiptWithNoTicket(inventedId, aliceSat, malformedReceiver, amount);
        uint256 index = _awayTokenSends(polygonGateway, polygonLite, receipt);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(
            inventedId, polygon, amount, receipt.askBlockHash, ITickets.ReceiptRefusal.WrongWallets
        );
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.AwayChainBlockSet(polygon, true);
        polygonGateway.relay(index);

        assertEq(boundCompliance.ticketOf(inventedId).fromIdentity, address(0), "nothing booked");
        assertEq(token.onHoldOf(inventedId), 0, "nothing on hold");
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice's tokens never moved");
        assertTrue(boundCompliance.isAwayChainBlocked(polygon), "the chain that sent it is blocked");
    }

    /* ----- A bring home racing a dropped spend ----- */

    /// @notice A reorg drops Bob paying Alice 5 and Alice paying Charlie 5 after polygon executed both, and the agent
    ///         brings Alice's 10 home before their receipts land. Polygon burns 10, but home books Alice's spend from
    ///         her away balance, which leaves 5: the burn receipt waits instead of reverting the delivery, and anyone
    ///         applies it once the reversal of Alice's spend gives her 5 back.
    function test_receiveReceipt_putsABringHomesBurnReceiptOnWait_whenADroppedSpendLeftTooLittleAwayBalance() public {
        uint256 spent = 5;
        _fundBobOnPolygon(spent);
        (bytes32 bobsSpendId,, uint256 bobsReceiptIndex) = _droppedAsk(bobOnPolygon, bobSat, aliceSat, spent);
        (bytes32 alicesSpendId,, uint256 alicesReceiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, charlieSat, spent);

        vm.prank(agent);
        bytes32 bringHomeId = boundCompliance.bringHome(aliceSat, ALICE_AWAY_BALANCE, alice, _salt());
        uint256 aliceHomeBalanceBefore = token.balanceOf(alice);
        polygonGateway.relay(polygonGateway.queueLength() - 1); // polygon burns the 10 Alice holds there
        uint256 burnReceiptIndex = polygonGateway.queueLength() - 1;
        polygonGateway.relay(bobsReceiptIndex);
        polygonGateway.relay(alicesReceiptIndex);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE - spent, "alice's spend came off her away balance");

        bytes32 burnHalfKey = MessageTypesLib.halfKeyOf(bringHomeId, 1);
        MessageTypesLib.ReceiptMessage memory burnReceipt = _receiptAt(polygonGateway, burnReceiptIndex);
        assertEq(burnReceipt.amount, ALICE_AWAY_BALANCE, "polygon burned all alice held there");
        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptWaiting(burnHalfKey, polygon, address(polygonGateway), burnReceipt);
        polygonGateway.relay(burnReceiptIndex);
        _assertStatus(bringHomeId, ITickets.TicketStatus.Open, "the bring home waits for its burn receipt");

        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.InsufficientAwayBalance.selector, aliceSat, ALICE_AWAY_BALANCE - spent, ALICE_AWAY_BALANCE
            )
        );
        boundCompliance.applyWaitingReceipt(burnHalfKey, burnReceipt);

        // Alice's dropped spend is reversed: Charlie's 5 burn and come back to Alice's away balance.
        vm.warp(boundCompliance.ticketOf(alicesSpendId).stopWaitingAt);
        _cancelHold(alicesSpendId, charlieSat);
        _relayAll(polygonGateway);
        assertEq(token.awayBalanceOf(aliceSat), ALICE_AWAY_BALANCE, "alice's away balance covers the burn again");

        boundCompliance.applyWaitingReceipt(burnHalfKey, burnReceipt);
        _assertStatus(bringHomeId, ITickets.TicketStatus.Done, "the bring home is over");
        assertEq(token.balanceOf(alice), aliceHomeBalanceBefore + ALICE_AWAY_BALANCE, "minted at alice's home wallet");

        // Bob's dropped spend is reversed too: Alice's 5 of uncounted credit burn and go back to Bob.
        vm.warp(boundCompliance.ticketOf(bobsSpendId).stopWaitingAt);
        _cancelHold(bobsSpendId, aliceSat);
        _relayAll(polygonGateway);
        _assertHomeAgreesWithPolygon();
        _assertPositionsAreTheSupply();
    }

    /// @dev Funds Bob's polygon wallet with `amount` by a real move out from his home wallet.
    function _fundBobOnPolygon(uint256 amount) private {
        vm.prank(agent);
        token.mint(bob, amount);
        vm.prank(bob);
        boundCompliance.askToMove(bobHome, bobSat, amount, amount, "", _salt());
        _relayAll(polygonGateway);
    }

    /// @dev Polygon executed Alice's ask, a reorg dropped it, and optimism reports the same id first, from Bob's wallet
    ///  there. Optimism is refused and blocked; polygon's receipt is booked, and Alice's ask takes it.
    function _assertOptimismCannotUseADroppedPolygonId() private {
        (bytes32 ticketId, bytes32 salt, uint256 receiptIndex) = _droppedAsk(aliceOnPolygon, aliceSat, bobSat, FOUR);
        MessageTypesLib.ReceiptMessage memory lie = _receiptWithNoTicket(ticketId, bobOptimismSat, bobSat, 1);
        uint256 lieIndex = _awayTokenSends(optimismGateway, optimismLite, lie);

        vm.expectEmit(true, true, false, true, address(boundCompliance));
        emit EventsLib.ReceiptRefused(ticketId, optimism, 1, lie.askBlockHash, ITickets.ReceiptRefusal.WrongChain);
        optimismGateway.relay(lieIndex);
        assertEq(boundCompliance.waitingReceiptOf(ticketId).bodyHash, bytes32(0), "nothing waits under the id");
        assertTrue(boundCompliance.isAwayChainBlocked(optimism), "the chain that lied is blocked");

        polygonGateway.relay(receiptIndex);
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "polygon did nothing wrong");
        _askAgain(aliceSat, bobSat, FOUR, salt);
        _assertStatus(ticketId, ITickets.TicketStatus.Done, "alice's ask takes her move");
        assertEq(token.awayBalanceOf(bobSat), FOUR);
    }

    /// @dev Gives every identity `asksPerWindow` asks per day, the other limits out of reach, from a new window: the
    ///  set up's move out of Alice's home wallet was an ask of her identity.
    function _setAsksPerWindow(uint32 asksPerWindow) private {
        ITickets.AskLimits memory limits = ITickets.AskLimits({
            openTicketsPerIdentity: 100, asksPerIdentityPerWindow: asksPerWindow, askWindow: 1 days, smallestAmount: 1
        });
        vm.prank(deployer);
        boundCompliance.setAskLimits(limits);
        vm.warp(block.timestamp + limits.askWindow);
    }

}
