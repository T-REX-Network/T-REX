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

pragma solidity ^0.8.30;

import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import { Initializable } from "@openzeppelin/contracts/proxy/utils/Initializable.sol";

import { IERC3643IdentityRegistry } from "contracts/ERC-3643/IERC3643IdentityRegistry.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";

import { TREXRegistryBaseUnitTest } from "./helpers/TREXRegistryBaseUnitTest.t.sol";

contract TREXRegistryInitUnitTest is TREXRegistryBaseUnitTest {

    /// @notice Should prevent re-initializing an already-initialized proxy
    function test_init_RevertWhen_AlreadyInitialized() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        registry.init(
            address(identityRegistryStorage),
            address(suiteManager),
            new uint256[](0),
            new address[](0),
            new uint256[][](0)
        );
    }

    /// @notice Should reject zero address for identity storage
    function test_init_RevertWhen_IdentityStorageZeroAddress() public {
        TREXRegistry impl = new TREXRegistry(address(idFactory));
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        new ERC1967Proxy(
            address(impl),
            abi.encodeCall(
                TREXRegistry.init,
                (address(0), address(suiteManager), new uint256[](0), new address[](0), new uint256[][](0))
            )
        );
    }

    /// @notice Should reject zero address for access manager
    function test_init_RevertWhen_AccessManagerZeroAddress() public {
        TREXRegistry impl = new TREXRegistry(address(idFactory));
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        new ERC1967Proxy(
            address(impl),
            abi.encodeCall(
                TREXRegistry.init,
                (address(identityRegistryStorage), address(0), new uint256[](0), new address[](0), new uint256[][](0))
            )
        );
    }

    /// @notice Should emit the four "init" events and wire the sub-registries to address(this)
    function test_init_EmitsExpectedEventsAndWiresState() public {
        TREXRegistry impl = new TREXRegistry(address(idFactory));

        address registryAddress = vm.computeCreateAddress(address(this), vm.getNonce(address(this)));

        vm.expectEmit(registryAddress);
        emit IERC3643IdentityRegistry.IdentityStorageSet(address(identityRegistryStorage));
        vm.expectEmit(registryAddress);
        emit IERC3643IdentityRegistry.ClaimTopicsRegistrySet(registryAddress);
        vm.expectEmit(registryAddress);
        emit IERC3643IdentityRegistry.TrustedIssuersRegistrySet(registryAddress);
        vm.expectEmit(registryAddress);
        emit EventsLib.EligibilityChecksEnabled();
        TREXRegistry newRegistry = TREXRegistry(
            address(
                new ERC1967Proxy(
                    address(impl),
                    abi.encodeCall(
                        TREXRegistry.init,
                        (
                            address(identityRegistryStorage),
                            address(suiteManager),
                            new uint256[](0),
                            new address[](0),
                            new uint256[][](0)
                        )
                    )
                )
            )
        );

        assertEq(address(newRegistry.identityStorage()), address(identityRegistryStorage));
        assertEq(address(newRegistry.topicsRegistry()), address(newRegistry));
        assertEq(address(newRegistry.issuersRegistry()), address(newRegistry));
    }

}
