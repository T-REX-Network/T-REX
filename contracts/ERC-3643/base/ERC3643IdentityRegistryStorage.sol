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

import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";
import { EnumerableSet } from "@openzeppelin/contracts/utils/structs/EnumerableSet.sol";

import { ERC3643ErrorsLib } from "../ERC3643ErrorsLib.sol";
import { IERC3643IdentityRegistryStorage } from "../IERC3643IdentityRegistryStorage.sol";

/// @title ERC3643IdentityRegistryStorage
/// @dev The ERC-3643 Identity Registry Storage surface and nothing else, over its own ERC-7201
/// namespace. Binding has its own authorization hook, separate from identity writes, because
/// deployments govern the two differently.
abstract contract ERC3643IdentityRegistryStorage is IERC3643IdentityRegistryStorage {

    using EnumerableSet for EnumerableSet.AddressSet;

    /// @dev Cap so enumerating the bound set stays affordable.
    uint256 internal constant MAX_IDENTITY_REGISTRIES = 300;

    struct StoredIdentity {
        IIdentity identityContract;
        uint16 investorCountry;
    }

    /// @dev OpenZeppelin's namespace and field order, so swapping in its upgradeable registry reads this
    ///  state in place instead of needing a per-contract storage migration.
    /// @custom:storage-location erc7201:openzeppelin.storage.ERC3643IdentityRegistryStorage
    struct ERC3643IdentityRegistryStorageStorage {
        mapping(address user => StoredIdentity) identities;

        EnumerableSet.AddressSet identityRegistries;
    }

    // keccak256(abi.encode(uint256(keccak256("openzeppelin.storage.ERC3643IdentityRegistryStorage")) - 1)) & ~bytes32(uint256(0xff));
    bytes32 private constant IDENTITY_REGISTRY_STORAGE_STORAGE_LOCATION =
        0xb0e2138ac37656a111a1c2b7ffab00f2e94062481b3435dccb8899e794d20400;

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function addIdentityToStorage(address _userAddress, IIdentity _identity, uint16 _country) external virtual {
        _authorizeIdentityWrite();
        _addIdentityToStorage(_userAddress, _identity, _country);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function modifyStoredIdentity(address _userAddress, IIdentity _identity) external virtual {
        _authorizeIdentityWrite();
        _modifyStoredIdentity(_userAddress, _identity);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function modifyStoredInvestorCountry(address _userAddress, uint16 _country) external virtual {
        _authorizeIdentityWrite();
        _modifyStoredInvestorCountry(_userAddress, _country);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function removeIdentityFromStorage(address _userAddress) external virtual {
        _authorizeIdentityWrite();
        _removeIdentityFromStorage(_userAddress);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function bindIdentityRegistry(address _identityRegistry) external virtual {
        _authorizeRegistryBinding(_identityRegistry);
        _bindIdentityRegistry(_identityRegistry);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function unbindIdentityRegistry(address _identityRegistry) external virtual {
        _authorizeRegistryBinding(_identityRegistry);
        _unbindIdentityRegistry(_identityRegistry);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function linkedIdentityRegistries() external view virtual returns (address[] memory) {
        return _linkedIdentityRegistries();
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function linkedIdentityRegistryCount() external view virtual returns (uint256) {
        return _linkedIdentityRegistryCount();
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function linkedIdentityRegistries(uint256 _start, uint256 _end) external view virtual returns (address[] memory) {
        return _linkedIdentityRegistries(_start, _end);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function storedIdentity(address _userAddress) external view virtual returns (IIdentity) {
        return _storedIdentity(_userAddress);
    }

    /// @inheritdoc IERC3643IdentityRegistryStorage
    function storedInvestorCountry(address _userAddress) external view virtual returns (uint16) {
        return _storedInvestorCountry(_userAddress);
    }

    /// @dev Authorization hook for the identity-writing functions.
    ///  Left abstract: the standard defines no access model.
    function _authorizeIdentityWrite() internal virtual;

    /// @dev Authorization hook for binding and unbinding registries. Receives the registry address so
    ///  derived contracts can apply per-target checks (a shared authority, for instance).
    function _authorizeRegistryBinding(address identityRegistry) internal virtual;

    /// @dev Stores an identity and country for a wallet that has none yet.
    function _addIdentityToStorage(address userAddress, IIdentity userIdentity, uint16 country) internal virtual {
        require(userAddress != address(0) && address(userIdentity) != address(0), ERC3643ErrorsLib.ZeroAddress());

        ERC3643IdentityRegistryStorageStorage storage s = _erc3643IdentityRegistryStorageStorage();
        require(
            address(s.identities[userAddress].identityContract) == address(0), ERC3643ErrorsLib.AddressAlreadyStored()
        );
        s.identities[userAddress].identityContract = userIdentity;
        emit IdentityStored(userAddress, userIdentity);
        // The standard store event omits the country, so the country is recorded through the same path
        // `modifyStoredInvestorCountry` uses and reported with the same event.
        _setStoredInvestorCountry(userAddress, country);
    }

    /// @dev Records a wallet's country and reports it. Separate from the write paths that call it so a
    ///  deployment that keeps no country can drop both the write and the event in one override.
    function _setStoredInvestorCountry(address userAddress, uint16 country) internal virtual {
        _erc3643IdentityRegistryStorageStorage().identities[userAddress].investorCountry = country;
        emit CountryModified(userAddress, country);
    }

    /// @dev Replaces the identity contract of an already-stored wallet.
    function _modifyStoredIdentity(address userAddress, IIdentity userIdentity) internal virtual {
        require(userAddress != address(0) && address(userIdentity) != address(0), ERC3643ErrorsLib.ZeroAddress());
        ERC3643IdentityRegistryStorageStorage storage s = _erc3643IdentityRegistryStorageStorage();
        IIdentity oldIdentity = s.identities[userAddress].identityContract;
        require(address(oldIdentity) != address(0), ERC3643ErrorsLib.AddressNotYetStored());
        s.identities[userAddress].identityContract = userIdentity;
        emit IdentityModified(oldIdentity, userIdentity);
    }

    /// @dev Replaces the country of an already-stored wallet.
    function _modifyStoredInvestorCountry(address userAddress, uint16 country) internal virtual {
        require(userAddress != address(0), ERC3643ErrorsLib.ZeroAddress());
        ERC3643IdentityRegistryStorageStorage storage s = _erc3643IdentityRegistryStorageStorage();
        require(
            address(s.identities[userAddress].identityContract) != address(0), ERC3643ErrorsLib.AddressNotYetStored()
        );
        _setStoredInvestorCountry(userAddress, country);
    }

    /// @dev Deletes a wallet's stored identity record.
    function _removeIdentityFromStorage(address userAddress) internal virtual {
        require(userAddress != address(0), ERC3643ErrorsLib.ZeroAddress());
        ERC3643IdentityRegistryStorageStorage storage s = _erc3643IdentityRegistryStorageStorage();
        IIdentity oldIdentity = s.identities[userAddress].identityContract;
        require(address(oldIdentity) != address(0), ERC3643ErrorsLib.AddressNotYetStored());
        delete s.identities[userAddress];
        emit IdentityUnstored(userAddress, oldIdentity);
    }

    /// @dev Adds a registry to the bound set. Callers are responsible for rejecting the zero address.
    function _bindIdentityRegistry(address identityRegistry) internal virtual {
        ERC3643IdentityRegistryStorageStorage storage s = _erc3643IdentityRegistryStorageStorage();
        require(
            s.identityRegistries.length() < MAX_IDENTITY_REGISTRIES,
            ERC3643ErrorsLib.MaxIRByIRSReached(MAX_IDENTITY_REGISTRIES)
        );

        // Rebinding an already-bound registry changes nothing, so it stays silent.
        if (s.identityRegistries.add(identityRegistry)) {
            emit IdentityRegistryBound(identityRegistry);
        }
    }

    /// @dev Removes a registry from the bound set.
    function _unbindIdentityRegistry(address identityRegistry) internal virtual {
        require(identityRegistry != address(0), ERC3643ErrorsLib.ZeroAddress());
        ERC3643IdentityRegistryStorageStorage storage s = _erc3643IdentityRegistryStorageStorage();
        require(s.identityRegistries.remove(identityRegistry), ERC3643ErrorsLib.IdentityRegistryNotStored());

        emit IdentityRegistryUnbound(identityRegistry);
    }

    /// @dev Reads the bound registries, separate from the external getter so derived contracts can
    ///  consult them without an external call.
    function _linkedIdentityRegistries() internal view virtual returns (address[] memory) {
        return _erc3643IdentityRegistryStorageStorage().identityRegistries.values();
    }

    /// @dev Reads a slice of the bound registries, separate from the external getter so derived contracts
    ///  can consult them without an external call. Bounds are clamped by the underlying set, so an
    ///  out-of-range page yields an empty array.
    function _linkedIdentityRegistries(uint256 start, uint256 end) internal view virtual returns (address[] memory) {
        return _erc3643IdentityRegistryStorageStorage().identityRegistries.values(start, end);
    }

    /// @dev Tests membership in the bound set, separate from the external getter so derived contracts
    ///  can consult it without an external call. Enumeration only, never an authorization check: the
    ///  bound set does not gate writes to this storage.
    function _isIdentityRegistryBound(address identityRegistry) internal view virtual returns (bool) {
        return _erc3643IdentityRegistryStorageStorage().identityRegistries.contains(identityRegistry);
    }

    /// @dev Reads the size of the bound set without copying it, separate from the external getter so
    ///  derived contracts can consult it without an external call.
    function _linkedIdentityRegistryCount() internal view virtual returns (uint256) {
        return _erc3643IdentityRegistryStorageStorage().identityRegistries.length();
    }

    /// @dev Reads the stored identity of a wallet, separate from the external getter so derived
    ///  contracts can consult the standard record without re-entering their own overridden view.
    function _storedIdentity(address userAddress) internal view virtual returns (IIdentity) {
        return _erc3643IdentityRegistryStorageStorage().identities[userAddress].identityContract;
    }

    /// @dev Reads the stored country of a wallet.
    function _storedInvestorCountry(address userAddress) internal view virtual returns (uint16) {
        return _erc3643IdentityRegistryStorageStorage().identities[userAddress].investorCountry;
    }

    function _erc3643IdentityRegistryStorageStorage()
        internal
        pure
        returns (ERC3643IdentityRegistryStorageStorage storage s)
    {
        assembly ("memory-safe") {
            s.slot := IDENTITY_REGISTRY_STORAGE_STORAGE_LOCATION
        }
    }

}
