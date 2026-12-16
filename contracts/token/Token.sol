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
import { ISettlementHandler } from "../interop/ISettlementHandler.sol";
import { ITREXMessaging } from "../interop/ITREXMessaging.sol";
import { TREXMessaging } from "../interop/TREXMessaging.sol";
import { TREXMessagingLib } from "../interop/TREXMessagingLib.sol";
import { ERC3643ErrorsLib } from "../libraries/ERC3643ErrorsLib.sol";
import { ErrorsLib } from "../libraries/ErrorsLib.sol";
import { EventsLib } from "../libraries/EventsLib.sol";
import { MessageTypesLib } from "../libraries/MessageTypesLib.sol";
import { ITREXRegistry } from "../registry/interface/ITREXRegistry.sol";
import {
    AccessManagedOwnableBase,
    AccessManagedOwnableUpgradeable
} from "../utils/AccessManagedOwnableUpgradeable.sol";
import { IToken } from "./IToken.sol";
import { TokenDelegationLib } from "./TokenDelegationLib.sol";
import { TokenGuardsLib } from "./TokenGuardsLib.sol";
import { TokenLedgerLib } from "./TokenLedgerLib.sol";
import { TokenRecoveryLib } from "./TokenRecoveryLib.sol";

/// @title Token
/// @dev The T-REX security token: OpenZeppelin's {ERC3643Upgradeable} plus AccessManager authorization,
/// validation on the collaborator setters, the spender check on `transferFrom`, the T-REX recovery policy,
/// ERC-2612 permit, ERC-165, and the bridged ledger the ERC-7786 messaging endpoint settles onto.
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
    function setRoute(bytes2 chainType, bytes calldata chainReference, address gateway) external restricted {
        _setRoute(chainType, chainReference, gateway);
    }

    /// @inheritdoc ITREXMessaging
    function setFastRoute(bytes2 chainType, bytes calldata chainReference, address gateway) external restricted {
        _setFastRoute(chainType, chainReference, gateway);
    }

    /// @inheritdoc ITREXMessaging
    function setPeer(bytes32 chainKey, bytes calldata peer) external restricted {
        _setPeer(chainKey, peer);
    }

    /// @inheritdoc ITREXMessaging
    /// @dev Bound to the pauser, like `pause` and `unpause`: it is the per-chain brake, the one the token pulls on
    ///  its own when a chain reports something already accounted for, and only an agent releases it.
    function setInboundPaused(bytes32 chainKey, bool pause) external restricted {
        _setInboundPaused(chainKey, pause);
    }

    /* ----- Interop Dispatch ----- */

    /// @dev Sends a compliance validation to this token's peer on `chainKey`, on its fast route when set, pinning
    /// its final route.
    ///
    /// The reference side has two contracts with something to say, the compliance and the token, but
    /// the wire has one author: the token. Compliance therefore dispatches through here, and the peer
    /// only ever has to trust a single reference address. A cross-chain validation is dispatched once
    /// per involved chain, under the same `validationId`, and each leg pins its own route.
    ///
    /// Callable by the bound compliance alone. No role opens this door: a validation body and the id it
    /// travels under are the compliance's to author, and a human holding the selector could otherwise
    /// forge either, or pin a route under an id the compliance has not reached yet. Reverts when the
    /// chain was never opened, or when this validation already went out toward `chainKey` through
    /// another gateway.
    function dispatchComplianceValidation(bytes32 chainKey, bytes32 validationId, bytes calldata body)
        external
        returns (bytes32)
    {
        require(_msgSender() == address(compliance()), ErrorsLib.SenderNotCompliance(_msgSender()));

        return _sendComplianceValidation(chainKey, validationId, body);
    }

    /// @inheritdoc IToken
    /// @dev The native burn happens here, the only part the library cannot reach; {TokenDelegationLib-delegateOut}
    ///  then checks the burn stayed inside the free balance, credits the bridged position, checks the wallets, tells
    ///  the compliance, commits and sends the instruction. One transaction, so a refusal anywhere undoes the burn,
    ///  and the satellite is never told to mint what this chain still holds. It is the only way a native position
    ///  reaches a satellite, and `totalSupply` never moves.
    function delegateOut(address holder, bytes calldata toWallet, uint256 amount)
        external
        whenNotPaused
        nonReentrant
        returns (bytes32)
    {
        ITREXRegistry registry = ITREXRegistry(address(identityRegistry()));
        if (_msgSender() != holder && _msgSender() != address(registry.identity(holder))) {
            _checkCanCallSelector(this.delegateOut.selector);
        }
        require(!isFrozen(holder), ERC3643FrozenWallet(holder));

        ERC20Upgradeable._update(holder, address(0), amount);

        return TokenDelegationLib.delegateOut(holder, toWallet, amount);
    }

    /// @inheritdoc IToken
    /// @dev No pause guard: an instruction moves nothing here. The proof that answers it is applied only once the
    ///  token is unpaused, and stays deliverable until then.
    function instructRecall(bytes calldata wallet, uint256 amount, address nativeWallet)
        external
        restricted
        returns (uint256)
    {
        return TokenDelegationLib.instructRecall(wallet, amount, nativeWallet);
    }

    /// @inheritdoc IToken
    /// @dev No pause guard, like {instructRecall}: a resend moves nothing.
    function resend(uint8 kind, uint256 id, bytes calldata data) external restricted returns (bytes32) {
        return TokenDelegationLib.resend(kind, id, data);
    }

    /// @inheritdoc IToken
    function settleValidation(bytes calldata from, bytes calldata to, uint256 amount, bytes32 validationId)
        external
        whenNotPaused
    {
        _requireBoundCompliance();
        _settle(from, to, amount, validationId);
    }

    /// @inheritdoc IToken
    /// @dev No pause guard: a brake is applied under any state, as it is at delivery.
    function applyVerdict(bytes32 chainKey, ISettlementHandler.Verdict verdict) external {
        _requireBoundCompliance();
        _applyVerdict(chainKey, verdict);
    }

    /// @inheritdoc IToken
    function holdInTransit(bytes calldata from, uint256 amount, bytes32 validationId, uint256 reserved)
        external
        whenNotPaused
    {
        _requireBoundCompliance();
        TokenLedgerLib.holdInTransit(from, amount, validationId, reserved);
    }

    /* ----- Ledger Views ----- */

    /// @inheritdoc IERC20
    /// @dev The whole issuance: the native ERC-20 supply plus every position on a satellite. A delegation-out, a
    ///  recall or either native-side settlement leg moves between the two terms and never changes the sum; only a
    ///  mint or a burn does.
    ///
    ///  The register reports the issuance, not the native float, and the events say so at the cost of one
    ///  trade-off. A native-to-bridged move emits `Transfer(holder, 0x0)` deliberately: that is what makes
    ///  `balanceOf` drop visibly and keeps every ERC-20 balance indexer correct. The price is that a supply
    ///  derived by summing `Transfer` events under-reports by `totalBridged`; `DelegatedOut`, `Recalled` and
    ///  `SettledToNative` are the reconciliation for anyone deriving it that way, and
    ///  `totalSupply() - totalBridged()` is the native float. An escrow address holding the delegated float
    ///  would keep Transfer-summing whole and was rejected: it would show the token holding its own supply.
    ///  `INV-7` sums the buckets to this figure and asserts that escrow is never there; `INV-8` holds
    ///  `totalBridged` to the positions, whichever transition moved it.
    function totalSupply() public view override(ERC20Upgradeable, IERC20) returns (uint256) {
        return super.totalSupply() + TokenLedgerLib.layout().totalBridged;
    }

    /// @inheritdoc IToken
    function freeBalanceOf(address wallet) public view returns (uint256) {
        return balanceOf(wallet) - getFrozenTokens(wallet);
    }

    /// @inheritdoc IToken
    function bridgedBalanceOf(bytes calldata wallet) external view returns (uint256) {
        return TokenLedgerLib.bridgedBalanceOf(wallet);
    }

    /// @inheritdoc IToken
    function returnHeldInTransit(bytes calldata to, bytes32 validationId) external whenNotPaused {
        _requireBoundCompliance();
        TokenLedgerLib.returnHeldInTransit(to, validationId);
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
    /// @dev No pause guard: a reservation moves no tokens, it only records what a validation may later draw.
    ///  Issuance itself is allowed while the token is paused, and the reservation has to follow it, or a paused
    ///  token would issue validations with nothing held against the wallet they draw from.
    function reserveForValidation(bytes calldata wallet, uint256 amount) external {
        _requireBoundCompliance();
        TokenLedgerLib.reserve(wallet, amount);
    }

    /// @inheritdoc IToken
    /// @dev No pause guard, for the reason `reserveForValidation` gives: a discard while the token is paused
    ///  must still give the wallet its room back.
    function releaseFromValidation(bytes calldata wallet, uint256 amount) external {
        _requireBoundCompliance();
        TokenLedgerLib.release(wallet, amount);
    }

    /// @inheritdoc IToken
    function totalBridged() external view returns (uint256) {
        return TokenLedgerLib.layout().totalBridged;
    }

    /// @inheritdoc IToken
    function inTransitOf(bytes32 validationId) external view returns (uint256) {
        return TokenLedgerLib.layout().inTransit[validationId];
    }

    /// @inheritdoc IToken
    function totalInTransit() external view returns (uint256) {
        return TokenLedgerLib.layout().totalInTransit;
    }

    /// @inheritdoc IToken
    function pendingRecall(uint256 recallId) external view returns (TokenLedgerLib.PendingRecall memory) {
        return TokenLedgerLib.layout().recalls[recallId];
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
    // themselves; the entry points that reach them do. Those are `_handleSettlement`, `settleValidation`,
    // `holdInTransit`, `delegateOut` and `_handleBurnProof`, each of which requires the token not to be paused,
    // so that the pause halts every movement between wallets, native or satellite, while mints and burns stay
    // allowed.

    /// @dev Applies the settled leg of a validation: `from`'s satellite position down, and either `to`'s free
    ///  balance up when `to` is on the reference chain (a native mint, `Transfer(0x0, to)`, and a distinct event
    ///  because ownership moves between identities), or `to`'s satellite position up otherwise (a bridged
    ///  transfer, nothing native). `validationId` is the validation the settlement consumed. The calling flow
    ///  owns the lifecycle; the ledger checks the buckets and the envelopes only. There is no mirror leaving a
    ///  native wallet: the compliance issues no validation whose sender is native, so the satellite executing
    ///  one always holds the position it moves. The one path every settlement takes, {settleValidation} adding
    ///  only the caller and pause checks.
    function _settle(bytes calldata from, bytes calldata to, uint256 amount, bytes32 validationId) internal {
        (bool toNative, address recipient, bytes32 fromKey) = TokenLedgerLib.settle(from, to, amount, validationId);
        if (!toNative) return;

        ERC20Upgradeable._update(address(0), recipient, amount);

        emit EventsLib.SettledToNative(fromKey, recipient, validationId, from, amount);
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
        _moveAddressFrozen(lostWallet, newWallet);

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

    /// @dev Carries the lost wallet's frozen flag onto the new wallet, leaving a new wallet that is frozen already
    ///  as it is. The token is recorded as the actor in both events.
    function _moveAddressFrozen(address lostWallet, address newWallet) private {
        if (!isFrozen(lostWallet)) return;
        _setAddressFrozen(lostWallet, false, address(this));
        if (!isFrozen(newWallet)) _setAddressFrozen(newWallet, true, address(this));
    }

    /// @inheritdoc TREXMessaging
    /// @dev The destination is structural: the bound compliance owns the slot lifecycle, so an attributed
    ///      settlement goes there and nowhere else. It is forwarded as decoded, by the linked messaging
    ///      library and with the token as the caller; classifying it against the stored validation is the
    ///      compliance's business, not the token's.
    ///
    ///      While the token is paused nothing is applied: the delivery reverts and stays deliverable, so an
    ///      incident under investigation settles nothing. When the compliance reports a replayed settlement, the
    ///      chain that sent it is misbehaving and everything it reports is suspect: the token stops taking that
    ///      chain's messages until an agent has investigated and called `setInboundPaused(chainKey, false)`. The
    ///      same brake answers every leg the compliance cannot account for, an id never issued included: a
    ///      validation id is a function of the request, so an unknown one is that chain's to explain, see
    ///      {ISettlementHandler-handleSettlement}.
    function _handleSettlement(bytes32 chainKey, bytes memory body) internal override whenNotPaused nonReentrant {
        _applyVerdict(chainKey, TREXMessagingLib.forwardSettlement(address(compliance()), chainKey, body));
    }

    /// @inheritdoc TREXMessaging
    /// @dev The recall path: the proof is judged against the instruction it answers and the bridged position
    ///      debited, see {TokenDelegationLib-consumeBurnProof}, then the native wallet that instruction named is
    ///      minted to, so a recall never moves ownership or `totalSupply`. The mint stays on the raw `_update`,
    ///      so the modules do not see a plain mint for tokens they never saw burned; the compliance is told a
    ///      `RECALL` instead, native wallet to the same native wallet, the exact inverse of the `DELEGATION`.
    ///      `consumeBurnProof` runs `syncOwner` before the mint, so the owner follow inside `agentTransferred`
    ///      finds nothing left to settle. Same pause policy as {_handleSettlement}: a paused token leaves the
    ///      proof deliverable, a proof for a recall already settled pauses the chain's inbound, a proof for a
    ///      recall never issued pauses the token. A duplicate of a settled proof changes nothing.
    function _handleBurnProof(bytes32 chainKey, bytes memory body)
        internal
        virtual
        override
        whenNotPaused
        nonReentrant
    {
        (ISettlementHandler.Verdict verdict, address nativeWallet, uint256 amount) =
            TokenDelegationLib.consumeBurnProof(chainKey, body);
        if (verdict != ISettlementHandler.Verdict.None) {
            _applyVerdict(chainKey, verdict);
            return;
        }
        if (amount == 0) return;
        ERC20Upgradeable._update(address(0), nativeWallet, amount);
        _reportAgentMovement(nativeWallet, nativeWallet, amount, MovementKindLib.RECALL);
    }

    /// @dev {TokenGuardsLib-checkOnchainID}, from `init` and from the setter. One function for both because every
    ///  separate call into a linked library is compiled in full, and the token sits at the contract size limit.
    function _checkOnchainID(address identityRegistryAddress, address onchainIdAddress) private view {
        TokenGuardsLib.checkOnchainID(identityRegistryAddress, onchainIdAddress);
    }

    /// @dev Tells the compliance about a movement an agent made, so the modules can leave it out of what they
    ///  count against the investor. One function for the forced transfer, the recovery and the recall, for the
    ///  reason {_checkOnchainID} gives.
    function _reportAgentMovement(address from, address to, uint256 amount, uint8 kind) private {
        IModularCompliance(address(compliance())).agentTransferred(from, to, amount, kind);
    }

    /// @dev The two brakes a handler can ask for, see {ISettlementHandler-Verdict}.
    function _applyVerdict(bytes32 chainKey, ISettlementHandler.Verdict verdict) private {
        if (verdict == ISettlementHandler.Verdict.HaltToken) _pause();
        else if (verdict == ISettlementHandler.Verdict.PauseChain) _setInboundPaused(chainKey, true);
    }

    /// @inheritdoc IERC3643
    function version() public pure override(ERC3643Upgradeable, IERC3643) returns (string memory) {
        return VERSION;
    }

    function _EIP712Name() internal view override returns (string memory) {
        return name();
    }

}
