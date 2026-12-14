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
import { IERC3643Identity, IERC3643IdentityRegistry } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { MovementKindLib } from "contracts/compliance/modular/MovementKindLib.sol";
import { IModule } from "contracts/compliance/modular/modules/IModule.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { ERC3643ErrorsLib } from "contracts/libraries/ERC3643ErrorsLib.sol";
import { ITREXRegistry } from "contracts/registry/interface/ITREXRegistry.sol";
import { Token } from "contracts/token/Token.sol";

import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { Countries } from "test/integration/helpers/Countries.sol";
import { InteropSuiteTest } from "test/integration/helpers/InteropSuiteTest.sol";
import { TokenLedgerHarness } from "test/integration/helpers/TokenLedgerHarness.sol";
import {
    DelegatedCapRuleModule,
    RecordingModule,
    RevertingAfterModule,
    RuleOnlyModule,
    SpenderOnlyModule,
    TrackerOnlyModule,
    UndeclaredRuleModule
} from "test/integration/mocks/CapabilityModules.sol";

/// @dev Pulls a holder's tokens with `transferFrom` and sends them on with a plain `transfer` in one call, so
///      both movements share one transaction and its transient storage.
contract PullThenSend {

    function pullThenSend(Token token, address holder, address recipient, uint256 amount) external {
        token.transferFrom(holder, address(this), amount);
        token.transfer(recipient, amount);
    }

}

/// @dev The point of the whole type design: a module is reached for the types it named and for no other.
///      Every test here asserts the negative as well as the positive.
///
///      A `TRACKER` is told every movement through one `afterTransfer`, so where three fixtures used to
///      declare one hook each there is now one that sorts the movement itself. The assertions are the same
///      ones: a mint must arrive as a mint, a burn as a burn, and a module of another type must hear nothing.
contract ComplianceDispatchTest is InteropSuiteTest {

    ModularCompliance internal mc;

    RecordingModule internal tracker;
    RecordingModule internal rule;

    function setUp() public override {
        super.setUp();

        mc = ModularCompliance(address(token.compliance()));

        // fund and unpause first, so the fixtures below start with clean counters
        vm.startPrank(agent);
        token.mint(alice, 1000);
        token.unpause();
        vm.stopPrank();

        tracker = RecordingModule(_deploy(address(new TrackerOnlyModule())));
        rule = RecordingModule(_deploy(address(new RuleOnlyModule())));

        vm.startPrank(deployer);
        mc.addModule(address(tracker));
        mc.addModule(address(rule));
        vm.stopPrank();
    }

    // ==== .created routing Tests ====

    /// @notice A mint arrives as a mint: no sender side, and no other counter moves.
    function test_created_Success_WhenTheTrackerIsToldAboutAMint() public {
        vm.prank(agent);
        token.mint(bob, 100);

        assertEq(tracker.mintActionCalls(), 1);
        assertEq(tracker.burnActionCalls(), 0);
        assertEq(tracker.transferActionCalls(), 0);
        assertEq(rule.totalHookCalls(), 0, "a rule is never told about a movement");
    }

    // ==== .destroyed routing Tests ====

    /// @notice A burn arrives as a burn: no recipient side, and no other counter moves.
    function test_destroyed_Success_WhenTheTrackerIsToldAboutABurn() public {
        vm.prank(agent);
        token.burn(alice, 100);

        assertEq(tracker.burnActionCalls(), 1);
        assertEq(tracker.mintActionCalls(), 0);
        assertEq(tracker.transferActionCalls(), 0);
        assertEq(rule.totalHookCalls(), 0, "a rule is never told about a movement");
    }

    // ==== .transferred routing Tests ====

    /// @notice A transfer arrives with both sides filled in, and no other counter moves.
    function test_transferred_Success_WhenTheTrackerIsToldAboutATransfer() public {
        vm.prank(alice);
        token.transfer(bob, 100);

        assertEq(tracker.transferActionCalls(), 1);
        assertEq(tracker.mintActionCalls(), 0);
        assertEq(tracker.burnActionCalls(), 0);
    }

    /// @notice Across a full mint, transfer and burn cycle the tracker is told each movement once, under the
    ///         kind it really was, and a module of another type is told none of them.
    function test_dispatch_Success_WhenDrivingEveryMovement() public {
        vm.prank(agent);
        token.mint(bob, 100);
        vm.prank(alice);
        token.transfer(bob, 100);
        vm.prank(agent);
        token.burn(alice, 100);

        assertEq(tracker.mintActionCalls(), 1);
        assertEq(tracker.transferActionCalls(), 1);
        assertEq(tracker.burnActionCalls(), 1);
        assertEq(rule.totalHookCalls(), 0);
    }

    /// @notice A forced transfer reaches the transfer hook, like a normal transfer does, and is reported as
    ///         forced: a tracker that counts the investor's own activity can leave it out.
    function test_agentTransferred_Success_WhenForcedTransfer() public {
        vm.prank(agent);
        token.forcedTransfer(alice, bob, 100);

        assertEq(tracker.transferActionCalls(), 1);
        assertEq(tracker.mintActionCalls(), 0);
        assertEq(tracker.burnActionCalls(), 0);
        assertEq(_lastKind(), MovementKindLib.FORCED_TRANSFER);
    }

    /// @notice An investor's own transfer is reported as a transfer, and the extension field is empty: nothing
    ///         fills it yet, and a module that decodes it has to see that.
    function test_transferred_Success_WhenReportingTheKindOfAPlainTransfer() public {
        vm.prank(alice);
        token.transfer(bob, 100);

        assertEq(_lastKind(), MovementKindLib.TRANSFER);
        assertEq(_lastData().length, 0);
    }

    /// @notice A burn is reported as a burn.
    function test_destroyed_Success_WhenReportingTheKindOfABurn() public {
        vm.prank(agent);
        token.burn(alice, 100);

        assertEq(_lastKind(), MovementKindLib.BURN);
    }

    /// @notice Nobody but the bound token may report an agent's movement.
    function test_agentTransferred_RevertWhen_CallerIsNotTheBoundToken() public {
        vm.expectRevert(ERC3643ErrorsLib.AddressNotATokenBoundToComplianceContract.selector);
        mc.agentTransferred(alice, bob, 100, MovementKindLib.FORCED_TRANSFER);
    }

    /// @notice An agent's movement is guarded like `transferred`: no zero wallet.
    function test_agentTransferred_RevertWhen_AWalletIsZero() public {
        vm.startPrank(address(token));
        vm.expectRevert(ERC3643ErrorsLib.ZeroAddress.selector);
        mc.agentTransferred(address(0), bob, 100, MovementKindLib.FORCED_TRANSFER);
        vm.expectRevert(ERC3643ErrorsLib.ZeroAddress.selector);
        mc.agentTransferred(alice, address(0), 100, MovementKindLib.RECOVERY);
        vm.stopPrank();
    }

    // ==== A refusing AFTER ====

    /// @notice A post-state veto is an `AFTER` module that reverts: the movement is undone with the module's own
    ///         error, the balances are untouched, and the compliance adds no error of its own.
    function test_afterTransfer_RevertWhen_AnAfterModuleRefusesThePostState() public {
        RecordingModule veto = RecordingModule(_deploy(address(new RevertingAfterModule())));
        vm.prank(deployer);
        mc.addModule(address(veto));
        veto.setAllow(false);
        uint256 aliceBalance = token.balanceOf(alice);
        uint256 bobPosition = mc.positionOf(address(bobIdentity));

        vm.prank(alice);
        vm.expectRevert(RevertingAfterModule.AfterRefused.selector);
        token.transfer(bob, 100);

        assertEq(token.balanceOf(alice), aliceBalance);
        assertEq(mc.positionOf(address(bobIdentity)), bobPosition, "the ledger move was undone with the transfer");
    }

    /// @notice An `AFTER` module is not reached at the issuance of a validation: nothing has moved yet, so
    ///         there is nothing to tell, and a veto bound there cannot block an issuance.
    function test_requestTransferValidation_Success_WhenAfterModulesAreNotTold() public {
        _openEvmChain(token, POLYGON, address(_newTrustedGateway(POLYGON)));
        bytes memory from = _fundSatelliteWallet(aliceIdentity, alice, POLYGON, makeAccount("aliceSat"), 1000);
        bytes memory to = _linkSatelliteWallet(bobIdentity, POLYGON, makeAccount("bobSat"));

        RecordingModule veto = RecordingModule(_deploy(address(new RevertingAfterModule())));
        vm.prank(deployer);
        mc.addModule(address(veto));
        veto.setAllow(false);

        vm.expectCall(address(veto), abi.encodeWithSelector(IModule.afterTransfer.selector), 0);
        _requestValidation(address(aliceIdentity), from, to, 10, 100);
    }

    function _lastKind() private view returns (uint8 kind) {
        (,,,,,,, kind,,,) = tracker.lastContext();
    }

    function _lastData() private view returns (bytes memory data) {
        (,,,,,,,,,, data) = tracker.lastContext();
    }

    function _lastSpender() private view returns (bytes memory spender) {
        (,,,,,,,,, spender,) = tracker.lastContext();
    }

    /// @notice A recovery reaches the transfer hook too. It moves the balance outside `_update`, so without an
    ///         explicit notification modules would keep crediting the lost wallet, and the lost wallet is
    ///         removed from the identity registry, so nothing could fix it afterwards.
    function test_agentTransferred_Success_WhenRecoveringAWallet() public {
        uint256 aliceBalance = token.balanceOf(alice);

        // Both wallets resolve to the same identity during the hook, which is what keeps a recovery from
        // corrupting the position: see TokenRecovery.t.sol for the regression this protects.
        IModule.TransferContext memory expected = IModule.TransferContext({
            compliance: address(mc),
            fromIdentity: address(aliceIdentity),
            toIdentity: address(aliceIdentity),
            fromWallet: bytes32(uint256(uint160(alice))),
            toWallet: bytes32(uint256(uint160(another))),
            amountMin: aliceBalance,
            amountMax: aliceBalance,
            kind: MovementKindLib.RECOVERY,
            isIssuance: false,
            spender: "",
            data: ""
        });
        vm.expectCall(address(tracker), abi.encodeCall(IModule.afterTransfer, (expected)), 1);
        vm.prank(agent);
        token.recoveryAddress(alice, another, address(aliceIdentity));

        assertEq(tracker.transferActionCalls(), 1);
        assertEq(tracker.mintActionCalls(), 0);
        assertEq(tracker.burnActionCalls(), 0);
    }

    /// @notice The tracker is genuinely invoked with the movement, not merely counted.
    function test_created_Success_WhenExpectingTheCallOnTheTracker() public {
        // A mint has no sender, so the from side of the context is zero throughout.
        IModule.TransferContext memory expected = IModule.TransferContext({
            compliance: address(mc),
            fromIdentity: address(0),
            toIdentity: address(bobIdentity),
            fromWallet: bytes32(0),
            toWallet: bytes32(uint256(uint160(bob))),
            amountMin: 100,
            amountMax: 100,
            kind: MovementKindLib.MINT,
            isIssuance: false,
            spender: "",
            data: ""
        });
        vm.expectCall(address(tracker), abi.encodeCall(IModule.afterTransfer, (expected)), 1);
        vm.prank(agent);
        token.mint(bob, 100);

        assertEq(tracker.lastAmount(), 100);
    }

    // ==== .canTransfer routing Tests ====

    /// @notice A recipient with no identity never reaches the rules: the token refuses it first, even with the
    ///         eligibility checks disabled, since disabling them skips the claims and not the identity.
    function test_transfer_RevertWhen_TheRecipientHasNoIdentity_EvenWithChecksDisabled() public {
        vm.prank(deployer);
        ITREXRegistry(address(token.identityRegistry())).disableEligibilityChecks();
        address unregistered = makeAddr("walletWithNoIdentity");

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, unregistered));
        token.transfer(unregistered, 1);
    }

    /// @notice A sender the registry no longer attributes, as after its storage was swapped, is refused while a
    ///         rule is bound: it would otherwise read as a mint and escape every rule about leaving.
    function test_canTransfer_Success_WhenTheSenderResolvesToNoIdentity() public {
        vm.mockCall(
            address(token.identityRegistry()),
            abi.encodeWithSignature("identity(address)", alice),
            abi.encode(address(0))
        );

        assertFalse(mc.canTransfer(alice, bob, 1), "an unattributable sender is refused");
    }

    /// @notice A rejecting module that declared the check blocks the transfer.
    function test_canTransfer_Success_WhenDeclaringModuleRejects() public {
        RuleOnlyModule checker = RuleOnlyModule(_deploy(address(new RuleOnlyModule())));
        vm.prank(deployer);
        mc.addModule(address(checker));

        assertTrue(mc.canTransfer(alice, bob, 100));

        checker.setAllow(false);
        assertFalse(mc.canTransfer(alice, bob, 100));
    }

    /// @notice A module that refuses but never named itself a rule is not consulted at all.
    function test_canTransfer_Success_WhenRejectingModuleDidNotDeclareTheCheck() public {
        UndeclaredRuleModule liar = UndeclaredRuleModule(_deploy(address(new UndeclaredRuleModule())));
        vm.prank(deployer);
        mc.addModule(address(liar));

        // its allowedAmount returns 0, but it never named itself a RULE
        assertTrue(mc.canTransfer(alice, bob, 100));

        vm.prank(alice);
        token.transfer(bob, 100);

        // the hook it did declare still fires on a mint
        vm.prank(agent);
        token.mint(bob, 100);
        assertEq(liar.mintActionCalls(), 1);
    }

    // ==== .canSpenderCall routing Tests ====

    /// @notice With no spender-aware module bound, nothing objects.
    function test_canSpenderCall_Success_WhenNoModuleDeclaresTheSpenderCheck() public {
        vm.prank(address(token));
        assertTrue(mc.canSpenderCall(charlie, alice, bob, 100));
    }

    /// @notice Only the bound token asks, since the spender it names is kept for the transfer that follows.
    function test_canSpenderCall_RevertWhen_CallerIsNotTheToken() public {
        vm.prank(charlie);
        vm.expectRevert(ERC3643ErrorsLib.AddressNotATokenBoundToComplianceContract.selector);
        mc.canSpenderCall(charlie, alice, bob, 100);
    }

    /// @notice A bound spender module decides the answer.
    function test_canSpenderCall_Success_WhenDeclaringModuleRejects() public {
        SpenderOnlyModule spenderCheck = SpenderOnlyModule(_deploy(address(new SpenderOnlyModule())));
        vm.prank(deployer);
        mc.addModule(address(spenderCheck));

        vm.prank(address(token));
        assertTrue(mc.canSpenderCall(charlie, alice, bob, 100));

        spenderCheck.setAllow(false);
        vm.prank(address(token));
        assertFalse(mc.canSpenderCall(charlie, alice, bob, 100));
    }

    /// @notice The spender check leaves the transfer path untouched.
    function test_canSpenderCall_Success_WhenTransferCheckIsUnaffected() public {
        SpenderOnlyModule spenderCheck = SpenderOnlyModule(_deploy(address(new SpenderOnlyModule())));
        vm.prank(deployer);
        mc.addModule(address(spenderCheck));
        spenderCheck.setAllow(false);

        assertTrue(mc.canTransfer(alice, bob, 100));
        vm.prank(alice);
        token.transfer(bob, 100);
    }

    /// @notice The trackers are told who called `transferFrom`, and a direct transfer in a later transaction
    ///         carries no spender.
    function test_transferFrom_Success_WhenTrackersSeeTheSpender() public {
        vm.prank(alice);
        token.approve(charlie, 100);

        vm.prank(charlie);
        token.transferFrom(alice, bob, 100);
        assertEq(_lastSpender(), InteroperableAddress.formatEvmV1(block.chainid, charlie));

        vm.prank(alice);
        token.transfer(bob, 100);
        assertEq(_lastSpender(), "");
    }

    /// @notice A plain transfer right after a `transferFrom` in the same transaction carries no spender: the
    ///         compliance forgets it once the `transferFrom` is recorded. Each call a test makes is its own
    ///         transaction, which clears transient storage, so one contract makes both movements here.
    function test_transferFrom_Success_WhenATransferInTheSameTransactionCarriesNoSpender() public {
        PullThenSend relay = new PullThenSend();
        IIdentity relayIdentity = _deployIdentity(address(relay), "relay");
        IERC3643IdentityRegistry identityRegistry = token.identityRegistry();
        vm.prank(agent);
        identityRegistry.registerIdentity(address(relay), IERC3643Identity(address(relayIdentity)), Countries.SPAIN);
        vm.prank(alice);
        token.approve(address(relay), 100);

        relay.pullThenSend(token, alice, bob, 100);

        assertEq(_lastSpender(), "");
    }

    /// @notice A rule sees who called `transferFrom`, so it can cap delegated transfers without touching
    ///         direct ones.
    function test_transferFrom_RevertWhen_ARuleCapsDelegatedTransfers() public {
        DelegatedCapRuleModule cap = DelegatedCapRuleModule(_deploy(address(new DelegatedCapRuleModule())));
        vm.prank(deployer);
        mc.addModule(address(cap));
        cap.setAllowedAmount(50);
        vm.prank(alice);
        token.approve(charlie, 100);

        vm.prank(charlie);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643ComplianceViolation.selector, alice, bob, 100));
        token.transferFrom(alice, bob, 100);

        vm.prank(alice);
        token.transfer(bob, 100);
        assertEq(token.balanceOf(bob), 100);
    }

    // ==== .requestTransferValidation routing Tests ====

    /// @notice Issuance asks every rule for an amount, and touches no tracker: nothing has moved yet.
    function test_requestTransferValidation_Success_WhenEveryRuleIsAsked() public {
        _openEvmChain(token, POLYGON, address(_newTrustedGateway(POLYGON)));
        bytes memory from = _delegatedSatelliteWallet(100);
        bytes memory to = _linkSatelliteWallet(bobIdentity, POLYGON, makeAccount("bobOnPolygon"));

        RuleOnlyModule firstRule = RuleOnlyModule(_deploy(address(new RuleOnlyModule())));
        RuleOnlyModule secondRule = RuleOnlyModule(_deploy(address(new RuleOnlyModule())));
        vm.startPrank(deployer);
        mc.addModule(address(firstRule));
        mc.addModule(address(secondRule));
        vm.stopPrank();

        IModule.TransferContext memory expected = IModule.TransferContext({
            compliance: address(mc),
            fromIdentity: address(aliceIdentity),
            toIdentity: address(bobIdentity),
            fromWallet: keccak256(from),
            toWallet: keccak256(to),
            amountMin: 10,
            amountMax: 100,
            kind: MovementKindLib.CROSS_CHAIN,
            isIssuance: true,
            spender: "",
            data: ""
        });
        vm.expectCall(address(firstRule), abi.encodeCall(IModule.checkTransfer, (expected)), 1);
        vm.expectCall(address(secondRule), abi.encodeCall(IModule.checkTransfer, (expected)), 1);
        _requestValidation(address(aliceIdentity), from, to, 10, 100);

        assertEq(tracker.totalHookCalls(), 0, "no tracker is told: nothing moved yet");
    }

    /// @notice A rule that allows less narrows the issued range, and the trackers stay untouched.
    function test_requestTransferValidation_Success_WhenARuleNarrowsTheRange() public {
        _openEvmChain(token, POLYGON, address(_newTrustedGateway(POLYGON)));
        bytes memory from = _delegatedSatelliteWallet(100);
        bytes memory to = _linkSatelliteWallet(bobIdentity, POLYGON, makeAccount("bobOnPolygon"));

        RuleOnlyModule narrowing = RuleOnlyModule(_deploy(address(new RuleOnlyModule())));
        narrowing.setAllowedAmount(40);
        vm.prank(deployer);
        mc.addModule(address(narrowing));

        bytes32 id = _requestValidation(address(aliceIdentity), from, to, 10, 100);

        assertEq(mc.validationOf(id).amountMax, 40, "narrowed to what the rule allows");
        assertEq(tracker.totalHookCalls(), 0);
    }

    function _deploy(address implementation) private returns (address) {
        return address(new ModuleProxy(implementation, abi.encodeCall(RecordingModule.initialize, ())));
    }

    /// @dev A satellite wallet for alice holding `amount`, delegated out of the balance minted in `setUp` so the
    ///  module counters stay clean.
    function _delegatedSatelliteWallet(uint256 amount) private returns (bytes memory envelope) {
        envelope = _linkSatelliteWallet(aliceIdentity, POLYGON, makeAccount("aliceOnPolygon"));
        vm.prank(agent);
        TokenLedgerHarness(address(token)).ledgerDelegateOut(alice, envelope, amount);
    }

}
