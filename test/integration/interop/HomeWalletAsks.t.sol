// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.31;

import { ERC3643Upgradeable } from "@openzeppelin/contracts-upgradeable/token/ERC3643/ERC3643Upgradeable.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { ITickets } from "contracts/compliance/modular/ITickets.sol";
import { MovementKindLib } from "contracts/compliance/modular/MovementKindLib.sol";
import { AsyncApprovalModule } from "contracts/compliance/modular/modules/AsyncApprovalModule.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";

import { SecondHalvesSuiteTest } from "test/integration/helpers/SecondHalvesSuiteTest.sol";
import { TrackerOnlyModule } from "test/integration/mocks/CapabilityModules.sol";

/// @dev A home wallet asks with `askToMove` like any wallet: its tokens burn at home onto hold and its move out leaves
///      in the ask, and every ask counts in its identity's limits.
contract HomeWalletAsksTest is SecondHalvesSuiteTest {

    uint256 internal constant MOVED = 100;

    /// @notice One ask per window for Alice's identity: her home wallet's move out uses it, so her next ask, from
    ///         home or away, is refused until the window turns.
    function test_askToMove_countsAHomeWalletsAskInItsIdentitysLimit() public {
        uint32 oneAskPerWindow = 1;
        vm.prank(deployer);
        boundCompliance.setAskLimitOf(address(aliceIdentity), oneAskPerWindow);

        vm.prank(alice);
        boundCompliance.askToMove(aliceHome, aliceOnB, MOVED, MOVED, "", _salt());

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AskLimitReached.selector, address(aliceIdentity)));
        boundCompliance.askToMove(aliceHome, aliceOnB, MOVED, MOVED, "", _salt());
        vm.prank(address(aliceIdentity));
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AskLimitReached.selector, address(aliceIdentity)));
        boundCompliance.askToMove(aliceOnA, bobOnA, MOVED, MOVED, "", _salt());

        vm.warp(block.timestamp + _askLimits().askWindow);
        vm.prank(alice);
        boundCompliance.askToMove(aliceHome, aliceOnB, MOVED, MOVED, "", _salt());
    }

    /// @notice A home wallet's ask sent to a receiver on another identity is a forward move: kept against Bob while
    ///         its move out is out, Bob owns it at Done.
    function test_askToMove_movesOutToAnotherIdentitysAwayWallet_andTheReceiptEndsIt() public {
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        assertEq(ledger.pendingInOf(address(bobIdentity)), MOVED, "kept for Bob");

        _deliver(optimismGateway, _minted(id, 1, bobOnB, MOVED));

        _assertStatus(id, ITickets.TicketStatus.Done);
        assertEq(token.awayBalanceOf(bobOnB), MOVED);
        assertEq(ledger.positionOf(address(bobIdentity)), MOVED);
        assertEq(ledger.pendingInOf(address(bobIdentity)), 0);
        _assertTotalOwned();
    }

    /// @notice Tokens that go to somebody else are told as the `CROSS_CHAIN` the rules were asked about, so a module
    ///         that limits what an investor sends also counts them.
    function test_receiveReceipt_tellsAMoveOutToAnotherIdentityAsACrossChain() public {
        TrackerOnlyModule tracker = _bindTracker();
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());

        _deliver(optimismGateway, _minted(id, 1, bobOnB, MOVED));

        (,,,,,,, uint8 kind,,,) = tracker.lastContext();
        assertEq(kind, MovementKindLib.CROSS_CHAIN);
    }

    /// @notice Asking for a home wallet burns its tokens, so an agent may only move them to a wallet of the same
    ///         identity. Giving them to Bob is a forced transfer, which the agent's role alone does not allow.
    function test_askToMove_reverts_when_anAgentMovesAHomeWalletsTokensToAnotherIdentity() public {
        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.WalletsNotLinked.selector, alice, bobOnB));
        boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());

        assertEq(token.balanceOf(alice), MINTED - ALICE_ON_A, "nothing burned");
    }

    /// @notice Alice may send 100 and keeps the rest locked. Her first ask burns those 100 onto hold; while they go to
    ///         Bob they still count against her, so a second ask finds nothing free. The receipt ends both counts.
    function test_askToMove_reverts_when_theMoneyOnHoldAlreadyUsedWhatTheLockupLeavesFree() public {
        uint256 locked = MINTED - MOVED;
        _bindLockedAmount(address(aliceIdentity), locked);
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        assertEq(ledger.pendingOutOf(address(aliceIdentity)), MOVED, "still promised out of Alice");

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.EmptyAmountRange.selector, MOVED, 0));
        boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());

        _deliver(optimismGateway, _minted(id, 1, bobOnB, MOVED));
        assertEq(ledger.pendingOutOf(address(aliceIdentity)), 0, "released once Bob has them");
        assertEq(ledger.positionOf(address(aliceIdentity)), locked, "Alice keeps what is locked");
    }

    function test_askToMove_reverts_when_aStrangerAsksForAHomeWalletEvenToItsOwnAwayWallet() public {
        vm.prank(charlie);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.NotAuthorizedForWallet.selector, charlie, aliceHome));
        boundCompliance.askToMove(aliceHome, aliceOnB, MOVED, MOVED, "", _salt());

        assertEq(token.balanceOf(alice), MINTED - ALICE_ON_A, "nothing burned");
    }

}

/// @dev With an approval module bound, a home wallet's ask waits like any ask: nothing burns until the approver
///      answered and the ticket is sent. A ticket waiting for approval reserves the away wallet, so a bring home asked
///      meanwhile never counts on those tokens.
contract HomeWalletAsksWithApprovalTest is SecondHalvesSuiteTest {

    uint256 internal constant MOVED = 100;

    AsyncApprovalModule internal module;
    address internal approver = makeAddr("approver");

    function setUp() public override {
        super.setUp();
        module = AsyncApprovalModule(
            address(
                new ModuleProxy(
                    address(new AsyncApprovalModule()),
                    abi.encodeCall(AsyncApprovalModule.initialize, (address(suiteManager)))
                )
            )
        );
        address[] memory approvers = new address[](1);
        approvers[0] = approver;
        bytes[] memory settings = new bytes[](1);
        settings[0] = abi.encodeCall(AsyncApprovalModule.setApprovers, (approvers));
        // An approval module is bound only while new tickets are paused.
        vm.startPrank(deployer);
        boundCompliance.setNewTicketsPaused(bytes32(0), true);
        boundCompliance.addAndSetModule(address(module), settings);
        boundCompliance.setNewTicketsPaused(bytes32(0), false);
        vm.stopPrank();
    }

    function test_askToMove_waitsForTheApprover_thenBurnsAndSendsTheMoveOut_whenTheSenderIsAHomeWallet() public {
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());

        _assertStatus(id, ITickets.TicketStatus.WaitingForApproval);
        assertEq(token.balanceOf(alice), MINTED - ALICE_ON_A, "nothing burned while it waits");
        assertEq(optimismGateway.queueLength(), 0, "nothing sent");

        _approve(id, MOVED);
        vm.expectEmit(true, true, false, true, address(token));
        emit IERC20.Transfer(alice, address(0), MOVED);
        boundCompliance.sendTicket(id, bobOnB, "");

        _assertStatus(id, ITickets.TicketStatus.OnHold);
        assertEq(token.onHoldOf(id), MOVED);
        assertEq(_queuedMoveOut(optimismGateway, _lastIndex(optimismGateway)).amount, MOVED);
        _deliver(optimismGateway, _minted(id, 1, bobOnB, MOVED));
        _assertStatus(id, ITickets.TicketStatus.Done);
        _assertTotalOwned();
    }

    /// @notice A home wallet reserves nothing on the token while its ask waits: if the holder spent the tokens
    ///         meanwhile, the send after the answer finds them no longer free and reverts.
    function test_sendTicket_reverts_when_theHomeHolderSpentItsTokensWhileTheAskWaited() public {
        uint256 atHome = MINTED - ALICE_ON_A;
        uint256 spent = atHome - MOVED + 1;
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        vm.prank(approver);
        module.approveTransfer(
            address(boundCompliance), keccak256("spend"), alice, charlie, spent, uint64(block.timestamp + 1 days)
        );
        vm.prank(alice);
        token.transfer(charlie, spent);
        _approve(id, MOVED);

        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.RequestAboveBalance.selector, aliceHome, atHome - spent, MOVED)
        );
        boundCompliance.sendTicket(id, bobOnB, "");

        _assertStatus(id, ITickets.TicketStatus.Open);
    }

    /// @notice Tokens frozen while the ask waited are not free: the send after the answer checks the free balance
    ///         again, as the ask did, and burns nothing.
    function test_sendTicket_reverts_when_theHomeTokensWereFrozenAfterTheAsk() public {
        uint256 atHome = MINTED - ALICE_ON_A;
        uint256 frozenAfterTheAsk = atHome - MOVED + 1;
        uint256 freeAtTheSend = atHome - frozenAfterTheAsk;
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        vm.prank(agent);
        token.freezePartialTokens(alice, frozenAfterTheAsk);
        _approve(id, MOVED);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.RequestAboveBalance.selector, aliceHome, freeAtTheSend, MOVED));
        boundCompliance.sendTicket(id, bobOnB, "");

        _assertStatus(id, ITickets.TicketStatus.Open);
        assertEq(token.balanceOf(alice), atHome, "nothing burned");
        assertEq(token.getFrozenTokens(alice), frozenAfterTheAsk, "the frozen tokens stay at home");
    }

    /// @notice A home wallet's opened move that can no longer be sent, because its holder spent the tokens, ends at
    ///         its valid until like a move waiting for approval: nothing left for it, so anyone cancels it and the
    ///         reservation against Bob and Alice comes back.
    function test_cancelTickets_cancelsAnApprovedHomeMove_atItsValidUntil_whenTheHolderSpentTheTokens() public {
        uint256 atHome = MINTED - ALICE_ON_A;
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        _approve(id, MOVED);
        vm.prank(approver);
        module.approveTransfer(
            address(boundCompliance), keccak256("spend"), alice, charlie, atHome, uint64(block.timestamp + 1 days)
        );
        vm.prank(alice);
        token.transfer(charlie, atHome);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.RequestAboveBalance.selector, aliceHome, 0, MOVED));
        boundCompliance.sendTicket(id, bobOnB, "");
        uint64 validUntil = boundCompliance.ticketOf(id).validUntil;

        vm.warp(validUntil - 1);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.CancelNotDue.selector, id, validUntil));
        boundCompliance.cancelTickets(_ids(id));

        vm.warp(validUntil);
        vm.expectEmit(true, false, false, true, address(boundCompliance));
        emit EventsLib.TicketCancelled(id);
        vm.prank(charlie);
        boundCompliance.cancelTickets(_ids(id));

        _assertStatus(id, ITickets.TicketStatus.Cancelled);
        assertEq(ledger.pendingInOf(address(bobIdentity)), 0, "nothing kept for Bob");
        assertEq(ledger.pendingOutOf(address(aliceIdentity)), 0, "nothing kept against Alice");
    }

    /// @notice The same for a home wallet frozen after the approver opened its move: the first send refuses the
    ///         frozen wallet, and the move is cancelled at its valid until.
    function test_cancelTickets_cancelsAnApprovedHomeMove_atItsValidUntil_whenTheWalletIsFrozen() public {
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        _approve(id, MOVED);
        vm.prank(agent);
        token.setAddressFrozen(alice, true);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, alice));
        boundCompliance.sendTicket(id, bobOnB, "");

        vm.warp(boundCompliance.ticketOf(id).validUntil);
        vm.prank(charlie);
        boundCompliance.cancelTickets(_ids(id));

        _assertStatus(id, ITickets.TicketStatus.Cancelled);
        assertEq(ledger.pendingInOf(address(bobIdentity)), 0, "nothing kept for Bob");
        assertEq(ledger.pendingOutOf(address(aliceIdentity)), 0, "nothing kept against Alice");
        assertEq(token.balanceOf(alice), MINTED - ALICE_ON_A, "nothing burned");
    }

    /// @notice Close by hand reads only an away chain whose receipt bridge a human closed. A home wallet's move
    ///         waiting for approval reads home, which has no receipt bridge, so a reading whose clock claims its valid
    ///         until passed cancels nothing, and the approver still answers it.
    function test_closeByHand_reverts_when_theTicketIsAHomeWalletsMoveWaitingForApproval() public {
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        bytes32 homeChainKey = keccak256(InteroperableAddress.formatEvmV1(block.chainid));
        ITickets.AwayChainReading memory readingPastItsValidUntil = _readingAt(boundCompliance.ticketOf(id).validUntil);

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ReceiptBridgeNotRemoved.selector, homeChainKey));
        boundCompliance.closeByHand(id, bobOnB, readingPastItsValidUntil);

        _assertStatus(id, ITickets.TicketStatus.WaitingForApproval);
        _approve(id, MOVED);
        _assertStatus(id, ITickets.TicketStatus.Open);
    }

    /// @notice The same for a home wallet's move the approver opened and nobody sent: close by hand refuses it, and
    ///         the first send still burns the tokens onto hold and sends the move out.
    function test_closeByHand_reverts_when_theTicketIsAHomeWalletsApprovedMoveNeverSent() public {
        vm.prank(alice);
        bytes32 id = boundCompliance.askToMove(aliceHome, bobOnB, MOVED, MOVED, "", _salt());
        _approve(id, MOVED);
        bytes32 homeChainKey = keccak256(InteroperableAddress.formatEvmV1(block.chainid));
        ITickets.AwayChainReading memory readingPastItsValidUntil = _readingAt(boundCompliance.ticketOf(id).validUntil);

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ReceiptBridgeNotRemoved.selector, homeChainKey));
        boundCompliance.closeByHand(id, bobOnB, readingPastItsValidUntil);

        _assertStatus(id, ITickets.TicketStatus.Open);
        boundCompliance.sendTicket(id, bobOnB, "");
        _assertStatus(id, ITickets.TicketStatus.OnHold);
        assertEq(token.onHoldOf(id), MOVED, "the first send burned the move onto hold");
    }

    /// @notice A ticket waiting for approval reserves its maximum on the away wallet. A bring home asked meanwhile
    ///         is bounded by what is free, so it is refused for even one token; once approved, the ticket executes
    ///         the whole amount and no bring home ever burns those tokens.
    function test_bringHome_reverts_when_aTicketWaitingForApprovalReservedTheTokens() public {
        bytes32 id = _requestTicket(address(aliceIdentity), aliceOnA, bobOnA, ALICE_ON_A, ALICE_ON_A);
        _assertStatus(id, ITickets.TicketStatus.WaitingForApproval);

        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.RequestAboveBalance.selector, aliceOnA, 0, 1));
        boundCompliance.bringHome(aliceOnA, 1, alice, _salt());

        _approve(id, ALICE_ON_A);
        boundCompliance.sendTicket(id, bobOnA, "");
        _aSendsTheTicketsReceipt(id, bobOnA, ALICE_ON_A);

        _assertStatus(id, ITickets.TicketStatus.Done);
        assertEq(token.awayBalanceOf(bobOnA), ALICE_ON_A, "the ticket moved everything");
        assertEq(token.awayBalanceOf(aliceOnA), 0);
        assertEq(token.balanceOf(alice), MINTED - ALICE_ON_A, "no bring home burned any of it");
        assertFalse(boundCompliance.isAwayChainBlocked(polygon));
    }

    function _approve(bytes32 id, uint256 amountMax) private {
        vm.prank(approver);
        module.approveTicket(address(boundCompliance), id, amountMax);
        module.finalize(address(boundCompliance), id);
    }

    /// @dev A read of a final block whose clock is `awayClockTime`, with no receipt and no ticket copy stored.
    function _readingAt(uint64 awayClockTime) private view returns (ITickets.AwayChainReading memory reading) {
        reading.blockNumber = uint64(block.number);
        reading.awayClockTime = awayClockTime;
    }

}
