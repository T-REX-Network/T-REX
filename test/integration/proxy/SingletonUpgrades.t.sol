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

import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IAccessManager } from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import { ERC1967Utils } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";
import { UpgradeableBeacon } from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";
import { Initializable } from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import { UUPSUpgradeable } from "@openzeppelin/contracts/proxy/utils/UUPSUpgradeable.sol";

import { TREXFactory } from "contracts/factory/TREXFactory.sol";
import { TrustedGatewayRegistry } from "contracts/interop/TrustedGatewayRegistry.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { Version, VersionLib } from "contracts/libraries/VersionLib.sol";
import {
    ITREXImplementationAuthority,
    TREXImplementationAuthority
} from "contracts/proxy/beacon/TREXImplementationAuthority.sol";
import { Token } from "contracts/token/Token.sol";

import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

/// @notice The factory, the implementation authority and the gateway registry sit behind ERC-1967 proxies.
///         These tests pin what an upgrade must keep: the addresses tokens and suites rely on, the beacons, the
///         state and the authority.
contract SingletonUpgradesTest is TREXSuiteTest {

    // ============ initialization ============

    function test_initialize_RevertWhen_CalledOnTheFactoryImplementation() public {
        TREXFactory implementation = new TREXFactory();

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        implementation.initialize(
            address(trexImplementationAuthority),
            address(idFactory),
            address(trustedGatewayRegistry),
            address(accessManager)
        );
    }

    function test_initialize_RevertWhen_CalledOnTheImplementationAuthorityImplementation() public {
        TREXImplementationAuthority implementation = new TREXImplementationAuthority();
        ITREXImplementationAuthority.SuiteImplementations memory implementations = _suiteImplementations();

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        implementation.initialize(address(accessManager), VersionLib.pack(5, 0, 0), implementations);
    }

    function test_initialize_RevertWhen_CalledOnTheGatewayRegistryImplementation() public {
        TrustedGatewayRegistry implementation = new TrustedGatewayRegistry();

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        implementation.initialize(address(accessManager));
    }

    function test_initialize_RevertWhen_TheFactoryProxyIsInitializedTwice() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        trexFactory.initialize(alice, alice, alice, address(accessManager));
    }

    function test_initialize_RevertWhen_TheImplementationAuthorityProxyIsInitializedTwice() public {
        ITREXImplementationAuthority.SuiteImplementations memory implementations = _suiteImplementations();

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        trexImplementationAuthority.initialize(address(accessManager), VersionLib.pack(9, 0, 0), implementations);
    }

    function test_initialize_RevertWhen_TheGatewayRegistryProxyIsInitializedTwice() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        trustedGatewayRegistry.initialize(address(accessManager));
    }

    /// @notice The beacons are created during the proxy's initialization, so they name the proxy as owner and
    ///         the authority can still rotate them after its implementation changes.
    function test_initialize_TheBeaconsAreOwnedByTheImplementationAuthorityProxy() public view {
        ITREXImplementationAuthority.SuiteBeacons memory beacons = trexImplementationAuthority.beacons();
        address authorityProxy = address(trexImplementationAuthority);

        assertEq(UpgradeableBeacon(beacons.tokenBeacon).owner(), authorityProxy);
        assertEq(UpgradeableBeacon(beacons.trexRegistryBeacon).owner(), authorityProxy);
        assertEq(UpgradeableBeacon(beacons.irsBeacon).owner(), authorityProxy);
        assertEq(UpgradeableBeacon(beacons.mcBeacon).owner(), authorityProxy);
        assertEq(UpgradeableBeacon(beacons.accessManagerBeacon).owner(), authorityProxy);
    }

    // ============ authorization ============

    /// @notice The upgrade is a code change, so the setup maps it to the role that publishes versions. Unmapped,
    ///         it would resolve to `ADMIN_ROLE` and wait only for the admin's execution delay.
    function test_setupRoles_MapsTheFactoryUpgradeToTheVersionManager() public view {
        uint64 upgradeRole =
            accessManager.getTargetFunctionRole(address(trexFactory), UUPSUpgradeable.upgradeToAndCall.selector);
        assertEq(upgradeRole, _versionManager());
    }

    function test_setupRoles_MapsTheImplementationAuthorityUpgradeToTheVersionManager() public view {
        uint64 upgradeRole = accessManager.getTargetFunctionRole(
            address(trexImplementationAuthority), UUPSUpgradeable.upgradeToAndCall.selector
        );
        assertEq(upgradeRole, _versionManager());
    }

    function test_setupRoles_MapsTheGatewayRegistryUpgradeToTheVersionManager() public view {
        uint64 upgradeRole = accessManager.getTargetFunctionRole(
            address(trustedGatewayRegistry), UUPSUpgradeable.upgradeToAndCall.selector
        );
        assertEq(upgradeRole, _versionManager());
    }

    /// @notice In production the version manager sits behind an execution delay: the upgrade is scheduled on the
    ///         AccessManager and runs only once the delay has passed.
    function test_upgradeToAndCall_RunsOnlyAfterTheVersionManagerDelayWhenScheduled() public {
        address delayedVersionManager = makeAddr("delayedVersionManager");
        uint32 twoDays = 2 days;
        accessManager.grantRole(_versionManager(), delayedVersionManager, twoDays);
        address authorityProxy = address(trexImplementationAuthority);
        address newImplementation = address(new TREXImplementationAuthority());
        bytes memory upgradeCall = abi.encodeCall(UUPSUpgradeable.upgradeToAndCall, (newImplementation, ""));
        bytes32 operationId = accessManager.hashOperation(delayedVersionManager, authorityProxy, upgradeCall);

        vm.prank(delayedVersionManager);
        accessManager.schedule(authorityProxy, upgradeCall, 0);

        vm.prank(delayedVersionManager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManager.AccessManagerNotReady.selector, operationId));
        accessManager.execute(authorityProxy, upgradeCall);

        vm.warp(block.timestamp + twoDays);
        vm.prank(delayedVersionManager);
        accessManager.execute(authorityProxy, upgradeCall);

        assertEq(_implementationOf(authorityProxy), newImplementation, "implementation swapped after the delay");
    }

    /// @notice A beacon implementation has no `proxiableUUID`, so it cannot be installed under a UUPS proxy.
    function test_upgradeToAndCall_RevertWhen_TheNewImplementationIsNotUUPS() public {
        address beaconImplementation = address(tokenImplementation);

        vm.expectRevert(
            abi.encodeWithSelector(ERC1967Utils.ERC1967InvalidImplementation.selector, beaconImplementation)
        );
        trexFactory.upgradeToAndCall(beaconImplementation, "");
    }

    /// @notice An implementation has no authority, so its restricted functions answer no to everyone.
    function test_restrictedFunctions_RevertWhen_CalledOnTheImplementations() public {
        TREXFactory factoryImplementation = new TREXFactory();
        TREXImplementationAuthority authorityImplementation = new TREXImplementationAuthority();
        TrustedGatewayRegistry registryImplementation = new TrustedGatewayRegistry();
        bytes memory unauthorized =
            abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, address(this));

        vm.expectRevert(unauthorized);
        factoryImplementation.setIdFactory(address(idFactory));

        vm.expectRevert(unauthorized);
        authorityImplementation.upgrade(VersionLib.pack(9, 0, 0));

        vm.expectRevert(unauthorized);
        registryImplementation.setTrustedGateway(alice, true);
    }

    /// @notice Only the current authority may move a contract to another one, and an implementation has none.
    function test_setAuthority_RevertWhen_CalledOnTheImplementations() public {
        TREXFactory factoryImplementation = new TREXFactory();
        TREXImplementationAuthority authorityImplementation = new TREXImplementationAuthority();
        TrustedGatewayRegistry registryImplementation = new TrustedGatewayRegistry();
        bytes memory unauthorized =
            abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, address(this));

        vm.expectRevert(unauthorized);
        factoryImplementation.setAuthority(address(accessManager));

        vm.expectRevert(unauthorized);
        authorityImplementation.setAuthority(address(accessManager));

        vm.expectRevert(unauthorized);
        registryImplementation.setAuthority(address(accessManager));
    }

    function test_upgradeToAndCall_RevertWhen_TheCallerHasNoRoleOnTheFactory() public {
        address newImplementation = address(new TREXFactory());

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        trexFactory.upgradeToAndCall(newImplementation, "");
    }

    function test_upgradeToAndCall_RevertWhen_TheCallerHasNoRoleOnTheImplementationAuthority() public {
        address newImplementation = address(new TREXImplementationAuthority());

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        trexImplementationAuthority.upgradeToAndCall(newImplementation, "");
    }

    function test_upgradeToAndCall_RevertWhen_TheCallerHasNoRoleOnTheGatewayRegistry() public {
        address newImplementation = address(new TrustedGatewayRegistry());

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        trustedGatewayRegistry.upgradeToAndCall(newImplementation, "");
    }

    /// @notice None of the three reads its caller from a calldata tail, so appending the address of a version
    ///         manager must not pass the upgrade check for it.
    function test_upgradeToAndCall_RevertWhen_TheCallerAppendsTheAdminAddressToCalldata() public {
        address newImplementation = address(new TREXFactory());
        bytes memory upgradeCall = abi.encodeCall(UUPSUpgradeable.upgradeToAndCall, (newImplementation, ""));
        bytes memory upgradeCallWithAdminTail = abi.encodePacked(upgradeCall, address(this));

        vm.prank(alice);
        (bool success, bytes memory revertData) = address(trexFactory).call(upgradeCallWithAdminTail);

        assertFalse(success);
        assertEq(revertData, abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
    }

    // ============ state across an upgrade ============

    function test_upgradeToAndCall_TheFactoryKeepsItsStateAndPredictedAddresses() public {
        string memory nextSalt = "after-upgrade";
        address predictedTokenBefore = _predictSuiteAddress(nextSalt, "Token");
        address predictedRegistryBefore = _predictSuiteAddress(nextSalt, "REGISTRY");
        address deployedTokenBefore = trexFactory.getToken("salt");
        address newImplementation = address(new TREXFactory());

        trexFactory.upgradeToAndCall(newImplementation, "");

        assertEq(_implementationOf(address(trexFactory)), newImplementation, "implementation swapped");
        assertEq(trexFactory.getImplementationAuthority(), address(trexImplementationAuthority), "authority kept");
        assertEq(trexFactory.getIdFactory(), address(idFactory), "identity factory kept");
        assertEq(trexFactory.getTrustedGatewayRegistry(), address(trustedGatewayRegistry), "gateway registry kept");
        assertEq(trexFactory.getToken("salt"), deployedTokenBefore, "deployed token kept");
        assertEq(trexFactory.tokenDeployed("salt"), deployedTokenBefore, "deployed token mapping kept");
        assertEq(trexFactory.authority(), address(accessManager), "access manager kept");
        assertEq(_predictSuiteAddress(nextSalt, "Token"), predictedTokenBefore, "predicted token kept");
        assertEq(_predictSuiteAddress(nextSalt, "REGISTRY"), predictedRegistryBefore, "predicted registry kept");
    }

    /// @notice A suite predicted before the upgrade lands at that address when deployed after it.
    function test_upgradeToAndCall_TheFactoryStillDeploysASuiteAtThePredictedAddress() public {
        string memory nextSalt = "after-upgrade";
        address predictedToken = _predictSuiteAddress(nextSalt, "Token");
        address newImplementation = address(new TREXFactory());
        trexFactory.upgradeToAndCall(newImplementation, "");

        Token deployedToken = _deployToken(nextSalt, "After Upgrade", "AFT");

        assertEq(address(deployedToken), predictedToken, "token at the predicted address");
        assertEq(trexFactory.getToken(nextSalt), predictedToken, "token recorded");
        assertEq(deployedToken.trustedGatewayRegistry(), address(trustedGatewayRegistry), "gateway registry wired");
    }

    function test_upgradeToAndCall_TheImplementationAuthorityKeepsItsBeaconsAndVersions() public {
        ITREXImplementationAuthority.SuiteBeacons memory beaconsBefore = trexImplementationAuthority.beacons();
        Version versionBefore = trexImplementationAuthority.currentVersion();
        ITREXImplementationAuthority.SuiteImplementations memory implementationsBefore =
            trexImplementationAuthority.implementations();
        address newImplementation = address(new TREXImplementationAuthority());

        trexImplementationAuthority.upgradeToAndCall(newImplementation, "");

        ITREXImplementationAuthority.SuiteBeacons memory beaconsAfter = trexImplementationAuthority.beacons();
        assertEq(_implementationOf(address(trexImplementationAuthority)), newImplementation, "implementation swapped");
        assertEq(beaconsAfter.tokenBeacon, beaconsBefore.tokenBeacon, "token beacon kept");
        assertEq(beaconsAfter.trexRegistryBeacon, beaconsBefore.trexRegistryBeacon, "registry beacon kept");
        assertEq(beaconsAfter.irsBeacon, beaconsBefore.irsBeacon, "storage beacon kept");
        assertEq(beaconsAfter.mcBeacon, beaconsBefore.mcBeacon, "compliance beacon kept");
        assertEq(beaconsAfter.accessManagerBeacon, beaconsBefore.accessManagerBeacon, "manager beacon kept");
        assertTrue(trexImplementationAuthority.currentVersion() == versionBefore, "version kept");
        assertEq(
            trexImplementationAuthority.implementations().tokenImplementation,
            implementationsBefore.tokenImplementation,
            "published implementations kept"
        );
        assertEq(trexImplementationAuthority.authority(), address(accessManager), "access manager kept");
    }

    /// @notice After its own upgrade the authority still owns the beacons, so a suite upgrade still reaches
    ///         every token.
    function test_upgradeToAndCall_TheImplementationAuthorityStillUpgradesTheSuite() public {
        address newImplementation = address(new TREXImplementationAuthority());
        trexImplementationAuthority.upgradeToAndCall(newImplementation, "");
        Version nextVersion = VersionLib.pack(5, 0, 1);
        ITREXImplementationAuthority.SuiteImplementations memory nextImplementations = _suiteImplementations();
        nextImplementations.tokenImplementation = address(new Token());

        vm.prank(deployer);
        trexImplementationAuthority.publishAndUpgrade(nextVersion, nextImplementations);

        address tokenBeacon = trexImplementationAuthority.beacons().tokenBeacon;
        assertEq(UpgradeableBeacon(tokenBeacon).implementation(), nextImplementations.tokenImplementation);
        assertTrue(trexImplementationAuthority.currentVersion() == nextVersion, "version moved");
    }

    function test_upgradeToAndCall_TheGatewayRegistryKeepsItsTrustedSet() public {
        address gateway = makeAddr("gateway");
        trustedGatewayRegistry.setTrustedGateway(gateway, true);
        address newImplementation = address(new TrustedGatewayRegistry());

        trustedGatewayRegistry.upgradeToAndCall(newImplementation, "");

        assertEq(_implementationOf(address(trustedGatewayRegistry)), newImplementation, "implementation swapped");
        assertTrue(trustedGatewayRegistry.isTrusted(gateway), "trusted gateway kept");
        assertEq(trustedGatewayRegistry.authority(), address(accessManager), "access manager kept");
    }

    // ============ helpers ============

    function _versionManager() internal pure returns (uint64) {
        return RolesLib.platform(RolesLib.PlatformRole.VERSION_MANAGER);
    }

    function _implementationOf(address proxy) internal view returns (address) {
        return address(uint160(uint256(vm.load(proxy, ERC1967Utils.IMPLEMENTATION_SLOT))));
    }

}
