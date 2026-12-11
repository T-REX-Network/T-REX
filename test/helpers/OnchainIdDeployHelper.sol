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

import { IdentityFactory } from "@onchain-id/solidity/contracts/factory/IdentityFactory.sol";
import { ERC734Validator } from "@onchain-id/solidity/contracts/modules/validators/ERC734Validator.sol";
import { ReputationRegistry } from "@onchain-id/solidity/contracts/reputation/ReputationRegistry.sol";
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

/// @notice Test-only deployment of the ONCHAINID singletons that sit behind an ERC-1967 proxy.
///
/// @dev Since ONCHAINID 3.1, `IdentityFactory`, `ReputationRegistry` and `ERC734Validator` are UUPS
///      upgradeable: each implementation is deployed bare, then wrapped in an `ERC1967Proxy` whose
///      constructor runs `initialize`. This mirrors `deployIdentityFactory`, `deployReputationRegistry`
///      and `deployERC734Validator` from ONCHAINID's own `test/helpers/IdentityHelper.sol`, which cannot be
///      imported here because its internal `contracts/...` imports resolve against this repo's remappings.
library OnchainIdDeployHelper {

    /// @notice Deploys an IdentityFactory behind an ERC-1967 proxy, initialized with `authority`.
    function deployIdentityFactory(address authority) internal returns (IdentityFactory) {
        IdentityFactory implementation = new IdentityFactory();
        bytes memory initCall = abi.encodeCall(IdentityFactory.initialize, (authority));
        return IdentityFactory(address(new ERC1967Proxy(address(implementation), initCall)));
    }

    /// @notice Deploys a ReputationRegistry behind an ERC-1967 proxy.
    function deployReputationRegistry(address authority, address identityFactory)
        internal
        returns (ReputationRegistry)
    {
        ReputationRegistry implementation = new ReputationRegistry();
        bytes memory initCall = abi.encodeCall(ReputationRegistry.initialize, (authority, identityFactory));
        return ReputationRegistry(address(new ERC1967Proxy(address(implementation), initCall)));
    }

    /// @notice Deploys an ERC734Validator behind an ERC-1967 proxy.
    function deployERC734Validator(address authority, address identityFactory, address registry)
        internal
        returns (ERC734Validator)
    {
        ERC734Validator implementation = new ERC734Validator();
        bytes memory initCall = abi.encodeCall(ERC734Validator.initialize, (authority, identityFactory, registry));
        return ERC734Validator(address(new ERC1967Proxy(address(implementation), initCall)));
    }

}
