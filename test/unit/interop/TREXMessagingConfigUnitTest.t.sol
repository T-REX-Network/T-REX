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

import { Vm } from "@forge-std/Vm.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { ITickets } from "contracts/compliance/modular/ITickets.sol";
import { TrustedGatewayRegistry } from "contracts/interop/TrustedGatewayRegistry.sol";
import { AccessManagerSetupLib } from "contracts/libraries/AccessManagerSetupLib.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { MessageTypesLib } from "contracts/libraries/MessageTypesLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";

import { ERC7786GatewayMock } from "test/integration/mocks/ERC7786GatewayMock.sol";
import { TokenBaseUnitTest } from "test/unit/token/TokenBaseUnitTest.t.sol";

contract TREXMessagingConfigUnitTest is TokenBaseUnitTest {

    TrustedGatewayRegistry registry;

    address identityManager = makeAddr("IdentityManager");
    address interopManager = makeAddr("InteropManager");

    /// @dev A receipt bridge whose receiving policy admits the away receipt bridge below at full finality only.
    address trustedGateway;
    address untrustedGateway = makeAddr("UntrustedGateway");

    /// @dev The away chain's CCIP selector and its receipt bridge, the one source the bridge's policy answers for.
    uint64 awayChainSelector = 4_949_039_107_694_359_620;
    bytes awayReceiptBridge = abi.encode(makeAddr("AwayReceiptBridge"));

    /// @dev An EVM chain that is not this one, so the peer default is exercised away from home.
    bytes2 evmType = MessageTypesLib.EVM_CHAIN_TYPE;
    bytes evmRef = hex"89";
    bytes32 evmChain = MessageTypesLib.chainKey(bytes2(0x0000), hex"89");

    /// @dev A non-EVM chain, where CREATE3 gives no address and a peer must be registered.
    bytes2 nonEvmType = 0x0002;
    bytes nonEvmRef = hex"01";
    bytes32 nonEvmChain = MessageTypesLib.chainKey(bytes2(0x0002), hex"01");

    /// @dev ERC-7930 v1: version, chain type 0x0002, reference length 1, reference 0x01, account length 4, account.
    bytes nonEvmPeer = hex"0001000201010401020304";

    function setUp() public override {
        super.setUp();

        // The network's registry the token was deployed against; the token exposes no way to move it.
        registry = trustedGatewayRegistry;
        AccessManagerSetupLib.setupTrustedGatewayRegistryRoles(
            platformManager, address(registry), RolesLib.platform(RolesLib.PlatformRole.INTEROP_MANAGER)
        );

        _grantManagerRoles(identityManager);
        _grantInteropManagerRole(interopManager);

        // A route or peer change reads the away chain's waiting time from the compliance: none is set for either
        // chain here, so a change keeps no former pair.
        vm.mockCall(compliance, abi.encodeCall(ITickets.waitingTimeOf, (evmChain)), abi.encode(uint64(0)));
        vm.mockCall(compliance, abi.encodeCall(ITickets.waitingTimeOf, (nonEvmChain)), abi.encode(uint64(0)));

        ERC7786GatewayMock receiptBridge = new ERC7786GatewayMock(0x89);
        receiptBridge.setReceivingPolicy(awayChainSelector, awayReceiptBridge, bytes4(0));
        trustedGateway = address(receiptBridge);
        vm.prank(interopManager);
        registry.setTrustedGateway(trustedGateway, true, 0);
    }

    /* ----- Registry ----- */

    function testTokenIsDeployedAgainstTheNetworkRegistry() public view {
        assertEq(token.trustedGatewayRegistry(), address(registry));
    }

    /// @dev The registry is not a lever any suite role holds: the old setter selector resolves to
    ///      nothing on the token, so the network's gateway removals cannot be escaped per token.
    function testNoRoleCanMoveTheRegistry() public {
        bytes4 legacySelector = bytes4(keccak256("setTrustedGatewayRegistry(address)"));

        vm.prank(identityManager);
        (bool ok,) = address(token).call(abi.encodeWithSelector(legacySelector, makeAddr("OwnRegistry")));

        assertFalse(ok);
        assertEq(token.trustedGatewayRegistry(), address(registry));
    }

    /* ----- Routes ----- */

    function testIdentityManagerOpensAChain() public {
        vm.expectEmit(true, false, false, true, address(token));
        emit EventsLib.ChainRegistered(evmChain, evmType, evmRef);
        vm.expectEmit(true, true, false, true, address(token));
        emit EventsLib.ReceiptBridgeSet(evmChain, trustedGateway, awayChainSelector, awayReceiptBridge);

        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        assertEq(token.receiptBridgeFor(evmChain), trustedGateway);
        assertTrue(token.isChainOpen(evmChain));

        (bytes2 chainType, bytes memory chainReference) = token.chainOf(evmChain);
        assertEq(chainType, evmType);
        assertEq(chainReference, evmRef);
    }

    function testChainIsRegisteredOnce() public {
        vm.startPrank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        vm.recordLogs();
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);
        vm.stopPrank();

        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i = 0; i < logs.length; i++) {
            assertTrue(logs[i].topics[0] != EventsLib.ChainRegistered.selector, "registered again");
        }
    }

    function testSetRouteRevertsOnAnEmptyChainReference() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InvalidChainReference.selector, evmType, bytes("")));
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, "", trustedGateway, awayChainSelector, awayReceiptBridge);
    }

    /// @dev A gateway derives the chain from a minimal big-endian id; a padded one would never match it.
    function testSetRouteRevertsOnAPaddedEvmChainReference() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InvalidChainReference.selector, evmType, hex"0089"));
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, hex"0089", trustedGateway, awayChainSelector, awayReceiptBridge);
    }

    /// @dev Only EVM references are minimal by construction; another chain type may start with a zero.
    function testNonEvmChainReferenceMayStartWithZero() public {
        vm.prank(identityManager);
        token.setReceiptBridge(nonEvmType, hex"0001", trustedGateway, awayChainSelector, awayReceiptBridge);

        assertEq(token.receiptBridgeFor(MessageTypesLib.chainKey(nonEvmType, hex"0001")), trustedGateway);
    }

    function testSetRouteRevertsOnUntrustedGateway() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.NotAReceiptBridge.selector, untrustedGateway));
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, untrustedGateway, awayChainSelector, awayReceiptBridge);
    }

    function test_setReceiptBridge_RevertWhen_TheBridgeIsZero() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.NotAReceiptBridge.selector, address(0)));
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, address(0), awayChainSelector, awayReceiptBridge);
    }

    function test_removeReceiptBridge_closesTheAwayChain() public {
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        vm.expectEmit(true, false, false, true, address(token));
        emit EventsLib.ReceiptBridgeRemoved(evmChain);
        vm.prank(identityManager);
        token.removeReceiptBridge(evmChain);

        assertEq(token.receiptBridgeFor(evmChain), address(0));
        assertFalse(token.isChainOpen(evmChain));
    }

    function test_removeReceiptBridge_closesAgain_whenTheRouteIsAlreadyClosed() public {
        vm.startPrank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);
        token.removeReceiptBridge(evmChain);

        vm.expectEmit(true, false, false, true, address(token));
        emit EventsLib.ReceiptBridgeRemoved(evmChain);
        token.removeReceiptBridge(evmChain);
        vm.stopPrank();

        assertEq(token.receiptBridgeFor(evmChain), address(0), "the route stays closed");
    }

    function test_removeReceiptBridge_RevertWhen_TheCallerHasNoRole() public {
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, agent));
        vm.prank(agent);
        token.removeReceiptBridge(evmChain);
    }

    function test_setReceiptBridge_RevertWhen_TheReceiverPolicyAllowsLessThanFullFinality() public {
        bytes4 depthThree = 0x00000003;
        ERC7786GatewayMock fastPolicyBridge = new ERC7786GatewayMock(0x89);
        fastPolicyBridge.setReceivingPolicy(awayChainSelector, awayReceiptBridge, depthThree);
        vm.prank(interopManager);
        registry.setTrustedGateway(address(fastPolicyBridge), true, 0);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.WrongFinality.selector, address(fastPolicyBridge), evmChain));
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, address(fastPolicyBridge), awayChainSelector, awayReceiptBridge);
    }

    function testSetRouteRevertsWhenNotIdentityManager() public {
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, agent));
        vm.prank(agent);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);
    }

    /// @dev The emergency lever: removal severs the route with no call on the token.
    function testRemovingTheGatewayClosesEveryRouteThroughIt() public {
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);
        assertTrue(token.isChainOpen(evmChain));

        vm.prank(interopManager);
        registry.setTrustedGateway(trustedGateway, false, 0);

        assertFalse(token.isChainOpen(evmChain));
        assertEq(token.receiptBridgeFor(evmChain), trustedGateway, "the route is stored, it is trust that went away");
    }

    /* ----- Peers ----- */

    /// @dev On the away chain, not on the home chain: the Lite lives at the token's address over there.
    function testPeerDefaultsToTheTokensOwnAddressOnThatChain() public {
        vm.prank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        assertEq(token.peerFor(evmChain), InteroperableAddress.formatEvmV1(0x89, address(token)));
        assertEq(
            token.peerFor(evmChain), InteroperableAddress.formatV1(evmType, evmRef, abi.encodePacked(address(token)))
        );
    }

    /// @dev Before the prefix is known there is no address to spell, and the chain is not open.
    function testPeerIsEmptyForAChainNeverSeen() public view {
        assertEq(token.peerFor(evmChain), "");
        assertFalse(token.isChainOpen(evmChain));
    }

    function testNonEvmChainHasNoDefaultPeer() public {
        vm.prank(identityManager);
        token.setReceiptBridge(nonEvmType, nonEvmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        assertEq(token.peerFor(nonEvmChain), "");
        assertFalse(token.isChainOpen(nonEvmChain), "routed, but nowhere to send to");

        vm.prank(identityManager);
        token.setPeer(nonEvmChain, nonEvmPeer, false);

        assertTrue(token.isChainOpen(nonEvmChain));
    }

    function testSetPeerRegistersTheChainToo() public {
        vm.prank(identityManager);
        token.setPeer(nonEvmChain, nonEvmPeer, false);

        (bytes2 chainType, bytes memory chainReference) = token.chainOf(nonEvmChain);
        assertEq(chainType, nonEvmType);
        assertEq(chainReference, nonEvmRef);
    }

    function testSetPeerRevertsWhenThePeerIsOnAnotherChain() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.PeerChainMismatch.selector, evmChain, nonEvmChain));
        vm.prank(identityManager);
        token.setPeer(evmChain, nonEvmPeer, false);
    }

    /// @dev Trailing bytes decode to the same peer but never equal a gateway's canonical sender.
    function testSetPeerRevertsOnTrailingBytes() public {
        bytes memory padded = bytes.concat(nonEvmPeer, hex"00");

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InvalidPeer.selector, padded));
        vm.prank(identityManager);
        token.setPeer(nonEvmChain, padded, false);
    }

    function testSetPeerRevertsOnAnEmptyAccount() public {
        bytes memory chainOnly = hex"00010002010100";

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InvalidPeer.selector, chainOnly));
        vm.prank(identityManager);
        token.setPeer(nonEvmChain, chainOnly, false);
    }

    /// @dev A left-padded EVM account names the same Lite, but a gateway reports 20 bytes, so no message would match.
    function testSetPeerRevertsOnAnEvmAccountThatIsNotTwentyBytes() public {
        bytes memory padded = InteroperableAddress.formatV1(evmType, evmRef, abi.encode(makeAddr("OtherLite")));

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.InvalidPeer.selector, padded));
        vm.prank(identityManager);
        token.setPeer(evmChain, padded, false);
    }

    function testEmptyPeerRestoresTheDefault() public {
        vm.startPrank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);

        bytes memory explicitPeer = InteroperableAddress.formatEvmV1(0x89, makeAddr("OtherLite"));
        token.setPeer(evmChain, explicitPeer, false);
        assertEq(token.peerFor(evmChain), explicitPeer);

        token.setPeer(evmChain, "", false);
        vm.stopPrank();

        assertEq(token.peerFor(evmChain), InteroperableAddress.formatEvmV1(0x89, address(token)));
    }

    /// @dev Clearing a peer on a chain the token never saw would write nothing; it says so instead.
    function testEmptyPeerRevertsOnAChainNeverSeen() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ChainNotRegistered.selector, evmChain));
        vm.prank(identityManager);
        token.setPeer(evmChain, "", false);
    }

    function testIdentityManagerRegistersANonEvmPeer() public {
        vm.expectEmit(true, false, false, true, address(token));
        emit EventsLib.PeerSet(nonEvmChain, nonEvmPeer);

        vm.prank(identityManager);
        token.setPeer(nonEvmChain, nonEvmPeer, false);

        assertEq(token.peerFor(nonEvmChain), nonEvmPeer);
    }

    function testSetPeerRevertsWhenNotIdentityManager() public {
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, agent));
        vm.prank(agent);
        token.setPeer(nonEvmChain, nonEvmPeer, false);
    }

    /* ----- Storage isolation ----- */

    function testRoutingDoesNotDisturbTheTokenLedger() public {
        vm.prank(agent);
        token.unpause();
        vm.prank(agent);
        token.mint(user1, 1000);

        uint256 balanceBefore = token.balanceOf(user1);
        uint256 supplyBefore = token.totalSupply();

        vm.startPrank(identityManager);
        token.setReceiptBridge(evmType, evmRef, trustedGateway, awayChainSelector, awayReceiptBridge);
        token.setPeer(nonEvmChain, nonEvmPeer, false);
        vm.stopPrank();

        assertEq(token.balanceOf(user1), balanceBefore);
        assertEq(token.totalSupply(), supplyBefore);
        assertEq(token.name(), "Token");
        assertEq(token.decimals(), 18);
    }

}
