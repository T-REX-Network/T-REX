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

import { Test } from "@forge-std/Test.sol";
import { IClaimIssuer } from "@onchain-id/solidity/contracts/interface/IClaimIssuer.sol";
import { IERC735 } from "@onchain-id/solidity/contracts/interface/IERC735.sol";
import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";
import { Structs } from "@onchain-id/solidity/contracts/storage/Structs.sol";
import {
    IERC3643ClaimIssuer,
    IERC3643Identity,
    IERC3643IdentityRegistry
} from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { ERC3643ErrorsLib } from "contracts/libraries/ERC3643ErrorsLib.sol";

import {
    ClaimTopicsRegistryMock,
    IdentityRegistryMock,
    IdentityRegistryStorageMock,
    TrustedIssuersRegistryMock
} from "./mocks/Mocks.sol";

/// @dev ERC-3643 standard: Identity Registry.
///
///  Runs against the standard bases alone (issue #65), wired the way the specification describes them:
///  four separate contracts, the registry pointing at the other three. T-REX consolidates them into one
///  address, which is an extension-layer choice; this file deliberately exercises the un-consolidated
///  shape, so it must pass unchanged when OpenZeppelin's bases replace ours.
contract IdentityRegistryBaseTest is Test {

    IdentityRegistryMock internal registry;
    IdentityRegistryStorageMock internal identityStorage;
    TrustedIssuersRegistryMock internal issuersRegistry;
    ClaimTopicsRegistryMock internal topicsRegistry;

    address internal investor = makeAddr("investor");
    IIdentity internal identity = IIdentity(makeAddr("identity"));
    IIdentity internal newIdentity = IIdentity(makeAddr("newIdentity"));

    uint16 internal constant COUNTRY = 42;

    function setUp() public {
        identityStorage = new IdentityRegistryStorageMock();
        issuersRegistry = new TrustedIssuersRegistryMock();
        topicsRegistry = new ClaimTopicsRegistryMock();

        registry = new IdentityRegistryMock();
        registry.init(address(identityStorage), address(issuersRegistry), address(topicsRegistry));

        identityStorage.bindIdentityRegistry(address(registry));
    }

    function test_collaborators_AreReadBack() public view {
        assertEq(address(registry.identityStorage()), address(identityStorage));
        assertEq(address(registry.issuersRegistry()), address(issuersRegistry));
        assertEq(address(registry.topicsRegistry()), address(topicsRegistry));
    }

    function test_registerIdentity_StoresThroughTheIdentityStorage() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        assertTrue(registry.contains(investor));
        assertEq(address(registry.identity(investor)), address(identity));
        assertEq(registry.investorCountry(investor), COUNTRY);
        assertEq(address(identityStorage.storedIdentity(investor)), address(identity));
    }

    function test_registerIdentity_EmitsIdentityRegistered() public {
        vm.expectEmit(true, true, false, true, address(registry));
        emit IERC3643IdentityRegistry.IdentityRegistered(investor, IERC3643Identity(address(identity)));

        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);
    }

    function test_contains_IsFalseForUnknownInvestor() public view {
        assertFalse(registry.contains(investor));
    }

    /// @dev A required topic is satisfied by the claim of an issuer trusted for it, and only while that issuer
    ///  confirms the claim.
    function test_isVerified_FollowsTheTrustedIssuersAnswer() public {
        uint256 topic = 1;
        address issuer = makeAddr("issuer");
        vm.etch(issuer, hex"00");
        uint256[] memory topics = new uint256[](1);
        topics[0] = topic;
        topicsRegistry.addClaimTopic(topic);
        issuersRegistry.addTrustedIssuer(IERC3643ClaimIssuer(issuer), topics);
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        Structs.ClaimData memory data;
        vm.mockCall(
            address(identity),
            abi.encodeCall(IERC735.getClaim, (keccak256(abi.encode(issuer, topic)))),
            abi.encode(topic, uint256(1), issuer, bytes(""), data, "")
        );
        bytes memory isClaimValidCall = abi.encodeCall(IClaimIssuer.isClaimValid, (identity, topic, "", data));
        vm.mockCall(issuer, isClaimValidCall, abi.encode(true));
        assertTrue(registry.isVerified(investor), "the issuer confirms the claim");

        vm.mockCall(issuer, isClaimValidCall, abi.encode(false));
        assertFalse(registry.isVerified(investor), "the issuer no longer confirms it");
    }

    function test_batchRegisterIdentity_RegistersEveryEntry() public {
        address[] memory investors = new address[](2);
        investors[0] = investor;
        investors[1] = makeAddr("investor2");

        IERC3643Identity[] memory identities = new IERC3643Identity[](2);
        identities[0] = IERC3643Identity(address(identity));
        identities[1] = IERC3643Identity(address(newIdentity));

        uint16[] memory countries = new uint16[](2);
        countries[0] = COUNTRY;
        countries[1] = 7;

        registry.batchRegisterIdentity(investors, identities, countries);

        assertTrue(registry.contains(investors[0]));
        assertTrue(registry.contains(investors[1]));
        assertEq(registry.investorCountry(investors[1]), 7);
    }

    function test_updateIdentity_ReplacesTheIdentity() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        registry.updateIdentity(investor, IERC3643Identity(address(newIdentity)));

        assertEq(address(registry.identity(investor)), address(newIdentity));
    }

    function test_updateIdentity_EmitsIdentityUpdated() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        vm.expectEmit(true, true, false, true, address(registry));
        emit IERC3643IdentityRegistry.IdentityUpdated(
            IERC3643Identity(address(identity)), IERC3643Identity(address(newIdentity))
        );

        registry.updateIdentity(investor, IERC3643Identity(address(newIdentity)));
    }

    function test_updateCountry_ReplacesTheCountry() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        registry.updateCountry(investor, 99);

        assertEq(registry.investorCountry(investor), 99);
    }

    function test_updateCountry_EmitsCountryUpdated() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        vm.expectEmit(true, true, false, true, address(registry));
        emit IERC3643IdentityRegistry.CountryUpdated(investor, 99);

        registry.updateCountry(investor, 99);
    }

    function test_deleteIdentity_RemovesTheInvestor() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        registry.deleteIdentity(investor);

        assertFalse(registry.contains(investor));
    }

    function test_deleteIdentity_EmitsIdentityRemoved() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        vm.expectEmit(true, true, false, true, address(registry));
        emit IERC3643IdentityRegistry.IdentityRemoved(investor, IERC3643Identity(address(identity)));

        registry.deleteIdentity(investor);
    }

    function test_setIdentityRegistryStorage_RepointsAndEmits() public {
        IdentityRegistryStorageMock replacement = new IdentityRegistryStorageMock();

        vm.expectEmit(true, false, false, true, address(registry));
        emit IERC3643IdentityRegistry.IdentityStorageSet(address(replacement));

        registry.setIdentityRegistryStorage(address(replacement));

        assertEq(address(registry.identityStorage()), address(replacement));
    }

    function test_setClaimTopicsRegistry_RepointsAndEmits() public {
        ClaimTopicsRegistryMock replacement = new ClaimTopicsRegistryMock();

        vm.expectEmit(true, false, false, true, address(registry));
        emit IERC3643IdentityRegistry.ClaimTopicsRegistrySet(address(replacement));

        registry.setClaimTopicsRegistry(address(replacement));

        assertEq(address(registry.topicsRegistry()), address(replacement));
    }

    function test_setTrustedIssuersRegistry_RepointsAndEmits() public {
        TrustedIssuersRegistryMock replacement = new TrustedIssuersRegistryMock();

        vm.expectEmit(true, false, false, true, address(registry));
        emit IERC3643IdentityRegistry.TrustedIssuersRegistrySet(address(replacement));

        registry.setTrustedIssuersRegistry(address(replacement));

        assertEq(address(registry.issuersRegistry()), address(replacement));
    }

    function test_setIdentityRegistryStorage_RevertWhen_ZeroAddress() public {
        vm.expectRevert(ERC3643ErrorsLib.ZeroAddress.selector);
        registry.setIdentityRegistryStorage(address(0));
    }

    /// @dev An unregistered address is never verified.
    function test_isVerified_IsFalseForUnknownInvestor() public view {
        assertFalse(registry.isVerified(investor));
    }

    /// @dev With no required topics, a registered identity is verified without any claim being read.
    function test_isVerified_IsTrueWhenNoTopicsAreRequired() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);

        assertTrue(registry.isVerified(investor));
    }

    /// @dev A required topic with no trusted issuer can never be satisfied.
    function test_isVerified_IsFalseWhenTopicHasNoTrustedIssuer() public {
        registry.registerIdentity(investor, IERC3643Identity(address(identity)), COUNTRY);
        topicsRegistry.addClaimTopic(1);

        assertFalse(registry.isVerified(investor));
    }

}
