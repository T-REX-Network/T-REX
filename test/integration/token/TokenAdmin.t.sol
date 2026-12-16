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

import { IdentityFactory } from "@onchain-id/solidity/contracts/factory/IdentityFactory.sol";
import { IIdentity } from "@onchain-id/solidity/contracts/interface/IIdentity.sol";
import { IERC20Permit } from "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC20PermitUpgradeable.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { IERC20Errors } from "@openzeppelin/contracts/interfaces/IERC6093.sol";
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import { BeaconProxy } from "@openzeppelin/contracts/proxy/beacon/BeaconProxy.sol";
import { UpgradeableBeacon } from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";
import { Initializable } from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { IERC165 } from "@openzeppelin/contracts/utils/introspection/IERC165.sol";

import { PausableUpgradeable } from "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import { IERC3643 } from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";
import { Token } from "contracts/token/Token.sol";
import { IERC173 } from "contracts/vendor/IERC173.sol";

import { MockContract } from "../mocks/MockContract.sol";
import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

contract TokenAdminTest is TREXSuiteTest {

    TREXRegistry public identityRegistry;

    function setUp() public override {
        super.setUp();

        identityRegistry = TREXRegistry(address(token.identityRegistry()));

        vm.prank(agent);
        token.unpause();
    }

    // ============ setName() Tests ============

    /// @notice Should revert when called by not owner
    function test_setName_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.setName("My Token");
    }

    /// @notice Should revert when the name is empty
    function test_setName_RevertWhen_EmptyString() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.EmptyString.selector);
        token.setName("");
    }

    /// @notice Should set the name
    function test_setName_Success() public {
        string memory newName = "Updated Test Token";

        vm.prank(deployer);
        token.setName(newName);

        assertEq(keccak256(bytes(token.name())), keccak256(bytes(newName)), "Token name should match");
    }

    // ============ setSymbol() Tests ============

    /// @notice Should revert when called by not owner
    function test_setSymbol_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.setSymbol("UpdtTK");
    }

    /// @notice Should revert when the symbol is empty
    function test_setSymbol_RevertWhen_EmptyString() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.EmptyString.selector);
        token.setSymbol("");
    }

    /// @notice Should set the symbol
    function test_setSymbol_Success() public {
        string memory newSymbol = "UpdtTK";

        vm.prank(deployer);
        token.setSymbol(newSymbol);

        assertEq(keccak256(bytes(token.symbol())), keccak256(bytes(newSymbol)), "Token symbol should match");
    }

    // ============ setOnchainID() Tests ============

    /// @notice Should revert when called by not owner
    function test_setOnchainID_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.setOnchainID(address(0));
    }

    /// @notice The token's own factory-bound identity is accepted
    function test_setOnchainID_SetsTheIdentityBoundToTheToken() public {
        address boundIdentity = _identityOf(address(token));

        vm.prank(deployer);
        token.setOnchainID(boundIdentity);

        assertEq(token.onchainID(), boundIdentity);
    }

    /// @notice An issuer cannot point its token at another token's identity
    function test_setOnchainID_RevertWhen_TheIdentityIsAnotherTokens() public {
        Token otherToken = _deployToken("other-salt", "Other Token", "OTK");
        address otherTokenIdentity = otherToken.onchainID();

        vm.prank(deployer);
        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, address(token), otherTokenIdentity)
        );
        token.setOnchainID(otherTokenIdentity);
    }

    /// @notice An identity the factory binds to an investor wallet is refused
    function test_setOnchainID_RevertWhen_TheIdentityIsBoundToAnotherAccount() public {
        IIdentity investorIdentity = _deployIdentity(deployer, "deployer-salt");

        vm.prank(deployer);
        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, address(token), address(investorIdentity))
        );
        token.setOnchainID(address(investorIdentity));
    }

    /// @notice A token whose identity is still bound cannot drop it
    function test_setOnchainID_RevertWhen_ClearingAnIdentityStillBoundToTheToken() public {
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, address(token), address(0)));
        token.setOnchainID(address(0));
    }

    // ============ setIdentityRegistry() Tests ============

    /// @notice Should revert when called by not owner
    function test_setIdentityRegistry_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.setIdentityRegistry(address(0));
    }

    /// @notice Should revert when the new Identity Registry does not authorize the token for recovery calls
    /// @notice Should swap to a new Identity Registry that authorizes the token through the shared AccessManager
    function test_setIdentityRegistry_Success() public {
        Token secondToken = _deployToken("token2", "Second Token", "TK2");
        address newIR = address(secondToken.identityRegistry());

        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.IdentityRegistryAdded(newIR);

        vm.prank(deployer);
        token.setIdentityRegistry(newIR);

        assertEq(address(token.identityRegistry()), newIR);
    }

    /// @notice The ONCHAINID was checked against the IdentityFactory of the registry the token had. A registry
    ///         built on another IdentityFactory, which binds no identity to the token, is refused: the token
    ///         would keep an ONCHAINID its registry's factory does not bind to it.
    function test_setIdentityRegistry_RevertWhen_TheNewRegistrysFactoryBindsNoIdentityToTheToken() public {
        address currentRegistry = address(token.identityRegistry());
        address tokenIdentity = token.onchainID();
        IdentityFactory otherFactory = _newIdentityFactory();
        address registryOnTheOtherFactory = _newRegistryOn(otherFactory);

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, address(token), tokenIdentity));
        token.setIdentityRegistry(registryOnTheOtherFactory);

        assertEq(address(token.identityRegistry()), currentRegistry, "the token keeps its registry");
        assertEq(token.onchainID(), tokenIdentity);
    }

    // ============ totalSupply() Tests ============

    /// @notice Should return the total supply
    function test_totalSupply_ReturnsTotalSupply() public view {
        // Token starts with zero total supply
        assertEq(token.totalSupply(), 0);
    }

    // ============ setCompliance() Tests ============

    /// @notice Should revert when called by not owner
    function test_setCompliance_RevertWhen_NotOwner() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.setCompliance(address(0));
    }

    /// @notice Should swap to a fresh, unbound compliance
    function test_setCompliance_Success() public {
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        vm.expectEmit(true, true, true, true, address(token));
        emit IERC3643.ComplianceAdded(address(complianceProxy));

        vm.prank(deployer);
        token.setCompliance(address(complianceProxy));

        assertEq(address(token.compliance()), address(complianceProxy));
    }

    /// @notice Should revert when the new compliance is already bound to another token
    function test_setCompliance_RevertWhen_ComplianceBoundToAnotherToken() public {
        // A second suite's compliance is bound to its own token, not to `token`.
        Token secondToken = _deployToken("token2", "Second Token", "TK2");
        address foreignBoundCompliance = address(secondToken.compliance());

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ComplianceAlreadyBoundToToken.selector);
        token.setCompliance(foreignBoundCompliance);
    }

    // ============ compliance() Tests ============

    /// @notice Should return the compliance address
    function test_compliance_ReturnsComplianceAddress() public {
        // Deploy ModularCompliance proxy (similar to deploySuiteWithModularCompliancesFixture)
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        // Set compliance
        vm.prank(deployer);
        token.setCompliance(address(complianceProxy));

        assertEq(address(token.compliance()), address(complianceProxy));
    }

    /// @notice Should unbind existing compliance when setting new compliance
    function test_setCompliance_UnbindsExistingCompliance() public {
        // Deploy first compliance
        ModularCompliance complianceProxy1 = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        // Deploy second compliance
        ModularCompliance complianceProxy2 = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        // Set first compliance
        vm.prank(deployer);
        token.setCompliance(address(complianceProxy1));
        assertEq(address(token.compliance()), address(complianceProxy1));

        // Set second compliance (should unbind first)
        vm.prank(deployer);
        token.setCompliance(address(complianceProxy2));
        assertEq(address(token.compliance()), address(complianceProxy2));
    }

    // ============ pause() Tests ============

    /// @notice Should revert when the caller is not an agent
    function test_pause_RevertWhen_NotAgent() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.pause();
    }

    /// @notice Should pause the token when not paused
    function test_pause_Success() public {
        vm.prank(agent);
        token.pause();

        assertTrue(token.paused());
    }

    /// @notice Should revert when the token is already paused
    function test_pause_RevertWhen_AlreadyPaused() public {
        // First pause
        vm.prank(agent);
        token.pause();

        // Try to pause again
        vm.prank(agent);
        vm.expectRevert(PausableUpgradeable.EnforcedPause.selector);
        token.pause();
    }

    // ============ unpause() Tests ============

    /// @notice Should revert when the caller is not an agent
    function test_unpause_RevertWhen_NotAgent() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.unpause();
    }

    /// @notice Should unpause the token when paused
    function test_unpause_Success() public {
        // First pause
        vm.prank(agent);
        token.pause();

        // Unpause
        vm.prank(agent);
        token.unpause();

        assertFalse(token.paused());
    }

    /// @notice Should revert when the token is not paused
    function test_unpause_RevertWhen_NotPaused() public {
        vm.prank(agent);
        vm.expectRevert(PausableUpgradeable.ExpectedPause.selector);
        token.unpause();
    }

    // ============ setAddressFrozen() Tests ============

    /// @notice Should revert when sender is not an agent
    function test_setAddressFrozen_RevertWhen_NotAgent() public {
        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        token.setAddressFrozen(another, true);
    }

    /// @notice Should freeze address successfully
    function test_setAddressFrozen_Success() public {
        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.AddressFrozen(alice, true, agent);
        token.setAddressFrozen(alice, true);

        assertTrue(token.isFrozen(alice));
    }

    /// @notice Should unfreeze address successfully
    function test_setAddressFrozen_UnfreezeSuccess() public {
        vm.prank(agent);
        token.setAddressFrozen(alice, true);

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.AddressFrozen(alice, false, agent);
        token.setAddressFrozen(alice, false);

        assertFalse(token.isFrozen(alice));
    }

    // ============ freezePartialTokens() Tests ============

    /// @notice Should revert when amounts exceed current balance
    function test_freezePartialTokens_RevertWhen_AmountExceedsBalance() public {
        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, another, 0, 1));
        token.freezePartialTokens(another, 1);
    }

    // ============ supportsInterface() Tests ============

    /// @notice Should return false for unsupported interfaces
    function test_supportsInterface_ReturnsFalse_ForUnsupported() public view {
        bytes4 unsupportedInterfaceId = 0x12345678;
        assertFalse(token.supportsInterface(unsupportedInterfaceId));
    }

    /// @notice Should correctly identify the IERC20 interface ID
    function test_supportsInterface_ReturnsTrue_ForIERC20() public view {
        assertTrue(token.supportsInterface(type(IERC20).interfaceId));
    }

    /// @notice Should correctly identify the IToken interface ID
    function test_supportsInterface_ReturnsTrue_ForIToken() public view {
        assertTrue(token.supportsInterface(type(IERC3643).interfaceId));
    }

    /// @notice The token answers OpenZeppelin's IERC3643 ID, not the one the local interface had before the swap
    function test_supportsInterface_AnswersTheOpenZeppelinERC3643Id() public view {
        bytes4 openZeppelinErc3643Id = 0xe5eacef7;
        bytes4 localErc3643IdBeforeTheSwap = 0xb97d944c;

        assertEq(type(IERC3643).interfaceId, openZeppelinErc3643Id);
        assertTrue(token.supportsInterface(openZeppelinErc3643Id));
        assertFalse(token.supportsInterface(localErc3643IdBeforeTheSwap));
    }

    /// @notice IERC173 is part of the public interface via the AccessManagerOwnable ERC-173 ownership shim
    function test_supportsInterface_ReturnsTrue_ForIERC173() public view {
        assertTrue(token.supportsInterface(type(IERC173).interfaceId));
    }

    /// @notice Should correctly identify the IERC165 interface ID
    function test_supportsInterface_ReturnsTrue_ForIERC165() public view {
        assertTrue(token.supportsInterface(type(IERC165).interfaceId));
    }

    /// @notice Should correctly identify the IERC20Permit interface ID
    function test_supportsInterface_ReturnsTrue_ForIERC20Permit() public view {
        assertTrue(token.supportsInterface(type(IERC20Permit).interfaceId));
    }

    // ============ batchSetAddressFrozen() Tests ============

    /// @notice Should perform batch address freezing
    function test_batchSetAddressFrozen_Success() public {
        address[] memory userAddresses = new address[](2);
        userAddresses[0] = alice;
        userAddresses[1] = bob;
        bool[] memory freeze = new bool[](2);
        freeze[0] = true;
        freeze[1] = true;

        vm.prank(agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.AddressFrozen(alice, true, agent);
        vm.expectEmit(true, true, true, false, address(token));
        emit IERC3643.AddressFrozen(bob, true, agent);
        token.batchSetAddressFrozen(userAddresses, freeze);

        assertTrue(token.isFrozen(alice));
        assertTrue(token.isFrozen(bob));
    }

    // ============ batchFreezePartialTokens() Tests ============

    /// @notice Should perform batch partial token freezing
    function test_batchFreezePartialTokens_Success() public {
        // Ensure users have balances
        vm.prank(agent);
        token.mint(alice, 1000);
        vm.prank(agent);
        token.mint(bob, 500);

        address[] memory userAddresses = new address[](2);
        userAddresses[0] = alice;
        userAddresses[1] = bob;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 100;
        amounts[1] = 200;

        vm.prank(agent);
        token.batchFreezePartialTokens(userAddresses, amounts);

        assertEq(token.getFrozenTokens(alice), 100);
        assertEq(token.getFrozenTokens(bob), 200);
    }

    // ============ batchUnfreezePartialTokens() Tests ============

    /// @notice Should perform batch partial token unfreezing
    function test_batchUnfreezePartialTokens_Success() public {
        // Ensure users have balances
        vm.prank(agent);
        token.mint(alice, 1000);
        vm.prank(agent);
        token.mint(bob, 500);

        // First freeze tokens
        vm.prank(agent);
        token.freezePartialTokens(alice, 200);
        vm.prank(agent);
        token.freezePartialTokens(bob, 300);

        address[] memory userAddresses = new address[](2);
        userAddresses[0] = alice;
        userAddresses[1] = bob;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 100;
        amounts[1] = 200;

        vm.prank(agent);
        token.batchUnfreezePartialTokens(userAddresses, amounts);

        assertEq(token.getFrozenTokens(alice), 100);
        assertEq(token.getFrozenTokens(bob), 100);
    }

    // ============ Constructor Tests ============

    /// @notice Should prevent direct initialization of Token implementation
    function test_constructor_CallsDisableInitializers() public {
        Token tokenImplementation = new Token();
        assertTrue(address(tokenImplementation) != address(0));

        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        tokenImplementation.init(
            "Test Token",
            "TEST",
            18,
            address(identityRegistry),
            address(complianceProxy),
            address(trustedGatewayRegistry),
            address(0),
            deployer
        );
    }

    /// @notice Should revert when the beacon is the zero address
    function test_TokenProxy_constructor_RevertWhen_BeaconZeroAddress() public {
        address randomAddress = vm.addr(999);
        vm.expectRevert();
        new BeaconProxy(address(0), _tokenInit(randomAddress, randomAddress, "Test", "TST", 18, address(0), deployer));
    }

    /// @notice Should revert when identity registry is zero address
    function test_TokenProxy_constructor_RevertWhen_IdentityRegistryZeroAddress() public {
        address randomAddress = vm.addr(999);
        address beacon = _tokenBeacon();
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        _newTokenProxy(beacon, address(0), randomAddress, "Test", "TST", 18, address(0), deployer);
    }

    /// @notice Should revert when compliance is zero address
    function test_TokenProxy_constructor_RevertWhen_ComplianceZeroAddress() public {
        address randomAddress = vm.addr(999);
        address beacon = _tokenBeacon();
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        _newTokenProxy(beacon, randomAddress, address(0), "Test", "TST", 18, address(0), deployer);
    }

    /// @notice Should revert when name is empty string
    function test_TokenProxy_constructor_RevertWhen_NameEmpty() public {
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);
        address beacon = _tokenBeacon();
        vm.expectRevert(ErrorsLib.EmptyString.selector);
        _newTokenProxy(beacon, randomAddress, address(complianceProxy), "", "TST", 18, address(0), deployer);
    }

    /// @notice Should revert when symbol is empty string
    function test_TokenProxy_constructor_RevertWhen_SymbolEmpty() public {
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);
        address beacon = _tokenBeacon();
        vm.expectRevert(ErrorsLib.EmptyString.selector);
        _newTokenProxy(beacon, randomAddress, address(complianceProxy), "Test", "", 18, address(0), deployer);
    }

    /// @notice Should revert when decimals is greater than 18
    function test_TokenProxy_constructor_RevertWhen_DecimalsGreaterThan18() public {
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);
        address beacon = _tokenBeacon();
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.DecimalsOutOfRange.selector, uint8(19)));
        _newTokenProxy(beacon, randomAddress, address(complianceProxy), "Test", "TST", 19, address(0), deployer);
    }

    /// @notice Should revert when initialization fails (implementation without init())
    function test_TokenProxy_constructor_RevertWhen_InitializationFails() public {
        MockContract mockImpl = new MockContract();
        address beacon = address(new UpgradeableBeacon(address(mockImpl), address(this)));

        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);

        // the delegatecall to mockImpl.init() finds no such function, so the proxy constructor reverts
        vm.expectRevert();
        _newTokenProxy(beacon, randomAddress, address(complianceProxy), "Test", "TST", 18, address(0), deployer);
    }

    /// @dev A registry of the token's own domain, built on `factory` instead of the suite's IdentityFactory.
    function _newRegistryOn(IdentityFactory factory) private returns (address registry) {
        registry = address(
            new ERC1967Proxy(
                address(new TREXRegistry(address(factory))),
                abi.encodeCall(
                    TREXRegistry.init,
                    (
                        address(token.identityRegistry().identityStorage()),
                        address(suiteManager),
                        new uint256[](0),
                        new address[](0),
                        new uint256[][](0)
                    )
                )
            )
        );
    }

    function _tokenBeacon() private view returns (address) {
        return trexImplementationAuthority.beacons().tokenBeacon;
    }

    function _tokenInit(
        address identityRegistry_,
        address compliance,
        string memory name,
        string memory symbol,
        uint8 decimals,
        address onchainId,
        address accessManager_
    ) private view returns (bytes memory) {
        return abi.encodeCall(
            Token.init,
            (
                name,
                symbol,
                decimals,
                identityRegistry_,
                compliance,
                address(trustedGatewayRegistry),
                onchainId,
                accessManager_
            )
        );
    }

    function _newTokenProxy(
        address beacon,
        address identityRegistry_,
        address compliance,
        string memory name,
        string memory symbol,
        uint8 decimals,
        address onchainId,
        address accessManager_
    ) private returns (address) {
        return address(
            new BeaconProxy(
                beacon, _tokenInit(identityRegistry_, compliance, name, symbol, decimals, onchainId, accessManager_)
            )
        );
    }

    // ============ Token.init() Tests ============

    function test_init_RevertWhen_IdentityRegistryZeroAddress_DirectCall() public {
        // Deploy new implementation
        Token implementation = new Token();
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));

        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(
                Token.init.selector,
                "Test Token",
                "TEST",
                18,
                address(0), // Zero address for Identity Registry
                address(complianceProxy),
                address(trustedGatewayRegistry),
                address(0),
                deployer
            )
        );
    }

    function test_init_RevertWhen_ComplianceZeroAddress_DirectCall() public {
        // Deploy new implementation
        Token implementation = new Token();
        address randomAddress = vm.addr(999);

        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(
                Token.init.selector,
                "Test Token",
                "TEST",
                18,
                randomAddress,
                address(0), // Zero address for Compliance
                address(trustedGatewayRegistry),
                address(0),
                deployer
            )
        );
    }

    function test_init_RevertWhen_NameEmpty_DirectCall() public {
        // Deploy new implementation
        Token implementation = new Token();
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);

        vm.expectRevert(ErrorsLib.EmptyString.selector);
        new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(
                Token.init.selector,
                "", // Empty name
                "TEST",
                18,
                randomAddress,
                address(complianceProxy),
                address(trustedGatewayRegistry),
                address(0),
                deployer
            )
        );
    }

    function test_init_RevertWhen_SymbolEmpty_DirectCall() public {
        // Deploy new implementation
        Token implementation = new Token();
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);

        vm.expectRevert(ErrorsLib.EmptyString.selector);
        new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(
                Token.init.selector,
                "Test Token",
                "", // Empty symbol
                18,
                randomAddress,
                address(complianceProxy),
                address(trustedGatewayRegistry),
                address(0),
                deployer
            )
        );
    }

    function test_init_RevertWhen_DecimalsGreaterThan18_DirectCall() public {
        // Deploy new implementation
        Token implementation = new Token();
        ModularCompliance complianceProxy = _newUnboundComplianceProxy(address(trexImplementationAuthority));
        address randomAddress = vm.addr(999);

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.DecimalsOutOfRange.selector, 19));
        new ERC1967Proxy(
            address(implementation),
            abi.encodeWithSelector(
                Token.init.selector,
                "Test Token",
                "TEST",
                19, // Decimals > 18
                randomAddress,
                address(complianceProxy),
                address(trustedGatewayRegistry),
                address(0),
                deployer
            )
        );
    }

}
