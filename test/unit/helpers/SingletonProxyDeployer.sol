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

import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import { TREXFactory } from "contracts/factory/TREXFactory.sol";
import { TrustedGatewayRegistry } from "contracts/interop/TrustedGatewayRegistry.sol";
import { Version } from "contracts/libraries/VersionLib.sol";
import {
    ITREXImplementationAuthority,
    TREXImplementationAuthority
} from "contracts/proxy/beacon/TREXImplementationAuthority.sol";

/// @notice Deploys the network singletons the way the deploy scripts do: the implementation, then an
///         ERC-1967 proxy that calls `initialize` in the same transaction. Internal library functions
///         are inlined, so both are created by the calling test contract.
///
///         A test asserting that `initialize` reverts deploys the implementation itself first, otherwise
///         `vm.expectRevert` binds to the implementation creation.
library SingletonProxyDeployer {

    function deployTREXFactory(
        address implementationAuthority,
        address idFactory,
        address trustedGatewayRegistry,
        address accessManager
    ) internal returns (TREXFactory) {
        TREXFactory implementation = new TREXFactory();
        bytes memory initCall = abi.encodeCall(
            TREXFactory.initialize, (implementationAuthority, idFactory, trustedGatewayRegistry, accessManager)
        );
        return TREXFactory(address(new ERC1967Proxy(address(implementation), initCall)));
    }

    function deployTREXImplementationAuthority(
        address accessManager,
        Version firstVersion,
        ITREXImplementationAuthority.SuiteImplementations memory implementations
    ) internal returns (TREXImplementationAuthority) {
        TREXImplementationAuthority implementation = new TREXImplementationAuthority();
        bytes memory initCall =
            abi.encodeCall(TREXImplementationAuthority.initialize, (accessManager, firstVersion, implementations));
        return TREXImplementationAuthority(address(new ERC1967Proxy(address(implementation), initCall)));
    }

    function deployTrustedGatewayRegistry(address accessManager) internal returns (TrustedGatewayRegistry) {
        TrustedGatewayRegistry implementation = new TrustedGatewayRegistry();
        bytes memory initCall = abi.encodeCall(TrustedGatewayRegistry.initialize, (accessManager));
        return TrustedGatewayRegistry(address(new ERC1967Proxy(address(implementation), initCall)));
    }

}
