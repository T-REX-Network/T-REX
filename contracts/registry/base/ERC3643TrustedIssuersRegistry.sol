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

pragma solidity 0.8.31;

import { EnumerableSet } from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";

import { ERC3643ErrorsLib } from "../../libraries/ERC3643ErrorsLib.sol";
import { IERC3643ClaimIssuer, IERC3643TrustedIssuersRegistry } from "@openzeppelin/contracts/interfaces/IERC3643.sol";

/// @title ERC3643TrustedIssuersRegistry
/// @dev The ERC-3643 Trusted Issuers Registry surface and nothing else, over its own ERC-7201 namespace.
/// `claimTopicsToTrustedIssuers` is a reverse index so verification reads a topic's issuers directly
/// instead of scanning every issuer. Both sides are always written together.
abstract contract ERC3643TrustedIssuersRegistry is IERC3643TrustedIssuersRegistry {

    using EnumerableSet for EnumerableSet.AddressSet;
    using EnumerableSet for EnumerableSet.UintSet;

    /// @dev OpenZeppelin's namespace and field order, so swapping in its upgradeable registry reads this
    ///  state in place instead of needing a per-contract storage migration.
    /// @custom:storage-location erc7201:openzeppelin.storage.ERC3643TrustedIssuersRegistry
    struct ERC3643TrustedIssuersRegistryStorage {
        /// @dev All registered trusted issuer addresses.
        EnumerableSet.AddressSet trustedIssuers;

        /// @dev Topics each trusted issuer is trusted for.
        mapping(address issuer => EnumerableSet.UintSet) trustedIssuerClaimTopics;

        /// @dev Reverse index: issuers trusted for a given topic.
        mapping(uint256 topic => EnumerableSet.AddressSet) claimTopicsToTrustedIssuers;
    }

    // keccak256(abi.encode(uint256(keccak256("openzeppelin.storage.ERC3643TrustedIssuersRegistry")) - 1)) & ~bytes32(uint256(0xff));
    bytes32 private constant TRUSTED_ISSUERS_REGISTRY_STORAGE_LOCATION =
        0xab0bc1dc958279c35baccc01b8bf9aff4ecab8d7b819575d5ea72539e92ecc00;

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function addTrustedIssuer(IERC3643ClaimIssuer _trustedIssuer, uint256[] calldata _claimTopics) external virtual {
        _authorizeIssuersUpdate();
        _addTrustedIssuer(address(_trustedIssuer), _claimTopics);
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function removeTrustedIssuer(IERC3643ClaimIssuer _trustedIssuer) external virtual {
        _authorizeIssuersUpdate();
        _removeTrustedIssuer(address(_trustedIssuer));
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function updateIssuerClaimTopics(IERC3643ClaimIssuer _trustedIssuer, uint256[] calldata _claimTopics)
        external
        virtual
    {
        _authorizeIssuersUpdate();
        _updateIssuerClaimTopics(address(_trustedIssuer), _claimTopics);
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function getTrustedIssuers() external view virtual returns (IERC3643ClaimIssuer[] memory) {
        return _asClaimIssuers(_erc3643TrustedIssuersRegistryStorage().trustedIssuers.values());
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function getTrustedIssuersForClaimTopic(uint256 claimTopic)
        external
        view
        virtual
        returns (IERC3643ClaimIssuer[] memory)
    {
        return _asClaimIssuers(_trustedIssuersForClaimTopic(claimTopic));
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function isTrustedIssuer(address _issuer) external view virtual returns (bool) {
        return _erc3643TrustedIssuersRegistryStorage().trustedIssuers.contains(_issuer);
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    /// @dev Unlike the reference implementation this never reverts: an unknown issuer yields an empty array.
    function getTrustedIssuerClaimTopics(IERC3643ClaimIssuer _trustedIssuer)
        external
        view
        virtual
        returns (uint256[] memory)
    {
        return _erc3643TrustedIssuersRegistryStorage().trustedIssuerClaimTopics[address(_trustedIssuer)].values();
    }

    /// @inheritdoc IERC3643TrustedIssuersRegistry
    function hasClaimTopic(address _issuer, uint256 _claimTopic) external view virtual returns (bool) {
        return _erc3643TrustedIssuersRegistryStorage().trustedIssuerClaimTopics[_issuer].contains(_claimTopic);
    }

    /// @dev Cap on registered trusted issuers. The standard sets none; override to bound `isVerified`.
    function _maxTrustedIssuers() internal view virtual returns (uint256) {
        return type(uint256).max;
    }

    /// @dev Cap on claim topics per issuer. The standard sets none; override to bound `isVerified`.
    function _maxIssuerClaimTopics() internal view virtual returns (uint256) {
        return type(uint256).max;
    }

    /// @dev Authorization hook for every state-changing function of this base.
    ///  Left abstract: the standard defines no access model.
    function _authorizeIssuersUpdate() internal virtual;

    /// @dev Registers a trusted issuer for a set of claim topics, maintaining the reverse index.
    function _addTrustedIssuer(address trustedIssuer, uint256[] memory claimTopics) internal virtual {
        require(trustedIssuer != address(0), ERC3643ErrorsLib.ZeroAddress());
        // The registry asks the issuer `isClaimValid`, and a call to an address without code answers nothing.
        require(trustedIssuer.code.length > 0, ERC3643ErrorsLib.TrustedIssuerHasNoCode(trustedIssuer));

        ERC3643TrustedIssuersRegistryStorage storage s = _erc3643TrustedIssuersRegistryStorage();
        require(!s.trustedIssuers.contains(trustedIssuer), ERC3643ErrorsLib.TrustedIssuerAlreadyExists());
        require(claimTopics.length > 0, ERC3643ErrorsLib.TrustedClaimTopicsCannotBeEmpty());
        uint256 maxTopics = _maxIssuerClaimTopics();
        require(claimTopics.length <= maxTopics, ERC3643ErrorsLib.MaxClaimTopicsReached(maxTopics));
        uint256 maxIssuers = _maxTrustedIssuers();
        require(s.trustedIssuers.length() < maxIssuers, ERC3643ErrorsLib.MaxTrustedIssuersReached(maxIssuers));

        s.trustedIssuers.add(trustedIssuer);
        EnumerableSet.UintSet storage issuerTopics = s.trustedIssuerClaimTopics[trustedIssuer];
        for (uint256 i = 0; i < claimTopics.length; i++) {
            if (issuerTopics.add(claimTopics[i])) {
                s.claimTopicsToTrustedIssuers[claimTopics[i]].add(trustedIssuer);
            }
        }

        // This event re-emits any duplicated topics. They are not added to storage (`.add` ignores them)
        // but are emitted here regardless, matching the reference implementation.
        emit TrustedIssuerAdded(IERC3643ClaimIssuer(trustedIssuer), claimTopics);
    }

    /// @dev Removes a trusted issuer and every reverse-index entry pointing at it.
    function _removeTrustedIssuer(address trustedIssuer) internal virtual {
        require(trustedIssuer != address(0), ERC3643ErrorsLib.ZeroAddress());
        ERC3643TrustedIssuersRegistryStorage storage s = _erc3643TrustedIssuersRegistryStorage();
        require(s.trustedIssuers.remove(trustedIssuer), ERC3643ErrorsLib.NotATrustedIssuer());

        EnumerableSet.UintSet storage issuerTopics = s.trustedIssuerClaimTopics[trustedIssuer];
        uint256[] memory claimTopics = issuerTopics.values();
        for (uint256 i = 0; i < claimTopics.length; i++) {
            s.claimTopicsToTrustedIssuers[claimTopics[i]].remove(trustedIssuer);
        }
        issuerTopics.clear();

        emit TrustedIssuerRemoved(IERC3643ClaimIssuer(trustedIssuer));
    }

    /// @dev Replaces the topics an issuer is trusted for, rebuilding its reverse-index entries.
    ///  An empty `claimTopics` reverts; `_removeTrustedIssuer` is the way to strip an issuer of every topic.
    function _updateIssuerClaimTopics(address trustedIssuer, uint256[] memory claimTopics) internal virtual {
        require(trustedIssuer != address(0), ERC3643ErrorsLib.ZeroAddress());
        ERC3643TrustedIssuersRegistryStorage storage s = _erc3643TrustedIssuersRegistryStorage();
        require(s.trustedIssuers.contains(trustedIssuer), ERC3643ErrorsLib.NotATrustedIssuer());
        uint256 maxTopics = _maxIssuerClaimTopics();
        require(claimTopics.length <= maxTopics, ERC3643ErrorsLib.MaxClaimTopicsReached(maxTopics));
        require(claimTopics.length > 0, ERC3643ErrorsLib.ClaimTopicsCannotBeEmpty());

        EnumerableSet.UintSet storage issuerTopics = s.trustedIssuerClaimTopics[trustedIssuer];
        uint256[] memory oldTopics = issuerTopics.values();
        for (uint256 i = 0; i < oldTopics.length; i++) {
            s.claimTopicsToTrustedIssuers[oldTopics[i]].remove(trustedIssuer);
        }
        issuerTopics.clear();

        for (uint256 i = 0; i < claimTopics.length; i++) {
            if (issuerTopics.add(claimTopics[i])) {
                s.claimTopicsToTrustedIssuers[claimTopics[i]].add(trustedIssuer);
            }
        }
        emit ClaimTopicsUpdated(IERC3643ClaimIssuer(trustedIssuer), claimTopics);
    }

    /// @dev Issuers trusted for `claimTopic`. Used by identity verification to avoid scanning all issuers.
    function _trustedIssuersForClaimTopic(uint256 claimTopic) internal view virtual returns (address[] memory) {
        return _erc3643TrustedIssuersRegistryStorage().claimTopicsToTrustedIssuers[claimTopic].values();
    }

    /// @dev The stored issuer addresses, typed as the standard interface returns them.
    function _asClaimIssuers(address[] memory issuerAddresses) private pure returns (IERC3643ClaimIssuer[] memory) {
        IERC3643ClaimIssuer[] memory claimIssuers = new IERC3643ClaimIssuer[](issuerAddresses.length);
        for (uint256 i = 0; i < issuerAddresses.length; i++) {
            claimIssuers[i] = IERC3643ClaimIssuer(issuerAddresses[i]);
        }
        return claimIssuers;
    }

    function _erc3643TrustedIssuersRegistryStorage()
        internal
        pure
        returns (ERC3643TrustedIssuersRegistryStorage storage s)
    {
        assembly ("memory-safe") {
            s.slot := TRUSTED_ISSUERS_REGISTRY_STORAGE_LOCATION
        }
    }

}
