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

import { Identity } from "@onchain-id/solidity/contracts/Identity.sol";
import { IIdentityFactory } from "@onchain-id/solidity/contracts/factory/IIdentityFactory.sol";
import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";
import { ERC3643Upgradeable } from "@openzeppelin/contracts-upgradeable/token/ERC3643/ERC3643Upgradeable.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IERC3643, IERC3643Identity } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { IComplianceLedger } from "contracts/compliance/modular/IComplianceLedger.sol";
import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";
import { Token } from "contracts/token/Token.sol";

import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

contract TokenRecoveryTest is TREXSuiteTest {

    TREXRegistry public identityRegistry;

    function setUp() public override {
        super.setUp();

        identityRegistry = TREXRegistry(address(token.identityRegistry()));

        vm.prank(agent);
        token.mint(bob, 500);

        vm.prank(agent);
        token.unpause();
    }

    // ============ recoveryAddress() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_recoveryAddress_RevertWhen_NotAgent() public {
        // Add key to bobIdentity for another address. addKey now derives the signer bytes from the
        // module, so a freshly-referenced address must be registered via the data-carrying entry point.
        bytes memory signerData = abi.encodePacked(another);
        vm.prank(bob);
        Identity(payable(address(bobIdentity))).addKeyWithData(keccak256(signerData), 1, 1, signerData, "");

        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.recoveryAddress(bob, another, address(bobIdentity));
    }

    /// @notice Should revert when wallet to recover has no balance
    function test_recoveryAddress_RevertWhen_NoBalance() public {
        // Use agent to burn all bob's tokens
        uint256 bobBalance = token.balanceOf(bob);
        vm.prank(agent);
        token.burn(bob, bobBalance);

        vm.prank(agent);
        vm.expectRevert(ErrorsLib.NoTokenToRecover.selector);
        token.recoveryAddress(bob, another, address(bobIdentity));
    }

    /// @notice Should still recover when the lost wallet was revoked: a revoked binding keeps its identity, so
    /// the lost wallet still resolves to its investor, and it is not revoked a second time.
    function test_recoveryAddress_Success_WhenLostWalletWasRevoked() public {
        // Revoke bob's local binding. Bob keeps his identity.
        vm.prank(agent);
        identityRegistry.deleteIdentity(bob);

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertTrue(identityRegistry.isLocallyRegistered(another));
        assertFalse(identityRegistry.isLocallyRegistered(bob));
    }

    /// @notice Should not register the new wallet locally when the global identity registry already binds it
    ///         to the investor: a local copy would outlive the global binding and stop following it.
    function test_recoveryAddress_Success_NewWalletOnlyGloballyRegistered_StaysGlobal() public {
        vm.mockCall(
            address(idFactory),
            abi.encodeWithSelector(
                idFactory.getIdentityIncludingRevoked.selector, InteroperableAddress.formatEvmV1(block.chainid, another)
            ),
            abi.encode(address(bobIdentity), IIdentityFactory.AccountStatus.Active)
        );
        assertTrue(identityRegistry.contains(another));
        assertFalse(identityRegistry.isLocallyRegistered(another));

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertFalse(identityRegistry.isLocallyRegistered(another));
        assertEq(address(identityRegistry.identity(another)), address(bobIdentity));
        assertFalse(identityRegistry.isLocallyRegistered(bob));
        assertEq(token.balanceOf(another), 500);
    }

    /// @notice Should recover and freeze tokens on the new wallet when wallet has frozen token
    function test_recoveryAddress_Success_WithFrozenTokens() public {
        // Add key to bobIdentity for another address. addKey now derives the signer bytes from the
        // module, so a freshly-referenced address must be registered via the data-carrying entry point.
        bytes memory signerData = abi.encodePacked(another);
        vm.prank(bob);
        Identity(payable(address(bobIdentity))).addKeyWithData(keccak256(signerData), 1, 1, signerData, "");

        // Freeze partial tokens on bob
        vm.prank(agent);
        token.freezePartialTokens(bob, 50);

        vm.prank(agent);
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertEq(token.getFrozenTokens(another), 50);
    }

    /// @notice Should revert when identity registry does not contain the lost or new wallet
    /// @notice Should update the identity registry correctly when recovery is successful
    function test_recoveryAddress_Success_WithIdentityTransfer() public {
        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertFalse(identityRegistry.isLocallyRegistered(bob));
        assertTrue(identityRegistry.isLocallyRegistered(another));
    }

    /// @notice The factory links the lost wallet to another identity than the storage does. The wallet may no
    ///         longer act, and recovery to a fresh wallet of the local identity is the way out.
    function test_recoveryAddress_Success_WhenLostWalletMismatchesTheFactory() public {
        vm.mockCall(
            address(idFactory),
            abi.encodeWithSelector(
                idFactory.getIdentityIncludingRevoked.selector, InteroperableAddress.formatEvmV1(block.chainid, bob)
            ),
            abi.encode(address(charlieIdentity), IIdentityFactory.AccountStatus.Active)
        );
        assertFalse(identityRegistry.isVerified(bob), "the mismatch already denies the wallet");

        vm.prank(agent);
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertTrue(identityRegistry.isVerified(another), "the fresh wallet may act");
        assertFalse(identityRegistry.isLocallyRegistered(bob));
        assertEq(address(identityRegistry.identity(bob)), address(bobIdentity));
        assertEq(token.balanceOf(another), 500);
    }

    /// @notice Should only remove the lost wallet from the registry when new wallet is already in it
    function test_recoveryAddress_Success_NewWalletAlreadyInRegistry() public {
        // Register another in identity registry
        vm.prank(agent);
        identityRegistry.registerIdentity(another, IERC3643Identity(address(bobIdentity)), 1);

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertFalse(identityRegistry.isLocallyRegistered(bob));
        assertTrue(identityRegistry.isLocallyRegistered(another));
    }

    /// @notice Should revert when the new wallet is already registered with an identity that differs from
    ///         investorOnchainId, instead of silently keeping the new wallet's pre-existing identity
    function test_recoveryAddress_RevertWhen_NewWalletHasDifferentIdentity() public {
        // Register another (new wallet) with a different identity than bob (lost wallet)
        vm.prank(agent);
        identityRegistry.registerIdentity(another, IERC3643Identity(address(charlieIdentity)), 1);

        // Sanity: both wallets registered, with distinct identities, before recovery
        assertTrue(identityRegistry.contains(bob));
        assertTrue(identityRegistry.contains(another));
        assertEq(address(identityRegistry.identity(bob)), address(bobIdentity));
        assertEq(address(identityRegistry.identity(another)), address(charlieIdentity));

        // Recovery must reject: another's on-chain identity (charlieIdentity) does not match investorOnchainId
        vm.prank(agent);
        vm.expectRevert(ErrorsLib.RecoveryNotPossible.selector);
        token.recoveryAddress(bob, another, address(bobIdentity));
    }

    /// @notice Should recover without touching IRS when recovery already happened on another token
    function test_recoveryAddress_Success_RecoveryAlreadyHappened() public {
        // Delete bob and register another (simulating recovery on another token)
        vm.prank(agent);
        identityRegistry.deleteIdentity(bob);
        vm.prank(agent);
        identityRegistry.registerIdentity(another, IERC3643Identity(address(bobIdentity)), 1);

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertFalse(identityRegistry.isLocallyRegistered(bob));
        assertTrue(identityRegistry.isLocallyRegistered(another));
    }

    /// @notice Should transfer the frozen status and transfer frozen tokens when old wallet is frozen and new is not
    function test_recoveryAddress_Success_OldFrozenNewNotFrozen() public {
        // Freeze bob address and partial tokens
        vm.prank(agent);
        token.setAddressFrozen(bob, true);
        vm.prank(agent);
        token.freezePartialTokens(bob, 50);

        vm.prank(agent);
        vm.expectEmit(true, false, false, false, address(token));
        emit IERC3643.TokensFrozen(another, 50);
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertTrue(token.isFrozen(another));
        assertEq(token.getFrozenTokens(another), 50);
    }

    /// @notice Should transfer frozen tokens and keep freeze status when both wallets are frozen
    function test_recoveryAddress_Success_BothFrozen() public {
        // Freeze both addresses and partial tokens on bob
        vm.prank(agent);
        token.setAddressFrozen(bob, true);
        vm.prank(agent);
        token.setAddressFrozen(another, true);
        vm.prank(agent);
        token.freezePartialTokens(bob, 30);

        vm.prank(agent);
        vm.expectEmit(true, false, false, false, address(token));
        emit IERC3643.TokensFrozen(another, 30);
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertTrue(token.isFrozen(another));
        assertEq(token.getFrozenTokens(another), 30);
    }

    /// @notice Should recover tokens without freezing any when there are no frozen tokens
    function test_recoveryAddress_Success_NoFrozenTokens() public {
        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertEq(token.getFrozenTokens(another), 0);
    }

    /// @notice Should keep both wallets frozen when the new wallet is already frozen
    function test_recoveryAddress_Success_NewWalletAlreadyFrozen() public {
        // Freeze old wallet and new wallet
        vm.prank(agent);
        token.setAddressFrozen(bob, true);
        vm.prank(agent);
        token.setAddressFrozen(another, true);

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertTrue(token.isFrozen(bob));
        assertTrue(token.isFrozen(another));
    }

    /// @notice Should leave the lost wallet frozen when the IdentityFactory alone binds it to the investor. Recovery
    ///         cannot delete that binding, so the lost wallet stays verified, and only its freeze keeps whoever holds
    ///         its key from receiving and moving tokens as the investor.
    function test_recoveryAddress_Success_FactoryOnlyLostWalletStaysFrozenAndCannotReceiveOrSend() public {
        Account memory lostAccount = makeAccount("factoryOnlyLostWallet");
        address lostWallet = lostAccount.addr;
        _linkSatelliteWallet(bobIdentity, block.chainid, lostAccount);
        assertFalse(identityRegistry.isLocallyRegistered(lostWallet));

        vm.prank(agent);
        token.mint(lostWallet, 100);
        vm.prank(agent);
        token.setAddressFrozen(lostWallet, true);

        vm.prank(agent);
        token.recoveryAddress(lostWallet, another, address(bobIdentity));

        assertEq(token.balanceOf(another), 100);
        assertTrue(token.isFrozen(another));
        assertTrue(identityRegistry.isVerified(lostWallet), "the factory binding survives recovery");
        assertTrue(token.isFrozen(lostWallet), "the agent's freeze survives recovery");

        _assertCannotReceiveOrSend(lostWallet);
    }

    /// @notice Should freeze the lost wallet when the agent recovers it without freezing it first. The IdentityFactory
    ///         alone binds it to the investor, so it stays verified and the freeze is all that stops its key. The new
    ///         wallet inherits no freeze and works.
    function test_recoveryAddress_Success_FactoryOnlyLostWalletIsFrozenWhenTheAgentDidNotFreezeIt() public {
        Account memory lostAccount = makeAccount("factoryOnlyLostWallet");
        address lostWallet = lostAccount.addr;
        _linkSatelliteWallet(bobIdentity, block.chainid, lostAccount);
        vm.prank(agent);
        token.mint(lostWallet, 100);
        assertFalse(token.isFrozen(lostWallet));

        vm.expectEmit(address(token));
        emit IERC3643.AddressFrozen(lostWallet, true, address(token));
        vm.prank(agent);
        token.recoveryAddress(lostWallet, another, address(bobIdentity));

        assertTrue(identityRegistry.isVerified(lostWallet), "the factory binding survives recovery");
        assertTrue(token.isFrozen(lostWallet), "recovery froze the lost wallet");
        _assertCannotReceiveOrSend(lostWallet);

        assertFalse(token.isFrozen(another), "the new wallet inherits no freeze");
        vm.prank(another);
        token.transfer(charlie, 100);
        assertEq(token.balanceOf(another), 0);
    }

    /// @notice Should recover when only new wallet is in registry (not lost wallet)
    function test_recoveryAddress_Success_OnlyNewWalletInRegistry() public {
        // Delete bob from identity registry but keep another registered
        vm.prank(agent);
        identityRegistry.deleteIdentity(bob);

        // Register another in identity registry
        vm.prank(agent);
        identityRegistry.registerIdentity(another, IERC3643Identity(address(bobIdentity)), 1);

        // Recovery should work because new wallet is in registry
        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.RecoverySuccess(bob, another, address(bobIdentity));
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertEq(token.balanceOf(another), 500);
        assertTrue(identityRegistry.isLocallyRegistered(another));
    }

    // ============ Identity-keyed positions (issue #70) ============

    /// @notice The compliance keeps one position per identity, and a recovery moves tokens between two wallets
    ///         of the same identity, so the position must not change. Both wallets resolve during the hook: the
    ///         new wallet is registered before the move and the lost wallet deleted after it. Before the fix the
    ///         lost wallet was deleted first, so the debit landed on the zero identity and the position doubled.
    function test_recoveryAddress_Success_PositionSurvivesRecovery() public {
        IComplianceLedger ledger = IComplianceLedger(address(token.compliance()));
        uint256 positionBefore = ledger.positionOf(address(bobIdentity));
        assertEq(positionBefore, token.balanceOf(bob), "position does not match the balance before recovery");
        _unbindGlobally(bob);

        vm.prank(agent);
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertEq(ledger.positionOf(address(bobIdentity)), positionBefore, "position corrupted by the recovery");
        assertEq(
            ledger.positionOf(address(bobIdentity)), token.balanceOf(another), "position lost track of the balance"
        );
        assertFalse(identityRegistry.isLocallyRegistered(bob));
        assertEq(address(identityRegistry.identity(another)), address(bobIdentity));
    }

    /// @notice Bindings are sticky, so the lost wallet cannot be rebound to another identity. Moving an investor to
    ///  another identity is a forced transfer to a wallet of that identity, and the position follows.
    function test_recoveryAddress_MigrationToAnotherIdentity_IsAForcedTransfer() public {
        IComplianceLedger ledger = IComplianceLedger(address(token.compliance()));
        uint256 recovered = token.balanceOf(bob);
        uint256 alicePositionBefore = ledger.positionOf(address(aliceIdentity));

        vm.prank(agent);
        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.WalletBoundToAnotherIdentity.selector, bob, address(bobIdentity))
        );
        identityRegistry.updateIdentity(bob, IERC3643Identity(address(aliceIdentity)));

        vm.prank(agent);
        token.forcedTransfer(bob, alice, recovered);

        assertEq(ledger.positionOf(address(bobIdentity)), 0, "lost identity not debited");
        assertEq(
            ledger.positionOf(address(aliceIdentity)), alicePositionBefore + recovered, "new identity not credited"
        );
    }

    /// @notice Recovery moves one investor's tokens between that investor's wallets: naming another investor's
    ///  identity is refused, so tokens cannot be handed to someone else and reported as a recovery.
    function test_recoveryAddress_RevertWhen_NamedIdentityDoesNotOwnTheLostWallet() public {
        address freshWallet = makeAddr("freshWallet");

        vm.prank(agent);
        vm.expectRevert(ErrorsLib.RecoveryNotPossible.selector);
        token.recoveryAddress(bob, freshWallet, address(aliceIdentity));
    }

    /// @notice Naming an identity that lacks the required claims is refused the same way, so recovery cannot
    ///  place tokens where a forced transfer, which checks the destination, would not be allowed.
    function test_recoveryAddress_RevertWhen_NamedIdentityIsAStranger() public {
        IIdentity strangerIdentity = _deployIdentity(makeAddr("strangerOwner"), "stranger");
        address freshWallet = makeAddr("freshWallet");

        vm.prank(agent);
        vm.expectRevert(ErrorsLib.RecoveryNotPossible.selector);
        token.recoveryAddress(bob, freshWallet, address(strangerIdentity));
    }

    /// @notice An agent holding only AGENT_RECOVERY_ADDRESS cannot map a wallet to another identity through
    ///  recovery: writing the registry stays with AGENT.
    function test_recoveryAddress_RevertWhen_RecoveryAgentNamesAnotherIdentity() public {
        address recoveryAgent = makeAddr("recoveryAgent");
        suiteManager.grantRole(_role(RolesLib.Role.AGENT_RECOVERY_ADDRESS), recoveryAgent, 0);
        address freshWallet = makeAddr("freshWallet");

        vm.prank(recoveryAgent);
        vm.expectRevert(ErrorsLib.RecoveryNotPossible.selector);
        token.recoveryAddress(bob, freshWallet, address(aliceIdentity));

        assertEq(address(identityRegistry.identity(freshWallet)), address(0), "no wallet was mapped");
    }

    /// @notice A wallet revoked in ONCHAINID keeps its binding to the investor's identity but is no longer
    ///  verified. Recovery refuses it as a forced transfer would, so the balance cannot land on a wallet whose
    ///  key the investor gave up and be moved out from there.
    function test_recoveryAddress_RevertWhen_NewWalletIsRevoked() public {
        Account memory revokedWallet = makeAccount("revokedWallet");
        bytes memory account = _linkSatelliteWallet(bobIdentity, block.chainid, revokedWallet);
        _revokeWallet(bobIdentity, account);
        assertEq(address(identityRegistry.identity(revokedWallet.addr)), address(bobIdentity), "binding stays");
        assertFalse(identityRegistry.isVerified(revokedWallet.addr), "but the wallet is not verified");

        vm.prank(agent);
        vm.expectRevert(
            abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, revokedWallet.addr)
        );
        token.recoveryAddress(bob, revokedWallet.addr, address(bobIdentity));

        assertEq(token.balanceOf(bob), 500, "the balance stays on the lost wallet");
    }

    /// @notice A fresh wallet registered by the recovery is judged on the identity's claims: an investor whose
    ///  identity no longer holds the required claims cannot be recovered onto it, as a forced transfer to it
    ///  would be refused too.
    function test_recoveryAddress_RevertWhen_IdentityLacksRequiredClaims() public {
        Token claimed = _deployTokenWithClaimedHolders("claimed", "Claimed", "CLM");
        vm.startPrank(agent);
        claimed.unpause();
        claimed.mint(bob, 100);
        vm.stopPrank();
        _removeClaim(bobIdentity, CLAIM_TOPIC_1, bob);
        address freshWallet = makeAddr("freshWallet");

        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643UnverifiedRecipient.selector, freshWallet));
        claimed.recoveryAddress(bob, freshWallet, address(bobIdentity));
    }

    /// @notice The lost wallet's local binding shadows a global one. The debit must land on the local identity
    ///         that held the tokens, not on the global one the wallet falls back to once the local entry is gone.
    function test_recoveryAddress_Success_PositionDebitsLocalIdentityNotGlobalShadow() public {
        IComplianceLedger ledger = IComplianceLedger(address(token.compliance()));
        uint256 positionBefore = ledger.positionOf(address(bobIdentity));
        vm.mockCall(
            address(idFactory),
            abi.encodeWithSelector(
                idFactory.getIdentityIncludingRevoked.selector, InteroperableAddress.formatEvmV1(block.chainid, bob)
            ),
            abi.encode(address(charlieIdentity), IIdentityFactory.AccountStatus.Active)
        );

        vm.prank(agent);
        token.recoveryAddress(bob, another, address(bobIdentity));

        assertEq(ledger.positionOf(address(bobIdentity)), positionBefore, "position corrupted");
        assertEq(ledger.positionOf(address(charlieIdentity)), 0, "global shadow leaked into the hook");
    }

    /// @dev Makes the ONCHAINID factory answer "unknown" for `wallet`, so only its local binding speaks for
    ///  it. Without this the global fallback keeps resolving the wallet after `deleteIdentity` and would hide
    ///  the pre-fix corruption.
    function _unbindGlobally(address wallet) private {
        vm.mockCall(
            address(idFactory),
            abi.encodeWithSelector(
                idFactory.getIdentity.selector, InteroperableAddress.formatEvmV1(block.chainid, wallet)
            ),
            abi.encode(address(0))
        );
    }

    /// @dev A mint skips the freeze check, so a frozen wallet can still be credited; its key cannot move the tokens.
    function _assertCannotReceiveOrSend(address wallet) private {
        uint256 amount = 50;
        vm.startPrank(agent);
        token.mint(charlie, amount);
        token.mint(wallet, amount);
        vm.stopPrank();

        vm.prank(charlie);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, wallet));
        token.transfer(wallet, amount);

        vm.prank(wallet);
        vm.expectRevert(abi.encodeWithSelector(ERC3643Upgradeable.ERC3643FrozenWallet.selector, wallet));
        token.transfer(charlie, amount);
    }

}
