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

import { Test } from "@forge-std/Test.sol";
import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";

import { ERC3643ErrorsLib } from "contracts/ERC-3643/ERC3643ErrorsLib.sol";
import { IERC3643Compliance } from "contracts/ERC-3643/IERC3643Compliance.sol";
import { IERC3643IdentityRegistry } from "contracts/ERC-3643/IERC3643IdentityRegistry.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";

import { TokenLedgerHarness } from "test/integration/helpers/TokenLedgerHarness.sol";

/// @title TokenHandler
/// @notice Bounded action driver for the Token invariant suite. Every public function here is a "transition"
///         the invariant fuzzer may call in any order. All token holders are restricted to one wallet per actor
///         (passed in at construction) so the invariant checker can enumerate every balance holder; an actor whose
///         wallet is replaced leaves nothing on the old one. Each actor also owns a fixed set of away wallets that
///         hold its away balances.
///
///         Ghost variables track supply movements (mint/burn) and the bridged total independently of the token
///         so the invariants can assert the token's own accounting matches an external model.
contract TokenHandler is Test {

    TokenLedgerHarness public immutable token;
    address public immutable agent;
    address public immutable owner;
    /// @dev The only caller the token accepts a hold from.
    address public immutable compliance;
    /// @dev A compliance bound to no token, the one the owner tries to swap in.
    address public immutable spareCompliance;

    address[] public actors;
    /// @dev The identity each actor's wallet is registered to, whichever wallet that is.
    IIdentity[] internal identities;
    bytes[][] internal satellites;

    // ----- ghost state -----
    uint256 public ghostMinted; // total ever minted via this handler
    uint256 public ghostBurned; // total ever burned via this handler
    uint256 public ghostBridgedTotal; // every transition that moves a position across the native boundary
    uint256 public ghostOnHold; // held minus settled from a hold
    bool public pausedTransferLeak; // set true if a transfer ever succeeded while paused (must stay false)
    bool public unverifiedRecipientLeak; // set true if tokens landed on an unverified recipient, on any path
    bool public frozenSenderLeak; // set true if a frozen wallet's tokens left without an agent moving them
    bool public compliancePartedLeak; // set true if the compliance was unbound or swapped while tokens circulate

    // ----- call counters (for the invariant summary) -----
    uint256 public callsMint;
    uint256 public callsBurn;
    uint256 public callsTransfer;
    uint256 public callsTransferFrom;
    uint256 public callsForcedTransfer;
    uint256 public callsRevokeWallet;
    uint256 public callsReplaceWallet;
    uint256 public callsPartTheCompliance;
    uint256 public callsFreeze;
    uint256 public callsUnfreeze;
    uint256 public callsPauseToggle;
    uint256 public callsDelegateOut;
    uint256 public callsRecall;
    uint256 public callsMoveToAwayWallet;
    uint256 public callsMoveToHomeWallet;
    uint256 public callsHoldOnHold;
    uint256 public callsSettleHeld;

    // ----- what really happened, so a summary shows the interesting steps are not all refused -----
    uint256 public landedMints;
    uint256 public landedTransfers;
    uint256 public landedSpenderTransfers;
    uint256 public landedForcedTransfers;
    uint256 public landedForcedOutOfAFrozenWallet;
    uint256 public landedRecoveries;
    uint256 public landedRecoveriesOfAFrozenWallet;
    uint256 public revokedWallets;
    uint256 public refusedForAnUnverifiedRecipient;
    uint256 public refusedForAFrozenWallet;
    uint256 public refusedToPartTheCompliance;

    uint256 internal replacementWallets;

    struct Hold {
        bytes32 ticketId;
        bytes from;
        uint256 amount;
    }

    /// @dev Live holds, so a receipt can pick one; ids are never reused.
    Hold[] internal holds;
    uint256 internal nextTicketId = 1;

    constructor(
        TokenLedgerHarness token_,
        address agent_,
        address owner_,
        address spareCompliance_,
        address[] memory actors_,
        bytes[][] memory satellites_
    ) {
        token = token_;
        agent = agent_;
        owner = owner_;
        compliance = address(token_.compliance());
        spareCompliance = spareCompliance_;
        actors = actors_;
        satellites = satellites_;
        for (uint256 i = 0; i < actors_.length; i++) {
            identities.push(token_.identityRegistry().identity(actors_[i]));
        }
    }

    function _actor(uint256 seed) internal view returns (uint256) {
        return seed % actors.length;
    }

    function _satellite(uint256 actor, uint256 seed) internal view returns (bytes memory) {
        return satellites[actor][seed % satellites[actor].length];
    }

    // ------------------------------------------------------------------
    // Native transitions
    // ------------------------------------------------------------------

    function mint(uint256 actorSeed, uint256 amount) external {
        callsMint++;
        address to = actors[_actor(actorSeed)];
        amount = bound(amount, 0, 1e24);
        vm.prank(agent);
        try token.mint(to, amount) {
            ghostMinted += amount;
            landedMints++;
            _noteRecipient(to);
        } catch (bytes memory reason) {
            _noteRefusal(reason);
        }
    }

    function burn(uint256 actorSeed, uint256 amount) external {
        callsBurn++;
        address from = actors[_actor(actorSeed)];
        uint256 bal = token.balanceOf(from);
        amount = bound(amount, 0, bal);
        vm.prank(agent);
        try token.burn(from, amount) {
            ghostBurned += amount;
        } catch { }
    }

    function transfer(uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        callsTransfer++;
        address from = actors[_actor(fromSeed)];
        address to = actors[_actor(toSeed)];
        uint256 bal = token.balanceOf(from);
        amount = bound(amount, 0, bal);
        bool wasPaused = token.paused();
        bool wasFrozen = token.isFrozen(from);
        vm.prank(from);
        try token.transfer(to, amount) {
            landedTransfers++;
            _noteInvestorTransfer(from, to, amount, wasPaused, wasFrozen);
        } catch (bytes memory reason) {
            _noteRefusal(reason);
        }
    }

    /// @notice The same move made by a spender the holder approved: a freeze or a revocation must hold it too.
    function transferFrom(uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        callsTransferFrom++;
        address from = actors[_actor(fromSeed)];
        address to = actors[_actor(toSeed)];
        address spender = makeAddr("spender");
        amount = bound(amount, 0, token.balanceOf(from));
        bool wasPaused = token.paused();
        bool wasFrozen = token.isFrozen(from);
        vm.prank(from);
        token.approve(spender, amount);
        vm.prank(spender);
        try token.transferFrom(from, to, amount) {
            landedSpenderTransfers++;
            _noteInvestorTransfer(from, to, amount, wasPaused, wasFrozen);
        } catch (bytes memory reason) {
            _noteRefusal(reason);
        }
    }

    /// @notice An agent's forced transfer: the designed way out of a frozen wallet, never into an unverified one.
    function forcedTransfer(uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        callsForcedTransfer++;
        address from = actors[_actor(fromSeed)];
        address to = actors[_actor(toSeed)];
        uint256 bal = token.balanceOf(from);
        amount = bound(amount, 0, bal);
        bool wasPaused = token.paused();
        bool wasFrozen = token.isFrozen(from);
        vm.prank(agent);
        try token.forcedTransfer(from, to, amount) {
            landedForcedTransfers++;
            if (wasFrozen && amount != 0) landedForcedOutOfAFrozenWallet++;
            if (wasPaused) pausedTransferLeak = true;
            _noteRecipient(to);
        } catch (bytes memory reason) {
            _noteRefusal(reason);
        }
    }

    // ------------------------------------------------------------------
    // Wallet bindings and the compliance binding
    // ------------------------------------------------------------------

    /// @notice An agent revokes the wallet an actor holds with. The registry never takes a revoked wallet back, so
    ///         the actor receives nothing more until {replaceWallet} gives it another one.
    function revokeWallet(uint256 actorSeed) external {
        callsRevokeWallet++;
        address wallet = actors[_actor(actorSeed)];
        IERC3643IdentityRegistry registry = token.identityRegistry();
        vm.prank(agent);
        try registry.deleteIdentity(wallet) {
            revokedWallets++;
        } catch { }
    }

    /// @notice An actor moves to a fresh wallet of the same identity: by a recovery, the other designed way out of a
    ///         frozen wallet, or by a plain registration when the old wallet holds nothing.
    function replaceWallet(uint256 actorSeed) external {
        callsReplaceWallet++;
        uint256 actor = _actor(actorSeed);
        address lostWallet = actors[actor];
        address newWallet = makeAddr(string.concat("replacement wallet ", vm.toString(replacementWallets++)));
        IERC3643IdentityRegistry registry = token.identityRegistry();

        if (token.balanceOf(lostWallet) == 0) {
            vm.prank(agent);
            registry.registerIdentity(newWallet, identities[actor], 0);
            actors[actor] = newWallet;
            return;
        }

        bool wasPaused = token.paused();
        bool wasFrozen = token.isFrozen(lostWallet);
        vm.prank(agent);
        try token.recoveryAddress(lostWallet, newWallet, address(identities[actor])) {
            actors[actor] = newWallet;
            landedRecoveries++;
            if (wasFrozen) landedRecoveriesOfAFrozenWallet++;
            if (wasPaused) pausedTransferLeak = true;
            _noteRecipient(newWallet);
        } catch { }
    }

    /// @notice The owner tries to part the token from its compliance, by unbinding it or by swapping another one in.
    ///         Only a token with no supply may do that, so the step is skipped until something circulates.
    function partTheCompliance(bool bySwap) external {
        if (token.totalSupply() == 0) return;
        callsPartTheCompliance++;
        address target = compliance;
        bytes memory parting = abi.encodeCall(IERC3643Compliance.unbindToken, (address(token)));
        if (bySwap) {
            target = address(token);
            parting = abi.encodeCall(token.setCompliance, (spareCompliance));
        }
        vm.prank(owner);
        (bool parted, bytes memory reason) = target.call(parting);
        if (parted) compliancePartedLeak = true;
        bool refusedForItsSupply = bytes4(reason) == ErrorsLib.TokenCirculating.selector;
        if (!parted && refusedForItsSupply) refusedToPartTheCompliance++;
    }

    /// @dev What must hold for any transfer an investor, or its spender, made. A transfer to oneself or of nothing
    ///  moves no tokens, so the pause has nothing to stop there.
    function _noteInvestorTransfer(address from, address to, uint256 amount, bool wasPaused, bool wasFrozen) internal {
        if (wasPaused && from != to && amount > 0) pausedTransferLeak = true;
        if (wasFrozen) frozenSenderLeak = true;
        _noteRecipient(to);
    }

    /// @dev Called right after tokens landed on `recipient`, whichever path brought them.
    function _noteRecipient(address recipient) internal {
        if (!token.identityRegistry().isVerified(recipient)) unverifiedRecipientLeak = true;
    }

    /// @dev Counts the refusals the verification and freeze invariants rely on.
    function _noteRefusal(bytes memory reason) internal {
        bytes4 selector = bytes4(reason);
        if (selector == ERC3643ErrorsLib.UnverifiedIdentity.selector) refusedForAnUnverifiedRecipient++;
        if (selector == ERC3643ErrorsLib.FrozenWallet.selector) refusedForAFrozenWallet++;
    }

    // ------------------------------------------------------------------
    // Freezes and pause
    // ------------------------------------------------------------------

    function freezePartial(uint256 actorSeed, uint256 amount) external {
        callsFreeze++;
        address user = actors[_actor(actorSeed)];
        amount = bound(amount, 0, 1e24);
        vm.prank(agent);
        try token.freezePartialTokens(user, amount) { } catch { }
    }

    function unfreezePartial(uint256 actorSeed, uint256 amount) external {
        callsUnfreeze++;
        address user = actors[_actor(actorSeed)];
        amount = bound(amount, 0, 1e24);
        vm.prank(agent);
        try token.unfreezePartialTokens(user, amount) { } catch { }
    }

    function setAddressFrozen(uint256 actorSeed, bool freeze) external {
        address user = actors[_actor(actorSeed)];
        vm.prank(agent);
        try token.setAddressFrozen(user, freeze) { } catch { }
    }

    function togglePause(uint256 seed) external {
        callsPauseToggle++;
        vm.startPrank(agent);
        if (seed % 2 == 0) {
            try token.pause() { } catch { }
        } else {
            try token.unpause() { } catch { }
        }
        vm.stopPrank();
    }

    // ------------------------------------------------------------------
    // Bridged transitions
    // ------------------------------------------------------------------

    function delegateOut(uint256 actorSeed, uint256 walletSeed, uint256 amount) external {
        callsDelegateOut++;
        uint256 actor = _actor(actorSeed);
        address holder = actors[actor];
        bytes memory to = _satellite(actor, walletSeed);
        amount = bound(amount, 0, token.freeBalanceOf(holder));
        vm.prank(agent);
        try token.ledgerMoveOut(holder, to, amount) {
            ghostBridgedTotal += amount;
        } catch { }
    }

    function recall(uint256 actorSeed, uint256 walletSeed, uint256 amount) external {
        callsRecall++;
        uint256 actor = _actor(actorSeed);
        address holder = actors[actor];
        bytes memory from = _satellite(actor, walletSeed);
        amount = bound(amount, 0, token.awayBalanceOf(from));
        vm.prank(agent);
        try token.ledgerBringHome(from, holder, amount) {
            ghostBridgedTotal -= amount;
        } catch { }
    }

    /// @dev Same-chain and cross-chain receipts alike: the wallets carry the chains. A fuzzed id can land on
    ///  a live hold: the token then takes the amount from that hold, in part or whole, instead of debiting `from`, so
    ///  the model follows it.
    function moveToAwayWallet(
        uint256 fromActorSeed,
        uint256 fromWalletSeed,
        uint256 toActorSeed,
        uint256 toWalletSeed,
        uint256 amount,
        bytes32 ticketId
    ) external {
        callsMoveToAwayWallet++;
        bytes memory from = _satellite(_actor(fromActorSeed), fromWalletSeed);
        bytes memory to = _satellite(_actor(toActorSeed), toWalletSeed);
        amount = bound(amount, 0, token.awayBalanceOf(from));
        uint256 held = token.onHoldOf(ticketId);
        vm.prank(agent);
        try token.moveToAwayWallet(from, to, amount, ticketId) {
            if (held != 0) _settledHold(ticketId, amount);
        } catch { }
    }

    /// @dev An away balance lands on another identity's native wallet: the seeds are independent, so the
    ///  leg crosses identities.
    function moveToHomeWallet(uint256 walletActorSeed, uint256 walletSeed, uint256 nativeSeed, uint256 amount)
        external
    {
        callsMoveToHomeWallet++;
        bytes memory from = _satellite(_actor(walletActorSeed), walletSeed);
        address to = actors[_actor(nativeSeed)];
        amount = bound(amount, 0, token.awayBalanceOf(from));
        bytes32 ticketId = bytes32(nativeSeed);
        uint256 held = token.onHoldOf(ticketId);
        vm.prank(agent);
        try token.moveToHomeWallet(from, to, amount, ticketId) {
            ghostBridgedTotal -= amount;
            // A fuzzed id can land on a live hold: the amount then leaves that hold, not `from`.
            if (held != 0) _settledHold(ticketId, amount);
        } catch { }
    }

    /// @dev The burn leg of a ticket: the amount leaves the wallet and waits under a fresh id.
    function putOnHold(uint256 fromActorSeed, uint256 fromWalletSeed, uint256 amount) external {
        callsHoldOnHold++;
        bytes memory from = _satellite(_actor(fromActorSeed), fromWalletSeed);
        amount = bound(amount, 0, token.awayBalanceOf(from));
        bytes32 ticketId = bytes32(nextTicketId++);
        vm.prank(compliance);
        try token.putOnHold(from, amount, ticketId) {
            holds.push(Hold({ ticketId: ticketId, from: from, amount: amount }));
            ghostOnHold += amount;
        } catch { }
    }

    /// @dev The mint leg: a live hold is credited to some wallet, at its amount or at a wrong one.
    function settleHeld(uint256 holdSeed, uint256 toActorSeed, uint256 toWalletSeed, bool exact) external {
        callsSettleHeld++;
        if (holds.length == 0) return;
        uint256 i = holdSeed % holds.length;
        Hold memory hold = holds[i];
        bytes memory to = _satellite(_actor(toActorSeed), toWalletSeed);
        uint256 amount = exact ? hold.amount : hold.amount + 1;
        vm.prank(agent);
        try token.moveToAwayWallet(hold.from, to, amount, hold.ticketId) {
            _settledHold(hold.ticketId, hold.amount);
        } catch { }
    }

    /// @dev `amount` left a hold: the model takes it off too, and lets go of a hold left empty.
    function _settledHold(bytes32 ticketId, uint256 amount) internal {
        ghostOnHold -= amount;
        for (uint256 i = 0; i < holds.length; i++) {
            if (holds[i].ticketId != ticketId) continue;
            holds[i].amount -= amount;
            if (holds[i].amount != 0) return;
            holds[i] = holds[holds.length - 1];
            holds.pop();
            return;
        }
    }

    // ------------------------------------------------------------------
    // Views used by the invariant contract
    // ------------------------------------------------------------------

    function actorsLength() external view returns (uint256) {
        return actors.length;
    }

    function actorAt(uint256 i) external view returns (address) {
        return actors[i];
    }

    function satellitesOf(uint256 i) external view returns (bytes[] memory) {
        return satellites[i];
    }

}
