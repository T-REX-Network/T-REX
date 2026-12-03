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
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
import { AccessManager } from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { UpgradeableBeacon } from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";

import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import { AccessManagerSetupLib } from "contracts/libraries/AccessManagerSetupLib.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { Version, VersionLib } from "contracts/libraries/VersionLib.sol";
import { ITREXImplementationAuthority } from "contracts/proxy/beacon/ITREXImplementationAuthority.sol";
import { TREXImplementationAuthority } from "contracts/proxy/beacon/TREXImplementationAuthority.sol";
import { SingletonProxyDeployer } from "test/unit/helpers/SingletonProxyDeployer.sol";

contract TREXImplementationAuthorityUnitTest is Test {

    TREXImplementationAuthority private authority;
    AccessManager private accessManager;

    address private versionManager = makeAddr("VersionManager");
    address private notVersionManager = makeAddr("NotVersionManager");

    // v0 implementations
    DummyTokenV0 private tokenImplV0;
    DummyTrexRegistryV0 private trexRegistryImplV0;
    DummyIrsV0 private irsImplV0;
    DummyMcV0 private mcImplV0;

    // v1 implementations
    DummyTokenV1 private tokenImplV1;
    DummyTrexRegistryV1 private trexRegistryImplV1;
    DummyIrsV1 private irsImplV1;
    DummyMcV1 private mcImplV1;

    Version private v0 = VersionLib.pack(4, 1, 0);
    Version private v1 = VersionLib.pack(5, 0, 0);

    function setUp() public {
        tokenImplV0 = new DummyTokenV0();
        trexRegistryImplV0 = new DummyTrexRegistryV0();
        irsImplV0 = new DummyIrsV0();
        mcImplV0 = new DummyMcV0();

        tokenImplV1 = new DummyTokenV1();
        trexRegistryImplV1 = new DummyTrexRegistryV1();
        irsImplV1 = new DummyIrsV1();
        mcImplV1 = new DummyMcV1();

        accessManager = new AccessManager(address(this));
        authority = SingletonProxyDeployer.deployTREXImplementationAuthority(address(accessManager), v0, _v0Impls());

        // publish / upgrade / publishAndUpgrade are gated by VERSION_MANAGER
        AccessManagerSetupLib.setupTREXImplementationAuthorityRoles(accessManager, address(authority));
        accessManager.grantRole(RolesLib.platform(RolesLib.PlatformRole.VERSION_MANAGER), versionManager, 0);
    }

    // ---------- constructor ----------

    function test_constructor_SetsAccessManagerAsOwner() public view {
        assertEq(authority.owner(), address(accessManager));
        assertEq(authority.authority(), address(accessManager));
    }

    function test_constructor_Deploys4BeaconsOwnedByRegistry() public view {
        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();

        assertTrue(bs.tokenBeacon != address(0));
        assertTrue(bs.trexRegistryBeacon != address(0));
        assertTrue(bs.irsBeacon != address(0));
        assertTrue(bs.mcBeacon != address(0));

        assertEq(UpgradeableBeacon(bs.tokenBeacon).owner(), address(authority));
        assertEq(UpgradeableBeacon(bs.trexRegistryBeacon).owner(), address(authority));
        assertEq(UpgradeableBeacon(bs.irsBeacon).owner(), address(authority));
        assertEq(UpgradeableBeacon(bs.mcBeacon).owner(), address(authority));
    }

    function test_constructor_BeaconsPointToProvidedImplementations() public view {
        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();

        assertEq(UpgradeableBeacon(bs.tokenBeacon).implementation(), address(tokenImplV0));
        assertEq(UpgradeableBeacon(bs.trexRegistryBeacon).implementation(), address(trexRegistryImplV0));
        assertEq(UpgradeableBeacon(bs.irsBeacon).implementation(), address(irsImplV0));
        assertEq(UpgradeableBeacon(bs.mcBeacon).implementation(), address(mcImplV0));
    }

    function test_constructor_SeedsCurrentVersionWithV0() public view {
        assertTrue(authority.currentVersion() == v0, "active version must be v0");
    }

    function test_constructor_ArchivesV0Implementations() public view {
        ITREXImplementationAuthority.SuiteImplementations memory archived = authority.implementationsFor(v0);

        assertEq(archived.tokenImplementation, address(tokenImplV0));
        assertEq(archived.trexRegistryImplementation, address(trexRegistryImplV0));
        assertEq(archived.irsImplementation, address(irsImplV0));
        assertEq(archived.mcImplementation, address(mcImplV0));
    }

    function test_constructor_ExposesV0AsCurrentImplementations() public view {
        ITREXImplementationAuthority.SuiteImplementations memory active = authority.implementations();

        assertEq(active.tokenImplementation, address(tokenImplV0));
        assertEq(active.trexRegistryImplementation, address(trexRegistryImplV0));
        assertEq(active.irsImplementation, address(irsImplV0));
        assertEq(active.mcImplementation, address(mcImplV0));
    }

    function test_initialize_RevertWhen_AccessManagerIsZero() public {
        bytes memory initCall = abi.encodeCall(TREXImplementationAuthority.initialize, (address(0), v0, _v0Impls()));
        address implementation = address(new TREXImplementationAuthority());
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AccessManagerNotAContract.selector, address(0)));
        new ERC1967Proxy(implementation, initCall);
    }

    function test_initialize_RevertWhen_AccessManagerHasNoCode() public {
        address eoa = makeAddr("NotAManager");
        bytes memory initCall = abi.encodeCall(TREXImplementationAuthority.initialize, (eoa, v0, _v0Impls()));
        address implementation = address(new TREXImplementationAuthority());
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AccessManagerNotAContract.selector, eoa));
        new ERC1967Proxy(implementation, initCall);
    }

    function test_initialize_RevertWhen_TokenImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v0Impls();
        impls.tokenImplementation = address(0);

        bytes memory initCall =
            abi.encodeCall(TREXImplementationAuthority.initialize, (address(accessManager), v0, impls));
        address implementation = address(new TREXImplementationAuthority());
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        new ERC1967Proxy(implementation, initCall);
    }

    function test_initialize_RevertWhen_TrexRegistryImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v0Impls();
        impls.trexRegistryImplementation = address(0);

        bytes memory initCall =
            abi.encodeCall(TREXImplementationAuthority.initialize, (address(accessManager), v0, impls));
        address implementation = address(new TREXImplementationAuthority());
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        new ERC1967Proxy(implementation, initCall);
    }

    function test_initialize_RevertWhen_IrsImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v0Impls();
        impls.irsImplementation = address(0);

        bytes memory initCall =
            abi.encodeCall(TREXImplementationAuthority.initialize, (address(accessManager), v0, impls));
        address implementation = address(new TREXImplementationAuthority());
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        new ERC1967Proxy(implementation, initCall);
    }

    function test_initialize_RevertWhen_McImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v0Impls();
        impls.mcImplementation = address(0);

        bytes memory initCall =
            abi.encodeCall(TREXImplementationAuthority.initialize, (address(accessManager), v0, impls));
        address implementation = address(new TREXImplementationAuthority());
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        new ERC1967Proxy(implementation, initCall);
    }

    // ---------- publishAndUpgrade happy path ----------

    function test_publishAndUpgrade_VersionManagerCanPublishNewVersion() public {
        ITREXImplementationAuthority.SuiteBeacons memory beforeUpgrade = authority.beacons();

        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteBeacons memory afterUpgrade = authority.beacons();

        // beacons must NOT change
        assertEq(beforeUpgrade.tokenBeacon, afterUpgrade.tokenBeacon);
        assertEq(beforeUpgrade.trexRegistryBeacon, afterUpgrade.trexRegistryBeacon);
        assertEq(beforeUpgrade.irsBeacon, afterUpgrade.irsBeacon);
        assertEq(beforeUpgrade.mcBeacon, afterUpgrade.mcBeacon);

        // implementations must switch to v1
        assertEq(UpgradeableBeacon(afterUpgrade.tokenBeacon).implementation(), address(tokenImplV1));
        assertEq(UpgradeableBeacon(afterUpgrade.trexRegistryBeacon).implementation(), address(trexRegistryImplV1));
        assertEq(UpgradeableBeacon(afterUpgrade.irsBeacon).implementation(), address(irsImplV1));
        assertEq(UpgradeableBeacon(afterUpgrade.mcBeacon).implementation(), address(mcImplV1));
    }

    function test_publishAndUpgrade_ArchivesV1Implementations() public {
        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteImplementations memory archived = authority.implementationsFor(v1);

        assertEq(archived.tokenImplementation, address(tokenImplV1));
        assertEq(archived.trexRegistryImplementation, address(trexRegistryImplV1));
        assertEq(archived.irsImplementation, address(irsImplV1));
        assertEq(archived.mcImplementation, address(mcImplV1));
    }

    function test_publishAndUpgrade_KeepsV0ArchiveIntact() public {
        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteImplementations memory archivedV0 = authority.implementationsFor(v0);

        assertEq(archivedV0.tokenImplementation, address(tokenImplV0));
        assertEq(archivedV0.trexRegistryImplementation, address(trexRegistryImplV0));
        assertEq(archivedV0.irsImplementation, address(irsImplV0));
        assertEq(archivedV0.mcImplementation, address(mcImplV0));
    }

    // ---------- publishAndUpgrade reverts ----------

    function test_publishAndUpgrade_RevertWhen_NotVersionManager() public {
        vm.prank(notVersionManager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, notVersionManager));
        authority.publishAndUpgrade(v1, _v1Impls());
    }

    function test_publishAndUpgrade_RevertWhen_DuplicateVersion() public {
        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.VersionAlreadyPublished.selector);
        authority.publishAndUpgrade(v0, _v1Impls());
    }

    function test_publishAndUpgrade_RevertWhen_TokenImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v1Impls();
        impls.tokenImplementation = address(0);

        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        authority.publishAndUpgrade(v1, impls);
    }

    function test_publishAndUpgrade_RevertWhen_TrexRegistryImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v1Impls();
        impls.trexRegistryImplementation = address(0);

        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        authority.publishAndUpgrade(v1, impls);
    }

    function test_publishAndUpgrade_RevertWhen_IrsImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v1Impls();
        impls.irsImplementation = address(0);

        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        authority.publishAndUpgrade(v1, impls);
    }

    function test_publishAndUpgrade_RevertWhen_McImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v1Impls();
        impls.mcImplementation = address(0);

        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        authority.publishAndUpgrade(v1, impls);
    }

    // ---------- publish (archive only) ----------

    function test_publish_DoesNotChangeBeaconImplementations() public {
        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();

        // beacons still resolve to the v0 implementations: publish must not touch any beacon
        assertEq(UpgradeableBeacon(bs.tokenBeacon).implementation(), address(tokenImplV0));
        assertEq(UpgradeableBeacon(bs.trexRegistryBeacon).implementation(), address(trexRegistryImplV0));
        assertEq(UpgradeableBeacon(bs.irsBeacon).implementation(), address(irsImplV0));
        assertEq(UpgradeableBeacon(bs.mcBeacon).implementation(), address(mcImplV0));
    }

    function test_publish_DoesNotMoveCurrentVersion() public {
        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());

        // active version stays at v0 until a separate upgrade rotates the beacons
        assertTrue(authority.currentVersion() == v0, "active version must stay at v0");
    }

    function test_publish_ArchivesImplementations() public {
        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteImplementations memory archived = authority.implementationsFor(v1);
        assertEq(archived.tokenImplementation, address(tokenImplV1));
        assertEq(archived.mcImplementation, address(mcImplV1));
    }

    function test_publish_EmitsVersionPublished() public {
        vm.expectEmit(true, true, true, true);
        emit EventsLib.VersionPublished(v1, _v1Impls());

        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());
    }

    function test_publish_RevertWhen_NotVersionManager() public {
        vm.prank(notVersionManager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, notVersionManager));
        authority.publish(v1, _v1Impls());
    }

    function test_publish_RevertWhen_DuplicateVersion() public {
        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.VersionAlreadyPublished.selector);
        authority.publish(v0, _v1Impls());
    }

    function test_publish_RevertWhen_McImplementationIsZero() public {
        ITREXImplementationAuthority.SuiteImplementations memory impls = _v1Impls();
        impls.mcImplementation = address(0);

        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.EmptyImplementations.selector);
        authority.publish(v1, impls);
    }

    // ---------- upgrade (rotate beacons to a published version) ----------

    function test_upgrade_RotatesBeaconsToPublishedVersion() public {
        vm.startPrank(versionManager);
        authority.publish(v1, _v1Impls());
        authority.upgrade(v1);
        vm.stopPrank();

        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();
        assertEq(UpgradeableBeacon(bs.tokenBeacon).implementation(), address(tokenImplV1));
        assertEq(UpgradeableBeacon(bs.trexRegistryBeacon).implementation(), address(trexRegistryImplV1));
        assertEq(UpgradeableBeacon(bs.irsBeacon).implementation(), address(irsImplV1));
        assertEq(UpgradeableBeacon(bs.mcBeacon).implementation(), address(mcImplV1));
    }

    function test_upgrade_UpdatesCurrentVersion() public {
        vm.startPrank(versionManager);
        authority.publish(v1, _v1Impls());
        authority.upgrade(v1);
        vm.stopPrank();

        assertTrue(authority.currentVersion() == v1, "active version must be v1");
    }

    function test_upgrade_EmitsSuiteUpgraded() public {
        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());

        vm.expectEmit(true, true, true, true);
        emit EventsLib.SuiteUpgraded(v1, _v1Impls());

        vm.prank(versionManager);
        authority.upgrade(v1);
    }

    function test_upgrade_RevertWhen_RollingBackToAnEarlierVersion() public {
        vm.startPrank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        // v0 is still published, but the beacons only ever move forward
        vm.expectRevert(ErrorsLib.VersionNotNewer.selector);
        authority.upgrade(v0);
        vm.stopPrank();
    }

    function test_upgrade_RevertWhen_TargetingTheActiveVersion() public {
        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.VersionNotNewer.selector);
        authority.upgrade(v0);
    }

    function test_upgrade_LeavesBeaconsUntouchedWhen_NotNewer() public {
        vm.startPrank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());
        vm.expectRevert(ErrorsLib.VersionNotNewer.selector);
        authority.upgrade(v0);
        vm.stopPrank();

        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();
        assertEq(UpgradeableBeacon(bs.tokenBeacon).implementation(), address(tokenImplV1));
        assertTrue(authority.currentVersion() == v1, "active version must stay at v1");
    }

    function test_upgrade_RevertWhen_UnknownVersion() public {
        vm.prank(versionManager);
        vm.expectRevert(ErrorsLib.UnknownVersion.selector);
        authority.upgrade(v1);
    }

    function test_upgrade_RevertWhen_NotVersionManager() public {
        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());

        vm.prank(notVersionManager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, notVersionManager));
        authority.upgrade(v1);
    }

    // ---------- publishAndUpgrade wrapper ----------

    function test_publishAndUpgrade_UpdatesCurrentVersion() public {
        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        assertTrue(authority.currentVersion() == v1, "active version must be v1");
    }

    function test_publishAndUpgrade_EmitsVersionPublishedThenSuiteUpgraded() public {
        vm.expectEmit(true, true, true, true);
        emit EventsLib.VersionPublished(v1, _v1Impls());
        vm.expectEmit(true, true, true, true);
        emit EventsLib.SuiteUpgraded(v1, _v1Impls());

        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());
    }

    // ---------- read API ----------

    function test_implementations_FollowsTheActiveVersion() public {
        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteImplementations memory active = authority.implementations();

        assertEq(active.tokenImplementation, address(tokenImplV1));
        assertEq(active.trexRegistryImplementation, address(trexRegistryImplV1));
        assertEq(active.irsImplementation, address(irsImplV1));
        assertEq(active.mcImplementation, address(mcImplV1));
    }

    function test_implementations_IgnoresAPublishedButNotUpgradedVersion() public {
        vm.prank(versionManager);
        authority.publish(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteImplementations memory active = authority.implementations();

        assertEq(active.tokenImplementation, address(tokenImplV0));
        assertEq(active.trexRegistryImplementation, address(trexRegistryImplV0));
        assertEq(active.irsImplementation, address(irsImplV0));
        assertEq(active.mcImplementation, address(mcImplV0));
    }

    function test_implementationsFor_RevertWhen_UnknownVersion() public {
        vm.expectRevert(ErrorsLib.UnknownVersion.selector);
        authority.implementationsFor(v1);
    }

    function test_beacons_StableAcrossVersions() public {
        ITREXImplementationAuthority.SuiteBeacons memory beforeUpgrade = authority.beacons();

        vm.prank(versionManager);
        authority.publishAndUpgrade(v1, _v1Impls());

        ITREXImplementationAuthority.SuiteBeacons memory afterUpgrade = authority.beacons();

        assertEq(beforeUpgrade.tokenBeacon, afterUpgrade.tokenBeacon);
        assertEq(beforeUpgrade.trexRegistryBeacon, afterUpgrade.trexRegistryBeacon);
        assertEq(beforeUpgrade.irsBeacon, afterUpgrade.irsBeacon);
        assertEq(beforeUpgrade.mcBeacon, afterUpgrade.mcBeacon);
    }

    // ---------- beacon-level access control ----------

    function test_beacon_EOACannotCallUpgradeToDirectly() public {
        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();

        vm.prank(versionManager);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, versionManager));
        UpgradeableBeacon(bs.tokenBeacon).upgradeTo(address(tokenImplV1));
    }

    function test_beacon_NonManagerEOACannotCallUpgradeToDirectly() public {
        ITREXImplementationAuthority.SuiteBeacons memory bs = authority.beacons();

        vm.prank(notVersionManager);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, notVersionManager));
        UpgradeableBeacon(bs.tokenBeacon).upgradeTo(address(tokenImplV1));
    }

    // ---------- helpers ----------

    function _v0Impls() private view returns (ITREXImplementationAuthority.SuiteImplementations memory) {
        return ITREXImplementationAuthority.SuiteImplementations({
            tokenImplementation: address(tokenImplV0),
            trexRegistryImplementation: address(trexRegistryImplV0),
            irsImplementation: address(irsImplV0),
            mcImplementation: address(mcImplV0),
            accessManagerImplementation: address(mcImplV0)
        });
    }

    function _v1Impls() private view returns (ITREXImplementationAuthority.SuiteImplementations memory) {
        return ITREXImplementationAuthority.SuiteImplementations({
            tokenImplementation: address(tokenImplV1),
            trexRegistryImplementation: address(trexRegistryImplV1),
            irsImplementation: address(irsImplV1),
            mcImplementation: address(mcImplV1),
            accessManagerImplementation: address(mcImplV1)
        });
    }

}

// ---------- dummy implementations ----------
// Each dummy is a distinct contract so its address differs and so that
// UpgradeableBeacon._setImplementation's `code.length > 0` invariant holds.

contract DummyTokenV0 {

    function marker() external pure returns (string memory) {
        return "token-v0";
    }

}

contract DummyTokenV1 {

    function marker() external pure returns (string memory) {
        return "token-v1";
    }

}

contract DummyTrexRegistryV0 {

    function marker() external pure returns (string memory) {
        return "trex-registry-v0";
    }

}

contract DummyTrexRegistryV1 {

    function marker() external pure returns (string memory) {
        return "trex-registry-v1";
    }

}

contract DummyIrsV0 {

    function marker() external pure returns (string memory) {
        return "irs-v0";
    }

}

contract DummyIrsV1 {

    function marker() external pure returns (string memory) {
        return "irs-v1";
    }

}

contract DummyMcV0 {

    function marker() external pure returns (string memory) {
        return "mc-v0";
    }

}

contract DummyMcV1 {

    function marker() external pure returns (string memory) {
        return "mc-v1";
    }

}
