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

import { UUPSUpgradeable } from "@openzeppelin/contracts/proxy/utils/UUPSUpgradeable.sol";

import { ErrorsLib } from "../libraries/ErrorsLib.sol";
import { EventsLib } from "../libraries/EventsLib.sol";
import { AccessManagedOwnableUpgradeable } from "../utils/AccessManagedOwnableUpgradeable.sol";
import { ITrustedGatewayRegistry } from "./ITrustedGatewayRegistry.sol";

/**
 * @title TrustedGatewayRegistry
 * @dev The network's set of vetted ERC-7786 gateways.
 *
 * A network singleton, deployed once per deployment and shared by every token. It holds nothing but the set.
 * Deployed behind an ERC-1967 proxy and upgraded through UUPS, gated by the AccessManager. Tokens hold the
 * proxy address, so an upgrade reaches every token at once.
 */
contract TrustedGatewayRegistry is ITrustedGatewayRegistry, AccessManagedOwnableUpgradeable, UUPSUpgradeable {

    /// @custom:storage-location erc7201:erc3643.storage.TrustedGatewayRegistry
    struct TrustedGatewayRegistryStorage {
        mapping(address gateway => bool) trusted;
    }

    // keccak256(abi.encode(uint256(keccak256("erc3643.storage.TrustedGatewayRegistry")) - 1)) & ~bytes32(uint256(0xff))
    bytes32 private constant TRUSTED_GATEWAY_REGISTRY_STORAGE_LOCATION =
        0x1e4cfbd968323fe088331052bb4d8bdef23ae6fc286a3b1f4b5f9a0e0e5e8000;

    constructor() {
        _disableInitializers();
    }

    /// @notice Sets up the registry proxy. Called once, by the proxy's constructor; it replaces the constructor the
    ///         registry had before it was upgradeable.
    /// @param accessManager The AccessManager behind every `restricted` function, upgrades included.
    /// @dev Reverts with `AccessManagerNotAContract` when the manager has no code, and `InvalidInitialization` on a
    ///      second call or on the implementation.
    function initialize(address accessManager) external initializer {
        // The same line `setAuthority` holds later: an address with no code answers no to every `restricted` call.
        require(accessManager.code.length != 0, ErrorsLib.AccessManagerNotAContract(accessManager));
        __AccessManaged_init(accessManager);
    }

    /// @inheritdoc ITrustedGatewayRegistry
    function setTrustedGateway(address gateway, bool trusted) external restricted {
        require(gateway != address(0), ErrorsLib.ZeroAddress());

        _getTrustedGatewayRegistryStorage().trusted[gateway] = trusted;

        emit EventsLib.TrustedGatewaySet(gateway, trusted);
    }

    /// @inheritdoc ITrustedGatewayRegistry
    function isTrusted(address gateway) external view returns (bool) {
        return _getTrustedGatewayRegistryStorage().trusted[gateway];
    }

    /// @dev Gated through the AccessManager, which `AccessManagerSetupLib` maps to VERSION_MANAGER. The UUPS check
    ///      only asks that the new implementation is UUPS, so this proxy would accept another singleton's
    ///      implementation: upgrade tooling must check the implementation type before scheduling.
    function _authorizeUpgrade(address) internal override restricted { }

    /// @dev The registry's state, in its ERC-7201 namespace so an upgrade never collides with inherited slots.
    function _getTrustedGatewayRegistryStorage() private pure returns (TrustedGatewayRegistryStorage storage $) {
        assembly ("memory-safe") {
            $.slot := TRUSTED_GATEWAY_REGISTRY_STORAGE_LOCATION
        }
    }

}
