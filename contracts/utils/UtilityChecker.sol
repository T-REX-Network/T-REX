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
// Copyright (C) 2023, Tokeny sàrl.
// Copyright (C) 2026 Digital Asset Operational Services ISAC Ltd. ("T-REX Network")
//
// This file is part of the T-REX smart contract suite. It derives from the
// T-REX v4 smart contracts developed by Tokeny sàrl and released under the
// GNU General Public License v3. All modifications made since then are the
// work of Digital Asset Operational Services ISAC Ltd. ("T-REX Network").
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

pragma solidity 0.8.30;

import { IIdentityFactory } from "@onchain-id/solidity/contracts/factory/IIdentityFactory.sol";
import { IClaimIssuer, IIdentity } from "@onchain-id/solidity/contracts/interface/IClaimIssuer.sol";
import { Structs } from "@onchain-id/solidity/contracts/storage/Structs.sol";

import { UUPSUpgradeable } from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { IERC3643 } from "../ERC-3643/IERC3643.sol";
import { IERC3643ClaimTopicsRegistry } from "../ERC-3643/IERC3643ClaimTopicsRegistry.sol";
import { IERC3643IdentityRegistry } from "../ERC-3643/IERC3643IdentityRegistry.sol";
import { IERC3643TrustedIssuersRegistry } from "../ERC-3643/IERC3643TrustedIssuersRegistry.sol";
import { issuerConfirmsClaim } from "../ERC-3643/base/ERC3643IdentityRegistry.sol";
import { IModularCompliance } from "../compliance/modular/IModularCompliance.sol";
import { MovementKindLib } from "../compliance/modular/MovementKindLib.sol";
import { IModule } from "../compliance/modular/modules/IModule.sol";
import { ErrorsLib } from "../libraries/ErrorsLib.sol";
import { WalletKeyLib } from "../libraries/WalletKeyLib.sol";
import { IIdentityRegistryStorage } from "../registry/interface/IIdentityRegistryStorage.sol";
import { ITREXRegistry } from "../registry/interface/ITREXRegistry.sol";
import { AccessManagedOwnableUpgradeable } from "./AccessManagedOwnableUpgradeable.sol";
import { IUtilityChecker } from "./IUtilityChecker.sol";

contract UtilityChecker is IUtilityChecker, AccessManagedOwnableUpgradeable, UUPSUpgradeable {

    constructor() {
        _disableInitializers();
    }

    /// @param accessManager the authority gating the implementation upgrade, like every other upgradeable
    ///        contract of the suite
    function initialize(address accessManager) external initializer {
        require(accessManager != address(0), ErrorsLib.ZeroAddress());
        __AccessManaged_init(accessManager);
    }

    /// @inheritdoc IUtilityChecker
    /// @dev This function is not gas optimized and should be called only OFF chain.
    function getTransferStatus(address _token, address _from, address _to, uint256 _amount)
        external
        view
        returns (bool _freezeStatus, bool _eligibilityStatus, bool _complianceStatus)
    {
        IERC3643 token = IERC3643(_token);

        // The pause stops movements between two wallets, never a mint or a burn, which have one side missing.
        bool isMint = _from == address(0);
        bool isBurn = _to == address(0);
        _freezeStatus = isMint || isBurn || !token.paused();

        (bool frozen,) = getFreezeStatus(_token, _from, _to, _amount);
        _freezeStatus = _freezeStatus && !frozen;

        IERC3643IdentityRegistry ir = token.identityRegistry();
        // A burn has no recipient to verify.
        _eligibilityStatus = isBurn || ir.isVerified(_to);

        ComplianceCheckDetails[] memory details = getTransferDetails(_token, _from, _to, _amount);
        _complianceStatus = true;
        for (uint256 i; i < details.length; i++) {
            if (!details[i].pass) {
                _complianceStatus = false;
                break;
            }
        }
    }

    /// @inheritdoc IUtilityChecker
    function getVerifiedDetails(address _token, address _userAddress)
        public
        view
        returns (EligibilityCheckDetails[] memory _details, IIdentityFactory.AccountStatus _walletStatus)
    {
        IERC3643IdentityRegistry identityRegistry = IERC3643(_token).identityRegistry();
        _walletStatus = _walletStatusOf(identityRegistry, _userAddress);
        IERC3643TrustedIssuersRegistry tokenIssuersRegistry = identityRegistry.issuersRegistry();
        // The registry keeps naming who owns a wallet, for attribution, but `isVerified` reads a wallet that may
        // not act as having no identity: one revoked anywhere, or one the IdentityFactory links elsewhere than the
        // storage does. The rows follow `isVerified`, through the same three reads, so the two never disagree.
        IIdentity identity;
        bool walletMayAct = _walletStatus != IIdentityFactory.AccountStatus.Revoked;
        bool factoryAgreesWithTheStorage = _factoryAgreesWithTheStorage(identityRegistry, _userAddress);
        if (walletMayAct && factoryAgreesWithTheStorage) identity = identityRegistry.identity(_userAddress);

        uint256[] memory requiredClaimTopics = _requiredClaimTopics(identityRegistry, identity);
        uint256 topicsCount = requiredClaimTopics.length;
        _details = new EligibilityCheckDetails[](topicsCount);
        for (uint256 claimTopic; claimTopic < topicsCount; claimTopic++) {
            uint256 topic = requiredClaimTopics[claimTopic];
            // Every row names its topic, with no issuer and `pass` false until a trusted issuer's claim matches.
            _details[claimTopic].topic = topic;
            // A wallet with no identity holds no claim, and asking the zero address for one would revert: its
            // topics stay not found, as `isVerified` refuses the wallet.
            if (address(identity) == address(0)) continue;
            address[] memory trustedIssuers = tokenIssuersRegistry.getTrustedIssuersForClaimTopic(topic);

            for (uint256 i; i < trustedIssuers.length; i++) {
                (bool topicMatch, bool pass) = _getEligibility(trustedIssuers[i], topic, identity);
                if (topicMatch) {
                    _details[claimTopic] =
                        EligibilityCheckDetails({ issuer: IClaimIssuer(trustedIssuers[i]), topic: topic, pass: pass });
                }
                // `isVerified` accepts a topic on its first valid claim, so a later issuer must not overwrite it.
                if (pass) break;
            }
        }
    }

    /// @dev Mirrors the type-aware topic resolution of `TREXRegistry.isVerified`: the identity type is
    ///  read from the IdentityFactory's creation-time record, and a non-empty override set for that
    ///  type replaces the default topics. The registry lookup is done through a try/catch so the
    ///  checker still works against registries without per-type overrides.
    function _requiredClaimTopics(IERC3643IdentityRegistry identityRegistry, IIdentity identity)
        internal
        view
        returns (uint256[] memory)
    {
        if (_eligibilityChecksDisabled(identityRegistry)) return new uint256[](0);

        IERC3643ClaimTopicsRegistry topicsRegistry = identityRegistry.topicsRegistry();
        if (address(identity) != address(0)) {
            try ITREXRegistry(address(topicsRegistry)).identityFactory() returns (IIdentityFactory factory) {
                uint256 identityType = factory.identityTypeOf(address(identity));
                if (identityType != 0) {
                    uint256[] memory typeTopics =
                        ITREXRegistry(address(topicsRegistry)).getClaimTopicsForIdentityType(identityType);
                    if (typeTopics.length > 0) {
                        return typeTopics;
                    }
                }
            } catch { }
        }
        return topicsRegistry.getClaimTopics();
    }

    /// @dev True while the registry's owner turned the claim checks off: `isVerified` then requires no topic. A plain
    ///  ERC-3643 registry has no such switch and always checks.
    function _eligibilityChecksDisabled(IERC3643IdentityRegistry identityRegistry) private view returns (bool) {
        try ITREXRegistry(address(identityRegistry)).eligibilityChecksDisabled() returns (bool disabled) {
            return disabled;
        } catch {
            return false;
        }
    }

    /// @dev The first two of the three reads of `TREXRegistry._activeIdentityOf`: a wallet the registry agent
    ///  revoked locally is `Revoked` whatever the IdentityFactory says, then the factory's own status. The third
    ///  read is `_factoryAgreesWithTheStorage`. A plain ERC-3643 registry has none of them and reports `None`.
    function _walletStatusOf(IERC3643IdentityRegistry identityRegistry, address userAddress)
        internal
        view
        returns (IIdentityFactory.AccountStatus)
    {
        address identityStorage = address(identityRegistry.identityStorage());
        // A call to an address with no code is not caught by `try`, so a storage that is not a contract is skipped.
        bool storageIsAContract = identityStorage.code.length != 0;
        if (storageIsAContract) {
            try IIdentityRegistryStorage(identityStorage).localAccountStatus(userAddress) returns (
                IIdentityFactory.AccountStatus localStatus
            ) {
                if (localStatus == IIdentityFactory.AccountStatus.Revoked) return localStatus;
            } catch { }
        }

        try ITREXRegistry(address(identityRegistry)).identityFactory() returns (IIdentityFactory factory) {
            return factory.getAccountStatus(InteroperableAddress.formatEvmV1(block.chainid, userAddress));
        } catch {
            return IIdentityFactory.AccountStatus.None;
        }
    }

    /// @dev The third read of `TREXRegistry._activeIdentityOf`: a wallet the IdentityFactory links to another
    ///  identity than the storage binds it to may not act, since the wallet's own signature and the agent's binding
    ///  disagree. True when either side names nobody, and for a plain ERC-3643 registry, which has nothing to compare.
    function _factoryAgreesWithTheStorage(IERC3643IdentityRegistry identityRegistry, address userAddress)
        internal
        view
        returns (bool)
    {
        try ITREXRegistry(address(identityRegistry)).identityFactory() returns (IIdentityFactory factory) {
            (address factoryIdentity,) =
                factory.getIdentityIncludingRevoked(InteroperableAddress.formatEvmV1(block.chainid, userAddress));
            if (factoryIdentity == address(0)) return true;
            IIdentity localIdentity = identityRegistry.identityStorage().storedIdentity(userAddress);
            if (address(localIdentity) == address(0)) return true;
            return factoryIdentity == address(localIdentity);
        } catch {
            return true;
        }
    }

    /// @dev Function splitted to avoid stack too deep error
    function _getEligibility(address trustedIssuer, uint256 topic, IIdentity identity)
        internal
        view
        returns (bool topicMatch, bool pass)
    {
        /// forge-lint: disable-next-line(asm-keccak256)
        bytes32 claimId = keccak256(abi.encode(trustedIssuer, topic));
        (uint256 foundClaimTopic,, address issuer, bytes memory sig, Structs.ClaimData memory data,) =
            identity.getClaim(claimId);
        // Same rule as the registry's `isVerified`: only a claim from the trusted issuer itself counts, and only
        // that issuer is asked about it.
        if (foundClaimTopic != topic || issuer != trustedIssuer) return (false, false);
        topicMatch = true;

        // The registry's own question, so the checker and `isVerified` always agree on an issuer's answer.
        pass = issuerConfirmsClaim(
            trustedIssuer, abi.encodeCall(IClaimIssuer.isClaimValid, (identity, topic, sig, data))
        );
    }

    /// @inheritdoc IUtilityChecker
    function getFreezeStatus(address _token, address _from, address _to, uint256 _amount)
        public
        view
        returns (bool _frozen, uint256 _availableBalance)
    {
        // A mint takes from no wallet, and the token mints to a frozen wallet as well.
        bool isMint = _from == address(0);
        if (isMint) return (false, type(uint256).max);

        IERC3643 token = IERC3643(_token);

        // A burn takes frozen tokens as well, from a frozen wallet too, so only the whole balance limits it.
        bool isBurn = _to == address(0);
        if (isBurn) {
            _availableBalance = token.balanceOf(_from);
            _frozen = _amount > _availableBalance;
            return (_frozen, _availableBalance);
        }

        if (token.isFrozen(_from) || token.isFrozen(_to)) {
            _availableBalance = 0;
            _frozen = true;
        } else {
            _availableBalance = token.balanceOf(_from) - token.getFrozenTokens(_from);
            _frozen = _amount > _availableBalance;
        }
    }

    /// @inheritdoc IUtilityChecker
    function getTransferDetails(address _token, address _from, address _to, uint256 _value)
        public
        view
        returns (ComplianceCheckDetails[] memory _details)
    {
        // The token asks no rule before a burn.
        bool isBurn = _to == address(0);
        if (isBurn) return new ComplianceCheckDetails[](0);

        IModularCompliance compliance = IModularCompliance(address(IERC3643(_token).compliance()));
        // Only the `TRANSFER_CHECK` modules are consulted, matching what the compliance actually calls. Listing the
        // others would report a pass they never gave.
        address[] memory rules = compliance.getModulesByType(IModule.ModuleType.TRANSFER_CHECK);
        IModule.TransferContext memory ctx = _buildContext(_token, address(compliance), _from, _to, _value);
        // A zero wallet is the missing side of a mint or a burn, not a wallet without an identity.
        // The compliance refuses a sender with no identity before asking any rule, so every rule is reported as
        // allowing nothing and as failing, a zero amount included. A recipient with no identity is refused by the
        // registry instead, which `getTransferStatus` reports as eligibility.
        bool senderHasNoIdentity = _from != address(0) && ctx.fromIdentity == address(0);

        _details = new ComplianceCheckDetails[](rules.length);
        for (uint256 i; i < rules.length; i++) {
            if (senderHasNoIdentity) {
                _details[i] =
                    ComplianceCheckDetails({ moduleName: IModule(rules[i]).name(), allowedAmount: 0, pass: false });
                continue;
            }
            uint256 allowed = IModule(rules[i]).checkTransfer(ctx);
            _details[i] = ComplianceCheckDetails({
                moduleName: IModule(rules[i]).name(), allowedAmount: allowed, pass: _value <= allowed
            });
        }
    }

    /// @dev The context the compliance would build for a native movement: both wallets resolved, no spender.
    function _buildContext(address _token, address _compliance, address _from, address _to, uint256 _value)
        private
        view
        returns (IModule.TransferContext memory ctx)
    {
        IERC3643IdentityRegistry registry = IERC3643(_token).identityRegistry();
        ctx.compliance = _compliance;
        if (_from != address(0)) {
            ctx.fromIdentity = address(registry.identity(_from));
            ctx.fromWallet = WalletKeyLib.walletId(_from);
        }
        if (_to != address(0)) {
            ctx.toIdentity = address(registry.identity(_to));
            ctx.toWallet = WalletKeyLib.walletId(_to);
        }
        ctx.amountMin = _value;
        ctx.amountMax = _value;
        // The same kind the compliance gives `canTransfer`, so a rule that reads it answers the same here.
        ctx.kind = _from == address(0) ? MovementKindLib.MINT : MovementKindLib.TRANSFER;
    }

    function _authorizeUpgrade(
        address /*newImplementation*/
    )
        internal
        override
        restricted
    { }

}
