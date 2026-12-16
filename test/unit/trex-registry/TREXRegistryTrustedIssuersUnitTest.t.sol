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

import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IERC3643ClaimIssuer, IERC3643TrustedIssuersRegistry } from "@openzeppelin/contracts/interfaces/IERC3643.sol";

import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";

import { TREXRegistryBaseUnitTest } from "./helpers/TREXRegistryBaseUnitTest.t.sol";
import { Utils } from "test/unit/helpers/Utils.sol";

contract TREXRegistryTrustedIssuersUnitTest is TREXRegistryBaseUnitTest {

    function setUp() public override {
        super.setUp();

        // Pre-register the base ClaimIssuer with CLAIM_TOPIC_1
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        vm.prank(deployer);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(claimIssuer)), topics);
    }

    // ============ addTrustedIssuer() ============

    function test_addTrustedIssuer_RevertWhen_NotOwner() public {
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        address anotherIssuer = Utils.addressWithCode("anotherIssuer");
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(anotherIssuer)), topics);
    }

    function test_addTrustedIssuer_RevertWhen_ZeroAddress() public {
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(0)), topics);
    }

    function test_addTrustedIssuer_RevertWhen_AlreadyRegistered() public {
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.TrustedIssuerAlreadyExists.selector);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(claimIssuer)), topics);
    }

    function test_addTrustedIssuer_RevertWhen_ClaimTopicsEmpty() public {
        address newIssuer = Utils.addressWithCode("newIssuer");
        uint256[] memory empty = new uint256[](0);
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.TrustedClaimTopicsCannotBeEmpty.selector);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(newIssuer)), empty);
    }

    function test_addTrustedIssuer_RevertWhen_MoreThan15ClaimTopics() public {
        address newIssuer = Utils.addressWithCode("newIssuer");
        uint256[] memory topics = new uint256[](16);
        for (uint256 i = 0; i < 16; i++) {
            topics[i] = i;
        }
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxClaimTopicsReached.selector, 15));
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(newIssuer)), topics);
    }

    function test_addTrustedIssuer_RevertWhen_MoreThan49Issuers() public {
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        // We already have 1 issuer from setUp; add 49 more to reach 50 total.
        for (uint256 i = 0; i < 49; i++) {
            address issuerAddress = address(uint160(uint256(keccak256(abi.encodePacked("issuer", i)))));
            vm.etch(issuerAddress, hex"00");
            vm.prank(deployer);
            registry.addTrustedIssuer(IERC3643ClaimIssuer(address(issuerAddress)), topics);
        }

        address overflow = Utils.addressWithCode("overflow");
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxTrustedIssuersReached.selector, 50));
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(overflow)), topics);
    }

    function test_addTrustedIssuer_Success_EmitsEvent() public {
        address newIssuer = Utils.addressWithCode("newIssuer");
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_2;

        vm.prank(deployer);
        vm.expectEmit(true, false, false, true, address(registry));
        emit IERC3643TrustedIssuersRegistry.TrustedIssuerAdded(IERC3643ClaimIssuer(address(newIssuer)), topics);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(newIssuer)), topics);

        assertTrue(registry.isTrustedIssuer(address(newIssuer)));
    }

    // ============ removeTrustedIssuer() ============

    function test_removeTrustedIssuer_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        registry.removeTrustedIssuer(IERC3643ClaimIssuer(address(claimIssuer)));
    }

    function test_removeTrustedIssuer_RevertWhen_ZeroAddress() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        registry.removeTrustedIssuer(IERC3643ClaimIssuer(address(0)));
    }

    function test_removeTrustedIssuer_RevertWhen_NotRegistered() public {
        address newIssuer = Utils.addressWithCode("newIssuer");
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.NotATrustedIssuer.selector);
        registry.removeTrustedIssuer(IERC3643ClaimIssuer(address(newIssuer)));
    }

    function test_removeTrustedIssuer_Success() public {
        address bobIssuer = Utils.addressWithCode("bobIssuer");
        address anotherIssuer = Utils.addressWithCode("anotherIssuer");
        address charlieIssuer = Utils.addressWithCode("charlieIssuer");

        uint256[] memory topicsBob = new uint256[](3);
        topicsBob[0] = CLAIM_TOPIC_3;
        topicsBob[1] = CLAIM_TOPIC_4;
        topicsBob[2] = CLAIM_TOPIC_1;
        uint256[] memory topicsAnother = new uint256[](2);
        topicsAnother[0] = CLAIM_TOPIC_1;
        topicsAnother[1] = CLAIM_TOPIC_2;
        uint256[] memory topicsCharlie = new uint256[](3);
        topicsCharlie[0] = CLAIM_TOPIC_2;
        topicsCharlie[1] = CLAIM_TOPIC_3;
        topicsCharlie[2] = CLAIM_TOPIC_1;

        vm.startPrank(deployer);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(bobIssuer)), topicsBob);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(anotherIssuer)), topicsAnother);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(charlieIssuer)), topicsCharlie);
        vm.stopPrank();

        assertTrue(registry.isTrustedIssuer(address(anotherIssuer)));

        vm.prank(deployer);
        vm.expectEmit(true, false, false, false, address(registry));
        emit IERC3643TrustedIssuersRegistry.TrustedIssuerRemoved(IERC3643ClaimIssuer(address(anotherIssuer)));
        registry.removeTrustedIssuer(IERC3643ClaimIssuer(address(anotherIssuer)));

        assertFalse(registry.isTrustedIssuer(address(anotherIssuer)));

        IERC3643ClaimIssuer[] memory trusted = registry.getTrustedIssuers();
        assertEq(trusted.length, 3);
        assertEq(address(trusted[0]), address(claimIssuer));
        assertEq(address(trusted[1]), address(bobIssuer));
        assertEq(address(trusted[2]), address(charlieIssuer));
    }

    function test_removeTrustedIssuer_ClearsClaimTopics() public {
        address bobIssuer = Utils.addressWithCode("bobIssuer");
        uint256[] memory topicsBob = new uint256[](2);
        topicsBob[0] = CLAIM_TOPIC_2;
        topicsBob[1] = CLAIM_TOPIC_3;

        vm.prank(deployer);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(bobIssuer)), topicsBob);

        vm.prank(deployer);
        registry.removeTrustedIssuer(IERC3643ClaimIssuer(address(bobIssuer)));

        assertEq(registry.getTrustedIssuersForClaimTopic(CLAIM_TOPIC_2).length, 0);
        assertEq(registry.getTrustedIssuersForClaimTopic(CLAIM_TOPIC_3).length, 0);
        assertFalse(registry.hasClaimTopic(address(bobIssuer), CLAIM_TOPIC_2));
        assertFalse(registry.hasClaimTopic(address(bobIssuer), CLAIM_TOPIC_3));

        assertEq(registry.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(bobIssuer))).length, 0);
    }

    function test_removeTrustedIssuer_KeepsCoIssuerOnSharedTopic() public {
        address bobIssuer = Utils.addressWithCode("bobIssuer");
        address charlieIssuer = Utils.addressWithCode("charlieIssuer");
        uint256[] memory sharedTopics = new uint256[](1);
        sharedTopics[0] = CLAIM_TOPIC_2;

        vm.startPrank(deployer);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(bobIssuer)), sharedTopics);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(charlieIssuer)), sharedTopics);
        registry.removeTrustedIssuer(IERC3643ClaimIssuer(address(bobIssuer)));
        vm.stopPrank();

        IERC3643ClaimIssuer[] memory issuers = registry.getTrustedIssuersForClaimTopic(CLAIM_TOPIC_2);
        assertEq(issuers.length, 1);
        assertEq(address(issuers[0]), address(charlieIssuer));
        assertTrue(registry.hasClaimTopic(address(charlieIssuer), CLAIM_TOPIC_2));
    }

    // ============ updateIssuerClaimTopics() ============

    function test_updateIssuerClaimTopics_RevertWhen_NotOwner() public {
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)), topics);
    }

    function test_updateIssuerClaimTopics_RevertWhen_ZeroAddress() public {
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(0)), topics);
    }

    function test_updateIssuerClaimTopics_RevertWhen_NotRegistered() public {
        address newIssuer = Utils.addressWithCode("newIssuer");
        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.NotATrustedIssuer.selector);
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(newIssuer)), topics);
    }

    function test_updateIssuerClaimTopics_RevertWhen_MoreThan15ClaimTopics() public {
        uint256[] memory topics = new uint256[](16);
        for (uint256 i = 0; i < 16; i++) {
            topics[i] = i;
        }
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxClaimTopicsReached.selector, 15));
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)), topics);
    }

    function test_updateIssuerClaimTopics_RevertWhen_ClaimTopicsEmpty() public {
        uint256[] memory empty = new uint256[](0);
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ClaimTopicsCannotBeEmpty.selector);
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)), empty);
    }

    function test_updateIssuerClaimTopics_KeepsTopics_WhenEmptySetRejected() public {
        uint256[] memory empty = new uint256[](0);
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ClaimTopicsCannotBeEmpty.selector);
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)), empty);

        uint256[] memory topics = registry.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)));
        assertEq(topics.length, 1);
        assertEq(topics[0], CLAIM_TOPIC_1);
        assertTrue(registry.hasClaimTopic(address(claimIssuer), CLAIM_TOPIC_1));
    }

    function test_updateIssuerClaimTopics_Success() public {
        uint256[] memory initial = registry.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)));
        assertGt(initial.length, 0);

        uint256[] memory newTopics = new uint256[](2);
        newTopics[0] = CLAIM_TOPIC_3;
        newTopics[1] = CLAIM_TOPIC_4;

        vm.prank(deployer);
        vm.expectEmit(true, false, false, true, address(registry));
        emit IERC3643TrustedIssuersRegistry.ClaimTopicsUpdated(IERC3643ClaimIssuer(address(claimIssuer)), newTopics);
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)), newTopics);

        assertTrue(registry.hasClaimTopic(address(claimIssuer), CLAIM_TOPIC_3));
        assertTrue(registry.hasClaimTopic(address(claimIssuer), CLAIM_TOPIC_4));
        assertFalse(registry.hasClaimTopic(address(claimIssuer), initial[0]));

        uint256[] memory after_ = registry.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)));
        assertEq(after_.length, 2);
        assertEq(after_[0], CLAIM_TOPIC_3);
        assertEq(after_[1], CLAIM_TOPIC_4);
    }

    function test_updateIssuerClaimTopics_CoversInnerLoopIncrement() public {
        address firstIssuer = Utils.addressWithCode("firstIssuer");
        address secondIssuer = Utils.addressWithCode("secondIssuer");

        uint256[] memory topics = new uint256[](1);
        topics[0] = CLAIM_TOPIC_1;

        vm.startPrank(deployer);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(firstIssuer)), topics);
        registry.addTrustedIssuer(IERC3643ClaimIssuer(address(secondIssuer)), topics);
        vm.stopPrank();

        uint256[] memory newTopics = new uint256[](1);
        newTopics[0] = CLAIM_TOPIC_2;

        vm.prank(deployer);
        vm.expectEmit(true, false, false, true, address(registry));
        emit IERC3643TrustedIssuersRegistry.ClaimTopicsUpdated(IERC3643ClaimIssuer(address(secondIssuer)), newTopics);
        registry.updateIssuerClaimTopics(IERC3643ClaimIssuer(address(secondIssuer)), newTopics);

        assertFalse(registry.hasClaimTopic(address(secondIssuer), CLAIM_TOPIC_1));
        assertTrue(registry.hasClaimTopic(address(secondIssuer), CLAIM_TOPIC_2));
    }

    // ============ getTrustedIssuerClaimTopics() ============

    function test_getTrustedIssuerClaimTopics_ReturnsEmptyWhen_NotRegistered() public {
        address newIssuer = Utils.addressWithCode("newIssuer");
        assertEq(registry.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(newIssuer))).length, 0);
    }

    function test_getTrustedIssuerClaimTopics_Success_ReturnsSetTopics() public view {
        uint256[] memory topics = registry.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(claimIssuer)));
        assertEq(topics.length, 1);
        assertEq(topics[0], CLAIM_TOPIC_1);
    }

    // ============ getTrustedIssuersForClaimTopic() ============

    function test_getTrustedIssuersForClaimTopic_ReturnsTrustedIssuers() public view {
        IERC3643ClaimIssuer[] memory issuers = registry.getTrustedIssuersForClaimTopic(CLAIM_TOPIC_1);
        assertEq(issuers.length, 1);
        assertEq(address(issuers[0]), address(claimIssuer));
    }

    function test_getTrustedIssuersForClaimTopic_ReturnsEmptyForUnknownTopic() public view {
        IERC3643ClaimIssuer[] memory issuers = registry.getTrustedIssuersForClaimTopic(CLAIM_TOPIC_4);
        assertEq(issuers.length, 0);
    }

    // ============ hasClaimTopic() ============

    function test_hasClaimTopic_ReturnsFalseForUnknownIssuer() public view {
        assertFalse(registry.hasClaimTopic(another, CLAIM_TOPIC_1));
    }

}
