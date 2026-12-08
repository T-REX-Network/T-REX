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

import { Test } from "@forge-std/Test.sol";

import { Utils } from "../unit/helpers/Utils.sol";

/// @dev Pins the expected ERC-7201 slot of every domain this repo uses. It hashes a string written
///  here against a constant written here, so it fixes the intended values for review and for the swap
///  checklist in `docs/erc3643-oz-swap.md`; it does not read the contracts. Real storage layout is
///  checked by the storage-layout tests named there.
contract DomainsTest is Test {

    /// @dev The token and the four registries below use OpenZeppelin's namespaces, so the swap to its
    ///  upgradeable contracts reads live state in place.
    function test_tokenDomain() public pure {
        assertEq(
            Utils.erc7201("openzeppelin.storage.ERC3643"),
            0x7e536efc6dd2d0823d680b1aa49ca7a3b2331bcd18b4356feafc451a8239fe00
        );
    }

    function test_identityRegistryDomain() public pure {
        assertEq(
            Utils.erc7201("openzeppelin.storage.ERC3643IdentityRegistry"),
            0xe4f0f1b199db74b020e09a694a262055c0f56863acc04566eeae8a562c00fe00
        );
    }

    function test_identityRegistryStorageDomain() public pure {
        assertEq(
            Utils.erc7201("openzeppelin.storage.ERC3643IdentityRegistryStorage"),
            0xb0e2138ac37656a111a1c2b7ffab00f2e94062481b3435dccb8899e794d20400
        );
    }

    function test_trustedIssuersRegistryDomain() public pure {
        assertEq(
            Utils.erc7201("openzeppelin.storage.ERC3643TrustedIssuersRegistry"),
            0xab0bc1dc958279c35baccc01b8bf9aff4ecab8d7b819575d5ea72539e92ecc00
        );
    }

    function test_claimTopicsRegistryDomain() public pure {
        assertEq(
            Utils.erc7201("openzeppelin.storage.ERC3643ClaimTopicsRegistry"),
            0x157be163ccf5f30df6fb16a1ca654ed162a466bf78801b574ee9c391108f8600
        );
    }

    function test_complianceDomain() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.Compliance"),
            0x9a630f7fb5b68c9ca32ffeadfd0de30d50c23b603074e205ad3eb7046278f900
        );
    }

    /// @dev The T-REX domains. Each had to change when its struct did, because the standard bases
    ///  took over fields that used to sit at the head of these structs. Reusing a domain over a
    ///  changed struct silently relocates every field after the one removed.
    function test_trexTokenDomain() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXToken"),
            0x05378669fd58b6f9251e6d5461e60e18b8b3fdf11d70481ba6f9fc72a4bfc600
        );
    }

    function test_trexRegistryDomain() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXEligibility"),
            0xe60ad881f2e5dd9ad5e5fabfb6687133de1b3b6f4c77607e9031b076e00b7500
        );
    }

    function test_trexComplianceDomain() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXCompliance"),
            0xbd2da5c5fcdced9ef28c358fe4e316978613e6ee5dda1f35de5eca5813787500
        );
    }

    function test_trexIdentityRegistryStorageDomain() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXIdentityRegistryStorage"),
            0xcb64a18d0bc273a26dd2f33432c876864881ae0a84f136720d41c3286c288f00
        );
    }

    /// @dev The namespaces the cross-chain layer adds on top of the suite. Both follow the same
    ///  lowercase `erc3643.storage.` rule as every T-REX namespace above.
    function test_transferValidationNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TransferValidation"),
            0x518dcda4927033bd42da8dd6047b92b4a950cebbc5bdd8461a5e9bb9c0545400
        );
    }

    function test_complianceLedgerNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.ComplianceLedger"),
            0x37065f79446a9096383af794d27f19e665b7dd5afcf9e812ca702bcc08bee600
        );
    }

    function test_maxBalancePerIdentityModuleNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.MaxBalancePerIdentityModule"),
            0xb46b06d4ef5f052799f86ec8b39b25cbd5647dec9a0f243c659eefdabbf28400
        );
    }

    function test_trexMessagingNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXMessaging"),
            0x2b7785d97e35cf618b41c256efdda42212baf2d424180e7d549907f2f911e900
        );
    }

    /// @dev The network singletons, each behind its own ERC-1967 proxy.
    function test_trexFactoryNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXFactory"),
            0x7e5cfccd8f60d0d605773e8e86d4a5eb1bcd4b5c74a6381cb8b59ad15a7b6600
        );
    }

    function test_trexImplementationAuthorityNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TREXImplementationAuthority"),
            0xbf9c2a9d375c26e3eea68d9f0a7409e78481c1a64ac7dbf8ef1b50e501e99d00
        );
    }

    function test_trustedGatewayRegistryNamespace() public pure {
        assertEq(
            Utils.erc7201("erc3643.storage.TrustedGatewayRegistry"),
            0x1e4cfbd968323fe088331052bb4d8bdef23ae6fc286a3b1f4b5f9a0e0e5e8000
        );
    }

    /// @dev The ERC-20 slot the token base reaches into for name and symbol. Declared by
    ///  `ERC20Upgradeable`, which keeps its own accessor private.
    function test_erc20DomainReachedByTokenBase() public pure {
        assertEq(
            Utils.erc7201("openzeppelin.storage.ERC20"),
            0x52c63247e1f47db19d5ce0460030c497f067ca4cebf71ba98eeadabe20bace00
        );
    }

}
