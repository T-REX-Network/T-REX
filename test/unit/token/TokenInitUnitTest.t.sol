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

pragma solidity 0.8.31;

import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { Token } from "contracts/token/Token.sol";

import { TokenBaseUnitTest } from "./TokenBaseUnitTest.t.sol";
import { IERC3643 } from "@openzeppelin/contracts/interfaces/IERC3643.sol";

contract TokenInitUnitTest is TokenBaseUnitTest {

    string pName;
    string pSymbol;
    uint8 pTokenDecimals;
    address pIdentityRegistry;
    address pCompliance;
    address pTrustedGatewayRegistry;
    address pOnchainId;
    address pOwner;

    function setUp() public override {
        super.setUp();

        pOnchainId = onchainId;
        pIdentityRegistry = identityRegistry;
        pCompliance = compliance;
        pTrustedGatewayRegistry = address(trustedGatewayRegistry);
        pTokenDecimals = 18;
        pName = "Token";
        pSymbol = "TKN";
        pOwner = address(this);
    }

    function testTokenInitRevertsIfNameIsEmpty() public {
        pName = "";
        vm.expectRevert(ErrorsLib.EmptyString.selector);
        initCall();
    }

    function testTokenInitRevertsIfSymbolIsEmpty() public {
        pSymbol = "";
        vm.expectRevert(ErrorsLib.EmptyString.selector);
        initCall();
    }

    function testTokenInitRevertsIfDecimalsIsOutOfRange() public {
        pTokenDecimals = 19;
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.DecimalsOutOfRange.selector, pTokenDecimals));
        initCall();
    }

    function testTokenInitRevertsIfIdentityRegistryIsZeroAddress() public {
        pIdentityRegistry = address(0);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        initCall();
    }

    function testTokenInitRevertsIfComplianceIsZeroAddress() public {
        pCompliance = address(0);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        initCall();
    }

    function testTokenInitRevertsIfTrustedGatewayRegistryIsZeroAddress() public {
        mockIdentityBoundToToken(nextDeployedAddress(), pOnchainId);
        pTrustedGatewayRegistry = address(0);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        initCall();
    }

    function testTokenInitWiresTheTrustedGatewayRegistry() public {
        mockIdentityBoundToToken(nextDeployedAddress(), pOnchainId);
        vm.expectEmit(false, false, false, true);
        emit EventsLib.TrustedGatewayRegistrySet(pTrustedGatewayRegistry);
        Token newToken = initCall();

        assertEq(newToken.trustedGatewayRegistry(), pTrustedGatewayRegistry);
    }

    function testTokenInitRevertsIfOwnerIsZeroAddress() public {
        pOwner = address(0);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        initCall();
    }

    function testTokenInitWithOnchainIdZeroAddressWhenNoIdentityIsBoundToTheToken() public {
        mockIdentityBoundToToken(nextDeployedAddress(), address(0));
        pOnchainId = address(0);
        Token newToken = initCall();

        assertEq(newToken.onchainID(), address(0));
    }

    function testTokenInitRevertsIfOnchainIdIsZeroAddressWhileAnIdentityIsBoundToTheToken() public {
        address nextToken = nextDeployedAddress();
        mockIdentityBoundToToken(nextToken, onchainId);
        pOnchainId = address(0);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, nextToken, address(0)));
        initCall();
    }

    function testTokenInitRevertsIfOnchainIdIsAnotherTokensIdentity() public {
        address nextToken = nextDeployedAddress();
        mockIdentityBoundToToken(nextToken, onchainId);
        address anotherTokensIdentity = makeAddr("AnotherTokensIdentity");
        pOnchainId = anotherTokensIdentity;

        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, nextToken, anotherTokensIdentity)
        );
        initCall();
    }

    function testTokenInitNominal() public {
        mockIdentityBoundToToken(nextDeployedAddress(), pOnchainId);
        vm.expectEmit(true, true, true, true);
        emit IERC3643.UpdatedTokenInformation(pName, pSymbol, pTokenDecimals, "5.0.0", address(pOnchainId));
        Token newToken = initCall();

        assertEq(newToken.name(), pName);
        assertEq(newToken.symbol(), pSymbol);
        assertEq(newToken.decimals(), pTokenDecimals);
        assertEq(address(newToken.identityRegistry()), address(pIdentityRegistry));
        assertEq(address(newToken.compliance()), address(pCompliance));
        assertEq(address(newToken.onchainID()), address(pOnchainId));
        assertEq(IAccessManaged(address(newToken)).authority(), pOwner);

        assertTrue(newToken.paused());
    }

    /// ----- Helpers -----

    function initCall() internal returns (Token) {
        return Token(
            address(
                new ERC1967Proxy(
                    address(tokenImplementation),
                    abi.encodeCall(
                        Token.init,
                        (
                            pName,
                            pSymbol,
                            pTokenDecimals,
                            pIdentityRegistry,
                            pCompliance,
                            pTrustedGatewayRegistry,
                            pOnchainId,
                            pOwner
                        )
                    )
                )
            )
        );
    }

}
