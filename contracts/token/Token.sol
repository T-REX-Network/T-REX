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

import {
    ERC20PermitUpgradeable,
    ERC20Upgradeable,
    IERC20Permit
} from "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC20PermitUpgradeable.sol";
import { ERC3643Upgradeable } from "@openzeppelin/contracts-upgradeable/token/ERC3643/ERC3643Upgradeable.sol";
import { IERC3643, IERC3643Compliance, IERC3643Identity } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { IERC20Errors } from "@openzeppelin/contracts/interfaces/IERC6093.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { IERC20Metadata } from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import { ReentrancyGuardTransient } from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";

import { IModularCompliance } from "../compliance/modular/IModularCompliance.sol";
import { MovementKindLib } from "../compliance/modular/MovementKindLib.sol";
import { ITREXMessaging } from "../interop/ITREXMessaging.sol";
import { TREXMessaging } from "../interop/TREXMessaging.sol";
import { TREXMessagingLib } from "../interop/TREXMessagingLib.sol";
import { ERC3643ErrorsLib } from "../libraries/ERC3643ErrorsLib.sol";
import { ErrorsLib } from "../libraries/ErrorsLib.sol";
import { EventsLib } from "../libraries/EventsLib.sol";
import { MessageTypesLib } from "../libraries/MessageTypesLib.sol";
import {
    AccessManagedOwnableBase,
    AccessManagedOwnableUpgradeable
} from "../utils/AccessManagedOwnableUpgradeable.sol";
import { IToken } from "./IToken.sol";
import { TokenGuardsLib } from "./TokenGuardsLib.sol";
import { TokenLedgerLib } from "./TokenLedgerLib.sol";
import { TokenRecoveryLib } from "./TokenRecoveryLib.sol";

/// @title Token
/// @dev The T-REX security token: OpenZeppelin's {ERC3643Upgradeable} plus AccessManager authorization,
/// validation on the collaborator setters, the spender check on `transferFrom`, the T-REX recovery policy,
/// ERC-2612 permit, ERC-165, and the away ledger the ERC-7786 receipts are applied to.
contract Token is
    ERC3643Upgradeable,
    ERC20PermitUpgradeable,
    ReentrancyGuardTransient,
    AccessManagedOwnableUpgradeable,
    TREXMessaging,
    IToken
{

    string internal constant VERSION = "5.0.0";

    constructor() {
        _disableInitializers();
    }

    function init(
        string memory tokenName,
        string memory tokenSymbol,
        uint8 tokenDecimals,
        address identityRegistryAddress,
        address complianceAddress,
        address trustedGatewayRegistryAddress,
        address onchainIdAddress,
        address accessManagerAddress
    ) external initializer {
        require(
            identityRegistryAddress != address(0) && complianceAddress != address(0)
                && accessManagerAddress != address(0),
            ErrorsLib.ZeroAddress()
        );
        require(bytes(tokenName).length > 0 && bytes(tokenSymbol).length > 0, ErrorsLib.EmptyString());
        require(tokenDecimals <= 18, ErrorsLib.DecimalsOutOfRange(tokenDecimals));

        // Name and symbol are written through the ERC-20 setters by name, like the ERC-3643 ones below: `__ERC20_init`
        // would go through the ERC-3643 overrides and emit `UpdatedTokenInformation` twice with no decimals yet.
        ERC20Upgradeable._setName(tokenName);
        ERC20Upgradeable._setSymbol(tokenSymbol);
        __ERC20Permit_init(tokenName);
        __Pausable_init();
        __AccessManaged_init(accessManagerAddress);

        TokenLedgerLib.layout().decimals = tokenDecimals;
        // The base setters are called by name so that the T-REX overrides below do not run: there is no previous
        // compliance to unbind, and the deployer binds the compliance separately. No `ComplianceAdded` is emitted
        // for this first compliance. The ONCHAINID write is the one that emits `UpdatedTokenInformation`.
        ERC3643Upgradeable._setIdentityRegistry(identityRegistryAddress);
        ERC3643Upgradeable._setCompliance(complianceAddress, false);
        ERC3643Upgradeable._setOnchainID(onchainIdAddress);
        // The ONCHAINID was written without the setter's check. A token deployed outside the factory could
        // otherwise start out pointing at another token's identity.
        _checkOnchainID(identityRegistryAddress, onchainIdAddress);

        // The network's registry, fixed for the token's lifetime: no role can move it afterwards.
        _setTrustedGatewayRegistry(trustedGatewayRegistryAddress);

        _pause();
    }

    /* ----- Main token properties ----- */

    /// @inheritdoc IERC20Metadata
    function decimals() public view override returns (uint8) {
        return TokenLedgerLib.layout().decimals;
    }

    /* ----- Interop Configuration ----- */

    /// @inheritdoc ITREXMessaging
    function setReceiptBridge(
        bytes2 chainType,
        bytes calldata chainReference,
        address bridge,
        uint64 awayChainSelector,
        bytes calldata awayReceiptBridge
    ) external restricted {
        _setReceiptBridge(chainType, chainReference, bridge, awayChainSelector, awayReceiptBridge);
    }

    /// @inheritdoc ITREXMessaging
    function removeReceiptBridge(bytes32 chainKey) external restricted {
        _removeReceiptBridge(chainKey);
    }

    /// @inheritdoc ITREXMessaging
    function setTicketBridge(bytes2 chainType, bytes calldata chainReference, address bridge) external restricted {
        _setTicketBridge(chainType, chainReference, bridge);
    }

    /// @inheritdoc ITREXMessaging
    function setPeer(bytes32 chainKey, bytes calldata peer, bool replacesAHostilePeer) external restricted {
        _setPeer(chainKey, peer, replacesAHostilePeer);
    }

    /* ----- Interop Dispatch ----- */

    /// @dev Sends a ticket the compliance put on the ticket bridge to this token's peer on `chainKey`, pinning the
    /// half to the receipt bridge and the peer. The compliance chooses the route at the ask; a ticket on the receipt
    /// bridge goes through {sendOnReceiptBridge}.
    ///
    /// The reference side has two contracts with something to say, the compliance and the token, but
    /// the wire has one author: the token. Compliance therefore dispatches through here, and the peer
    /// only ever has to trust a single reference address. A ticket goes to the sender's away chain only.
    ///
    /// Callable by the bound compliance alone, for a ticket's first send and each ask for its receipt. No role
    /// opens this door: a ticket body and the id it travels under are the compliance's to author, and a human
    /// holding the selector could otherwise forge either, or pin a route under an id the compliance has not
    /// reached yet. Reverts when the chain was never opened.
    function sendOnTicketBridge(bytes32 chainKey, bytes32 ticketId, bytes calldata body) external returns (bytes32) {
        require(_msgSender() == address(compliance()), ErrorsLib.SenderNotCompliance(_msgSender()));

        return _sendComplianceTicket(chainKey, ticketId, body);
    }

    /// @inheritdoc IToken
    function sendOnReceiptBridge(
        bytes32 chainKey,
        bytes32 halfKey,
        MessageTypesLib.Message messageType,
        bytes calldata body
    ) external returns (bytes32) {
        _requireBoundCompliance();
        return TREXMessagingLib.sendOnReceiptBridge(chainKey, halfKey, messageType, body);
    }

    /// @inheritdoc IToken
    function finishMove(bytes calldata from, bytes calldata to, uint256 amount, bytes32 ticketId)
        external
        whenNotPaused
    {
        _requireBoundCompliance();
        _applyMove(from, to, amount, ticketId);
    }

    /// @inheritdoc IToken
    function putOnHold(bytes calldata from, uint256 amount, bytes32 ticketId) external whenNotPaused {
        _requireBoundCompliance();
        TokenLedgerLib.putOnHold(from, amount, ticketId);
    }

    /// @inheritdoc IToken
    /// @dev The burn stays on the raw `_update`: the compliance tells the trackers once, when the move is done.
    function burnOntoHold(bytes calldata from, uint256 amount, bytes32 ticketId) external whenNotPaused {
        _requireBoundCompliance();
        address holder = TokenLedgerLib.holdFromHome(from, amount, ticketId);
        ERC20Upgradeable._update(holder, address(0), amount);
    }

    /* ----- Ledger Views ----- */

    /// @inheritdoc IERC20
    /// @dev The whole issuance: the native ERC-20 supply, plus every away balance, plus the money on hold.
    ///  A home wallet's move out, a bring home or a move ending at home moves between these three terms and never
    ///  changes the sum; only a mint or a burn does.
    ///
    ///  The register reports the issuance, not the native float, and the events say so at the cost of one
    ///  trade-off. A move from home to an away wallet emits `Transfer(holder, 0x0)` deliberately: that is what makes
    ///  `balanceOf` drop visibly and keeps every ERC-20 balance indexer correct. The price is that a supply
    ///  derived by summing `Transfer` events under-reports by `totalAwayBalance + totalOnHold`; `PutOnHold` and
    ///  `MovedToHomeWallet` make up the difference for anyone deriving it that way, and
    ///  `totalSupply() - totalAwayBalance() - totalOnHold()` is the native float. An escrow address holding the delegated float
    ///  would keep Transfer-summing whole and was rejected: it would show the token holding its own supply.
    ///  The three terms always add up to this figure, and no escrow address ever holds part of it; the total away
    ///  balance always matches the positions the compliance counts, whichever move changed it.
    function totalSupply() public view override(ERC20Upgradeable, IERC20) returns (uint256) {
        TokenLedgerLib.TokenStorage storage tokenStorage = TokenLedgerLib.layout();
        return super.totalSupply() + tokenStorage.totalAwayBalance + tokenStorage.totalOnHold;
    }

    /// @inheritdoc IToken
    function freeBalanceOf(address wallet) public view returns (uint256) {
        return balanceOf(wallet) - getFrozenTokens(wallet);
    }

    /// @inheritdoc IToken
    function awayBalanceOf(bytes calldata wallet) external view returns (uint256) {
        return TokenLedgerLib.awayBalanceOf(wallet);
    }

    /// @inheritdoc IToken
    function reservedOf(bytes calldata wallet) external view returns (uint256) {
        return TokenLedgerLib.reservedOf(wallet);
    }

    /// @inheritdoc IToken
    function availableOf(bytes calldata wallet) public view returns (uint256) {
        return TokenLedgerLib.availableOf(wallet);
    }

    /// @inheritdoc IToken
    /// @dev No pause guard of its own: a reservation moves no tokens, it only records what a ticket may later draw.
    ///  The compliance refuses asks and bring homes while the token is paused, so no reservation is made then.
    function reserveForTicket(bytes calldata wallet, uint256 amount) external {
        _requireBoundCompliance();
        TokenLedgerLib.reserve(wallet, amount);
    }

    /// @inheritdoc IToken
    /// @dev No pause guard of its own: the compliance refuses cancels while the token is paused, but an approver's
    ///  answer that narrows or refuses a ticket waiting for approval still gives the wallet its room back then.
    function releaseFromTicket(bytes calldata wallet, uint256 amount) external {
        _requireBoundCompliance();
        TokenLedgerLib.release(wallet, amount);
    }

    /// @inheritdoc IToken
    function setUncountedCredit(bytes32 walletKey, uint256 amount) external {
        _requireBoundCompliance();
        TokenLedgerLib.layout().uncountedCredit[walletKey] = amount;
        emit EventsLib.UncountedCreditSet(walletKey, amount);
    }

    /// @inheritdoc IToken
    function uncountedCreditOf(bytes32 walletKey) external view returns (uint256) {
        return TokenLedgerLib.layout().uncountedCredit[walletKey];
    }

    /// @inheritdoc IToken
    function totalAwayBalance() external view returns (uint256) {
        return TokenLedgerLib.layout().totalAwayBalance;
    }

    /// @inheritdoc IToken
    function onHoldOf(bytes32 ticketId) external view returns (uint256) {
        return TokenLedgerLib.layout().onHold[ticketId];
    }

    /// @inheritdoc IToken
    function totalOnHold() external view returns (uint256) {
        return TokenLedgerLib.layout().totalOnHold;
    }

    /* ----- Transfer Functions ----- */

    /// @inheritdoc IERC20
    /// @dev The bound modules vet the spender before the allowance is spent: a `SPENDER` module may refuse
    ///      the caller even when the transfer itself would comply.
    ///      A direct {transfer} never reaches this path, so it carries no spender check and no extra gas.
    /// @param from address the tokens are taken from
    /// @param to address the tokens are sent to
    /// @param value amount of tokens moved
    /// @return true when the transfer succeeded
    function transferFrom(address from, address to, uint256 value)
        public
        override(ERC20Upgradeable, IERC20)
        returns (bool)
    {
        require(
            IModularCompliance(address(compliance())).canSpenderCall(_msgSender(), from, to, value),
            ErrorsLib.SpenderNotAllowed(_msgSender(), from, to, value)
        );

        return super.transferFrom(from, to, value);
    }

    /// @notice Moves tokens out of a wallet on behalf of the investor's own identity.
    /// @dev The identity itself must be the caller: it is an ERC-7579 account, so the call already carries
    ///      the account's own authentication. A key holder calling the token directly is just another caller.
    /// @dev No allowance is read or written, and the spender gate never runs: it vets third-party spenders,
    ///      and the owner's own identity is not one. `approve`, `transferFrom` and `permit` stay plain ERC-20.
    /// @dev Carries no revocation gate of its own. A wallet revoked in ONCHAINID still resolves here whenever
    ///      it holds a local registration, and it can still {transfer} out, so gating this path alone would be
    ///      bypassable rather than protective. Revoked wallets are a token-wide policy question, not this
    ///      function's.
    /// @param from wallet the tokens are taken from, linked to the calling identity
    /// @param to address the tokens are sent to
    /// @param amount number of tokens moved
    /// @return true when the transfer succeeded
    function identityTransfer(address from, address to, uint256 amount) external returns (bool) {
        // An unlinked wallet resolves to the zero identity. No caller can be the zero address, so the sender
        // check alone already rejects it; the explicit guard keeps the zero identity from ever authorizing
        // itself if `_msgSender()` is later overridden.
        IERC3643Identity identity = identityRegistry().identity(from);
        require(
            address(identity) != address(0) && _msgSender() == address(identity),
            ErrorsLib.NotLinkedIdentity(from, _msgSender())
        );
        _transfer(from, to, amount);
        // Emitted after the move so the operator event follows `Transfer`, the ordering {_forcedTransfer} keeps.
        emit EventsLib.IdentityTransfer(address(identity), from, to, amount);

        return true;
    }

    /* ----- Ledger Transitions ----- */

    // Pause policy for everything below: the transitions move balances without {_update} and check no pause
    // themselves; the entry points that reach them do. Those are `finishMove`, `putOnHold` and `burnOntoHold`, each
    // of which requires the token not to be paused, so that the pause halts every movement between wallets, native or
    // away chain, while mints and burns stay allowed.

    /// @dev Ends a move: the amount leaves the ticket's hold, or `from`'s away balance for a move inside one away
    ///  chain, and either lands on `to`'s free balance when `to` is on this chain (a native mint, `Transfer(0x0,
    ///  to)`, and a distinct event because ownership moves between identities), or on `to`'s away balance otherwise
    ///  (nothing native). `ticketId` is the ticket of the move. The compliance owns the lifecycle; the ledger checks
    ///  the buckets and the envelopes only. The one path every move's end takes, {finishMove} adding only the caller
    ///  and pause checks.
    function _applyMove(bytes calldata from, bytes calldata to, uint256 amount, bytes32 ticketId) internal {
        (bool toNative, address recipient, bytes32 fromKey) = TokenLedgerLib.applyMove(from, to, amount, ticketId);
        if (!toNative) return;

        ERC20Upgradeable._update(address(0), recipient, amount);

        emit EventsLib.MovedToHomeWallet(fromKey, recipient, ticketId, from, amount);
    }

    /// @dev The ledger entry points only the bound compliance may call, which classified the movement first.
    function _requireBoundCompliance() private view {
        require(_msgSender() == address(compliance()), ErrorsLib.OnlyBoundCompliance());
    }

    /* ----- Utility Functions ----- */

    /// @inheritdoc AccessManagedOwnableBase
    function supportsInterface(bytes4 interfaceId) public view virtual override returns (bool) {
        return interfaceId == type(IERC20).interfaceId || interfaceId == type(IERC3643).interfaceId
            || interfaceId == type(IERC20Permit).interfaceId || super.supportsInterface(interfaceId);
    }

    /* ----- OpenZeppelin ERC-3643 hook implementations ----- */

    /// @dev Guards the base's compliance check, balance move and compliance notification. A module hook is arbitrary
    ///  code: reentering, it could make a later stateful module judge two operations against accounting that
    ///  records neither yet. Batches call this in a loop, not nested, so the guard clears between items.
    function _update(address from, address to, uint256 value)
        internal
        override(ERC3643Upgradeable, ERC20Upgradeable)
        nonReentrant
    {
        super._update(from, to, value);
    }

    /// @dev Every ERC-3643 admin function asks the AccessManager about its own selector, except the batches,
    ///  which ask about their single-item counterpart: `batchMint` needs whatever `mint` needs.
    function _checkAdmin() internal override {
        _checkCanCallSelector(_singleItemSelector(msg.sig));
    }

    /// @dev The selector a batch entry point is authorized as. Any other selector is authorized as itself.
    function _singleItemSelector(bytes4 calledSelector) private pure returns (bytes4) {
        if (calledSelector == this.batchMint.selector) return this.mint.selector;
        if (calledSelector == this.batchBurn.selector) return this.burn.selector;
        if (calledSelector == this.batchForcedTransfer.selector) return this.forcedTransfer.selector;
        if (calledSelector == this.batchSetAddressFrozen.selector) return this.setAddressFrozen.selector;
        if (calledSelector == this.batchFreezePartialTokens.selector) return this.freezePartialTokens.selector;
        if (calledSelector == this.batchUnfreezePartialTokens.selector) return this.unfreezePartialTokens.selector;
        return calledSelector;
    }

    /// @dev T-REX rejects an empty name. Changing it rotates the EIP-712 domain separator,
    ///  invalidating outstanding ERC-2612 permit signatures.
    function _setName(string memory tokenName) internal override(ERC20Upgradeable, ERC3643Upgradeable) {
        require(bytes(tokenName).length > 0, ErrorsLib.EmptyString());
        super._setName(tokenName);
    }

    /// @dev T-REX rejects an empty symbol.
    function _setSymbol(string memory tokenSymbol) internal override(ERC20Upgradeable, ERC3643Upgradeable) {
        require(bytes(tokenSymbol).length > 0, ErrorsLib.EmptyString());
        super._setSymbol(tokenSymbol);
    }

    /// @dev Adds T-REX validation to the standard setter. Investors find the token through its ONCHAINID, so
    ///  the token may only point at the identity the IdentityFactory binds to it, never at another token's.
    function _setOnchainID(address onchainIdAddress) internal override {
        _checkOnchainID(address(identityRegistry()), onchainIdAddress);
        super._setOnchainID(onchainIdAddress);
    }

    /// @dev Adds T-REX validation to the standard setter. A wrong registry halts the token, since
    ///  `isVerified` is called on every transfer, so the target must advertise the standard interface
    ///  and share this token's authority. `onlySharedAuthority` is a misconfiguration guard only:
    ///  `authority()` is spoofable.
    ///
    ///  A token with supply keeps its registry. The compliance attributes every position through it, so a
    ///  registry that binds wallets differently would leave positions under identities no wallet resolves
    ///  to any more. Wallet bindings are changed in the registry the token has, never by swapping it.
    ///
    ///  The new registry's IdentityFactory must bind the token to the ONCHAINID the token holds, the rule of
    ///  {_setOnchainID} seen from the other side: whichever of the two changes, the token never points at an
    ///  identity its registry's factory does not bind to it.
    function _setIdentityRegistry(address identityRegistryAddress)
        internal
        override
        onlySharedAuthority(identityRegistryAddress)
    {
        TokenGuardsLib.checkIdentityRegistry(
            address(identityRegistry()), identityRegistryAddress, totalSupply(), onchainID()
        );

        super._setIdentityRegistry(identityRegistryAddress);
    }

    /// @dev Adds T-REX validation and the bind/unbind handshake to the standard setter. A compliance
    ///  already bound to a different token would make every transferred/created/destroyed hook revert
    ///  (onlyBoundedToken), silently breaking transfers after the swap.
    ///
    ///  A token with supply keeps its compliance. The compliance keeps every identity's position from the
    ///  token's first mint and has no seeding step, so a new one would start every holder at zero and every
    ///  rule over the ledger would be wrong from the first transfer. A circulating token's compliance is
    ///  upgraded in place through its beacon, or changed through its modules.
    function _setCompliance(address complianceAddress, bool emitEvent)
        internal
        override
        onlySharedAuthority(complianceAddress)
    {
        TokenGuardsLib.prepareCompliance(address(compliance()), complianceAddress, totalSupply());

        // The event lands after the bind so that it only ever reports a binding that succeeded.
        super._setCompliance(complianceAddress, false);
        IERC3643Compliance(complianceAddress).bindToken(address(this));
        if (emitEvent) emit ComplianceAdded(complianceAddress);
    }

    /// @dev Rejects freezing more than the free balance, where the base would freeze less than asked without a
    ///  word: an agent always freezes exactly the amount it named, or nothing.
    function _freezePartialTokens(address userAddress, uint256 amount) internal override {
        uint256 availableBalance = freeBalanceOf(userAddress);
        require(
            amount <= availableBalance, IERC20Errors.ERC20InsufficientBalance(userAddress, availableBalance, amount)
        );
        super._freezePartialTokens(userAddress, amount);
    }

    /// @dev Rejects unfreezing more than is frozen with a named error, where the base would revert with a panic.
    function _unfreezePartialTokens(address userAddress, uint256 amount) internal override {
        uint256 frozenAmount = getFrozenTokens(userAddress);
        require(frozenAmount >= amount, ERC3643ErrorsLib.AmountAboveFrozenTokens(amount, frozenAmount));
        super._unfreezePartialTokens(userAddress, amount);
    }

    /// @inheritdoc IERC3643
    /// @dev The T-REX recovery policy replaces the base's checks: {TokenRecoveryLib-checkRecovery} also accepts a
    ///  lost wallet the registry does not know, when the new wallet already belongs to the investor.
    function recoveryAddress(address lostWallet, address newWallet, address investorOnchainId)
        public
        override(ERC3643Upgradeable, IERC3643)
        onlyAdmin
        returns (bool)
    {
        return _recoveryAddress(lostWallet, newWallet, investorOnchainId);
    }

    /// @dev The standard recovery with the T-REX preconditions in front, a wallet may not be recovered onto
    ///  itself, there must be something to recover, at least one of the two wallets must already be known
    ///  to the identity registry, and each known wallet must belong to `investorOnchainId`, and the move
    ///  reported to the modular compliance as an agent's movement, so the trackers can leave it out of what
    ///  they count against the investor.
    /// @dev Reimplements the base body instead of calling `super`: the registry conversation follows the T-REX
    ///  policy, and the compliance is told an agent's movement. The pause halts it, as it halts every movement
    ///  between wallets, and it carries the reentrancy guard because the compliance call bypasses {_update}.
    function _recoveryAddress(address lostWallet, address newWallet, address investorOnchainId)
        internal
        override
        whenNotPaused
        nonReentrant
        returns (bool)
    {
        uint256 investorTokens = balanceOf(lostWallet);
        TokenRecoveryLib.checkRecovery(identityRegistry(), lostWallet, newWallet, investorOnchainId, investorTokens);

        uint256 frozenTokens = getFrozenTokens(lostWallet);

        // The new wallet is registered before the move and the lost wallet is deleted after the compliance
        // call, so that during `agentTransferred` both wallets still resolve to the identities that hold and
        // receive the tokens. A module keyed by identity can then debit and credit through the registry.
        bool lostWalletLocal =
            TokenRecoveryLib.registerRecoveredWallet(identityRegistry(), lostWallet, newWallet, investorOnchainId);

        // The lost wallet's frozen amount is read above, before the move auto-unfreezes and zeroes it.
        _forceUpdate(lostWallet, newWallet, investorTokens);
        if (frozenTokens > 0) _freezePartialTokens(newWallet, frozenTokens);
        _freezeTheLostWallet(lostWallet, newWallet);

        _reportAgentMovement(lostWallet, newWallet, investorTokens, MovementKindLib.RECOVERY);

        if (lostWalletLocal) identityRegistry().deleteIdentity(lostWallet);

        emit RecoverySuccess(lostWallet, newWallet, investorOnchainId);
        return true;
    }

    /// @dev Adds the T-REX `ForcedTransfer` event to the standard forced transfer. It is emitted before
    ///  the compliance hook so that no module log can land between `Transfer` and this event.
    /// @dev Carries its own `nonReentrant` and `whenNotPaused` because it reimplements the base body
    ///  instead of calling `super`, so the base modifiers never run on this path. {_recoveryAddress} does
    ///  the same.
    function _forcedTransfer(address from, address to, uint256 amount)
        internal
        override
        whenNotPaused
        nonReentrant
        returns (bool)
    {
        require(identityRegistry().isVerified(to), ERC3643UnverifiedRecipient(to));
        _forceUpdate(from, to, amount);
        emit EventsLib.ForcedTransfer(_msgSender());
        // Reported as an agent's movement, so a module counting what the investor does can leave it out.
        _reportAgentMovement(from, to, amount, MovementKindLib.FORCED_TRANSFER);
        return true;
    }

    /// @dev Moves tokens without the pause, freeze, identity and compliance checks of {_update}, unfreezing just
    ///  enough of `from`'s frozen balance to cover the amount. Rejects the zero address on either side, as the
    ///  base's `_forcedTransfer` does, so a forced move never mints or burns.
    function _forceUpdate(address from, address to, uint256 amount) private {
        require(from != address(0), ERC20InvalidSender(address(0)));
        require(to != address(0), ERC20InvalidReceiver(address(0)));
        _autoUnfreezeFor(from, amount);
        ERC20Upgradeable._update(from, to, amount);
    }

    /// @dev Leaves the lost wallet frozen after every recovery, and gives the new wallet only a freeze the lost one
    ///  already had. A lost wallet bound only through the IdentityFactory is not deleted by recovery and stays
    ///  verified, so left unfrozen it would still be a working wallet for whoever holds its key. The token is recorded
    ///  as the actor in both events.
    function _freezeTheLostWallet(address lostWallet, address newWallet) private {
        bool lostWalletWasFrozen = isFrozen(lostWallet);
        if (!lostWalletWasFrozen) _setAddressFrozen(lostWallet, true, address(this));

        bool newWalletNeedsTheFreeze = lostWalletWasFrozen && !isFrozen(newWallet);
        if (newWalletNeedsTheFreeze) _setAddressFrozen(newWallet, true, address(this));
    }

    /// @inheritdoc TREXMessaging
    /// @dev The destination is structural: the bound compliance owns the slot lifecycle, so an attributed
    ///      receipt goes there and nowhere else. It is forwarded as decoded, by the linked messaging
    ///      library and with the token as the caller; classifying it against the stored ticket is the
    ///      compliance's business, not the token's.
    ///
    ///      No pause guard: while the token is stopped the compliance keeps the receipt waiting, with the bridge
    ///      and peer that delivered it, and applies nothing, see {IReceiptHandler-receiveReceipt}. Blocking the
    ///      away chain of a bad receipt is the compliance's too.
    function _handleReceipt(bytes32 chainKey, address bridge, bytes32 senderPeerKey, bytes memory body)
        internal
        override
        nonReentrant
    {
        TREXMessagingLib.forwardReceipt(address(compliance()), chainKey, bridge, senderPeerKey, body);
    }

    /// @dev {TokenGuardsLib-checkOnchainID}, from `init` and from the setter. One function for both because every
    ///  separate call into a linked library is compiled in full, and the token sits at the contract size limit.
    function _checkOnchainID(address identityRegistryAddress, address onchainIdAddress) private view {
        TokenGuardsLib.checkOnchainID(identityRegistryAddress, onchainIdAddress);
    }

    /// @dev Tells the compliance about a movement an agent made, so the modules can leave it out of what they
    ///  count against the investor. One function for the forced transfer and the recovery, for the reason
    ///  {_checkOnchainID} gives.
    function _reportAgentMovement(address from, address to, uint256 amount, uint8 kind) private {
        IModularCompliance(address(compliance())).agentTransferred(from, to, amount, kind);
    }

    /// @inheritdoc IERC3643
    function version() public pure override(ERC3643Upgradeable, IERC3643) returns (string memory) {
        return VERSION;
    }

    function _EIP712Name() internal view override returns (string memory) {
        return name();
    }

}
