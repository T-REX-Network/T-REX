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

// T-REX Smart Contracts
// The ERC-3643 token suite of the T-REX ecosystem.
//
// Copyright (C) 2026 Digital Asset Operational Services ISAC Ltd. ("T-REX Network")
//
// This file is part of the T-REX smart contract suite.
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.

pragma solidity 0.8.31;

import { MulticallUpgradeable } from "@openzeppelin/contracts-upgradeable/utils/MulticallUpgradeable.sol";
import { IAccessManager } from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import { IERC3643, IERC3643Compliance } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";
import { EnumerableSet } from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";

import { IReceiptHandler } from "../../interop/IReceiptHandler.sol";
import { ErrorsLib } from "../../libraries/ErrorsLib.sol";
import { EventsLib } from "../../libraries/EventsLib.sol";
import { MessageTypesLib } from "../../libraries/MessageTypesLib.sol";
import { ITREXRegistry } from "../../registry/interface/ITREXRegistry.sol";
import { IToken } from "../../token/IToken.sol";
import { AccessManagedOwnableUpgradeable } from "../../utils/AccessManagedOwnableUpgradeable.sol";
import { ERC3643Compliance } from "../base/ERC3643Compliance.sol";
import { ComplianceLedgerLib } from "./ComplianceLedgerLib.sol";
import { HoldLib } from "./HoldLib.sol";
import { IComplianceLedger } from "./IComplianceLedger.sol";
import { IModularCompliance } from "./IModularCompliance.sol";
import { ITickets } from "./ITickets.sol";
import { ModuleSetLib } from "./ModuleSetLib.sol";
import { MovementKindLib } from "./MovementKindLib.sol";
import { ReceiptLib } from "./ReceiptLib.sol";
import { SecondHalfLib } from "./SecondHalfLib.sol";
import { TicketLib } from "./TicketLib.sol";
import { Tickets } from "./Tickets.sol";
import { TransferContextLib } from "./TransferContextLib.sol";
import { IApprovalModule } from "./modules/IApprovalModule.sol";
import { IModule } from "./modules/IModule.sol";

/// @title ModularCompliance
/// @dev {ERC3643Compliance} plus the module system that supplies the rules: the bound modules sorted by what
/// they are, the dispatch implementing the base hooks over the ledger, the `canSpenderCall` check, the
/// ticket lifecycle of {Tickets} and AccessManager authorization.
///
/// Every module reads the same numbers. On a movement the compliance resolves both identities once, asks every
/// `TRANSFER_CHECK` module the largest amount it allows and keeps the smallest answer, moves the positions, then tells
/// every `AFTER` module what happened. A mint and a burn are the same movement with one side missing, so the
/// three base hooks differ only in which side they fill in. A module is kept in one list per type it named at
/// binding, so a dispatch is a plain loop over the modules concerned and nothing else.
contract ModularCompliance is
    IModularCompliance,
    IReceiptHandler,
    ERC3643Compliance,
    Tickets,
    AccessManagedOwnableUpgradeable
{

    using EnumerableSet for EnumerableSet.AddressSet;

    /// @dev The caller of the `transferFrom` the token is running. The ERC-3643 hooks carry no spender, so
    ///  {canSpenderCall}, which the token asks right before that transfer moves anything, writes it here for
    ///  the rules and trackers of the same transfer, and {_applyMovement} forgets it. Transient: it never
    ///  outlives the transaction and takes no storage slot.
    address private transient _transferFromSpender;

    constructor() {
        _disableInitializers();
    }

    /// @notice Sets up the compliance behind its beacon proxy. Called once, by the factory.
    /// @dev The factory passes the address the token will be deployed at, so the token starts out bound. Reverts with
    ///  `ZeroAddress` when the token or the access manager is zero, and with `InvalidCompliancePattern` when there are
    ///  more settings than modules.
    /// @param tokenAddress The token this compliance serves.
    /// @param accessManagerAddress The AccessManager that authorizes the restricted functions.
    /// @param modules The modules to bind, in order.
    /// @param moduleSettings Encoded calls run through the module at the same index; may be shorter than `modules`.
    function init(
        address tokenAddress,
        address accessManagerAddress,
        address[] calldata modules,
        bytes[] calldata moduleSettings
    ) external initializer {
        // `_bindToken` refuses a zero token with the same error, so only the manager is checked here.
        require(accessManagerAddress != address(0), ErrorsLib.ZeroAddress());
        require(modules.length >= moduleSettings.length, ErrorsLib.InvalidCompliancePattern());

        __AccessManaged_init(accessManagerAddress);

        _bindToken(tokenAddress);

        // An approval module is bound only while new tickets are paused. No ask can exist before this compliance is set
        // up, so new tickets are paused while the first modules are added and run again once they are.
        TicketLib.TicketStorage storage store = _ticketStorage();
        store.newTicketsPaused = true;
        for (uint256 i = 0; i < modules.length; i++) {
            _addModule(modules[i]);
            if (i < moduleSettings.length) {
                _callModuleFunction(moduleSettings[i], modules[i]);
            }
        }
        store.newTicketsPaused = false;
    }

    /**
     *  @dev See {IModularCompliance-removeModule}.
     *  Deletes the module from the routing set, then calls `unbindCompliance` on it directly so the module
     *  drops its own binding record. The call is not best effort on purpose: if the module reverts, or a
     *  caller supplies only enough gas for the outer call so the subcall runs out under the 63/64 rule, the
     *  whole removal reverts and the module stays bound on both sides. A module that reverts on
     *  `unbindCompliance` is removed with {forceRemoveModule}.
     *  Restricted to the configured AccessManager role (OWNER).
     *  Emits a ModuleRemoved event.
     *  @param _module address of the module to remove
     */
    function removeModule(address _module) external restricted {
        _removeModule(_module);
        IModule(_module).unbindCompliance(address(this));
        emit EventsLib.ModuleRemoved(_module);
    }

    /**
     *  @dev See {IModularCompliance-forceRemoveModule}.
     *  Deletes the module from the routing set without any call into it, so a module that reverts on
     *  `unbindCompliance` or everywhere cannot hold the token hostage. The module keeps its own binding
     *  record, so the same address cannot be added to this compliance again; a fresh deployment can.
     *  Restricted to the configured AccessManager role (OWNER).
     *  Emits a ModuleForceRemoved event and no ModuleRemoved, so indexers can tell a forced removal
     *  from a regular one.
     *  @param _module address of the module to remove
     */
    function forceRemoveModule(address _module) external restricted {
        ModuleSetLib.forceRemoveModule(_module);
        emit EventsLib.ModuleForceRemoved(_module);
    }

    /**
     *  @dev See {IModularCompliance-resyncModuleTypes}.
     *  Re-reads what the module says it is and files it again, as a rebind would, without touching the
     *  module's own state.
     */
    function resyncModuleTypes(address _module) external restricted {
        ModuleSetLib.resyncModuleTypes(_module);
    }

    /// @inheritdoc IReceiptHandler
    function receiveReceipt(
        bytes32 originChainKey,
        address bridge,
        bytes32 senderPeerKey,
        MessageTypesLib.ReceiptMessage calldata notification
    ) external onlyBoundToken {
        ReceiptLib.receiveReceipt(originChainKey, bridge, senderPeerKey, notification, _getTokenBound());
    }

    /**
     *  @dev See {IModularCompliance-addAndSetModule}.
     */
    function addAndSetModule(address _module, bytes[] calldata _interactions) external restricted {
        require(_interactions.length <= 5, ErrorsLib.ArraySizeLimited(5));
        _addModule(_module);
        for (uint256 i = 0; i < _interactions.length; i++) {
            _callModuleFunction(_interactions[i], _module);
        }
    }

    /**
     *  @dev See {IModularCompliance-isModuleBound}.
     */
    function isModuleBound(address _module) external view returns (bool) {
        return _moduleSet().modules.contains(_module);
    }

    /**
     *  @dev See {IModularCompliance-getModules}.
     */
    function getModules() external view returns (address[] memory) {
        return _moduleSet().modules.values();
    }

    /**
     *  @dev See {IModularCompliance-getModulesByType}.
     */
    function getModulesByType(IModule.ModuleType moduleType) external view returns (address[] memory) {
        return _moduleSet().byType[moduleType].values();
    }

    /**
     *  @dev See {IModularCompliance-canSpenderCall}.
     *  Every `SPENDER` module must agree. The context is built, and the wallets resolved, only when one is
     *  bound, so a token with no spender policy pays nothing here.
     */
    function canSpenderCall(address _spender, address _from, address _to, uint256 _value)
        external
        onlyBoundToken
        returns (bool)
    {
        _transferFromSpender = _spender;
        if (_moduleSet().byType[IModule.ModuleType.SPENDER].length() == 0) return true;
        return ModuleSetLib.spenderAllowed(_buildNativeContext(_from, _to, _value));
    }

    /**
     *  @dev See {IModularCompliance-addModule}.
     */
    function addModule(address _module) public restricted {
        _addModule(_module);
    }

    /**
     *  @dev see {IModularCompliance-callModuleFunction}.
     *  Not `restricted`: a role of its own opens one module function to its holders, and every other call takes
     *  the full check, so an owner granted with a delay still schedules it.
     */
    function callModuleFunction(bytes calldata callData, address _module) public {
        bool callerHoldsTheFunctionRole = _holdsModuleFunctionRole(msg.sender, bytes4(callData));
        if (!callerHoldsTheFunctionRole) _checkCanCall(msg.sender, _msgData());
        _callModuleFunction(callData, _module);
    }

    /* ----- Ticket settings ----- */

    /// @inheritdoc ITickets
    function setValidityWindows(uint64 onTicketBridge, uint64 onReceiptBridge) external restricted {
        TicketLib.setValidityWindows(onTicketBridge, onReceiptBridge);
    }

    /// @inheritdoc ITickets
    function setWaitingTime(bytes32 chainKey, uint64 duration) external restricted {
        TicketLib.setWaitingTime(chainKey, duration);
    }

    /// @inheritdoc ITickets
    function setMeasuredTimes(bytes32 chainKey, MeasuredTimes calldata times) external restricted {
        TicketLib.setMeasuredTimes(chainKey, times);
    }

    /// @inheritdoc ITickets
    function setNewTicketsPaused(bytes32 chainKey, bool paused) external restricted {
        _setNewTicketsPaused(chainKey, paused);
    }

    /// @inheritdoc ITickets
    function setAskLimits(AskLimits calldata limits) external restricted {
        _setAskLimits(limits);
    }

    /// @inheritdoc ITickets
    function setAskLimitOf(address identity, uint32 asksPerWindow) external restricted {
        _setAskLimitOf(identity, asksPerWindow);
    }

    /// @inheritdoc ITickets
    function setTicketLimits(bytes32 chainKey, uint256 perTicketCap, uint256 perWindowCap) external restricted {
        _setTicketLimits(chainKey, perTicketCap, perWindowCap);
    }

    /* ----- Block an away chain ----- */

    /// @inheritdoc ITickets
    function blockAwayChain(bytes32 chainKey) external restricted {
        TicketLib.blockAwayChain(chainKey);
    }

    /// @inheritdoc ITickets
    function unblockAwayChain(bytes32 chainKey) external restricted {
        TicketLib.unblockAwayChain(chainKey);
    }

    /// @inheritdoc ITickets
    function refuseWaitingReceipt(bytes32 halfKey) external restricted {
        ReceiptLib.refuseWaitingReceipt(halfKey);
    }

    /// @inheritdoc ITickets
    /// @dev Not `restricted`: the receipt was sent by the chain's away token and admitted by the token already, and
    ///  it is applied as a delivery would be, once its route check passes again. The caller chooses when, as
    ///  whoever relays a delivery does.
    function applyWaitingReceipt(bytes32 halfKey, MessageTypesLib.ReceiptMessage calldata receipt) external {
        ReceiptLib.applyWaitingReceipt(halfKey, receipt, _getTokenBound());
    }

    /// @inheritdoc ITickets
    /// @dev Not `restricted`: anyone may cancel, once the ticket's clock allows it.
    function cancelTickets(bytes32[] calldata ticketIds) external {
        ReceiptLib.cancelTickets(ticketIds, _getTokenBound());
    }

    /// @inheritdoc ITickets
    /// @dev The checks, the record and the send live in {SecondHalfLib-bringHome}.
    function bringHome(bytes calldata awayWallet, uint256 amount, address homeWallet, bytes32 salt)
        external
        restricted
        returns (bytes32)
    {
        return SecondHalfLib.bringHome(awayWallet, amount, homeWallet, salt, _getTokenBound());
    }

    /// @inheritdoc ITickets
    /// @dev Not `restricted`: anyone may cancel money on hold with no ticket, once its clock allows it, see
    ///  {HoldLib-cancelHold}.
    function cancelHold(bytes32 ticketId) external {
        HoldLib.cancelHold(ticketId, _getTokenBound());
    }

    /// @inheritdoc ITickets
    /// @dev `restricted`: the role that holds it attests the read of the closed away chain, see
    ///  {ReceiptLib-closeByHand}.
    function closeByHand(bytes32 ticketId, bytes calldata receiver, AwayChainReading calldata reading)
        external
        restricted
    {
        ReceiptLib.closeByHand(ticketId, receiver, reading, _getTokenBound());
    }

    /**
     *  @dev See {IERC165-supportsInterface}.
     */
    function supportsInterface(bytes4 interfaceId) public view virtual override returns (bool) {
        return interfaceId == type(IModularCompliance).interfaceId
            || interfaceId == type(IERC3643Compliance).interfaceId || interfaceId == type(IReceiptHandler).interfaceId
            || interfaceId == type(ITickets).interfaceId || interfaceId == type(IComplianceLedger).interfaceId
            || super.supportsInterface(interfaceId);
    }

    /// @dev Binding policy: an unbound compliance accepts a bind from the token itself (so a Token can
    ///  claim a fresh compliance during setup), and anyone else needs the role the AccessManager binds to
    ///  `bindToken`, checked the way `restricted` checks it, so an owner granted with a delay schedules the call.
    ///
    ///  A token claiming the compliance must be one this compliance's AccessManager governs: it has given the
    ///  token's `setCompliance` a role. The caller writes its own `compliance()` and `authority()`, so neither
    ///  proves anything; only the manager's admin can configure a target, so any contract with no supply could
    ///  otherwise bind itself and write positions for any identity through a registry it chose.
    ///
    ///  The ledger keeps every position from the token's first mint and nothing seeds it, so the new token must
    ///  have no supply, and the token it replaces must be able to leave.
    function _authorizeTokenBinding(address token) internal override {
        bool tokenClaimsUnboundCompliance = _getTokenBound() == address(0) && msg.sender == token;
        // A target the manager never configured answers the admin role, 0, for every selector.
        bool tokenGovernedByThisManager =
            IAccessManager(authority()).getTargetFunctionRole(token, IERC3643.setCompliance.selector) != 0;
        bool governedTokenClaimsUnboundCompliance = tokenClaimsUnboundCompliance && tokenGovernedByThisManager;
        if (!governedTokenClaimsUnboundCompliance) _checkCanCall(msg.sender, _msgData());
        require(!_hasSupply(token), ErrorsLib.TokenCirculating());
        _requireBoundTokenCanLeave();
    }

    /// @dev Unbinding does not allow the "first bind" path: only the token itself, or the role bound to
    ///  `unbindToken`, and only once the token can leave.
    function _authorizeTokenUnbinding(address token) internal override {
        if (msg.sender != token) _checkCanCall(msg.sender, _msgData());
        _requireBoundTokenCanLeave();
    }

    /// @dev The ledger's positions belong to the bound token's holders, and no path binds a circulating token
    ///  back, so the token may leave only once it has no supply. An open ticket keeps it too: closing one
    ///  releases its reservation on the bound token. So does every ticket home still waits for, until its
    ///  `stopWaitingAt`: a new compliance would meet its late receipt with no record. A compliance that must change
    ///  under it is upgraded instead.
    function _requireBoundTokenCanLeave() private view {
        require(!_hasSupply(_getTokenBound()), ErrorsLib.TokenCirculating());
        require(_ledger().pendingTotal == 0, ErrorsLib.StillWaitingForTickets());
        bool homeStoppedWaiting = block.timestamp >= _ticketStorage().latestStopWaitingAt;
        require(homeStoppedWaiting, ErrorsLib.StillWaitingForTickets());
    }

    /* ----- The ERC-3643 hooks over the ledger ----- */

    /// @dev Rule evaluation: the amount must be at most the smallest amount any `TRANSFER_CHECK` module allows.
    ///  Nothing is resolved when no rule is bound.
    ///
    ///  A sender that resolves to no identity is refused outright while a rule is bound: it would read as a mint
    ///  and escape every rule about leaving. A holding wallet resolves to nobody only after the owner swaps the
    ///  registry's storage or unbinds a registry from it. The recipient needs no such guard, since the token asks
    ///  `isVerified` first, and that requires an active identity even with the eligibility checks disabled.
    function _canTransfer(address from, address to, uint256 value) internal view override returns (bool) {
        if (_moduleSet().byType[IModule.ModuleType.TRANSFER_CHECK].length() == 0) return true;
        IModule.TransferContext memory ctx = _buildNativeContext(from, to, value);
        if (from != address(0) && ctx.fromIdentity == address(0)) return false;
        return value <= ModuleSetLib.callCheckTransfer(ctx);
    }

    /// @dev A transfer: the position follows the tokens, then every `AFTER` module is told.
    function _transferred(address from, address to, uint256 value) internal override {
        _applyMovement(from, to, value, MovementKindLib.TRANSFER);
    }

    /// @dev A mint: no sender, the recipient's position grows.
    function _created(address to, uint256 value) internal override {
        _applyMovement(address(0), to, value, MovementKindLib.MINT);
    }

    /// @dev A burn: no recipient, the sender's position shrinks.
    function _destroyed(address from, uint256 value) internal override {
        _applyMovement(from, address(0), value, MovementKindLib.BURN);
    }

    /// @dev See {IModularCompliance-agentTransferred}. Same guards as `transferred`, which this replaces on
    ///  the token's forced and recovery paths so that the trackers learn what moved the tokens.
    function agentTransferred(address from, address to, uint256 amount, uint8 kind) external onlyBoundToken {
        require(from != address(0) && to != address(0), ErrorsLib.ZeroAddress());
        _applyMovement(from, to, amount, kind);
    }

    /// @dev Moves the positions and tells the trackers. One function serves all three hooks: the absent side of
    ///  a mint or a burn is a zero wallet and stays a zero identity. The context carries the kind the token
    ///  reported and the spender the rules were asked about, with each side's owner settled.
    ///
    ///  The hooks run after the token moved the balances, so each side's owner is settled with that already
    ///  applied: the sender's balance is what it holds now plus what just left, the recipient's what it holds now
    ///  minus what just arrived. A wallet whose owner changed since it was last credited has its balance moved
    ///  to the new owner here, before the movement itself is counted.
    ///
    ///  A self-transfer leaves the wallet's balance where it was, so neither side adds the value back: the
    ///  adjustment is the net effect on the wallet, zero when sender and recipient are the same.
    ///
    ///  The spender of a `transferFrom` is forgotten before the trackers run, so a transfer one of them makes
    ///  is not taken for it.
    function _applyMovement(address from, address to, uint256 value, uint8 kind) private {
        address token = _getTokenBound();
        ITREXRegistry registry = _registryOf(token);
        address fromIdentity;
        address toIdentity;
        // A self-transfer leaves the balance where it was.
        bool balanceUnchanged = from == to;
        int256 adjustment = balanceUnchanged ? int256(0) : int256(value);
        if (from != address(0)) {
            fromIdentity = ComplianceLedgerLib.currentOwner(token, from, address(registry.identity(from)), adjustment);
        }
        if (to != address(0)) {
            toIdentity = ComplianceLedgerLib.currentOwner(token, to, address(registry.identity(to)), -adjustment);
        }

        IModule.TransferContext memory ctx = TransferContextLib.native(
            address(this), kind, fromIdentity, toIdentity, from, to, value, _transferFromSpenderEnvelope()
        );
        _transferFromSpender = address(0);
        ComplianceLedgerLib.movePosition(ctx.fromIdentity, ctx.toIdentity, ctx.fromWallet, ctx.toWallet, ctx.amountMax);
        ModuleSetLib.callAfterTransfer(ctx);
    }

    /// @dev Resolves both wallets once, through the registry's native lookup, and builds the context of a
    ///  native movement. A zero wallet (the mint or burn side) stays a zero identity and a zero key. The
    ///  spender is the caller of the `transferFrom` in progress, empty on any other movement.
    function _buildNativeContext(address from, address to, uint256 value)
        private
        view
        returns (IModule.TransferContext memory)
    {
        ITREXRegistry registry = _registryOf(_getTokenBound());
        address fromIdentity;
        address toIdentity;
        if (from != address(0)) fromIdentity = address(registry.identity(from));
        if (to != address(0)) toIdentity = address(registry.identity(to));
        // Only a transfer or a mint is previewed: a burn asks no rule, and an agent's movement asks none either.
        uint8 kind = from == address(0) ? MovementKindLib.MINT : MovementKindLib.TRANSFER;
        return TransferContextLib.native(
            address(this), kind, fromIdentity, toIdentity, from, to, value, _transferFromSpenderEnvelope()
        );
    }

    /// @dev {_transferFromSpender} as the ERC-7930 envelope a module reads, empty when no `transferFrom` runs.
    function _transferFromSpenderEnvelope() private view returns (bytes memory) {
        if (_transferFromSpender == address(0)) return "";
        return InteroperableAddress.formatEvmV1(block.chainid, _transferFromSpender);
    }

    /* ----- What the ticket layer needs ----- */

    /// @inheritdoc Tickets
    function _boundToken() internal view override returns (IToken) {
        return IToken(_getTokenBound());
    }

    /// @dev The registry of the bound token.
    function _registryOf(address token) private view returns (ITREXRegistry) {
        return ITREXRegistry(address(IToken(token).identityRegistry()));
    }

    /// @inheritdoc Tickets
    function _authority() internal view override returns (address) {
        return authority();
    }

    /* ----- Module lifecycle ----- */

    /// @dev Binds a module. No caller check: wrappers enforce it. See {ModuleSetLib-addModule}.
    function _addModule(address _module) internal {
        ModuleSetLib.addModule(_module);
    }

    /// @dev Takes a module out of every list it sits in, without calling into it.
    function _removeModule(address _module) internal {
        ModuleSetLib.removeModule(_module);
    }

    /// @dev Whether the AccessManager gave `moduleFunction` a role on this compliance and `caller` holds it with no
    ///  delay. A function with no role answers `ADMIN_ROLE`, 0, which must not open it to the manager's admins.
    ///  What the compliance itself calls on a module, and the `multicall` that wraps any other function, stay with
    ///  the OWNER whatever role they were given.
    function _holdsModuleFunctionRole(address caller, bytes4 moduleFunction) private view returns (bool) {
        bool staysWithTheOwner = moduleFunction == MulticallUpgradeable.multicall.selector
            || moduleFunction == IModule.afterTransfer.selector
            || moduleFunction == IApprovalModule.approvalRequested.selector;
        if (staysWithTheOwner) return false;

        IAccessManager manager = IAccessManager(authority());
        bool functionHasItsOwnRole = manager.getTargetFunctionRole(address(this), moduleFunction) != 0;
        if (!functionHasItsOwnRole) return false;

        (bool mayCallNow,) = manager.canCall(caller, address(this), moduleFunction);
        return mayCallNow;
    }

    /// @dev Forwards `callData` to a bound `_module`. No caller check: wrappers enforce it.
    function _callModuleFunction(bytes calldata callData, address _module) internal {
        ModuleSetLib.callModuleFunction(callData, _module);
    }

    /// @dev An address with no code has no supply. A compliance is bound to the token's predicted address before
    ///  the token is deployed, and a spare compliance is prepared by binding a placeholder then unbinding it.
    function _hasSupply(address token) private view returns (bool) {
        return token.code.length != 0 && IToken(token).totalSupply() != 0;
    }

    function _moduleSet() private pure returns (ModuleSetLib.ModuleSet storage) {
        return ModuleSetLib.layout();
    }

}
