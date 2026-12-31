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
import { BeaconProxy } from "@openzeppelin/contracts/proxy/beacon/BeaconProxy.sol";
import { UpgradeableBeacon } from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";
import { Initializable } from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import { IERC165 } from "@openzeppelin/contracts/utils/introspection/IERC165.sol";

import {
    IERC3643Compliance,
    IModularCompliance,
    IModule,
    ModularCompliance
} from "contracts/compliance/modular/ModularCompliance.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { WalletKeyLib } from "contracts/libraries/WalletKeyLib.sol";
import { Token } from "contracts/token/Token.sol";
import { IERC173 } from "contracts/vendor/IERC173.sol";

import { RecordingModule, TrackerOnlyModule } from "../mocks/CapabilityModules.sol";
import { MockContract } from "../mocks/MockContract.sol";
import { ModuleNotPnP } from "../mocks/ModuleNotPnP.sol";
import { TestModule } from "../mocks/TestModule.sol";
import { IERC3643 } from "contracts/ERC-3643/IERC3643.sol";
import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

/// @dev A contract with no supply that claims a compliance for itself and reports its own registry, so it
///  decides which identity every wallet it names resolves to.
contract ComplianceClaimer {

    address public immutable creditedIdentity;

    constructor(address identity_) {
        creditedIdentity = identity_;
    }

    function claimAndCredit(IERC3643Compliance compliance, address wallet, uint256 amount) external {
        compliance.bindToken(address(this));
        compliance.created(wallet, amount);
    }

    function totalSupply() external pure returns (uint256) {
        return 0;
    }

    function identityRegistry() external view returns (address) {
        return address(this);
    }

    function identity(address) external view returns (address) {
        return creditedIdentity;
    }

}

contract ComplianceTest is TREXSuiteTest {

    uint256 internal constant ALICE_BALANCE = 1000;
    uint256 internal constant BOB_BALANCE = 500;

    ModularCompliance public compliance;
    ModularCompliance public complianceBeta;

    /// @notice Helper to deploy TestModule with proxy
    function _deployTestModuleWithProxy() internal returns (address moduleAddress) {
        TestModule moduleImplementation = new TestModule();
        bytes memory initData = abi.encodeCall(TestModule.initialize, ());
        ModuleProxy moduleProxy = new ModuleProxy(address(moduleImplementation), initData);
        moduleAddress = address(moduleProxy);
    }

    /// @notice Helper to deploy ModuleNotPnP with proxy
    function _deployModuleNotPnPWithProxy() internal returns (address moduleAddress) {
        ModuleNotPnP moduleImplementation = new ModuleNotPnP();
        bytes memory initData = abi.encodeCall(ModuleNotPnP.initialize, ());
        ModuleProxy moduleProxy = new ModuleProxy(address(moduleImplementation), initData);
        moduleAddress = address(moduleProxy);
    }

    /// @notice Helper to deploy ModularCompliance with proxy in a fresh, unbound state managed by the
    ///         test AccessManager (`deployer` holds the OWNER role).
    function _deployModularComplianceWithProxy(address implementationAuthority) internal returns (ModularCompliance) {
        return _newUnboundComplianceProxy(implementationAuthority);
    }

    function setUp() public override {
        super.setUp();

        compliance = ModularCompliance(address(token.compliance()));
        complianceBeta = _deployModularComplianceWithProxy(address(trexImplementationAuthority));

        vm.startPrank(agent);
        token.mint(alice, ALICE_BALANCE);
        token.mint(bob, BOB_BALANCE);
        vm.stopPrank();
    }

    // ============================================
    // .init Tests
    // ============================================

    /// @notice Should prevent calling init twice
    function test_init_RevertWhen_CalledTwice() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        compliance.init(address(token), deployer, new address[](0), new bytes[](0));
    }

    // ============================================
    // Constructor Tests
    // ============================================

    /// @notice Should revert when the beacon is the zero address
    function test_constructor_RevertWhen_BeaconIsZeroAddress() public {
        vm.expectRevert();
        new BeaconProxy(
            address(0),
            abi.encodeCall(ModularCompliance.init, (address(token), deployer, new address[](0), new bytes[](0)))
        );
    }

    /// @notice Should revert when initialization fails (implementation without init())
    function test_constructor_RevertWhen_InitializationFails() public {
        MockContract mockImpl = new MockContract();
        address beacon = address(new UpgradeableBeacon(address(mockImpl), address(this)));

        // the delegatecall to mockImpl.init() finds no such function, so the proxy constructor reverts
        vm.expectRevert();
        new BeaconProxy(
            beacon, abi.encodeCall(ModularCompliance.init, (address(token), deployer, new address[](0), new bytes[](0)))
        );
    }

    // ============================================
    // .bindToken Tests
    // ============================================

    /// @notice Should revert when calling as another account than the owner
    function test_bindToken_RevertWhen_CalledByNonOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        compliance.bindToken(address(token));
    }

    /// @notice Should revert when compliance is already bound and caller is not token
    function test_bindToken_RevertWhen_AlreadyBoundAndNotToken() public {
        // A circulating token cannot be bound, so retire the supply first
        vm.startPrank(agent);
        token.burn(alice, 1000);
        token.burn(bob, 500);
        vm.stopPrank();

        // Deploy new compliance and bind it to token
        ModularCompliance newCompliance = _deployModularComplianceWithProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        newCompliance.bindToken(address(token));

        // Try to bind again as another account
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        newCompliance.bindToken(address(token));
    }

    /// @notice Should set the new compliance when calling as the token
    function test_bindToken_Success_WhenCalledByToken() public {
        // Deploy a fresh token suite (without compliance bound)
        Token testToken = _deployToken("salt2", "Dino Token", "DINO");

        // Deploy a compliance and bind it
        ModularCompliance compliance1 = _deployModularComplianceWithProxy(address(trexImplementationAuthority));
        vm.prank(deployer);
        compliance1.bindToken(address(testToken));

        // Deploy new compliance (not bound yet)
        ModularCompliance newCompliance = _deployModularComplianceWithProxy(address(trexImplementationAuthority));
        // Verify new compliance is not bound yet
        assertFalse(newCompliance.isTokenBound(address(testToken)));

        // Token sets new compliance (this should bind it)
        // Event order: TokenBound (new), then the second event ComplianceAdded (token)
        vm.expectEmit(true, false, false, false, address(newCompliance));
        emit IERC3643Compliance.TokenBound(address(testToken));

        vm.expectEmit(true, false, false, false, address(testToken));
        emit IERC3643.ComplianceAdded(address(newCompliance));

        vm.prank(deployer);
        testToken.setCompliance(address(newCompliance));

        assertTrue(newCompliance.isTokenBound(address(testToken)));
    }

    /// @notice An owner granted with an execution delay schedules `bindToken` and `unbindToken` like any other
    ///         owner function: both selectors have their own row on OWNER.
    function test_bindAndUnbindToken_Success_WhenScheduledByDelayedOwner() public {
        Token testToken = _deployToken("salt2", "Dino Token", "DINO");
        address delayedOwner = makeAddr("delayedOwner");
        suiteManager.grantRole(_role(RolesLib.Role.OWNER), delayedOwner, 1 days);
        bytes memory bindCall = abi.encodeCall(IERC3643Compliance.bindToken, (address(testToken)));
        bytes memory unbindCall = abi.encodeCall(IERC3643Compliance.unbindToken, (address(testToken)));

        uint256 start = block.timestamp;
        vm.prank(delayedOwner);
        suiteManager.schedule(address(complianceBeta), bindCall, 0);
        vm.warp(start + 1 days);
        vm.prank(delayedOwner);
        complianceBeta.bindToken(address(testToken));
        assertTrue(complianceBeta.isTokenBound(address(testToken)));

        vm.prank(delayedOwner);
        suiteManager.schedule(address(complianceBeta), unbindCall, 0);
        vm.warp(start + 2 days);
        vm.prank(delayedOwner);
        complianceBeta.unbindToken(address(testToken));
        assertFalse(complianceBeta.isTokenBound(address(testToken)));
    }

    /// @notice A contract the compliance's AccessManager does not govern cannot claim an unbound compliance
    ///  and write a position for an identity of its choice.
    function test_bindToken_RevertWhen_UngovernedContractClaimsUnboundCompliance() public {
        ModularCompliance unboundCompliance = _deployModularComplianceWithProxy(address(trexImplementationAuthority));
        ComplianceClaimer claimer = new ComplianceClaimer(address(aliceIdentity));

        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, address(claimer)));
        claimer.claimAndCredit(unboundCompliance, alice, 1e24);

        assertEq(unboundCompliance.getTokenBound(), address(0));
        assertEq(unboundCompliance.positionOf(address(aliceIdentity)), 0);
    }

    /// @notice The owner cannot bind a fresh token over a bound token that has supply, which would leave every
    ///  hook of the circulating token reverting.
    function test_bindToken_RevertWhen_DisplacingACirculatingToken() public {
        Token freshToken = _deployToken("salt2", "Dino Token", "DINO");

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.TokenCirculating.selector);
        compliance.bindToken(address(freshToken));

        assertEq(compliance.getTokenBound(), address(token));
    }

    /// @notice Should revert when token address is zero
    function test_bindToken_RevertWhen_TokenAddressIsZero() public {
        ModularCompliance newCompliance = _deployModularComplianceWithProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        newCompliance.bindToken(address(0));
    }

    // ============================================
    // .unbindToken Tests
    // ============================================

    /// @notice Should revert when calling as another account
    function test_unbindToken_RevertWhen_CalledByNonOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        compliance.unbindToken(address(token));
    }

    /// @notice The owner cannot detach a token that has supply: nothing could bind it back.
    function test_unbindToken_RevertWhen_TokenIsCirculating() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.TokenCirculating.selector);
        compliance.unbindToken(address(token));

        assertEq(compliance.getTokenBound(), address(token));
    }

    /// @notice Should revert when token is zero address
    function test_unbindToken_RevertWhen_TokenIsZeroAddress() public {
        ModularCompliance newCompliance = _deployModularComplianceWithProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        newCompliance.unbindToken(address(0));
    }

    /// @notice Should revert when token is not bound
    function test_unbindToken_RevertWhen_TokenNotBound() public {
        ModularCompliance newCompliance = _deployModularComplianceWithProxy(address(trexImplementationAuthority));

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.TokenNotBound.selector);
        newCompliance.unbindToken(address(token));
    }

    /// @notice Should bind the new compliance to the token when called as token
    function test_unbindToken_Success_WhenCalledByToken() public {
        // A token with supply keeps its compliance, so the swap is only possible once nothing circulates.
        vm.startPrank(agent);
        token.burn(alice, token.balanceOf(alice));
        token.burn(bob, token.balanceOf(bob));
        vm.stopPrank();

        // Set new compliance (this triggers unbind on old compliance)
        // Event order: TokenUnbound (old) -> TokenBound (new) -> ComplianceAdded (token)
        vm.expectEmit(true, false, false, false, address(compliance));
        emit IERC3643Compliance.TokenUnbound(address(token));

        vm.expectEmit(true, false, false, false, address(complianceBeta));
        emit IERC3643Compliance.TokenBound(address(token));

        vm.expectEmit(true, false, false, false, address(token));
        emit IERC3643.ComplianceAdded(address(complianceBeta));

        vm.prank(deployer);
        token.setCompliance(address(complianceBeta));

        assertEq(complianceBeta.getTokenBound(), address(token));
        assertFalse(compliance.isTokenBound(address(token)));
    }

    // ============================================
    // .addModule Tests
    // ============================================

    /// @notice Should revert when not calling as the owner
    function test_addModule_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        compliance.addModule(address(0));
    }

    /// @notice Should revert when module address is zero
    function test_addModule_RevertWhen_ModuleAddressIsZero() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        compliance.addModule(address(0));
    }

    /// @notice Should revert when module address is already bound
    function test_addModule_RevertWhen_ModuleAlreadyBound() public {
        address moduleAddress = _deployTestModuleWithProxy();
        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ModuleAlreadyBound.selector);
        compliance.addModule(moduleAddress);
    }

    /// @notice Should revert when module is not plug & play and compliance is not suitable
    function test_addModule_RevertWhen_ModuleNotPnPAndNotSuitable() public {
        address moduleAddress = _deployModuleNotPnPWithProxy();

        vm.prank(deployer);
        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.ComplianceNotSuitableForBindingToModule.selector, moduleAddress)
        );
        compliance.addModule(moduleAddress);
    }

    /// @notice Should bind when module is not plug & play but compliance is suitable
    function test_addModule_Success_WhenModuleNotPnPAndSuitable() public {
        // Burn tokens to make compliance suitable
        vm.prank(agent);
        token.burn(alice, 1000);
        vm.prank(agent);
        token.burn(bob, 500);

        address moduleAddress = _deployModuleNotPnPWithProxy();
        ModuleNotPnP module = ModuleNotPnP(moduleAddress);

        // Set module as ready for this compliance
        vm.prank(deployer);
        module.setModuleReady(address(compliance), true);

        vm.expectEmit(true, false, false, false, address(compliance));
        emit EventsLib.ModuleAdded(moduleAddress);
        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        address[] memory modules = compliance.getModules();
        assertEq(modules.length, 1);
        assertEq(modules[0], moduleAddress);
    }

    /// @notice Should add the module when module is plug & play
    function test_addModule_Success_WhenModuleIsPlugAndPlay() public {
        address moduleAddress = _deployTestModuleWithProxy();

        vm.expectEmit(true, false, false, false, address(compliance));
        emit EventsLib.ModuleAdded(moduleAddress);
        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        address[] memory modules = compliance.getModules();
        assertEq(modules.length, 1);
        assertEq(modules[0], moduleAddress);
    }

    /// @notice Should revert when attempting to bind a 25th module
    function test_addModule_RevertWhen_MaxModulesReached() public {
        // Add 24 modules (max is 25, so 24 + 1 more = 25)
        for (uint256 i = 0; i < 24; i++) {
            address moduleAddress = _deployTestModuleWithProxy();
            vm.prank(deployer);
            compliance.addModule(moduleAddress);
        }

        // Add 25th module
        address module25 = _deployTestModuleWithProxy();
        vm.prank(deployer);
        compliance.addModule(module25);

        // Try to add 26th module (should revert)
        address module26 = _deployTestModuleWithProxy();
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxModulesReached.selector, 25));
        compliance.addModule(module26);
    }

    // ============================================
    // .removeModule Tests
    // ============================================

    /// @notice Should revert when not calling as owner
    function test_removeModule_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        compliance.removeModule(address(0));
    }

    /// @notice Should revert when module address is zero
    function test_removeModule_RevertWhen_ModuleAddressIsZero() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        compliance.removeModule(address(0));
    }

    /// @notice Should revert when module address is not bound
    function test_removeModule_RevertWhen_ModuleNotBound() public {
        address moduleAddress = _deployTestModuleWithProxy();

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ModuleNotBound.selector);
        compliance.removeModule(moduleAddress);
    }

    /// @notice Should remove the module when module is bound
    function test_removeModule_Success_WhenModuleBound() public {
        address moduleA = _deployTestModuleWithProxy();
        address moduleB = _deployTestModuleWithProxy();

        vm.prank(deployer);
        compliance.addModule(moduleA);
        vm.prank(deployer);
        compliance.addModule(moduleB);

        vm.expectEmit(true, false, false, false, address(compliance));
        emit EventsLib.ModuleRemoved(moduleB);
        vm.prank(deployer);
        compliance.removeModule(moduleB);

        assertFalse(compliance.isModuleBound(moduleB));
    }

    // ============================================
    // .transferred Tests
    // ============================================

    /// @notice Should revert when not calling as a bound token
    function test_transferred_RevertWhen_NotBoundToken() public {
        vm.prank(another);
        vm.expectRevert(ErrorsLib.AddressNotATokenBoundToComplianceContract.selector);
        compliance.transferred(address(0), address(0), 0);
    }

    /// @notice Should revert when from address is null
    function test_transferred_RevertWhen_FromAddressIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();

        vm.prank(address(testToken));
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        compliance.transferred(address(0), bob, 10);
    }

    /// @notice Should revert when to address is null
    function test_transferred_RevertWhen_ToAddressIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();

        vm.prank(address(testToken));
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        compliance.transferred(alice, address(0), 10);
    }

    /// @notice Should accept a zero amount, which a token reports for a zero-value movement
    function test_transferred_Succeeds_WhenAmountIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();
        RecordingModule tracker = _bindATracker();

        vm.prank(address(testToken));
        compliance.transferred(alice, bob, 0);

        assertEq(tracker.transferActionCalls(), 1, "the tracker is told about the zero-value transfer");
        assertEq(tracker.lastAmount(), 0);
        _assertPositions(ALICE_BALANCE, BOB_BALANCE);
    }

    /// @notice Should move the positions and tell every tracker when amount is greater than zero
    function test_transferred_Success_WhenAmountGreaterThanZero() public {
        Token testToken = _setupComplianceBoundToWallet();
        RecordingModule tracker = _bindATracker();
        uint256 amount = 10;

        vm.prank(address(testToken));
        compliance.transferred(alice, bob, amount);

        assertEq(tracker.transferActionCalls(), 1, "the tracker is told once");
        assertEq(tracker.totalHookCalls(), 1, "and only about a transfer");
        assertEq(tracker.lastAmount(), amount);
        _assertPositions(ALICE_BALANCE - amount, BOB_BALANCE + amount);
    }

    // ============================================
    // .created Tests
    // ============================================

    /// @notice Should revert when not calling as a bound token
    function test_created_RevertWhen_NotBoundToken() public {
        vm.prank(another);
        vm.expectRevert(ErrorsLib.AddressNotATokenBoundToComplianceContract.selector);
        compliance.created(address(0), 0);
    }

    /// @notice Should revert when to address is null
    function test_created_RevertWhen_ToAddressIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();

        vm.prank(address(testToken));
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        compliance.created(address(0), 10);
    }

    /// @notice Should accept a zero amount, which a token reports for a zero-value movement
    function test_created_Succeeds_WhenAmountIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();
        RecordingModule tracker = _bindATracker();

        vm.prank(address(testToken));
        compliance.created(bob, 0);

        assertEq(tracker.mintActionCalls(), 1, "the tracker is told about the zero-value mint");
        assertEq(tracker.lastAmount(), 0);
        _assertPositions(ALICE_BALANCE, BOB_BALANCE);
    }

    /// @notice Should credit the recipient's position when amount is greater than zero
    function test_created_Success_WhenAmountGreaterThanZero() public {
        Token testToken = _setupComplianceBoundToWallet();
        uint256 amount = 10;

        vm.prank(address(testToken));
        compliance.created(bob, amount);

        _assertPositions(ALICE_BALANCE, BOB_BALANCE + amount);
    }

    /// @notice Should call afterTransfer on every bound tracker, with a zero sender side
    function test_created_Success_CallsAfterTransfer() public {
        Token testToken = _setupComplianceBoundToWallet();
        RecordingModule firstTracker = _bindATracker();
        RecordingModule secondTracker = _bindATracker();
        uint256 amount = 100;

        vm.prank(address(testToken));
        compliance.created(bob, amount);

        _assertToldOnceAboutAMintToBob(firstTracker, amount);
        _assertToldOnceAboutAMintToBob(secondTracker, amount);
    }

    // ============================================
    // .destroyed Tests
    // ============================================

    /// @notice Should revert when not calling as a bound token
    function test_destroyed_RevertWhen_NotBoundToken() public {
        vm.prank(another);
        vm.expectRevert(ErrorsLib.AddressNotATokenBoundToComplianceContract.selector);
        compliance.destroyed(address(0), 0);
    }

    /// @notice Should revert when from address is null
    function test_destroyed_RevertWhen_FromAddressIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();

        vm.prank(address(testToken));
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        compliance.destroyed(address(0), 10);
    }

    /// @notice Should accept a zero amount, which a token reports for a zero-value movement
    function test_destroyed_Succeeds_WhenAmountIsZero() public {
        Token testToken = _setupComplianceBoundToWallet();
        RecordingModule tracker = _bindATracker();

        vm.prank(address(testToken));
        compliance.destroyed(alice, 0);

        assertEq(tracker.burnActionCalls(), 1, "the tracker is told about the zero-value burn");
        assertEq(tracker.lastAmount(), 0);
        _assertPositions(ALICE_BALANCE, BOB_BALANCE);
    }

    /// @notice Should debit the sender's position when amount is greater than zero
    function test_destroyed_Success_WhenAmountGreaterThanZero() public {
        Token testToken = _setupComplianceBoundToWallet();
        uint256 amount = 10;

        vm.prank(address(testToken));
        compliance.destroyed(alice, amount);

        _assertPositions(ALICE_BALANCE - amount, BOB_BALANCE);
    }

    /// @notice Should call afterTransfer on every bound tracker, with a zero recipient side
    function test_destroyed_Success_CallsAfterTransfer() public {
        Token testToken = _setupComplianceBoundToWallet();
        RecordingModule firstTracker = _bindATracker();
        RecordingModule secondTracker = _bindATracker();
        uint256 amount = 100;

        vm.prank(address(testToken));
        compliance.destroyed(alice, amount);

        _assertToldOnceAboutABurnFromAlice(firstTracker, amount);
        _assertToldOnceAboutABurnFromAlice(secondTracker, amount);
    }

    // ============================================
    // .callModuleFunction Tests
    // ============================================

    /// @notice Should revert when sender is not the owner
    function test_callModuleFunction_RevertWhen_NotOwner() public {
        vm.prank(another);
        bytes memory randomData = new bytes(32);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        compliance.callModuleFunction(randomData, address(0));
    }

    /// @notice Should revert when module is not bound
    function test_callModuleFunction_RevertWhen_ModuleNotBound() public {
        vm.prank(deployer);
        bytes memory randomData = new bytes(32);
        vm.expectRevert(ErrorsLib.ModuleNotBound.selector);
        compliance.callModuleFunction(randomData, address(0));
    }

    /// @notice Should call module function and emit ModuleInteraction event
    function test_callModuleFunction_Success_EmitsModuleInteraction() public {
        address moduleAddress = _deployTestModuleWithProxy();
        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        bytes memory callData = abi.encodeWithSignature("blockModule(bool)", true);

        vm.expectEmit(address(compliance));
        emit EventsLib.ModuleInteraction(moduleAddress, callData);

        vm.prank(deployer);
        compliance.callModuleFunction(callData, moduleAddress);
    }

    /// @notice Should revert when module function call fails
    function test_callModuleFunction_RevertWhen_ModuleCallFails() public {
        // Use ModuleNotPnP which doesn't have a fallback function
        // So calls to non-existent functions will revert
        address moduleAddress = _deployModuleNotPnPWithProxy();

        // Make compliance suitable for ModuleNotPnP by burning tokens
        vm.startPrank(agent);
        token.burn(alice, 1000);
        token.burn(bob, 500);
        vm.stopPrank();

        // Set module as ready for this compliance and add it
        vm.startPrank(deployer);
        ModuleNotPnP(moduleAddress).setModuleReady(address(compliance), true);
        compliance.addModule(moduleAddress);
        vm.stopPrank();

        // Call a non-existent function to trigger revert (no fallback function)
        bytes memory callData = abi.encodeWithSignature("nonExistentFunction()");

        vm.prank(deployer);
        vm.expectRevert();
        compliance.callModuleFunction(callData, moduleAddress);
    }

    /// @notice Should handle callData with length less than 4 bytes
    function test_callModuleFunction_Success_WithShortCallData() public {
        // Use TestModule which has a fallback function
        // This allows the module call to succeed even with invalid callData
        address moduleAddress = _deployTestModuleWithProxy();

        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        // Create callData with less than 4 bytes (covers _selector's return bytes4(0) path)
        bytes memory shortCallData = new bytes(3);
        shortCallData[0] = 0x12;
        shortCallData[1] = 0x34;
        shortCallData[2] = 0x56;

        // The fallback function accepts any callData, so the module call succeeds
        // This allows _selector to be called with short callData, testing the explicit return
        vm.expectEmit(address(compliance));
        emit EventsLib.ModuleInteraction(moduleAddress, shortCallData);
        vm.prank(deployer);
        compliance.callModuleFunction(shortCallData, moduleAddress);
    }

    // ============================================
    // .addAndSetModule Tests
    // ============================================

    /// @notice Should revert when not calling as the owner
    function test_addAndSetModule_RevertWhen_NotOwner() public {
        address moduleAddress = _deployTestModuleWithProxy();
        bytes[] memory interactions = new bytes[](0);

        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        compliance.addAndSetModule(moduleAddress, interactions);
    }

    /// @notice Should revert when interactions array exceeds 5 elements
    function test_addAndSetModule_RevertWhen_InteractionsArrayExceeds5() public {
        address moduleAddress = _deployTestModuleWithProxy();
        bytes[] memory interactions = new bytes[](6);
        for (uint256 i = 0; i < 6; i++) {
            interactions[i] = abi.encodeWithSignature("someFunction()");
        }

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.ArraySizeLimited.selector, 5));
        compliance.addAndSetModule(moduleAddress, interactions);
    }

    /// @notice Should add module and perform interactions
    function test_addAndSetModule_Success_WithInteractions() public {
        address moduleAddress = _deployTestModuleWithProxy();
        bytes[] memory interactions = new bytes[](2);
        interactions[0] = abi.encodeWithSignature("blockModule(bool)", true);
        interactions[1] = abi.encodeWithSignature("blockModule(bool)", false);

        vm.expectEmit(true, false, false, false, address(compliance));
        emit EventsLib.ModuleAdded(moduleAddress);

        vm.expectEmit(address(compliance));
        emit EventsLib.ModuleInteraction(moduleAddress, interactions[0]);

        vm.prank(deployer);
        compliance.addAndSetModule(moduleAddress, interactions);

        assertTrue(compliance.isModuleBound(moduleAddress));
    }

    /// @notice Should work with empty interactions array
    function test_addAndSetModule_Success_WithEmptyInteractions() public {
        address moduleAddress = _deployTestModuleWithProxy();
        bytes[] memory interactions = new bytes[](0);

        vm.expectEmit(true, false, false, false, address(compliance));
        emit EventsLib.ModuleAdded(moduleAddress);

        vm.prank(deployer);
        compliance.addAndSetModule(moduleAddress, interactions);

        assertTrue(compliance.isModuleBound(moduleAddress));
    }

    // ============================================
    // .supportsInterface Tests
    // ============================================

    /// @notice Should return false for unsupported interfaces
    function test_supportsInterface_ReturnsFalse_ForUnsupportedInterface() public view {
        bytes4 unsupportedInterfaceId = 0x12345678;
        assertFalse(compliance.supportsInterface(unsupportedInterfaceId));
    }

    /// @notice Should correctly identify the IModularCompliance interface ID
    function test_supportsInterface_ReturnsTrue_ForIModularCompliance() public view {
        assertTrue(compliance.supportsInterface(type(IModularCompliance).interfaceId));
    }

    /// @notice Should correctly identify the IERC3643Compliance interface ID
    function test_supportsInterface_ReturnsTrue_ForIERC3643Compliance() public view {
        assertTrue(compliance.supportsInterface(type(IERC3643Compliance).interfaceId));
    }

    /// @notice IERC173 is part of the public interface via the AccessManagerOwnable ERC-173 ownership shim
    function test_supportsInterface_ReturnsTrue_ForIERC173() public view {
        assertTrue(compliance.supportsInterface(type(IERC173).interfaceId));
    }

    /// @notice Should correctly identify the IERC165 interface ID
    function test_supportsInterface_ReturnsTrue_ForIERC165() public view {
        assertTrue(compliance.supportsInterface(type(IERC165).interfaceId));
    }

    /// @notice Should correctly identify the IModule interface ID
    function test_getIModuleInterfaceId_ReturnsCorrectId() public {
        // Deploy a test module to verify the interface ID
        address moduleAddress = _deployTestModuleWithProxy();
        TestModule testModule = TestModule(moduleAddress);
        assertTrue(testModule.supportsInterface(type(IModule).interfaceId));
    }

    // ============================================
    // Edge Cases Tests
    // ============================================

    /// @notice Should return false if any module check fails
    function test_canTransfer_ReturnsFalse_WhenBlockedModule() public {
        address moduleAddress = _deployTestModuleWithProxy();
        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        // Block the module so the rule allows nothing
        bytes memory callData = abi.encodeWithSignature("blockModule(bool)", true);
        vm.prank(deployer);
        compliance.callModuleFunction(callData, moduleAddress);

        bool result = compliance.canTransfer(alice, bob, 100);
        assertFalse(result);
    }

    /// @notice Should return true when all modules pass
    function test_canTransfer_ReturnsTrue_WhenAllModulesPass() public {
        address moduleAddress = _deployTestModuleWithProxy();
        vm.prank(deployer);
        compliance.addModule(moduleAddress);

        // Ensure module is not blocked (default state allows transfers)
        bool result = compliance.canTransfer(alice, bob, 100);
        assertTrue(result);
    }

    /// @notice Should still remove the module from array when removing middle module
    function test_removeModule_Success_RemovesMiddleModule() public {
        address moduleA = _deployTestModuleWithProxy();
        address moduleB = _deployTestModuleWithProxy();
        address moduleC = _deployTestModuleWithProxy();

        vm.prank(deployer);
        compliance.addModule(moduleA);
        vm.prank(deployer);
        compliance.addModule(moduleB);
        vm.prank(deployer);
        compliance.addModule(moduleC);

        vm.expectEmit(true, false, false, false, address(compliance));
        emit EventsLib.ModuleRemoved(moduleB);

        vm.prank(deployer);
        compliance.removeModule(moduleB);

        address[] memory modules = compliance.getModules();
        assertEq(modules.length, 2);
        // Check that moduleA and moduleC are present, moduleB is not
        bool foundA = false;
        bool foundC = false;
        for (uint256 i = 0; i < modules.length; i++) {
            if (modules[i] == moduleA) foundA = true;
            if (modules[i] == moduleC) foundC = true;
            assertTrue(modules[i] != moduleB);
        }
        assertTrue(foundA);
        assertTrue(foundC);
    }

    // ============================================
    // Helper Functions
    // ============================================

    /// @dev A module the compliance tells about every movement, which records what it was told.
    function _bindATracker() internal returns (RecordingModule tracker) {
        tracker = RecordingModule(
            address(new ModuleProxy(address(new TrackerOnlyModule()), abi.encodeCall(RecordingModule.initialize, ())))
        );
        vm.prank(deployer);
        compliance.addModule(address(tracker));
    }

    function _assertPositions(uint256 alicePosition, uint256 bobPosition) internal view {
        assertEq(compliance.positionOf(address(aliceIdentity)), alicePosition, "alice's position");
        assertEq(compliance.positionOf(address(bobIdentity)), bobPosition, "bob's position");
    }

    function _assertToldOnceAboutAMintToBob(RecordingModule tracker, uint256 amount) internal view {
        assertEq(tracker.mintActionCalls(), 1, "told once, with a zero sender side");
        assertEq(tracker.totalHookCalls(), 1, "and about nothing else");
        assertEq(tracker.lastAmount(), amount);
        (, address fromIdentity, address toIdentity,, bytes32 toWallet,,,,,,) = tracker.lastContext();
        assertEq(fromIdentity, address(0), "no sender");
        assertEq(toIdentity, address(bobIdentity));
        assertEq(toWallet, WalletKeyLib.walletId(bob));
    }

    function _assertToldOnceAboutABurnFromAlice(RecordingModule tracker, uint256 amount) internal view {
        assertEq(tracker.burnActionCalls(), 1, "told once, with a zero recipient side");
        assertEq(tracker.totalHookCalls(), 1, "and about nothing else");
        assertEq(tracker.lastAmount(), amount);
        (, address fromIdentity, address toIdentity, bytes32 fromWallet,,,,,,,) = tracker.lastContext();
        assertEq(fromIdentity, address(aliceIdentity));
        assertEq(fromWallet, WalletKeyLib.walletId(alice));
        assertEq(toIdentity, address(0), "no recipient");
    }

    /// @notice Helper to setup compliance bound to token
    /// @return testToken The deployed token bound to the compliance
    function _setupComplianceBoundToWallet() internal returns (Token) {
        // Deploy and add modules
        address moduleA = _deployTestModuleWithProxy();
        address moduleB = _deployTestModuleWithProxy();
        vm.startPrank(deployer);
        compliance.addModule(moduleA);
        compliance.addModule(moduleB);
        vm.stopPrank();

        // Deploy a token and bind compliance to it
        //testToken = _deployToken("compliance-salt");

        // Bind compliance to token
        //vm.prank(deployer);
        //testToken.setCompliance(address(compliance));

        return token;
    }

}
