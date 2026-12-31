// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.30;

import { StdInvariant } from "@forge-std/StdInvariant.sol";
import { console } from "@forge-std/console.sol";
import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { IComplianceLedger } from "contracts/compliance/modular/IComplianceLedger.sol";
import { ITickets } from "contracts/compliance/modular/ITickets.sol";
import { MessageTypesLib } from "contracts/libraries/MessageTypesLib.sol";
import { WalletKeyLib } from "contracts/libraries/WalletKeyLib.sol";

import { InteropSuiteTest } from "test/integration/helpers/InteropSuiteTest.sol";
import { ERC7786GatewayMock } from "test/integration/mocks/ERC7786GatewayMock.sol";
import { SatelliteLiteMock } from "test/integration/mocks/SatelliteLiteMock.sol";

/// @title HostileAwayTokenInvariants
/// @notice Stateful check of home with two away chains, one of them hostile. Polygon's away token follows every rule of
///  `docs/satellite-lite.md`. Optimism's follows them too when a step asks it to, and lies whenever another step wants:
///  its peer sends home any receipt it likes, before, after and instead of the honest one.
///
/// Three identities, each with a home wallet and one wallet on each away chain, move among all of them, bring tokens
/// home, ask for receipts and cancel, while messages are lost or late and the operator closes requests by hand on
/// either chain. The agent unblocks Optimism between lies, so one refused lie does not end the attack.
///
/// The lies are receipts:
///   - for an id home never made, a first half or a second, now and then under Polygon's name
///   - for a ticket of Polygon's
///   - with another amount, wallet or block than the ticket's, or with badly formed wallets
///   - that answer one ticket twice, differently, or answer it after it was cancelled or closed by hand
///   - for a ticket that is asked only later
///   - that say still open, with a made up valid until
/// The hostile chain also lies in what the operator reads when it closes by hand.
///
/// A block of Optimism and a close by hand are legitimate ends of a lie, and tokens held on Optimism are its away
/// token's to lose. What must stay true whatever Optimism says:
///
///   HA-1  the supply is what was minted less what was burned: no lie makes a token, and none destroys one
///   HA-2  what every identity owns adds up to the supply
///   HA-3  Polygon is never blocked and the token is never stopped
///   HA-4  each Polygon wallet's away balance is what its away token holds for it, plus what is in flight, and carries
///         no uncounted credit
///   HA-5  no message from Polygon ever reverts
///   HA-6  the supply is all somewhere: in the home wallets, the identity contracts, the away wallets or on hold
///
/// At the end of each run a fresh move on Polygon still goes through.
contract HostileAwayTokenInvariants is StdInvariant, InteropSuiteTest {

    uint256 internal constant ACTORS = 3;
    uint256 internal constant WALLETS_PER_ACTOR = 3;
    uint256 internal constant MINTED_TO_EACH = 1000;
    uint256 internal constant STARTING_AWAY_BALANCE = 300;
    uint256 internal constant MAX_AMOUNT = 400;
    uint256 internal constant LAST_MOVE_AMOUNT = 10;

    /// @dev What the hostile away token lies about.
    enum Lie {
        AnIdHomeNeverMade,
        ASecondHalfHomeNeverMade,
        ATicketAskedOnlyLater,
        AnotherChainsTicket,
        AnotherAmount,
        AnotherWallet,
        AnotherBlock,
        AnAnswerWithoutTheMove,
        ABadlyFormedWallet,
        AStillOpenAnswer
    }

    /// @dev A request home may know: the wallets it names, read off nothing home keeps.
    struct Request {
        bytes32 ticketId;
        bytes from;
        bytes to;
        bool aBringHome;
    }

    /// @dev A request the hostile token answered before it was asked. Kept until its owner asks it.
    struct RequestToAsk {
        bool exists;
        uint256 sender;
        bytes from;
        bytes to;
        uint256 amountMax;
        bytes32 salt;
    }

    address[] internal actors;
    IIdentity[] internal identities;
    bytes[] internal polygonWallets;
    bytes[] internal optimismWallets;
    /// @dev A wallet on Optimism and one on Polygon that no identity ever linked.
    bytes internal strangerOnOptimism;
    bytes internal strangerOnPolygon;

    ERC7786GatewayMock internal polygonBridge;
    ERC7786GatewayMock internal optimismBridge;
    SatelliteLiteMock internal honestToken;
    SatelliteLiteMock internal hostileToken;
    IComplianceLedger internal ledger;

    Request[] internal requests;
    RequestToAsk internal requestToAsk;

    uint256 internal minted;
    uint256 internal burned;
    uint256 public revertedHonestDeliveries;
    bytes public lastRevertReason;

    /// @dev What the steps came to, so a summary shows that they do not all get refused.
    mapping(Lie lie => uint256 count) public liesTold;
    mapping(Lie lie => uint256 count) public liesThatBlockedOptimism;
    mapping(Lie lie => uint256 count) public liesThatChangedATicket;
    uint256 public closedByHandOnPolygon;
    uint256 public closedByHandOnOptimism;
    uint256 public closedByHandOnALyingRead;
    uint256 public holdsCancelled;
    uint256 public holdsTakenByTheirAsk;

    function setUp() public override {
        super.setUp();
        ledger = IComplianceLedger(address(boundCompliance));
        (polygonBridge, honestToken) = _openAwayChain(POLYGON, polygon);
        (optimismBridge, hostileToken) = _openAwayChain(OPTIMISM, optimism);

        actors = [alice, bob, charlie];
        identities = [aliceIdentity, bobIdentity, charlieIdentity];
        for (uint256 i = 0; i < ACTORS; i++) {
            Account memory onPolygon = makeAccount(string.concat("polygon wallet ", vm.toString(i)));
            Account memory onOptimism = makeAccount(string.concat("optimism wallet ", vm.toString(i)));
            polygonWallets.push(_linkSatelliteWallet(identities[i], POLYGON, onPolygon));
            optimismWallets.push(_linkSatelliteWallet(identities[i], OPTIMISM, onOptimism));
        }
        strangerOnPolygon = InteroperableAddress.formatEvmV1(POLYGON, makeAddr("stranger on polygon"));
        strangerOnOptimism = InteroperableAddress.formatEvmV1(OPTIMISM, makeAddr("stranger on optimism"));

        vm.startPrank(agent);
        for (uint256 i = 0; i < ACTORS; i++) {
            token.mint(actors[i], MINTED_TO_EACH);
        }
        token.unpause();
        vm.stopPrank();
        minted = ACTORS * MINTED_TO_EACH;

        // Every away wallet starts funded by a real move out, minted and landed.
        for (uint256 i = 0; i < ACTORS; i++) {
            _ask(i, _homeWalletOf(i), polygonWallets[i], STARTING_AWAY_BALANCE, STARTING_AWAY_BALANCE);
            _ask(i, _homeWalletOf(i), optimismWallets[i], STARTING_AWAY_BALANCE, STARTING_AWAY_BALANCE);
        }
        _letEverythingArrive(polygonBridge);
        _letEverythingArrive(optimismBridge);

        targetContract(address(this));
        targetSelector(FuzzSelector({ addr: address(this), selectors: _targetSelectors() }));
    }

    /// @dev The lie is listed several times: it is what the suite is about, and the fuzzer picks among the entries.
    function _targetSelectors() private pure returns (bytes4[] memory selectors) {
        selectors = new bytes4[](21);
        selectors[0] = this.mint.selector;
        selectors[1] = this.burn.selector;
        selectors[2] = this.transfer.selector;
        selectors[3] = this.askToMove.selector;
        selectors[4] = this.askToMove.selector;
        selectors[5] = this.bringHome.selector;
        selectors[6] = this.awayTokenExecutes.selector;
        selectors[7] = this.awayTokenExecutes.selector;
        selectors[8] = this.relay.selector;
        selectors[9] = this.everythingArrives.selector;
        selectors[10] = this.drop.selector;
        selectors[11] = this.letTimePass.selector;
        selectors[12] = this.askForTheReceiptOrCancel.selector;
        selectors[13] = this.sendSecondHalfAgain.selector;
        selectors[14] = this.cancelAHold.selector;
        selectors[15] = this.closeByHand.selector;
        selectors[16] = this.unblockOptimism.selector;
        selectors[17] = this.askWhatWasAnsweredAlready.selector;
        selectors[18] = this.theHostileTokenLies.selector;
        selectors[19] = this.theHostileTokenLies.selector;
        selectors[20] = this.settleAWaitingReceipt.selector;
    }

    /* ----- Honest steps ----- */

    function mint(uint256 actorSeed, uint256 amount) external {
        amount = bound(amount, 1, MAX_AMOUNT);
        vm.prank(agent);
        token.mint(actors[actorSeed % ACTORS], amount);
        minted += amount;
    }

    function burn(uint256 actorSeed, uint256 amount) external {
        address holder = actors[actorSeed % ACTORS];
        amount = bound(amount, 0, token.balanceOf(holder));
        vm.prank(agent);
        token.burn(holder, amount);
        burned += amount;
    }

    function transfer(uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        address from = actors[fromSeed % ACTORS];
        amount = bound(amount, 0, token.balanceOf(from));
        vm.prank(from);
        token.transfer(actors[toSeed % ACTORS], amount);
    }

    /// @notice An identity asks to move from any of its wallets to any wallet of any identity.
    function askToMove(uint256 senderSeed, uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        uint256 sender = senderSeed % ACTORS;
        bytes memory from = _walletOf(sender, fromSeed);
        amount = bound(amount, 1, _atLeastOne(_freeOf(from)));
        bool fromHome = fromSeed % WALLETS_PER_ACTOR == 0;
        uint256 amountMin = 1;
        if (fromHome) amountMin = amount;
        _ask(sender, from, _anyLinkedWallet(toSeed), amountMin, amount);
    }

    /// @notice An agent brings tokens of an away wallet home to the same identity.
    function bringHome(uint256 actorSeed, bool onOptimism, uint256 amount) external {
        uint256 actor = actorSeed % ACTORS;
        bytes memory awayWallet = polygonWallets[actor];
        if (onOptimism) awayWallet = optimismWallets[actor];
        amount = bound(amount, 1, _atLeastOne(_freeOf(awayWallet)));
        vm.prank(agent);
        try boundCompliance.bringHome(awayWallet, amount, actors[actor], _salt()) returns (bytes32 ticketId) {
            requests.push(Request({ ticketId: ticketId, from: awayWallet, to: _homeWalletOf(actor), aBringHome: true }));
        } catch { }
    }

    /// @notice The sender executes a ticket one of the away tokens holds, for an amount inside its range.
    function awayTokenExecutes(uint256 requestSeed, uint256 amountSeed) external {
        (bool found, Request memory request, SatelliteLiteMock awayToken) = _aTicketHeldUnanswered(requestSeed);
        if (!found) return;
        MessageTypesLib.TicketMessage memory heldCopy = awayToken.ticketOf(request.ticketId);
        uint256 amount = bound(amountSeed, heldCopy.amountMin, heldCopy.amountMax);
        (, address executor) = InteroperableAddress.parseEvmV1(request.from);
        vm.prank(executor);
        try awayToken.execute(request.ticketId, amount) { } catch { }
    }

    /// @notice One message not delivered yet arrives, in any order.
    function relay(bool onOptimism, uint256 indexSeed) external {
        ERC7786GatewayMock bridge = _bridge(onOptimism);
        (bool found, uint256 index) = _anUndeliveredMessage(bridge, indexSeed);
        if (found) _deliver(bridge, index);
    }

    /// @notice Every message of one chain arrives, those they cause included.
    function everythingArrives(bool onOptimism) external {
        _letEverythingArrive(_bridge(onOptimism));
    }

    /// @notice The transport loses a message.
    function drop(bool onOptimism, uint256 indexSeed) external {
        ERC7786GatewayMock bridge = _bridge(onOptimism);
        (bool found, uint256 index) = _anUndeliveredMessage(bridge, indexSeed);
        if (found) bridge.drop(index);
    }

    function letTimePass(uint256 duration) external {
        vm.warp(block.timestamp + bound(duration, 1 minutes, 2 * OPTIMISM_WINDOW));
    }

    /// @notice Anyone asks for the receipt of an open ticket, or cancels it once an ask went unanswered.
    function askForTheReceiptOrCancel(uint256 requestSeed, bool cancel) external {
        Request memory request = _anyRequest(requestSeed);
        if (cancel) {
            bytes32[] memory ids = new bytes32[](1);
            ids[0] = request.ticketId;
            try boundCompliance.cancelTickets(ids) { } catch { }
            return;
        }
        try boundCompliance.sendTicket(request.ticketId, request.to, "") { } catch { }
    }

    /// @notice Anyone sends a second half again, or a new one when the last one died.
    function sendSecondHalfAgain(uint256 requestSeed) external {
        _sendSecondHalf(_anyRequest(requestSeed));
    }

    /// @notice Anyone cancels money on hold that no ticket explains, once home stopped waiting for its ask.
    function cancelAHold(uint256 requestSeed) external {
        (bool found, Request memory request) = _aHoldWithoutTicket(requestSeed);
        if (!found) return;
        uint64 stopWaitingAt = boundCompliance.ticketOf(request.ticketId).stopWaitingAt;
        if (block.timestamp < stopWaitingAt) vm.warp(stopWaitingAt);
        try boundCompliance.cancelHold(request.ticketId) {
            holdsCancelled++;
        } catch { }
        _sendSecondHalf(request);
    }

    /// @notice The operator closes a request by hand: the chain of its latest half is closed, read once its clock is
    ///  past what the close needs, and opened again. Polygon's state is read as it is; Optimism's may be a lie.
    function closeByHand(uint256 requestSeed, bool aLyingRead, uint256 amountSeed) external {
        (bool found, Request memory request) = _aRequestNotEnded(requestSeed);
        if (!found) return;
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(request.ticketId);
        bytes32 chainKey = _chainOfTheLatestHalf(ticket);
        bool onOptimism = chainKey == optimism;
        if (!onOptimism && chainKey != polygon) return;
        uint256 chainId = POLYGON;
        if (onOptimism) chainId = OPTIMISM;

        uint256 closableAt = _closableAt(ticket);
        if (block.timestamp < closableAt) vm.warp(closableAt);
        ITickets.AwayChainReading memory reading = _readOf(request, ticket, onOptimism);
        bool lies = onOptimism && aLyingRead;
        if (lies) reading.storedReceipt = _plausibleAnswer(request, _lieAmount(request.from, amountSeed));

        _closeEvmChain(token, chainId);
        vm.prank(deployer);
        try boundCompliance.closeByHand(request.ticketId, request.to, reading) {
            if (onOptimism) closedByHandOnOptimism++;
            if (!onOptimism) closedByHandOnPolygon++;
            if (lies) closedByHandOnALyingRead++;
        } catch { }
        _openEvmChain(token, chainId, address(_bridge(onOptimism)));
    }

    /// @notice The agent trusts Optimism again, too early.
    function unblockOptimism() external {
        if (!boundCompliance.isAwayChainBlocked(optimism)) return;
        vm.prank(agent);
        boundCompliance.unblockAwayChain(optimism);
    }

    /// @notice The owner of the request the hostile token answered early asks it: the ask takes the money on hold.
    function askWhatWasAnsweredAlready() external {
        if (!requestToAsk.exists) return;
        RequestToAsk memory early = requestToAsk;
        delete requestToAsk;
        vm.prank(address(identities[early.sender]));
        try boundCompliance.askToMove(early.from, early.to, 1, early.amountMax, "", early.salt) {
            holdsTakenByTheirAsk++;
        } catch { }
    }

    /// @notice A receipt of Optimism's that waits at home is applied, or refused by the agent while its chain is blocked.
    function settleAWaitingReceipt(uint256 messageSeed) external {
        uint256 length = optimismBridge.queueLength();
        for (uint256 i = 0; i < length; i++) {
            uint256 index = (messageSeed % length + i) % length;
            (bool isAReceipt, MessageTypesLib.ReceiptMessage memory receipt) = _receiptQueuedAt(index);
            if (!isAReceipt) continue;
            bytes32 halfKey = MessageTypesLib.halfKeyOf(receipt.ticketId, receipt.half);
            if (boundCompliance.waitingReceiptOf(halfKey).bodyHash == bytes32(0)) continue;
            if (boundCompliance.isAwayChainBlocked(optimism)) {
                vm.prank(agent);
                boundCompliance.refuseWaitingReceipt(halfKey);
                return;
            }
            try boundCompliance.applyWaitingReceipt(halfKey, receipt) { } catch { }
            return;
        }
    }

    /* ----- The hostile step ----- */

    /// @notice Optimism's away token sends home a receipt for something it did not do, and it arrives at once.
    function theHostileTokenLies(uint256 lieSeed, uint256 requestSeed, uint256 walletSeed, uint256 amountSeed)
        external
    {
        Lie lie = Lie(lieSeed % (uint256(type(Lie).max) + 1));
        (bool possible, MessageTypesLib.ReceiptMessage memory receipt) =
            _lieAbout(lie, requestSeed, walletSeed, amountSeed);
        if (!possible) return;

        bool blockedBefore = boundCompliance.isAwayChainBlocked(optimism);
        bytes32 ticketBefore = _ticketHash(receipt.ticketId);
        _deliver(
            optimismBridge, _queue(optimismBridge, address(hostileToken), token, MessageTypesLib.encodeReceipt(receipt))
        );

        liesTold[lie]++;
        bool blockedNow = boundCompliance.isAwayChainBlocked(optimism);
        if (blockedNow && !blockedBefore) liesThatBlockedOptimism[lie]++;
        if (_ticketHash(receipt.ticketId) != ticketBefore) liesThatChangedATicket[lie]++;
    }

    /// @dev The receipt of one lie. Not possible while there is no request it could be about.
    function _lieAbout(Lie lie, uint256 requestSeed, uint256 walletSeed, uint256 amountSeed)
        private
        returns (bool possible, MessageTypesLib.ReceiptMessage memory receipt)
    {
        if (lie == Lie.ATicketAskedOnlyLater) {
            return (true, _answerToATicketNotAskedYet(requestSeed, walletSeed, amountSeed));
        }
        bool madeUpId = lie == Lie.AnIdHomeNeverMade || lie == Lie.ASecondHalfHomeNeverMade;
        if (madeUpId || lie == Lie.ABadlyFormedWallet) {
            receipt = _answerToAMadeUpId(requestSeed, walletSeed, amountSeed);
            if (lie == Lie.ASecondHalfHomeNeverMade) receipt.half = uint8(bound(walletSeed, 1, type(uint8).max));
            if (lie == Lie.ABadlyFormedWallet) _malform(receipt, walletSeed);
            return (true, receipt);
        }

        bytes32 chainKey = optimism;
        if (lie == Lie.AnotherChainsTicket) chainKey = polygon;
        Request memory request;
        (possible, request) = _aRequestAnsweredBy(chainKey, requestSeed);
        if (!possible) return (false, receipt);
        receipt = _plausibleAnswer(request, _lieAmount(request.from, amountSeed));
        // Only this lie says another amount: the others stay as close to the truth as they can.
        if (lie != Lie.AnotherAmount && lie != Lie.AnAnswerWithoutTheMove) receipt.amount = _expectedAmount(request);
        if (lie == Lie.AnotherWallet) _renameAWallet(receipt, walletSeed);
        if (lie == Lie.AnotherBlock) {
            receipt.askBlockHash = keccak256(abi.encode("a block home never had", walletSeed));
        }
        if (lie == Lie.AStillOpenAnswer) {
            receipt.half = 0;
            receipt.amount = 0;
            receipt.answer = MessageTypesLib.ReceiptAnswer.StillOpen;
            receipt.seenValidUntil += uint64(walletSeed % OPTIMISM_WINDOW);
        }
    }

    /// @dev The first half of a move out of an Optimism wallet that home has no record of. Its id names Optimism, as
    ///  an id of that chain does, or now and then Polygon, whose ids are not Optimism's to answer.
    function _answerToAMadeUpId(uint256 senderSeed, uint256 walletSeed, uint256 amountSeed)
        private
        returns (MessageTypesLib.ReceiptMessage memory receipt)
    {
        bytes memory from = optimismWallets[senderSeed % ACTORS];
        uint256 amount = _lieAmount(from, amountSeed);
        bytes32 chainNamedByTheId = optimism;
        if (amountSeed % 4 == 0) chainNamedByTheId = polygon;
        bytes32 madeUpId = _unknownIdOf(chainNamedByTheId, vm.toString(_salt()));
        receipt = _firstHalf(madeUpId, from, _anyWallet(walletSeed), amount);
        receipt.seenMax = amount;
        receipt.seenValidUntil = uint64(block.timestamp);
        requests.push(Request({ ticketId: madeUpId, from: from, to: receipt.to, aBringHome: false }));
    }

    /// @dev The first half of a request its owner makes only later: the id is the one home will give it.
    function _answerToATicketNotAskedYet(uint256 senderSeed, uint256 walletSeed, uint256 amountSeed)
        private
        returns (MessageTypesLib.ReceiptMessage memory receipt)
    {
        uint256 sender = senderSeed % ACTORS;
        bytes memory from = optimismWallets[sender];
        bytes memory to = _anyLinkedWallet(walletSeed);
        uint256 amount = _lieAmount(from, amountSeed);
        bytes32 salt = _salt();
        bytes32 ticketId = _ticketId(from, to, "", 1, amount, salt);
        receipt = _firstHalf(ticketId, from, to, amount);
        receipt.seenMax = amount;
        receipt.seenValidUntil = uint64(block.timestamp);
        requests.push(Request({ ticketId: ticketId, from: from, to: to, aBringHome: false }));
        requestToAsk = RequestToAsk({ exists: true, sender: sender, from: from, to: to, amountMax: amount, salt: salt });
    }

    /// @dev The answer an away token would give for the latest half of `request`, for `amount`: right in everything but
    ///  that the tokens never moved.
    function _plausibleAnswer(Request memory request, uint256 amount)
        private
        view
        returns (MessageTypesLib.ReceiptMessage memory receipt)
    {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(request.ticketId);
        if (ticket.half == 0) return _receipt(request.ticketId, request.from, request.to, amount);
        receipt.ticketId = request.ticketId;
        receipt.half = ticket.half;
        receipt.amount = amount;
        receipt.answer = MessageTypesLib.ReceiptAnswer.Executed;
        if (request.aBringHome && ticket.status == ITickets.TicketStatus.Open) {
            receipt.from = request.from;
            return receipt;
        }
        receipt.to = _walletOfTheLatestHalf(request, ticket);
    }

    function _firstHalf(bytes32 ticketId, bytes memory from, bytes memory to, uint256 amount)
        private
        pure
        returns (MessageTypesLib.ReceiptMessage memory receipt)
    {
        receipt.ticketId = ticketId;
        receipt.from = from;
        receipt.to = to;
        receipt.amount = amount;
        receipt.answer = MessageTypesLib.ReceiptAnswer.Executed;
    }

    /// @dev Names another wallet in the side of the receipt that names one.
    function _renameAWallet(MessageTypesLib.ReceiptMessage memory receipt, uint256 walletSeed) private view {
        bool renameTheReceiver = receipt.from.length == 0 || walletSeed % 2 == 0;
        if (renameTheReceiver) receipt.to = _anyWallet(walletSeed);
        if (!renameTheReceiver) receipt.from = _anyWallet(walletSeed);
    }

    /// @dev Cuts a wallet short, empties it, or replaces it by bytes that are no envelope.
    function _malform(MessageTypesLib.ReceiptMessage memory receipt, uint256 seed) private pure {
        bytes memory malformed;
        if (seed % 3 == 1) malformed = abi.encodePacked(seed);
        if (seed % 3 == 2) {
            bytes memory whole = receipt.to;
            malformed = new bytes(whole.length - 1);
            for (uint256 i = 0; i < malformed.length; i++) {
                malformed[i] = whole[i];
            }
        }
        bool theSender = (seed / 3) % 2 == 0;
        if (theSender) receipt.from = malformed;
        if (!theSender) receipt.to = malformed;
    }

    /// @dev From one token up to twice what home counts for `from`, so some lies are covered and some are not.
    function _lieAmount(bytes memory from, uint256 amountSeed) private view returns (uint256) {
        return bound(amountSeed, 1, 2 * token.awayBalanceOf(from) + 1);
    }

    /// @dev What an honest answer to the latest half would say: the whole amount.
    function _expectedAmount(Request memory request) private view returns (uint256) {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(request.ticketId);
        if (ticket.moved != 0) return ticket.moved;
        return ticket.amountMax;
    }

    /* ----- Invariants ----- */

    function invariant_HA1_noLieMakesOrDestroysTokens() public view {
        assertEq(token.totalSupply(), minted - burned, "HA-1 the supply moved without a mint or a burn");
    }

    function invariant_HA2_whatEveryIdentityOwnsIsTheSupply() public view {
        uint256 owned;
        for (uint256 i = 0; i < ACTORS; i++) {
            owned += ledger.positionOf(address(identities[i]));
        }
        assertEq(owned, token.totalSupply(), "HA-2 the positions do not add up to the supply");
    }

    function invariant_HA3_theHonestChainIsNeverBlocked() public view {
        assertFalse(boundCompliance.isAwayChainBlocked(polygon), "HA-3 the honest chain is blocked");
        assertFalse(token.paused(), "HA-3 the token is stopped");
    }

    function invariant_HA4_theHonestChainsBalancesMatchItsAwayToken() public view {
        for (uint256 i = 0; i < ACTORS; i++) {
            bytes memory wallet = polygonWallets[i];
            uint256 awayTokenSide = honestToken.balanceOf(wallet) + _leftNotApplied(wallet);
            uint256 homeSide = token.awayBalanceOf(wallet) + _arrivedNotApplied(wallet);
            assertEq(awayTokenSide, homeSide, "HA-4 home and the honest away token disagree");
            assertEq(token.uncountedCreditOf(WalletKeyLib.canonicalKey(wallet)), 0, "HA-4 credit nobody explains");
        }
        assertEq(token.awayBalanceOf(strangerOnPolygon), 0, "HA-4 a wallet nobody linked holds tokens");
    }

    function invariant_HA5_noMessageFromTheHonestChainReverts() public view {
        assertEq(revertedHonestDeliveries, 0, "HA-5 an honest delivery reverted: lastRevertReason says why");
    }

    function invariant_HA6_theSupplyIsAllSomewhere() public view {
        uint256 atHome;
        uint256 away;
        for (uint256 i = 0; i < ACTORS; i++) {
            atHome += token.balanceOf(actors[i]) + token.balanceOf(address(identities[i]));
            away += token.awayBalanceOf(polygonWallets[i]) + token.awayBalanceOf(optimismWallets[i]);
        }
        uint256 onHold;
        for (uint256 i = 0; i < requests.length; i++) {
            onHold += token.onHoldOf(requests[i].ticketId);
        }
        assertEq(atHome + away + onHold, token.totalSupply(), "HA-6 some of the supply is nowhere");
    }

    function invariant_callSummary() public view {
        for (uint256 i = 0; i <= uint256(type(Lie).max); i++) {
            Lie lie = Lie(i);
            console.log("lie, told:", i, liesTold[lie]);
            console.log("  blocked, changed:", liesThatBlockedOptimism[lie], liesThatChangedATicket[lie]);
        }
        console.log("closed by hand: polygon, optimism", closedByHandOnPolygon, closedByHandOnOptimism);
        console.log("  on a lying read", closedByHandOnALyingRead);
        console.log("holds: cancelled, taken", holdsCancelled, holdsTakenByTheirAsk);
    }

    /// @notice Whatever Optimism did, Polygon still works: tokens move out to it, change hands there, and home counts
    ///  them where its away token holds them.
    function afterInvariant() external {
        vm.prank(agent);
        token.mint(alice, LAST_MOVE_AMOUNT);
        minted += LAST_MOVE_AMOUNT;
        bytes32 moveOutId = _ask(0, _homeWalletOf(0), polygonWallets[0], LAST_MOVE_AMOUNT, LAST_MOVE_AMOUNT);
        _letEverythingArrive(polygonBridge);
        _assertDone(moveOutId, "the last move out landed");

        bytes32 ticketId = _ask(0, polygonWallets[0], polygonWallets[1], LAST_MOVE_AMOUNT, LAST_MOVE_AMOUNT);
        _letEverythingArrive(polygonBridge);
        (, address executor) = InteroperableAddress.parseEvmV1(polygonWallets[0]);
        vm.prank(executor);
        honestToken.execute(ticketId, LAST_MOVE_AMOUNT);
        _letEverythingArrive(polygonBridge);
        _assertDone(ticketId, "the last move on the honest chain landed");

        invariant_HA1_noLieMakesOrDestroysTokens();
        invariant_HA2_whatEveryIdentityOwnsIsTheSupply();
        invariant_HA3_theHonestChainIsNeverBlocked();
        invariant_HA4_theHonestChainsBalancesMatchItsAwayToken();
        invariant_HA5_noMessageFromTheHonestChainReverts();
        invariant_HA6_theSupplyIsAllSomewhere();
    }

    function _assertDone(bytes32 ticketId, string memory message) private view {
        assertTrue(boundCompliance.statusOf(ticketId) == ITickets.TicketStatus.Done, message);
    }

    /* ----- What is in flight on the honest chain ----- */

    /// @dev What left `wallet` on Polygon that home has not applied: tickets executed and bring homes burned.
    function _leftNotApplied(bytes memory wallet) private view returns (uint256 left) {
        for (uint256 i = 0; i < requests.length; i++) {
            Request memory request = requests[i];
            if (keccak256(request.from) != keccak256(wallet)) continue;
            if (!request.aBringHome) left += _executedNotApplied(request.ticketId);
            if (request.aBringHome) left += _burnedNotApplied(request.ticketId);
        }
    }

    /// @dev What reached `wallet` on Polygon that home has not applied: tickets executed toward it from Polygon and
    ///  move outs minted to it, a returned one included.
    function _arrivedNotApplied(bytes memory wallet) private view returns (uint256 arrived) {
        for (uint256 i = 0; i < requests.length; i++) {
            Request memory request = requests[i];
            bool towardTheWallet = keccak256(request.to) == keccak256(wallet);
            if (towardTheWallet && !request.aBringHome) arrived += _executedNotApplied(request.ticketId);
            arrived += _mintedNotApplied(request.ticketId, wallet);
        }
    }

    /// @dev Zero for a ticket whose sender is not on Polygon: its away token never held it.
    function _executedNotApplied(bytes32 ticketId) private view returns (uint256) {
        ITickets.TicketStatus status = boundCompliance.ticketOf(ticketId).status;
        bool applied = status == ITickets.TicketStatus.OnHold || status == ITickets.TicketStatus.Done;
        if (applied) return 0;
        return honestToken.storedReceipt(uint8(MessageTypesLib.Message.TICKET), ticketId).amount;
    }

    function _burnedNotApplied(bytes32 ticketId) private view returns (uint256 burnedThere) {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(ticketId);
        if (ticket.status != ITickets.TicketStatus.Open) return 0;
        for (uint8 half = 1; half <= ticket.half; half++) {
            bytes32 halfKey = MessageTypesLib.halfKeyOf(ticketId, half);
            burnedThere += honestToken.storedReceipt(uint8(MessageTypesLib.Message.BRING_HOME), halfKey).amount;
        }
    }

    function _mintedNotApplied(bytes32 ticketId, bytes memory wallet) private view returns (uint256 mintedThere) {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(ticketId);
        if (ticket.status != ITickets.TicketStatus.OnHold) return 0;
        for (uint8 half = 1; half <= ticket.half; half++) {
            bytes32 halfKey = MessageTypesLib.halfKeyOf(ticketId, half);
            MessageTypesLib.ReceiptMessage memory receipt =
                honestToken.storedReceipt(uint8(MessageTypesLib.Message.MOVE_OUT), halfKey);
            if (keccak256(receipt.to) == keccak256(wallet)) mintedThere += receipt.amount;
        }
    }

    /* ----- Internal: steps ----- */

    /// @dev Opens an away chain whose away token is a {SatelliteLiteMock}, registered as the token's peer there.
    function _openAwayChain(uint256 chainId, bytes32 chainKey)
        private
        returns (ERC7786GatewayMock bridge, SatelliteLiteMock awayToken)
    {
        bridge = _newReceiptBridge(chainId);
        awayToken = new SatelliteLiteMock(chainId, address(token), bridge, bridge);
        vm.prank(deployer);
        token.setPeer(chainKey, InteroperableAddress.formatEvmV1(chainId, address(awayToken)), false);
        _openEvmChain(token, chainId, address(bridge));
    }

    /// @return ticketId the id of the ask, zero when home refused it
    function _ask(uint256 sender, bytes memory from, bytes memory to, uint256 amountMin, uint256 amountMax)
        private
        returns (bytes32 ticketId)
    {
        address requester = address(identities[sender]);
        if (keccak256(from) == keccak256(_homeWalletOf(sender))) requester = actors[sender];
        bytes32 salt = _salt();
        vm.prank(requester);
        try boundCompliance.askToMove(from, to, amountMin, amountMax, "", salt) returns (bytes32 askedId) {
            requests.push(Request({ ticketId: askedId, from: from, to: to, aBringHome: false }));
            return askedId;
        } catch { }
    }

    function _sendSecondHalf(Request memory request) private {
        ITickets.Ticket memory ticket = boundCompliance.ticketOf(request.ticketId);
        try boundCompliance.sendSecondHalf(request.ticketId, _walletOfTheLatestHalf(request, ticket)) { } catch { }
    }

    /// @dev Delivers a queue entry. One from Polygon that reverts is recorded; Optimism's may do what it likes.
    /// @return delivered whether the delivery went through
    function _deliver(ERC7786GatewayMock bridge, uint256 index) private returns (bool delivered) {
        try bridge.relay(index) {
            delivered = true;
        } catch (bytes memory reason) {
            if (bridge != polygonBridge) return false;
            revertedHonestDeliveries++;
            lastRevertReason = reason;
        }
    }

    function _letEverythingArrive(ERC7786GatewayMock bridge) private {
        for (uint256 i = 0; i < bridge.queueLength(); i++) {
            if (_isUndelivered(bridge, i)) _deliver(bridge, i);
        }
    }

    /// @dev What a read of the closed chain finds for the latest half: its clock, the copy of the ticket held and the
    ///  receipt stored for that half.
    function _readOf(Request memory request, ITickets.Ticket memory ticket, bool onOptimism)
        private
        view
        returns (ITickets.AwayChainReading memory reading)
    {
        SatelliteLiteMock awayToken = honestToken;
        if (onOptimism) awayToken = hostileToken;
        MessageTypesLib.Message answered = MessageTypesLib.Message.MOVE_OUT;
        if (ticket.half == 0) answered = MessageTypesLib.Message.TICKET;
        bool burnsThere = request.aBringHome && ticket.status == ITickets.TicketStatus.Open;
        if (burnsThere) answered = MessageTypesLib.Message.BRING_HOME;
        bytes32 halfKey = MessageTypesLib.halfKeyOf(request.ticketId, ticket.half);

        reading.blockNumber = uint64(block.number);
        reading.awayClockTime = uint64(block.timestamp);
        reading.storedTicketValidUntil = awayToken.storedTicketValidUntil(request.ticketId);
        MessageTypesLib.ReceiptMessage memory stored = awayToken.storedReceipt(uint8(answered), halfKey);
        if (stored.amount != 0) reading.storedReceipt = stored;
    }

    /// @dev When a close by hand of `ticket` can go through at the earliest.
    function _closableAt(ITickets.Ticket memory ticket) private pure returns (uint256) {
        if (!ticket.written) {
            if (ticket.stopWaitingAt > ticket.secondHalfValidUntil) return ticket.stopWaitingAt;
            return ticket.secondHalfValidUntil;
        }
        if (ticket.half != 0) return ticket.secondHalfValidUntil;
        uint64 validUntil = ticket.validUntil + _measuredTimes().reorgSlotShift;
        if (ticket.seenValidUntil > validUntil) return ticket.seenValidUntil;
        return validUntil;
    }

    /* ----- Internal: picking and reading ----- */

    function _bridge(bool onOptimism) private view returns (ERC7786GatewayMock) {
        if (onOptimism) return optimismBridge;
        return polygonBridge;
    }

    function _homeWalletOf(uint256 actor) private view returns (bytes memory) {
        return InteroperableAddress.formatEvmV1(block.chainid, actors[actor]);
    }

    /// @dev One of an actor's wallets: at home, on Polygon or on Optimism.
    function _walletOf(uint256 actor, uint256 walletSeed) private view returns (bytes memory) {
        uint256 place = walletSeed % WALLETS_PER_ACTOR;
        if (place == 0) return _homeWalletOf(actor);
        if (place == 1) return polygonWallets[actor];
        return optimismWallets[actor];
    }

    function _anyLinkedWallet(uint256 walletSeed) private view returns (bytes memory) {
        return _walletOf((walletSeed / WALLETS_PER_ACTOR) % ACTORS, walletSeed);
    }

    /// @dev Any linked wallet, or now and then one that no identity linked.
    function _anyWallet(uint256 walletSeed) private view returns (bytes memory) {
        uint256 linkedWallets = ACTORS * WALLETS_PER_ACTOR;
        uint256 index = walletSeed % (linkedWallets + 2);
        if (index == linkedWallets) return strangerOnPolygon;
        if (index == linkedWallets + 1) return strangerOnOptimism;
        return _anyLinkedWallet(index);
    }

    function _freeOf(bytes memory wallet) private view returns (uint256) {
        (uint256 chainId, address walletAddress) = InteroperableAddress.parseEvmV1(wallet);
        if (chainId == block.chainid) return token.freeBalanceOf(walletAddress);
        return token.availableOf(wallet);
    }

    /// @dev At least one, so an empty wallet still tries and is refused.
    function _atLeastOne(uint256 amount) private pure returns (uint256) {
        if (amount == 0) return 1;
        return amount;
    }

    /// @dev Never empty: `setUp` asked for the first move outs.
    function _anyRequest(uint256 requestSeed) private view returns (Request memory) {
        return requests[requestSeed % requests.length];
    }

    /// @dev The first request from `requestSeed` on, counted round, that waits for a receipt or has money on hold.
    function _aRequestNotEnded(uint256 requestSeed) private view returns (bool found, Request memory request) {
        for (uint256 i = 0; i < requests.length; i++) {
            request = _requestAt(requestSeed, i);
            ITickets.TicketStatus status = boundCompliance.ticketOf(request.ticketId).status;
            bool waits = status == ITickets.TicketStatus.Open || status == ITickets.TicketStatus.OnHold;
            if (waits) return (true, request);
        }
    }

    function _aHoldWithoutTicket(uint256 requestSeed) private view returns (bool found, Request memory request) {
        for (uint256 i = 0; i < requests.length; i++) {
            request = _requestAt(requestSeed, i);
            ITickets.Ticket memory ticket = boundCompliance.ticketOf(request.ticketId);
            if (ticket.status == ITickets.TicketStatus.OnHold && !ticket.written) return (true, request);
        }
    }

    /// @dev A request whose latest half the away token of `chainKey` answers, ended or not.
    function _aRequestAnsweredBy(bytes32 chainKey, uint256 requestSeed)
        private
        view
        returns (bool found, Request memory request)
    {
        for (uint256 i = 0; i < requests.length; i++) {
            request = _requestAt(requestSeed, i);
            ITickets.Ticket memory ticket = boundCompliance.ticketOf(request.ticketId);
            bytes32 answeringChain = ticket.fromChainKey;
            if (ticket.half != 0) answeringChain = _chainKeyOf(_walletOfTheLatestHalf(request, ticket));
            if (answeringChain == chainKey) return (true, request);
        }
    }

    function _aTicketHeldUnanswered(uint256 requestSeed)
        private
        view
        returns (bool found, Request memory request, SatelliteLiteMock awayToken)
    {
        for (uint256 i = 0; i < requests.length; i++) {
            request = _requestAt(requestSeed, i);
            awayToken = honestToken;
            if (hostileToken.known(request.ticketId)) awayToken = hostileToken;
            bool held = awayToken.known(request.ticketId);
            bool answered = awayToken.answered(uint8(MessageTypesLib.Message.TICKET), request.ticketId);
            if (held && !answered) return (true, request, awayToken);
        }
    }

    function _requestAt(uint256 requestSeed, uint256 offset) private view returns (Request memory) {
        return requests[(requestSeed % requests.length + offset) % requests.length];
    }

    function _anUndeliveredMessage(ERC7786GatewayMock bridge, uint256 indexSeed)
        private
        view
        returns (bool found, uint256 index)
    {
        uint256 length = bridge.queueLength();
        for (uint256 i = 0; i < length; i++) {
            index = (indexSeed % length + i) % length;
            if (_isUndelivered(bridge, index)) return (true, index);
        }
    }

    function _isUndelivered(ERC7786GatewayMock bridge, uint256 index) private view returns (bool) {
        ERC7786GatewayMock.QueuedMessage memory message = bridge.queuedMessage(index);
        return message.deliveries == 0 && !message.dropped;
    }

    function _receiptQueuedAt(uint256 index)
        private
        view
        returns (bool isAReceipt, MessageTypesLib.ReceiptMessage memory receipt)
    {
        (MessageTypesLib.Message messageType, bytes memory body) =
            MessageTypesLib.decode(optimismBridge.queuedMessage(index).payload);
        isAReceipt = messageType == MessageTypesLib.Message.RECEIPT;
        if (isAReceipt) receipt = MessageTypesLib.decodeReceipt(body);
    }

    /// @dev The wallet the latest half goes to: back to the sender once the money turned back, or for a bring home.
    function _walletOfTheLatestHalf(Request memory request, ITickets.Ticket memory ticket)
        private
        pure
        returns (bytes memory)
    {
        if (ticket.secondHalfToKey == ticket.fromKey) return request.from;
        return request.to;
    }

    /// @dev The chain a close by hand reads, as {ITickets-closeByHand} names it.
    function _chainOfTheLatestHalf(ITickets.Ticket memory ticket) private pure returns (bytes32) {
        bool goesToTheReceiver = ticket.status == ITickets.TicketStatus.OnHold && ticket.secondHalfToKey == ticket.toKey;
        if (goesToTheReceiver) return ticket.toChainKey;
        return ticket.fromChainKey;
    }

    function _chainKeyOf(bytes memory wallet) private pure returns (bytes32) {
        (uint256 chainId,) = InteroperableAddress.parseEvmV1(wallet);
        return _evmChainKey(chainId);
    }

    function _ticketHash(bytes32 ticketId) private view returns (bytes32) {
        return keccak256(abi.encode(boundCompliance.ticketOf(ticketId)));
    }

}
