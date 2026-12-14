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

import { ERC3643Upgradeable } from "@openzeppelin/contracts-upgradeable/token/ERC3643/ERC3643Upgradeable.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";

import {
    IERC3643,
    IERC3643Compliance,
    IERC3643IdentityRegistry
} from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { IModularCompliance } from "contracts/compliance/modular/IModularCompliance.sol";
import { ISettlementHandler } from "contracts/interop/ISettlementHandler.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";

import { TokenBaseUnitTest } from "./TokenBaseUnitTest.t.sol";

contract TokenSetComplianceUnitTest is TokenBaseUnitTest {

    address newCompliance = makeAddr("NewComplianceMock");

    constructor() {
        vm.mockCall(compliance, abi.encodeWithSelector(IERC3643Compliance.unbindToken.selector, address(token)), "");
        vm.mockCall(newCompliance, abi.encodeWithSelector(IERC3643Compliance.bindToken.selector, address(token)), "");
        // By default the new compliance reports itself as unbound, so it is free to bind to this Token.
        vm.mockCall(
            newCompliance, abi.encodeWithSelector(IERC3643Compliance.getTokenBound.selector), abi.encode(address(0))
        );
    }

    function setUp() public override {
        super.setUp();

        suiteManager.grantRole(RolesLib.forDomain(1, RolesLib.Role.IDENTITY_MANAGER), address(this), 0);

        // setCompliance is guarded by onlySharedAuthority(compliance): the new compliance must report the
        // same AccessManager authority as the Token, so the mock advertises the suite's AccessManager.
        vm.mockCall(newCompliance, abi.encodeCall(IAccessManaged.authority, ()), abi.encode(address(suiteManager)));

        // setCompliance also requires the target to advertise, via ERC-165, every interface the token calls.
        mockSupportsInterface(newCompliance, type(IERC3643Compliance).interfaceId);
        mockSupportsInterface(newCompliance, type(IModularCompliance).interfaceId);
        mockSupportsInterface(newCompliance, type(ISettlementHandler).interfaceId);
    }

    function testTokenSetComplianceRevertsWhenUnauthorized(address caller) public {
        vm.assume(caller != address(this));

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, caller));
        vm.prank(caller);
        token.setCompliance(makeAddr("NewCompliance"));
    }

    function testTokenSetComplianceRevertsWhenCallerOnlyTokenAdmin() public {
        address tokenAdmin = makeAddr("TokenAdmin");
        suiteManager.grantRole(RolesLib.forDomain(1, RolesLib.Role.TOKEN_MANAGER), tokenAdmin, 0);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, tokenAdmin));
        vm.prank(tokenAdmin);
        token.setCompliance(makeAddr("NewCompliance"));
    }

    function testTokenSetComplianceRevertsWhenZeroAddress() public {
        // The onlySharedAuthority guard rejects the zero address before the in-body ZeroAddress check,
        // since address(0) cannot share the Token's authority.
        vm.expectRevert(ERC3643Upgradeable.ERC3643MissingCompliance.selector);
        token.setCompliance(address(0));
    }

    /// @notice A target with no ERC-165 support is refused, so a mistyped address cannot break transfers.
    function testTokenSetComplianceRevertsWhenNoERC165() public {
        address notAContract = makeAddr("NotAContract");
        vm.mockCall(notAContract, abi.encodeCall(IAccessManaged.authority, ()), abi.encode(address(suiteManager)));

        vm.expectRevert(ErrorsLib.InvalidCompliance.selector);
        token.setCompliance(notAContract);

        assertEq(address(token.compliance()), compliance, "rejected compliance must not be recorded");
    }

    /// @notice A contract that is not a compliance is refused, ahead of the getTokenBound() probe.
    function testTokenSetComplianceRevertsWhenWrongInterface() public {
        address wrongType = makeAddr("IdentityRegistryNotCompliance");
        vm.mockCall(wrongType, abi.encodeCall(IAccessManaged.authority, ()), abi.encode(address(suiteManager)));
        mockSupportsInterface(wrongType, type(IERC3643IdentityRegistry).interfaceId);

        vm.expectRevert(ErrorsLib.InvalidCompliance.selector);
        token.setCompliance(wrongType);

        assertEq(address(token.compliance()), compliance, "rejected compliance must not be recorded");
    }

    /// @notice A compliance with only the standard interface is refused: the token calls `canSpenderCall` on
    ///  every `transferFrom` and `handleSettlement` on every settlement delivery, and those would revert.
    function testTokenSetComplianceRevertsWhenOnlyStandardInterface() public {
        address standardOnly = makeAddr("StandardOnlyCompliance");
        vm.mockCall(standardOnly, abi.encodeCall(IAccessManaged.authority, ()), abi.encode(address(suiteManager)));
        vm.mockCall(
            standardOnly, abi.encodeWithSelector(IERC3643Compliance.getTokenBound.selector), abi.encode(address(0))
        );
        vm.mockCall(standardOnly, abi.encodeWithSelector(IERC3643Compliance.bindToken.selector, address(token)), "");
        mockSupportsInterface(standardOnly, type(IERC3643Compliance).interfaceId);

        vm.expectRevert(ErrorsLib.InvalidCompliance.selector);
        token.setCompliance(standardOnly);

        assertEq(address(token.compliance()), compliance, "rejected compliance must not be recorded");
    }

    /// @notice A compliance that is modular but cannot receive settlements is refused as well.
    function testTokenSetComplianceRevertsWhenNoSettlementHandler() public {
        address noSettlement = makeAddr("NoSettlementCompliance");
        vm.mockCall(noSettlement, abi.encodeCall(IAccessManaged.authority, ()), abi.encode(address(suiteManager)));
        vm.mockCall(
            noSettlement, abi.encodeWithSelector(IERC3643Compliance.getTokenBound.selector), abi.encode(address(0))
        );
        vm.mockCall(noSettlement, abi.encodeWithSelector(IERC3643Compliance.bindToken.selector, address(token)), "");
        mockSupportsInterface(noSettlement, type(IERC3643Compliance).interfaceId);
        mockSupportsInterface(noSettlement, type(IModularCompliance).interfaceId);

        vm.expectRevert(ErrorsLib.InvalidCompliance.selector);
        token.setCompliance(noSettlement);

        assertEq(address(token.compliance()), compliance, "rejected compliance must not be recorded");
    }

    function testTokenSetComplianceRevertsWhenAlreadyBoundToAnotherToken() public {
        address foreignToken = makeAddr("ForeignToken");
        vm.mockCall(
            newCompliance, abi.encodeWithSelector(IERC3643Compliance.getTokenBound.selector), abi.encode(foreignToken)
        );

        vm.expectRevert(ErrorsLib.ComplianceAlreadyBoundToToken.selector);
        token.setCompliance(newCompliance);
    }

    function testTokenSetComplianceRevertsWhenAlreadyBoundToThisToken() public {
        // A compliance already bound to a token is rejected even when that token is this one: the new
        // compliance must be completely unbound (getTokenBound() == address(0)).
        vm.mockCall(
            newCompliance, abi.encodeWithSelector(IERC3643Compliance.getTokenBound.selector), abi.encode(address(token))
        );

        vm.expectRevert(ErrorsLib.ComplianceAlreadyBoundToToken.selector);
        token.setCompliance(newCompliance);
    }

    function testTokenSetComplianceNominal() public {
        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.ComplianceAdded(newCompliance);
        token.setCompliance(newCompliance);

        assertEq(address(token.compliance()), newCompliance);
    }

    function testTokenSetComplianceUnbindsPreviousCompliance() public {
        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.ComplianceAdded(newCompliance);
        token.setCompliance(newCompliance);
    }

}
