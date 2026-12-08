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

pragma solidity 0.8.30;

import { UpgradeableBeacon } from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";
import { UUPSUpgradeable } from "@openzeppelin/contracts/proxy/utils/UUPSUpgradeable.sol";

import { ErrorsLib } from "../../libraries/ErrorsLib.sol";
import { EventsLib } from "../../libraries/EventsLib.sol";
import { Version } from "../../libraries/VersionLib.sol";
import { AccessManagedOwnableUpgradeable } from "../../utils/AccessManagedOwnableUpgradeable.sol";
import { ITREXImplementationAuthority } from "./ITREXImplementationAuthority.sol";

/// @dev Deployed behind an ERC-1967 proxy and upgraded through UUPS, gated by the AccessManager. The beacons are
///  created in {initialize}, so they name the proxy as owner and an upgrade keeps them.
contract TREXImplementationAuthority is ITREXImplementationAuthority, AccessManagedOwnableUpgradeable, UUPSUpgradeable {

    /// @custom:storage-location erc7201:erc3643.storage.TREXImplementationAuthority
    struct TREXImplementationAuthorityStorage {
        /// @dev addresses of the beacons. set once in the initializer, never modified.
        address tokenBeacon;
        address trexRegistryBeacon;
        address irsBeacon;
        address mcBeacon;
        address accessManagerBeacon;
        /// @dev implementations per published version.
        mapping(Version version => SuiteImplementations implementations) implementations;
        /// @dev active version
        Version currentVersion;
    }

    // keccak256(abi.encode(uint256(keccak256("erc3643.storage.TREXImplementationAuthority")) - 1)) & ~bytes32(uint256(0xff))
    bytes32 private constant TREX_IMPLEMENTATION_AUTHORITY_STORAGE_LOCATION =
        0xbf9c2a9d375c26e3eea68d9f0a7409e78481c1a64ac7dbf8ef1b50e501e99d00;

    constructor() {
        _disableInitializers();
    }

    /// @notice Sets up the authority proxy, publishes `v0` and creates the five beacons on it. Called once, by the
    ///         proxy's constructor; it replaces the constructor the authority had before it was upgradeable.
    /// @param accessManager The AccessManager behind every `restricted` function, upgrades included.
    /// @param v0 The first version, made active.
    /// @param impls The implementations of `v0`, one per beacon.
    /// @dev Creating the beacons here makes the proxy their owner. Reverts with `AccessManagerNotAContract` when
    ///      the manager has no code, `EmptyImplementations` on any zero implementation, and
    ///      `InvalidInitialization` on a second call or on the implementation.
    function initialize(address accessManager, Version v0, SuiteImplementations memory impls) external initializer {
        // The same line `setAuthority` holds later: an address with no code answers no to every `restricted` call.
        require(accessManager.code.length != 0, ErrorsLib.AccessManagerNotAContract(accessManager));
        __AccessManaged_init(accessManager);

        _publish(v0, impls);

        TREXImplementationAuthorityStorage storage $ = _getTREXImplementationAuthorityStorage();
        $.tokenBeacon = address(new UpgradeableBeacon(impls.tokenImplementation, address(this)));
        $.trexRegistryBeacon = address(new UpgradeableBeacon(impls.trexRegistryImplementation, address(this)));
        $.irsBeacon = address(new UpgradeableBeacon(impls.irsImplementation, address(this)));
        $.mcBeacon = address(new UpgradeableBeacon(impls.mcImplementation, address(this)));
        $.accessManagerBeacon = address(new UpgradeableBeacon(impls.accessManagerImplementation, address(this)));
        $.currentVersion = v0;

        emit EventsLib.BeaconsDeployed(_assembleBeacons());
        emit EventsLib.SuiteUpgraded(v0, impls);
    }

    /// @inheritdoc ITREXImplementationAuthority
    function publish(Version version, SuiteImplementations calldata impls) external restricted {
        _publish(version, impls);
    }

    /// @inheritdoc ITREXImplementationAuthority
    function upgrade(Version version) external restricted {
        _upgrade(version);
    }

    /// @inheritdoc ITREXImplementationAuthority
    function publishAndUpgrade(Version version, SuiteImplementations calldata impls) external restricted {
        _publish(version, impls);
        _upgrade(version);
    }

    /// @inheritdoc ITREXImplementationAuthority
    function currentVersion() external view returns (Version) {
        return _getTREXImplementationAuthorityStorage().currentVersion;
    }

    /// @inheritdoc ITREXImplementationAuthority
    function beacons() external view returns (SuiteBeacons memory) {
        return _assembleBeacons();
    }

    /// @inheritdoc ITREXImplementationAuthority
    function implementations() external view returns (SuiteImplementations memory) {
        TREXImplementationAuthorityStorage storage $ = _getTREXImplementationAuthorityStorage();
        return $.implementations[$.currentVersion];
    }

    /// @inheritdoc ITREXImplementationAuthority
    function implementationsFor(Version version) external view returns (SuiteImplementations memory) {
        SuiteImplementations memory impls = _getTREXImplementationAuthorityStorage().implementations[version];
        require(impls.tokenImplementation != address(0), ErrorsLib.UnknownVersion());
        return impls;
    }

    /// @dev archives `impls` under `version` without touching a beacon.
    ///  reverts if the version was already published or if any implementation address is zero.
    function _publish(Version version, SuiteImplementations memory impls) private {
        TREXImplementationAuthorityStorage storage $ = _getTREXImplementationAuthorityStorage();
        require($.implementations[version].tokenImplementation == address(0), ErrorsLib.VersionAlreadyPublished());
        require(
            impls.tokenImplementation != address(0) && impls.trexRegistryImplementation != address(0)
                && impls.irsImplementation != address(0) && impls.mcImplementation != address(0)
                && impls.accessManagerImplementation != address(0),
            ErrorsLib.EmptyImplementations()
        );

        $.implementations[version] = impls;

        emit EventsLib.VersionPublished(version, impls);
    }

    /// @dev rotates the beacons to the implementations archived for `version` and marks it active.
    ///  reverts if the version does not move forward or was never published.
    function _upgrade(Version version) private {
        TREXImplementationAuthorityStorage storage $ = _getTREXImplementationAuthorityStorage();
        require(version > $.currentVersion, ErrorsLib.VersionNotNewer());

        SuiteImplementations memory impls = $.implementations[version];
        require(impls.tokenImplementation != address(0), ErrorsLib.UnknownVersion());

        UpgradeableBeacon($.tokenBeacon).upgradeTo(impls.tokenImplementation);
        UpgradeableBeacon($.trexRegistryBeacon).upgradeTo(impls.trexRegistryImplementation);
        UpgradeableBeacon($.irsBeacon).upgradeTo(impls.irsImplementation);
        UpgradeableBeacon($.mcBeacon).upgradeTo(impls.mcImplementation);
        UpgradeableBeacon($.accessManagerBeacon).upgradeTo(impls.accessManagerImplementation);

        $.currentVersion = version;

        emit EventsLib.SuiteUpgraded(version, impls);
    }

    /// @dev assembles the stored beacon addresses into a `SuiteBeacons` struct.
    function _assembleBeacons() private view returns (SuiteBeacons memory) {
        TREXImplementationAuthorityStorage storage $ = _getTREXImplementationAuthorityStorage();
        return SuiteBeacons({
            tokenBeacon: $.tokenBeacon,
            trexRegistryBeacon: $.trexRegistryBeacon,
            irsBeacon: $.irsBeacon,
            mcBeacon: $.mcBeacon,
            accessManagerBeacon: $.accessManagerBeacon
        });
    }

    /// @dev Gated through the AccessManager, which `AccessManagerSetupLib` maps to VERSION_MANAGER. The UUPS check
    ///      only asks that the new implementation is UUPS, so this proxy would accept another singleton's
    ///      implementation: upgrade tooling must check the implementation type before scheduling.
    function _authorizeUpgrade(address) internal override restricted { }

    /// @dev The authority's state, in its ERC-7201 namespace so an upgrade never collides with inherited slots.
    function _getTREXImplementationAuthorityStorage()
        private
        pure
        returns (TREXImplementationAuthorityStorage storage $)
    {
        assembly ("memory-safe") {
            $.slot := TREX_IMPLEMENTATION_AUTHORITY_STORAGE_LOCATION
        }
    }

}
