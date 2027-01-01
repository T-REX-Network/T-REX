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
import { Errors } from "@onchain-id/solidity/contracts/libraries/Errors.sol";
import { IdentityTypes } from "@onchain-id/solidity/contracts/libraries/IdentityTypes.sol";
import { KeyPurposes } from "@onchain-id/solidity/contracts/libraries/KeyPurposes.sol";
import { Structs } from "@onchain-id/solidity/contracts/storage/Structs.sol";
import { AccessManager } from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import { IAccessManaged } from "@openzeppelin/contracts/access/manager/IAccessManaged.sol";
import { BeaconProxy } from "@openzeppelin/contracts/proxy/beacon/BeaconProxy.sol";
import { Create3 } from "@openzeppelin/contracts/utils/Create3.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import {
    IERC3643,
    IERC3643ClaimIssuer,
    IERC3643IdentityRegistry
} from "@openzeppelin/contracts/interfaces/IERC3643.sol";
import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { AsyncApprovalModule } from "contracts/compliance/modular/modules/AsyncApprovalModule.sol";
import { IModule } from "contracts/compliance/modular/modules/IModule.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { ITREXFactory, TREXFactory } from "contracts/factory/TREXFactory.sol";
import { TrustedGatewayRegistry } from "contracts/interop/TrustedGatewayRegistry.sol";
import { AccessManagerSetupLib } from "contracts/libraries/AccessManagerSetupLib.sol";
import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { VersionLib } from "contracts/libraries/VersionLib.sol";
import {
    ITREXImplementationAuthority,
    TREXImplementationAuthority
} from "contracts/proxy/beacon/TREXImplementationAuthority.sol";
import { IdentityRegistryStorage } from "contracts/registry/implementation/IdentityRegistryStorage.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";
import { Token } from "contracts/token/Token.sol";

import { IAccessManager } from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import { TREXAccessManager } from "contracts/utils/TREXAccessManager.sol";
import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";
import { TestModule } from "test/integration/mocks/TestModule.sol";
import { TestTREXFactory } from "test/integration/mocks/TestTREXFactory.sol";
import { Utils } from "test/unit/helpers/Utils.sol";

contract TREXFactoryTest is TREXSuiteTest {

    // Helper function to create empty TokenDetails
    function _createEmptyTokenDetails() internal view returns (ITREXFactory.TokenDetails memory) {
        address[] memory emptyModules;
        bytes[] memory emptySettings;

        return ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: emptyModules,
            complianceSettings: emptySettings,
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
    }

    // Helper function to create empty ClaimDetails
    function _createEmptyClaimDetails() internal pure returns (ITREXFactory.ClaimDetails memory) {
        uint256[] memory emptyTopics;
        address[] memory emptyIssuers;
        uint256[][] memory emptyClaims;

        return ITREXFactory.ClaimDetails({ claimTopics: emptyTopics, issuers: emptyIssuers, issuerClaims: emptyClaims });
    }

    // ============ Existing Basic Tests ============

    function test_TREXSuiteDeploys() public view {
        // Verify all components are deployed
        assertNotEq(address(trexFactory), address(0), "TREX Factory should be deployed");
        assertNotEq(address(trexImplementationAuthority), address(0), "TREX IA should be deployed");
        assertNotEq(address(idFactory), address(0), "IdentityFactory should be deployed");
    }

    function test_TREXFactoryLinked() public view {
        // Verify factory knows about IA
        assertEq(
            trexFactory.getImplementationAuthority(),
            address(trexImplementationAuthority),
            "Factory should reference IA"
        );
        assertEq(trexFactory.getIdFactory(), address(idFactory), "Factory should reference IdentityFactory");
        assertEq(
            trexFactory.getTrustedGatewayRegistry(),
            address(trustedGatewayRegistry),
            "Factory should reference the network gateway registry"
        );
    }

    // ============ deployTREXSuite() Tests ============

    // Access Control Tests
    function test_deployTREXSuite_RevertWhen_NotOwner() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        vm.prank(another);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, another));
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    // Ticket Tests
    function test_deployTREXSuite_RevertWhen_SaltAlreadyUsed() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        // First deployment should succeed
        _deploySuite("salt2", tokenDetails, claimDetails);

        // Second deployment with same salt should revert
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.TokenAlreadyDeployed.selector);
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    function test_deployTREXSuite_RevertWhen_InvalidClaimPattern() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();

        address[] memory issuers = new address[](1);
        issuers[0] = address(0x123);
        uint256[][] memory issuerClaims = new uint256[][](0); // Empty array - mismatch

        ITREXFactory.ClaimDetails memory claimDetails =
            ITREXFactory.ClaimDetails({ claimTopics: new uint256[](0), issuers: issuers, issuerClaims: issuerClaims });

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.InvalidClaimPattern.selector);
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    function test_deployTREXSuite_RevertWhen_MoreThan5ClaimIssuers() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();

        address[] memory issuers = new address[](6); // 6 issuers > 5
        uint256[][] memory issuerClaims = new uint256[][](6);

        for (uint256 i = 0; i < 6; i++) {
            issuers[i] = address(uint160(i + 1));
            issuerClaims[i] = new uint256[](0);
        }

        ITREXFactory.ClaimDetails memory claimDetails =
            ITREXFactory.ClaimDetails({ claimTopics: new uint256[](0), issuers: issuers, issuerClaims: issuerClaims });

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxClaimIssuersReached.selector, 5));
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    function test_deployTREXSuite_RevertWhen_MoreThan5ClaimTopics() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();

        uint256[] memory claimTopics = new uint256[](6); // 6 topics > 5
        for (uint256 i = 0; i < 6; i++) {
            claimTopics[i] = uint256(i);
        }

        ITREXFactory.ClaimDetails memory claimDetails = ITREXFactory.ClaimDetails({
            claimTopics: claimTopics, issuers: new address[](0), issuerClaims: new uint256[][](0)
        });

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxClaimTopicsReached.selector, 5));
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    function test_deployTREXSuite_RevertWhen_MoreThan25ComplianceModules() public {
        address[] memory complianceModules = new address[](26); // 26 modules > 25
        for (uint256 i = 0; i < 26; i++) {
            complianceModules[i] = address(uint160(i + 200));
            // make each address behave like a bindable plug-and-play module so init binds the first
            // 25 and reaches ModularCompliance's own 25-module cap on the 26th, instead of failing
            // earlier on a call to a non-contract address
            vm.mockCall(complianceModules[i], abi.encodeCall(IModule.isPlugAndPlay, ()), abi.encode(true));
            vm.mockCall(complianceModules[i], abi.encodeWithSelector(IModule.bindCompliance.selector), abi.encode());
            vm.mockCall(complianceModules[i], abi.encodeCall(IModule.moduleTypes, ()), abi.encode(_ruleOnly()));
        }

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: complianceModules,
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });

        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.MaxModulesReached.selector, 25));
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    function test_deployTREXSuite_RevertWhen_InvalidCompliancePattern() public {
        address[] memory complianceModules = new address[](1);
        complianceModules[0] = address(0x456);

        bytes[] memory complianceSettings = new bytes[](2); // 2 settings > 1 module

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: complianceModules,
            complianceSettings: complianceSettings,
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });

        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.InvalidCompliancePattern.selector);
        trexFactory.deployTREXSuite("salt2", tokenDetails, claimDetails);
    }

    function test_deployTREXSuite_Success() public {
        // The TIR only records issuer addresses; it never calls back into them.
        address claimIssuer = Utils.addressWithCode("suiteClaimIssuer");
        uint256 claimTopic = 1;

        _runDeployTREXSuiteSuccess(claimIssuer, claimTopic);

        address tokenAddress = trexFactory.getToken("salt2");
        assertNotEq(tokenAddress, address(0), "Token should be deployed");

        _assertDeployTREXSuiteSuccess(tokenAddress, claimTopic, address(claimIssuer));
    }

    /// @notice An approval module is bound only while new tickets are paused, but no ask exists while the compliance is
    ///         being set up: a suite deployed with one in its initial modules binds it, and leaves asks running.
    function test_deployTREXSuite_bindsAnApprovalModule_fromTheInitialModules() public {
        AsyncApprovalModule approvalModule = AsyncApprovalModule(
            address(
                new ModuleProxy(
                    address(new AsyncApprovalModule()),
                    abi.encodeCall(AsyncApprovalModule.initialize, (address(suiteManager)))
                )
            )
        );
        address approver = makeAddr("approver");
        address[] memory approvers = new address[](1);
        approvers[0] = approver;
        address[] memory complianceModules = new address[](1);
        complianceModules[0] = address(approvalModule);
        bytes[] memory complianceSettings = new bytes[](1);
        complianceSettings[0] = abi.encodeCall(AsyncApprovalModule.setApprovers, (approvers));
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.complianceModules = complianceModules;
        tokenDetails.complianceSettings = complianceSettings;

        _deploySuite("approval-salt", tokenDetails, _createEmptyClaimDetails());

        Token deployedToken = Token(trexFactory.getToken("approval-salt"));
        ModularCompliance deployedCompliance = ModularCompliance(address(deployedToken.compliance()));
        assertTrue(deployedCompliance.isModuleBound(address(approvalModule)), "the approval module is bound");
        assertEq(approvalModule.approversOf(address(deployedCompliance))[0], approver, "its approver is set");
        assertFalse(deployedCompliance.areNewTicketsPaused(bytes32(0)), "asks run once the suite is deployed");
    }

    // Replaces the removed AddressPredictionMismatch require: CREATE3 makes each suite contract's
    // address a pure function of (factory, salt, contractType). These assertions lock in that the
    // factory deploys Token and IR at the exact addresses it predicted and wired into dependents
    // (the predicted Token address into its OnchainID, the predicted IR address into the IRS proxy).
    function test_deployTREXSuite_DeployedAddressesMatchPredicted() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("predict-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("predict-salt"));

        assertEq(
            address(deployedToken),
            _predictSuiteAddress("predict-salt", "Token"),
            "Token must deploy at its predicted CREATE3 address"
        );
        assertEq(
            address(deployedToken.identityRegistry()),
            _predictSuiteAddress("predict-salt", "REGISTRY"),
            "IR must deploy at its predicted CREATE3 address"
        );
    }

    function _runDeployTREXSuiteSuccess(address claimIssuer, uint256 claimTopic) internal {
        // Deploy TestModule (implementation + proxy)
        TestModule testModuleImplementation = new TestModule();
        bytes memory initData = abi.encodeCall(TestModule.initialize, ());
        ModuleProxy testModuleProxy = new ModuleProxy(address(testModuleImplementation), initData);
        TestModule testModule = TestModule(address(testModuleProxy));

        // Prepare TokenDetails with agents and modules
        address[] memory complianceModules = new address[](1);
        complianceModules[0] = address(testModule);

        // Encode blockModule function call, this function is included in the TestModule
        bytes memory blockModuleCall = abi.encodeWithSignature("blockModule(bool)", true);
        bytes[] memory complianceSettings = new bytes[](1);
        complianceSettings[0] = blockModuleCall;

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: complianceModules,
            complianceSettings: complianceSettings,
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });

        // Prepare ClaimDetails
        uint256[] memory claimTopics = new uint256[](1);
        claimTopics[0] = claimTopic;

        address[] memory issuers = new address[](1);
        issuers[0] = address(claimIssuer);

        uint256[][] memory issuerClaims = new uint256[][](1);
        uint256[] memory claims = new uint256[](1);
        claims[0] = claimTopic;
        issuerClaims[0] = claims;

        ITREXFactory.ClaimDetails memory claimDetails =
            ITREXFactory.ClaimDetails({ claimTopics: claimTopics, issuers: issuers, issuerClaims: issuerClaims });

        _deploySuite("salt2", tokenDetails, claimDetails);
    }

    function _assertDeployTREXSuiteSuccess(address tokenAddress, uint256 claimTopic, address claimIssuerAddress)
        internal
        view
    {
        Token deployedToken = Token(tokenAddress);

        // Verify token configuration
        assertEq(deployedToken.name(), "Token name", "Token name should match");
        assertEq(deployedToken.symbol(), "SYM", "Token symbol should match");

        // Verify CTR is owned by the suite AccessManager
        TREXRegistry ctr = TREXRegistry(address(deployedToken.identityRegistry().topicsRegistry()));
        assertEq(
            IAccessManaged(address(ctr)).authority(), address(suiteManager), "CTR owner must be the suite AccessManager"
        );

        uint256[] memory storedTopics = ctr.getClaimTopics();
        assertEq(storedTopics.length, 1, "CTR should have 1 initial topic");
        assertEq(storedTopics[0], claimTopic, "CTR topic should match input");

        // Verify TIR is owned by the suite AccessManager
        TREXRegistry tir = TREXRegistry(address(deployedToken.identityRegistry().issuersRegistry()));
        assertEq(
            IAccessManaged(address(tir)).authority(), address(suiteManager), "TIR owner must be the suite AccessManager"
        );
        assertTrue(tir.isTrustedIssuer(claimIssuerAddress), "Claim issuer should be registered in TIR");

        // Verify IRS is owned by the suite AccessManager and the IR is pre-bound at init time
        IdentityRegistryStorage irs =
            IdentityRegistryStorage(address(deployedToken.identityRegistry().identityStorage()));
        assertEq(
            IAccessManaged(address(irs)).authority(), address(suiteManager), "IRS owner must be the suite AccessManager"
        );
        address irAddress = address(deployedToken.identityRegistry());
        address[] memory linkedIRs = irs.linkedIdentityRegistries();
        assertEq(linkedIRs.length, 1, "IRS must have exactly one linked IR after deploy");
        assertEq(linkedIRs[0], irAddress, "IRS linked IR must match the deployed IR");

        // Verify IR is owned by the suite AccessManager, with neither the Token nor any account holding
        // the AGENT role from deploy time.
        TREXRegistry ir = TREXRegistry(irAddress);
        assertEq(
            IAccessManaged(address(ir)).authority(), address(suiteManager), "IR owner must be the suite AccessManager"
        );
        assertFalse(_hasAgentRole(tokenAddress), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(alice), "factory must not grant AGENT");

        // Verify MC is owned by the suite AccessManager, bound to the deployed Token at init time, with
        // every configured complianceModule already bound.
        ModularCompliance mc = ModularCompliance(address(deployedToken.compliance()));
        assertEq(
            IAccessManaged(address(mc)).authority(), address(suiteManager), "MC owner must be the suite AccessManager"
        );
        assertEq(mc.getTokenBound(), tokenAddress, "MC must be bound to the deployed Token at init time");

        // Verify Token is owned by the suite AccessManager, its OID was wired in via init (the auto-OID
        // path), nobody holds the AGENT role, and the factory holds no AGENT role.
        assertEq(
            IAccessManaged(address(deployedToken)).authority(),
            address(suiteManager),
            "Token owner must be the suite AccessManager"
        );
        assertNotEq(deployedToken.onchainID(), address(0), "Token OID must be wired in at init time");
        assertEq(
            _identityOf(tokenAddress),
            deployedToken.onchainID(),
            "Token OID must match the one minted by IdentityFactory for the predicted Token address"
        );
        assertFalse(_hasAgentRole(bob), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(address(trexFactory)), "Factory must not be agent on Token");
    }

    /// @notice TIR must be owned by the suite AccessManager
    function test_deployTREXSuite_TIR_OwnershipAndIssuers_SetAtInit() public {
        address issuerA = Utils.addressWithCode("issuerA");
        address issuerB = Utils.addressWithCode("issuerB");

        address[] memory issuers = new address[](2);
        issuers[0] = address(issuerA);
        issuers[1] = address(issuerB);

        uint256[][] memory issuerClaims = new uint256[][](2);
        uint256[] memory topicsA = new uint256[](2);
        topicsA[0] = 42;
        topicsA[1] = 1337;
        issuerClaims[0] = topicsA;
        uint256[] memory topicsB = new uint256[](1);
        topicsB[0] = 99;
        issuerClaims[1] = topicsB;

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });

        ITREXFactory.ClaimDetails memory claimDetails =
            ITREXFactory.ClaimDetails({ claimTopics: new uint256[](0), issuers: issuers, issuerClaims: issuerClaims });

        _deploySuite("tir-init-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("tir-init-salt"));
        TREXRegistry tir = TREXRegistry(address(deployedToken.identityRegistry().issuersRegistry()));

        assertEq(
            IAccessManaged(address(tir)).authority(), address(suiteManager), "TIR owner must be the suite AccessManager"
        );

        assertTrue(tir.isTrustedIssuer(address(issuerA)), "issuerA must be registered after init");
        assertTrue(tir.isTrustedIssuer(address(issuerB)), "issuerB must be registered after init");

        uint256[] memory storedTopicsA = tir.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(issuerA)));
        assertEq(storedTopicsA.length, 2, "TIR topics length for issuerA must match input");
        assertEq(storedTopicsA[0], 42, "first topic for issuerA must match input");
        assertEq(storedTopicsA[1], 1337, "second topic for issuerA must match input");

        uint256[] memory storedTopicsB = tir.getTrustedIssuerClaimTopics(IERC3643ClaimIssuer(address(issuerB)));
        assertEq(storedTopicsB.length, 1, "TIR topics length for issuerB must match input");
        assertEq(storedTopicsB[0], 99, "topic for issuerB must match input");
    }

    /// @notice CTR must be owned by the suite AccessManager
    function test_deployTREXSuite_CTR_OwnershipAndTopics_SetAtInit() public {
        uint256[] memory claimTopics = new uint256[](2);
        claimTopics[0] = 42;
        claimTopics[1] = 1337;

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });

        ITREXFactory.ClaimDetails memory claimDetails = ITREXFactory.ClaimDetails({
            claimTopics: claimTopics, issuers: new address[](0), issuerClaims: new uint256[][](0)
        });

        _deploySuite("ctr-init-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("ctr-init-salt"));
        TREXRegistry ctr = TREXRegistry(address(deployedToken.identityRegistry().topicsRegistry()));

        assertEq(
            IAccessManaged(address(ctr)).authority(), address(suiteManager), "CTR owner must be the suite AccessManager"
        );

        uint256[] memory storedTopics = ctr.getClaimTopics();
        assertEq(storedTopics.length, 2, "CTR.getClaimTopics length must match _claimDetails.claimTopics");
        assertEq(storedTopics[0], claimTopics[0], "first topic must match input");
        assertEq(storedTopics[1], claimTopics[1], "second topic must match input");
    }

    /// @notice IRS must be owned by the suite AccessManager, with the deployed IR pre-bound at init time
    function test_deployTREXSuite_IRS_OwnershipAndIRBinding_SetAtInit() public {
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("irs-init-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("irs-init-salt"));
        IdentityRegistryStorage irs =
            IdentityRegistryStorage(address(deployedToken.identityRegistry().identityStorage()));
        address irAddress = address(deployedToken.identityRegistry());

        assertEq(
            IAccessManaged(address(irs)).authority(), address(suiteManager), "IRS owner must be the suite AccessManager"
        );

        address[] memory linkedIRs = irs.linkedIdentityRegistries();
        assertEq(linkedIRs.length, 1, "IRS.linkedIdentityRegistries must contain exactly one IR after deploy");
        assertEq(linkedIRs[0], irAddress, "IRS.linkedIdentityRegistries[0] must match the deployed IR");
    }

    /// @notice MC must be owned by the suite AccessManager, bound to the deployed Token at init time with
    ///         every configured complianceModule already bound (no post-deploy `addModule` loop)
    function test_deployTREXSuite_MC_OwnershipAndTokenBinding_SetAtInit() public {
        // Deploy TestModule (implementation + proxy) so the configured module passes the isPlugAndPlay check
        TestModule testModuleImplementation = new TestModule();
        bytes memory initData = abi.encodeCall(TestModule.initialize, ());
        ModuleProxy testModuleProxy = new ModuleProxy(address(testModuleImplementation), initData);
        TestModule testModule = TestModule(address(testModuleProxy));

        address[] memory complianceModules = new address[](1);
        complianceModules[0] = address(testModule);

        bytes[] memory complianceSettings = new bytes[](1);
        complianceSettings[0] = abi.encodeWithSignature("blockModule(bool)", true);

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: complianceModules,
            complianceSettings: complianceSettings,
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("mc-init-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("mc-init-salt"));
        ModularCompliance mc = ModularCompliance(address(deployedToken.compliance()));

        assertEq(
            IAccessManaged(address(mc)).authority(), address(suiteManager), "MC owner must be the suite AccessManager"
        );
        assertEq(
            mc.getTokenBound(),
            address(deployedToken),
            "MC.getTokenBound must equal the deployed Token immediately after deployTREXSuite"
        );
        assertTrue(mc.isModuleBound(address(testModule)), "configured complianceModule must be bound at init time");
        assertTrue(
            testModule.getBlockedTransfers(address(mc)),
            "configured complianceSetting must be applied to the module at init time"
        );
    }

    /// @notice Token must be owned by the suite AccessManager, with no agent role granted by the factory,
    ///         the OID minted by IdentityFactory and wired in at init time, and the factory holding
    ///         no role on the Token (no agent, no pending ownership)
    function test_deployTREXSuite_Token_OwnershipAgentsAndOID_SetAtInit() public {
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("token-init-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("token-init-salt"));

        assertEq(
            IAccessManaged(address(deployedToken)).authority(),
            address(suiteManager),
            "Token owner must be the suite AccessManager"
        );

        assertNotEq(deployedToken.onchainID(), address(0), "Token OID must be wired in at init time");
        assertEq(
            _identityOf(address(deployedToken)),
            deployedToken.onchainID(),
            "Token OID must match the IdentityFactory-registered identity for the deployed Token address"
        );

        assertFalse(_hasAgentRole(bob), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(charlie), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(address(trexFactory)), "Factory must not be agent on Token");
    }

    /// @notice When the caller supplies an ONCHAINID, Token.onchainID must equal that exact address (and the
    ///         factory must NOT have created a new identity via IdentityFactory)
    function test_deployTREXSuite_Token_UsesProvidedONCHAINID() public {
        address suppliedOID = _bindTokenIdentity("token-provided-oid-salt", deployer);

        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: suppliedOID,
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("token-provided-oid-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("token-provided-oid-salt"));
        assertEq(deployedToken.onchainID(), suppliedOID, "Token.onchainID must equal the supplied ONCHAINID");
        assertEq(
            _identityOf(address(deployedToken)),
            suppliedOID,
            "IdentityFactory must resolve the token to the supplied ONCHAINID, not to a newly minted one"
        );
    }

    /// @notice The factory never binds a supplied ONCHAINID. If it accepted one the IdentityFactory does not
    ///         bind to the token address yet, that address would stay open after deployment, and any holder
    ///         of the ASSET role could bind the live token to an identity of its own.
    function test_deployTREXSuite_RevertWhen_SuppliedONCHAINIDIsNotBoundToTheToken() public {
        string memory salt = "unbound-token-salt";
        address predictedToken = _predictSuiteAddress(salt, "Token");
        address suppliedOID = makeAddr("SuppliedOID");

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.ONCHAINID = suppliedOID;

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, predictedToken, suppliedOID));
        _deploySuite(salt, tokenDetails, _createEmptyClaimDetails());
    }

    /// @notice Binding and deploying are two transactions and the salt is not tied to the caller. Another
    ///         suite deployer must not be able to deploy the salt in between with the issuer's identity and
    ///         its own admin, so only a MANAGEMENT key of the supplied identity may attach it to a token.
    function test_deployTREXSuite_RevertWhen_CallerIsNotAManagementKeyOfTheSuppliedONCHAINID() public {
        string memory salt = "front-run-token-salt";
        address issuer = makeAddr("Issuer");
        address suppliedOID = _bindTokenIdentity(salt, issuer);

        // The deployer holds the suite deployer role but no key on the issuer's identity.
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.ONCHAINID = suppliedOID;

        vm.expectRevert(
            abi.encodeWithSelector(ErrorsLib.TokenIdentityNotManagedByCaller.selector, suppliedOID, deployer)
        );
        _deploySuite(salt, tokenDetails, _createEmptyClaimDetails());
        assertEq(trexFactory.getToken(salt), address(0), "the salt must stay free for the issuer");
    }

    /// @notice The auto-mint path is gated on the factory holding ASSET_DEPLOYER at the IdentityFactory's
    ///         own authority. Strip the role and a deploy that leaves ONCHAINID at zero must revert from
    ///         inside `createIdentityFor`, not silently fall back to a zero OID.
    /// @dev Locks the deploy-time prerequisite documented on `TREXFactory._deployToken` and bundled by
    ///      `AccessManagerSetupLib.setupIdentityFactoryPolicy`. The suite grants this role in
    ///      `_deployFactories`, so the test has to revoke it first.
    function test_deployTREXSuite_RevertWhen_FactoryLacksTokenOidMinter() public {
        // Revoked as the test contract, which is the AccessManager admin (see AccessManagerHelper).
        platformManager.revokeRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        assertEq(tokenDetails.ONCHAINID, address(0), "Test only covers the auto-mint path");

        vm.expectRevert(
            abi.encodeWithSelector(
                Errors.NotAuthorizedForIdentityType.selector,
                address(trexFactory),
                IdentityTypes.ASSET,
                RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER)
            )
        );
        _deploySuite("no-oid-minter-salt", tokenDetails, _createEmptyClaimDetails());
    }

    /// @notice A revoked binding no longer resolves: the IdentityFactory would answer no identity for the live
    ///         token, so a supplied ONCHAINID bound to the token and then revoked is refused.
    function test_deployTREXSuite_RevertWhen_SuppliedONCHAINIDBindingIsRevoked() public {
        string memory salt = "revoked-token-salt";
        address predictedToken = _predictSuiteAddress(salt, "Token");
        bytes memory tokenAccount = InteroperableAddress.formatEvmV1(block.chainid, predictedToken);

        // ASSET identities cannot revoke their account, so a revocable INDIVIDUAL identity stands in.
        address suppliedOID = address(_deployIdentity(predictedToken, "revoked-token-identity"));
        vm.prank(suppliedOID);
        idFactory.revokeAccount(tokenAccount);
        assertEq(idFactory.getIdentity(tokenAccount), address(0), "the revoked binding must not resolve");

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.ONCHAINID = suppliedOID;

        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, predictedToken, suppliedOID));
        _deploySuite(salt, tokenDetails, _createEmptyClaimDetails());
    }

    /// @notice The ASSET_DEPLOYER gate covers minting only. With the role revoked, a caller-supplied
    ///         ONCHAINID must still deploy, since that path never calls `createIdentityFor`.
    function test_deployTREXSuite_Succeeds_WithoutTokenOidMinter_WhenONCHAINIDSupplied() public {
        platformManager.revokeRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));

        address suppliedOID = _bindTokenIdentity("no-oid-minter-supplied-salt", deployer);
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.ONCHAINID = suppliedOID;

        _deploySuite("no-oid-minter-supplied-salt", tokenDetails, _createEmptyClaimDetails());

        Token deployedToken = Token(trexFactory.getToken("no-oid-minter-supplied-salt"));
        assertEq(deployedToken.onchainID(), suppliedOID, "Supplied ONCHAINID must survive the missing role");
    }

    /// @notice The token's CREATE3 address is public before the suite exists, and the
    ///         IdentityFactory's ASSET binding is write-once. Another ASSET_DEPLOYER can bind that
    ///         address to its own identity first. The auto-mint path fails loudly inside
    ///         `createIdentityFor`, but a caller-supplied ONCHAINID skips that call, so `_deployToken`
    ///         checks the binding itself rather than deploying onto a squatted address.
    function test_deployTREXSuite_RevertWhen_PredictedTokenBoundToAnotherIdentity() public {
        string memory salt = "squatted-token-salt";
        address predictedToken = _predictSuiteAddress(salt, "Token");

        // A second holder of ASSET_DEPLOYER binds the predicted address before the suite deploys.
        address squatter = makeAddr("Squatter");
        _grantAssetDeployerRole(squatter);
        Structs.KeyParam[] memory squatterKeys = new Structs.KeyParam[](1);
        squatterKeys[0] = _ecdsaKey(squatter, KeyPurposes.MANAGEMENT);
        vm.prank(squatter);
        address squattedIdentity =
            idFactory.createIdentityFor(predictedToken, IdentityTypes.ASSET, "squatter-salt", squatterKeys);

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        address suppliedOID = makeAddr("SuppliedOID");
        tokenDetails.ONCHAINID = suppliedOID;

        assertEq(
            idFactory.getIdentity(InteroperableAddress.formatEvmV1(block.chainid, predictedToken)), squattedIdentity
        );
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.TokenIdentityNotBound.selector, predictedToken, suppliedOID));
        _deploySuite(salt, tokenDetails, _createEmptyClaimDetails());
    }

    /// @notice An INDIVIDUAL or CORPORATE identity binds any account set as its only MANAGEMENT key. With
    ///         creation for others open to anyone, a stranger could bind the predicted token address first
    ///         and the suite could never deploy on that salt, so the reference policy keeps them off the
    ///         public role.
    function test_registerIdentityTypePolicies_StrangerCannotBindThePredictedTokenAddress() public {
        address predictedToken = _predictSuiteAddress("squat-by-stranger-salt", "Token");
        address stranger = makeAddr("Stranger");
        Structs.KeyParam[] memory tokenKeys = new Structs.KeyParam[](1);
        tokenKeys[0] = _ecdsaKey(predictedToken, KeyPurposes.MANAGEMENT);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(
                Errors.NotAuthorizedForIdentityType.selector, stranger, IdentityTypes.INDIVIDUAL, _identityIssuerRole()
            )
        );
        idFactory.createIdentityFor(predictedToken, IdentityTypes.INDIVIDUAL, "squat-individual", tokenKeys);

        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSelector(
                Errors.NotAuthorizedForIdentityType.selector, stranger, IdentityTypes.CORPORATE, _identityIssuerRole()
            )
        );
        idFactory.createIdentityFor(predictedToken, IdentityTypes.CORPORATE, "squat-corporate", tokenKeys);
    }

    /// @notice Pre-creating the token identity and passing it in is the normal flow, so a binding that
    ///         already resolves to the supplied ONCHAINID must deploy rather than trip the guard.
    function test_deployTREXSuite_Succeeds_WhenPredictedTokenBoundToSuppliedONCHAINID() public {
        string memory salt = "prebound-token-salt";
        address predictedToken = _predictSuiteAddress(salt, "Token");

        _grantAssetDeployerRole(address(this));
        Structs.KeyParam[] memory ownerKeys = new Structs.KeyParam[](1);
        ownerKeys[0] = _ecdsaKey(deployer, KeyPurposes.MANAGEMENT);
        address boundIdentity =
            idFactory.createIdentityFor(predictedToken, IdentityTypes.ASSET, "prebound-salt", ownerKeys);

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.ONCHAINID = boundIdentity;

        _deploySuite(salt, tokenDetails, _createEmptyClaimDetails());

        Token deployedToken = Token(trexFactory.getToken(salt));
        assertEq(address(deployedToken), predictedToken, "Deployed Token must land on the predicted address");
        assertEq(deployedToken.onchainID(), boundIdentity, "Token.onchainID must equal the pre-bound identity");
    }

    // ============ AccessManagerSetupLib.setupIdentityFactoryPolicy() Tests ============

    /// @notice The helper must be sufficient wiring on its own: starting from a fully unwired state
    ///         (ASSET unregistered on the IdentityFactory, factory holding no ASSET_DEPLOYER), the
    ///         single call restores the auto-mint path end to end.
    /// @dev Nothing in production calls this helper — it exists for deployers, and `TREXFactory._deployToken`
    ///      points at it — so without a test it would rot silently against IdentityFactory changes.
    /// @dev Teardown and the helper both run as the test contract, which is the AccessManager admin and
    ///      therefore satisfies the helper's two documented reachability conditions: it can call the
    ///      `restricted` `setIdentityTypePolicy`, and it is ASSET_DEPLOYER's role admin.
    function test_setupIdentityFactoryPolicy_RestoresAutoMintPath() public {
        // Undo both prerequisites the suite wires by hand in `_registerIdentityTypePolicies` and
        // `_deployFactories`. Removing the policy unregisters the type, so even a role holder is
        // rejected.
        idFactory.removeIdentityTypePolicy(IdentityTypes.ASSET);
        platformManager.revokeRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));

        AccessManagerSetupLib.setupIdentityFactoryPolicy(
            platformManager, idFactory, address(trexFactory), _assetDeployerRole()
        );

        (uint64 roleId, bool selfDeployable,,) = idFactory.getIdentityTypePolicy(IdentityTypes.ASSET);
        assertEq(
            roleId,
            RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER),
            "ASSET minting must be gated behind ASSET_DEPLOYER"
        );
        assertFalse(selfDeployable, "A token must not be able to self-deploy its own OID");

        (bool isMember, uint32 executionDelay) =
            platformManager.hasRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));
        assertTrue(isMember, "TREX factory must hold ASSET_DEPLOYER after the helper call");
        // Auto-mint is a direct call from inside deployTREXSuite; a delay would make it unschedulable.
        assertEq(executionDelay, NO_EXECUTION_DELAY, "ASSET_DEPLOYER must be granted without execution delay");

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        assertEq(tokenDetails.ONCHAINID, address(0), "Test only covers the auto-mint path");

        _deploySuite("setup-policy-salt", tokenDetails, _createEmptyClaimDetails());

        Token deployedToken = Token(trexFactory.getToken("setup-policy-salt"));
        assertNotEq(deployedToken.onchainID(), address(0), "Auto-mint must have produced a token OID");
        assertEq(
            _identityOf(address(deployedToken)),
            deployedToken.onchainID(),
            "Token OID must match the IdentityFactory-registered identity for the deployed Token address"
        );
    }

    /// @notice Locks the footgun the helper's NatSpec warns about: `createIdentityFor` resolves
    ///         ASSET_DEPLOYER against the IdentityFactory's own `authority()`, so passing any other
    ///         manager grants the role somewhere the check never looks and auto-mint still reverts.
    function test_setupIdentityFactoryPolicy_RevertWhen_RoleGrantedOnForeignAuthority() public {
        idFactory.removeIdentityTypePolicy(IdentityTypes.ASSET);
        platformManager.revokeRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));

        // Not the IdentityFactory's authority. The policy write still lands (that call is routed by the
        // factory's real authority), but the grant is stranded on this manager.
        AccessManager foreignManager = new AccessManager(address(this));
        AccessManagerSetupLib.setupIdentityFactoryPolicy(
            foreignManager, idFactory, address(trexFactory), _assetDeployerRole()
        );

        (bool isMemberOnForeign,) =
            foreignManager.hasRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));
        assertTrue(isMemberOnForeign, "Grant must have landed on the foreign manager");
        (bool isMemberOnAuthority,) =
            platformManager.hasRole(RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), address(trexFactory));
        assertFalse(isMemberOnAuthority, "Grant must be absent from the authority the factory actually checks");

        vm.expectRevert(
            abi.encodeWithSelector(
                Errors.NotAuthorizedForIdentityType.selector,
                address(trexFactory),
                IdentityTypes.ASSET,
                RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER)
            )
        );
        _deploySuite("foreign-authority-salt", _createEmptyTokenDetails(), _createEmptyClaimDetails());
    }

    /// @notice IR must be owned by the suite AccessManager, with no agent role granted by the factory
    function test_deployTREXSuite_IR_OwnershipAndAgents_SetAtInit() public {
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("ir-init-salt", tokenDetails, claimDetails);

        Token deployedToken = Token(trexFactory.getToken("ir-init-salt"));
        TREXRegistry ir = TREXRegistry(address(deployedToken.identityRegistry()));

        assertEq(
            IAccessManaged(address(ir)).authority(), address(suiteManager), "IR owner must be the suite AccessManager"
        );

        assertFalse(_hasAgentRole(address(deployedToken)), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(bob), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(charlie), "factory must not grant AGENT");
    }

    /// @notice End-to-end guard: with a fully-populated `_claimTopics`, `_issuers`,
    ///         `_complianceModules` + `_complianceSettings`, and the auto-OID path
    ///         (`ONCHAINID == address(0)`), every configuration item must land at init time, all six
    ///         suite contracts must end up owned by the suite AccessManager, and the factory must hold
    ///         no role on any suite contract.
    function test_deployTREXSuite_FullConfig_FactoryOwnsNothing() public {
        (address testModuleAddr, address issuerAddr) = _runFullConfigDeploy("full-config-salt");
        _assertFullConfigSuite("full-config-salt", testModuleAddr, issuerAddr);
    }

    /// @notice Builds and submits a fully-populated `TokenDetails` + `ClaimDetails` to the factory.
    function _runFullConfigDeploy(string memory salt) internal returns (address testModuleAddr, address issuerAddr) {
        // Deploy TestModule (implementation + proxy) so the configured module passes isPlugAndPlay
        TestModule testModuleImplementation = new TestModule();
        ModuleProxy testModuleProxy =
            new ModuleProxy(address(testModuleImplementation), abi.encodeCall(TestModule.initialize, ()));
        testModuleAddr = address(testModuleProxy);

        // Issuer for the TIR + claim topic. The TIR only records the address.
        issuerAddr = Utils.addressWithCode("tirClaimIssuer");

        address[] memory complianceModules = new address[](1);
        complianceModules[0] = testModuleAddr;
        bytes[] memory complianceSettings = new bytes[](1);
        complianceSettings[0] = abi.encodeWithSignature("blockModule(bool)", true);

        uint256[] memory claimTopics = new uint256[](1);
        claimTopics[0] = 1;
        address[] memory issuers = new address[](1);
        issuers[0] = issuerAddr;
        uint256[][] memory issuerClaims = new uint256[][](1);
        uint256[] memory claims = new uint256[](1);
        claims[0] = 1;
        issuerClaims[0] = claims;

        _deploySuite(
            salt,
            ITREXFactory.TokenDetails({
                name: "Token name",
                symbol: "SYM",
                decimals: 8,
                irs: address(0),
                ONCHAINID: address(0),
                complianceModules: complianceModules,
                complianceSettings: complianceSettings,
                accessManager: address(suiteManager),
                accessManagerAdmin: address(0)
            }),
            ITREXFactory.ClaimDetails({ claimTopics: claimTopics, issuers: issuers, issuerClaims: issuerClaims })
        );
    }

    /// @notice Verifies that every config item landed at init time and the factory holds no role on any
    ///         suite contract. Split out of the test body so the function fits inside the stack budget.
    function _assertFullConfigSuite(string memory salt, address testModuleAddr, address issuerAddr) internal view {
        Token deployedToken = Token(trexFactory.getToken(salt));
        TREXRegistry ir = TREXRegistry(address(deployedToken.identityRegistry()));
        _assertFullConfigOwnership(deployedToken, ir);
        _assertFullConfigInitState(deployedToken, ir, testModuleAddr, issuerAddr);
    }

    /// @notice All 6 suite contracts must report the suite AccessManager as their authority.
    function _assertFullConfigOwnership(Token deployedToken, TREXRegistry ir) internal view {
        assertEq(
            IAccessManaged(address(ir.topicsRegistry())).authority(),
            address(suiteManager),
            "CTR authority must be the suite AccessManager"
        );
        assertEq(
            IAccessManaged(address(ir.issuersRegistry())).authority(),
            address(suiteManager),
            "TIR authority must be the suite AccessManager"
        );
        assertEq(
            IAccessManaged(address(ir.identityStorage())).authority(),
            address(suiteManager),
            "IRS authority must be the suite AccessManager"
        );
        assertEq(
            IAccessManaged(address(ir)).authority(),
            address(suiteManager),
            "IR authority must be the suite AccessManager"
        );
        assertEq(
            IAccessManaged(address(deployedToken.compliance())).authority(),
            address(suiteManager),
            "MC authority must be the suite AccessManager"
        );
        assertEq(
            IAccessManaged(address(deployedToken)).authority(),
            address(suiteManager),
            "Token authority must be the suite AccessManager"
        );
    }

    /// @notice Topics, issuers, agents, modules, settings, OID, IRS binding all in place at init time.
    function _assertFullConfigInitState(
        Token deployedToken,
        TREXRegistry ir,
        address testModuleAddr,
        address issuerAddr
    ) internal view {
        TREXRegistry ctr = TREXRegistry(address(ir.topicsRegistry()));
        uint256[] memory storedTopics = ctr.getClaimTopics();
        assertEq(storedTopics.length, 1, "CTR must have the configured claim topic");
        assertEq(storedTopics[0], 1, "CTR topic must match input");

        TREXRegistry tir = TREXRegistry(address(ir.issuersRegistry()));
        assertTrue(tir.isTrustedIssuer(issuerAddr), "TIR must have the configured issuer registered");

        IdentityRegistryStorage irs = IdentityRegistryStorage(address(ir.identityStorage()));
        address[] memory linkedIRs = irs.linkedIdentityRegistries();
        assertEq(linkedIRs.length, 1, "IRS must have the deployed IR bound at init time");
        assertEq(linkedIRs[0], address(ir), "IRS.linkedIdentityRegistries[0] must match the deployed IR");

        assertFalse(_hasAgentRole(address(deployedToken)), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(alice), "factory must not grant AGENT");

        ModularCompliance mc = ModularCompliance(address(deployedToken.compliance()));
        assertEq(mc.getTokenBound(), address(deployedToken), "MC must be bound to the deployed Token at init time");
        assertTrue(mc.isModuleBound(testModuleAddr), "Configured compliance module must be bound at init time");
        assertTrue(
            TestModule(testModuleAddr).getBlockedTransfers(address(mc)),
            "Configured compliance setting must be applied to the module at init time"
        );

        assertNotEq(deployedToken.onchainID(), address(0), "Token OID must be wired in at init time");
        assertEq(
            _identityOf(address(deployedToken)),
            deployedToken.onchainID(),
            "Token OID must match the IdentityFactory-registered identity for the deployed Token address"
        );
        assertFalse(_hasAgentRole(bob), "factory must not grant AGENT");
    }

    /// @notice deployTREXSuite must grant the AGENT role to nobody: not the token, not the IR, not any
    ///         account; the issuer grants what the suite needs afterwards
    function test_deployTREXSuite_GrantsNoAgentRole() public {
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });

        assertFalse(_hasAgentRole(alice), "precondition: irAgent must not hold AGENT yet");
        assertFalse(_hasAgentRole(bob), "precondition: tokenAgent must not hold AGENT yet");

        _deploySuite("agent-grant-salt", tokenDetails, _createEmptyClaimDetails());

        Token deployedToken = Token(trexFactory.getToken("agent-grant-salt"));
        address ir = address(deployedToken.identityRegistry());

        assertFalse(_hasAgentRole(address(deployedToken)), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(ir), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(alice), "factory must not grant AGENT");
        assertFalse(_hasAgentRole(bob), "factory must not grant AGENT");
    }

    // ============ getToken() Tests ============

    function test_getToken_ReturnsTokenAddress() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("salt2", tokenDetails, claimDetails);

        address tokenAddress = trexFactory.getToken("salt2");
        assertNotEq(tokenAddress, address(0), "Token address should not be zero");
    }

    // ============ constructor() Tests ============

    function test_constructor_RevertWhen_AccessManagerZeroAddress() public {
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AccessManagerNotAContract.selector, address(0)));
        new TREXFactory(
            address(trexImplementationAuthority), address(idFactory), address(trustedGatewayRegistry), address(0)
        );
    }

    function test_constructor_RevertWhen_AccessManagerHasNoCode() public {
        address eoa = makeAddr("NotAManager");
        vm.expectRevert(abi.encodeWithSelector(ErrorsLib.AccessManagerNotAContract.selector, eoa));
        new TREXFactory(address(trexImplementationAuthority), address(idFactory), address(trustedGatewayRegistry), eoa);
    }

    function test_constructor_RevertWhen_TrustedGatewayRegistryZeroAddress() public {
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        new TREXFactory(address(trexImplementationAuthority), address(idFactory), address(0), address(platformManager));
    }

    // ============ setImplementationAuthority() Tests ============

    function test_setImplementationAuthority_RevertWhen_ZeroAddress() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        trexFactory.setImplementationAuthority(address(0));
    }

    /// @dev A real authority cannot be incomplete: its constructor rejects a zero implementation. The
    ///      factory's guard therefore only fires for an authority-shaped contract reporting empty beacons.
    function test_setImplementationAuthority_RevertWhen_IncompleteIA() public {
        EmptyBeaconsAuthority incompleteIA = new EmptyBeaconsAuthority();

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.InvalidImplementationAuthority.selector);
        trexFactory.setImplementationAuthority(address(incompleteIA));
    }

    function test_setImplementationAuthority_Success() public {
        // Deploy a complete IA using the helper
        TREXImplementationAuthority newIA = _deployTREXImplementationAuthority();

        vm.prank(deployer);
        trexFactory.setImplementationAuthority(address(newIA));

        assertEq(trexFactory.getImplementationAuthority(), address(newIA), "Implementation Authority should be updated");
    }

    function test_deployTREXSuite_RevertWhen_CREATE2Fails() public {
        // Deploy test factory that invoke the internal functon _deploy
        TestTREXFactory testFactory = new TestTREXFactory(
            address(trexImplementationAuthority),
            address(idFactory),
            address(trustedGatewayRegistry),
            address(platformManager)
        );

        // Use empty bytecode so the CREATE2 will return address(0)
        bytes memory emptyBytecode = new bytes(0);

        vm.expectRevert(); // Should revert from the assembly revert(0, 0) because CREATE2 will return address(0) so the extcodesize(address(0)) = 0
        testFactory.testDeploy("test-salt-empty", emptyBytecode);
    }

    // ============ setIdFactory() Tests ============

    function test_setIdFactory_RevertWhen_ZeroAddress() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        trexFactory.setIdFactory(address(0));
    }

    function test_setIdFactory_Success() public {
        IdentityFactory newIdFactory = _newIdentityFactory();

        vm.prank(deployer);
        trexFactory.setIdFactory(address(newIdFactory));

        assertEq(trexFactory.getIdFactory(), address(newIdFactory), "IdentityFactory should be updated");
    }

    /// @notice A fresh storage is pinned to the factory's IdentityFactory and binds the new registry without asking
    ///         its factory, so a suite whose registry beacon resolves through another IdentityFactory is refused
    ///         instead of deployed with two factories that disagree.
    function test_deployTREXSuite_RevertWhen_TheRegistryUsesAnotherIdentityFactory() public {
        IdentityFactory otherIdFactory = _newIdentityFactory();
        ITREXImplementationAuthority.SuiteImplementations memory implementations = _suiteImplementations();
        implementations.trexRegistryImplementation = address(new TREXRegistry(address(otherIdFactory)));
        vm.prank(deployer);
        trexImplementationAuthority.publishAndUpgrade(VersionLib.pack(5, 0, 1), implementations);

        vm.prank(deployer);
        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.IdentityFactoryMismatch.selector, address(idFactory), address(otherIdFactory)
            )
        );
        trexFactory.deployTREXSuite("mismatched-factory", _createEmptyTokenDetails(), _createEmptyClaimDetails());
    }

    // ============ setTrustedGatewayRegistry() Tests ============

    function test_setTrustedGatewayRegistry_RevertWhen_ZeroAddress() public {
        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        trexFactory.setTrustedGatewayRegistry(address(0));
    }

    function test_setTrustedGatewayRegistry_RevertWhen_NotOwner() public {
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, alice));
        vm.prank(alice);
        trexFactory.setTrustedGatewayRegistry(makeAddr("OtherRegistry"));
    }

    function test_setTrustedGatewayRegistry_Success() public {
        TrustedGatewayRegistry newRegistry = new TrustedGatewayRegistry(address(platformManager));

        vm.expectEmit(false, false, false, true, address(trexFactory));
        emit EventsLib.TrustedGatewayRegistrySet(address(newRegistry));
        vm.prank(deployer);
        trexFactory.setTrustedGatewayRegistry(address(newRegistry));

        assertEq(trexFactory.getTrustedGatewayRegistry(), address(newRegistry), "Registry should be updated");
    }

    /// @dev The registry a token resolves gateway trust against is the factory's at deployment time. A
    ///      later move on the factory reaches new tokens only: an already deployed token keeps its own.
    function test_deployTREXSuite_WiresTheFactoryRegistryIntoTheToken() public {
        Token earlier = _deploySuiteAndGetToken("registry-before");
        assertEq(earlier.trustedGatewayRegistry(), address(trustedGatewayRegistry));

        TrustedGatewayRegistry newRegistry = new TrustedGatewayRegistry(address(platformManager));
        vm.prank(deployer);
        trexFactory.setTrustedGatewayRegistry(address(newRegistry));

        Token later = _deploySuiteAndGetToken("registry-after");
        assertEq(later.trustedGatewayRegistry(), address(newRegistry));
        assertEq(earlier.trustedGatewayRegistry(), address(trustedGatewayRegistry));
    }

    function _deploySuiteAndGetToken(string memory salt) private returns (Token) {
        _deploySuite(salt, _createEmptyTokenDetails(), _createEmptyClaimDetails());
        return Token(trexFactory.getToken(salt));
    }

    /// @notice Should revert when the CREATE3 target address already contains code
    function test_deployTREXSuite_RevertWhen_Create3AddressCollides() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        string memory salt = "collision-salt";

        // The first contract deployed by deployTREXSuite is the IRS. Pre-populating code at its
        // predicted CREATE3 address makes the inner CREATE return zero, so the deploy reverts.
        vm.etch(_predictSuiteAddress(salt, "IRS"), hex"60006000");

        vm.prank(deployer);
        vm.expectRevert();
        trexFactory.deployTREXSuite(salt, tokenDetails, claimDetails);
    }

    /// @notice Should deploy TREX suite when irs is provided (not address(0))
    function test_deployTREXSuite_Success_WithProvidedIRS() public {
        // First deploy a TREX suite to get an IRS that's already properly set up
        ITREXFactory.TokenDetails memory tempTokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory tempClaimDetails = _createEmptyClaimDetails();

        _deploySuite("temp-salt", tempTokenDetails, tempClaimDetails);

        // Get the IRS from the deployed token's identity registry
        address tempTokenAddress = trexFactory.getToken("temp-salt");
        Token tempToken = Token(tempTokenAddress);
        address irAddress = address(tempToken.identityRegistry());
        IERC3643IdentityRegistry ir = IERC3643IdentityRegistry(irAddress);
        address deployedIRS = address(ir.identityStorage());

        require(deployedIRS != address(0), "IRS should be deployed");

        // Wire bindIdentityRegistry -> IRS_BINDER on the reused IRS. The factory never binds: the
        // issuer binds the new registry after the deploy with IRS_BINDER of its own.
        _setupStorageRoles(deployedIRS);

        // Sanity: the factory holds neither OWNER nor IRS_BINDER going into the reused-IRS deploy.
        (bool hasOwner,) = suiteManager.hasRole(_role(RolesLib.Role.OWNER), address(trexFactory));
        (bool hasBinder,) = suiteManager.hasRole(_role(RolesLib.Role.IRS_BINDER), address(trexFactory));
        assertFalse(hasOwner, "Factory must not hold standing OWNER");
        assertFalse(hasBinder, "Factory must not hold standing IRS_BINDER before deploy");

        // Now use the deployed IRS in a new deployment
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: "Token name",
            symbol: "SYM",
            decimals: 8,
            irs: deployedIRS, // Use provided IRS instead of address(0)
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(suiteManager),
            accessManagerAdmin: address(0)
        });
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        _deploySuite("salt-irs", tokenDetails, claimDetails);

        address tokenAddress = trexFactory.getToken("salt-irs");
        assertNotEq(tokenAddress, address(0), "Token should be deployed");

        // Verify both tokens share the same identity registry storage
        Token newToken = Token(tokenAddress);
        IERC3643IdentityRegistry newIR = newToken.identityRegistry();
        IERC3643IdentityRegistry tempIR = tempToken.identityRegistry();
        assertEq(
            address(newIR.identityStorage()),
            address(tempIR.identityStorage()),
            "Both tokens should share the same identity registry storage"
        );

        // Reused-IRS path leaves binding to the issuer (regression guard)
        IdentityRegistryStorage reusedIRS = IdentityRegistryStorage(deployedIRS);
        assertEq(reusedIRS.linkedIdentityRegistries().length, 1, "factory must not bind the new IR");
        _grantIRSBinderRole(address(this));
        reusedIRS.bindIdentityRegistry(address(newIR));
        address[] memory linked = reusedIRS.linkedIdentityRegistries();
        assertEq(linked.length, 2, "Reused IRS should have both old and new IR bound");

        bool sawOld;
        bool sawNew;
        for (uint256 i = 0; i < linked.length; i++) {
            if (linked[i] == address(tempIR)) sawOld = true;
            if (linked[i] == address(newIR)) sawNew = true;
        }
        assertTrue(sawOld, "Reused IRS should still have the old IR bound");
        assertTrue(sawNew, "Reused IRS should have the new IR bound");

        // The factory holds no privilege over the IRS at any point: it never granted itself IRS_BINDER.
        (bool stillBinder,) = suiteManager.hasRole(_role(RolesLib.Role.IRS_BINDER), address(trexFactory));
        assertFalse(stillBinder, "Factory must not retain IRS_BINDER after deploy");
        (bool stillOwner,) = suiteManager.hasRole(_role(RolesLib.Role.OWNER), address(trexFactory));
        assertFalse(stillOwner, "Factory must not hold standing OWNER on the IRS");
    }

    // ============ AccessManagerSetupLib.setupTREXImplementationAuthorityRoles() Tests ============

    /// @notice Wires the 3 TREXImplementationAuthority version selectors to the VERSION_MANAGER role.
    function test_setupTREXImplementationAuthorityRoles_MapsSelectorsToVersionManager() public {
        address authority = address(trexImplementationAuthority);

        AccessManagerSetupLib.setupTREXImplementationAuthorityRoles(platformManager, authority, _versionManagerRole());

        assertEq(
            platformManager.getTargetFunctionRole(authority, TREXImplementationAuthority.publish.selector),
            RolesLib.platform(RolesLib.PlatformRole.VERSION_MANAGER),
            "publish must be mapped to VERSION_MANAGER"
        );
        assertEq(
            platformManager.getTargetFunctionRole(authority, TREXImplementationAuthority.upgrade.selector),
            RolesLib.platform(RolesLib.PlatformRole.VERSION_MANAGER),
            "upgrade must be mapped to VERSION_MANAGER"
        );
        assertEq(
            platformManager.getTargetFunctionRole(authority, TREXImplementationAuthority.publishAndUpgrade.selector),
            RolesLib.platform(RolesLib.PlatformRole.VERSION_MANAGER),
            "publishAndUpgrade must be mapped to VERSION_MANAGER"
        );
    }

    // ============ fresh manager Tests ============

    /// @notice A fresh manager lays the suite out as it is initialized, with the issuer's admin as its only
    ///         admin. The factory never holds a role on it, before or after the deploy.
    function test_deployTREXSuite_FreshManagerIsOperableAndTheFactoryHoldsNoRoleOnIt() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.accessManager = address(0);
        tokenDetails.accessManagerAdmin = alice;
        _deploySuite("own-manager", tokenDetails, _createEmptyClaimDetails());

        Token token = Token(trexFactory.getToken("own-manager"));
        TREXAccessManager manager = TREXAccessManager(token.authority());
        uint32 domainId = manager.domainOf(address(token));

        assertEq(manager.domainName(domainId), tokenDetails.name, "the domain is named after the token");
        assertEq(
            manager.getTargetFunctionRole(address(token), IERC3643.mint.selector),
            RolesLib.forDomain(domainId, RolesLib.Role.AGENT_MINTER),
            "mint lands on AGENT_MINTER of the suite domain"
        );
        (bool issuerIsAdmin,) = manager.hasRole(AccessManagerSetupLib.ADMIN_ROLE, alice);
        (bool factoryIsAdmin,) = manager.hasRole(AccessManagerSetupLib.ADMIN_ROLE, address(trexFactory));
        assertTrue(issuerIsAdmin, "accessManagerAdmin must hold ADMIN_ROLE");
        assertFalse(factoryIsAdmin, "the factory must never hold ADMIN_ROLE");
    }

    // ============ AccessManagerSetupLib.setupTREXFactoryRoles() Tests ============

    /// @notice The deploy selectors land on the suite deployer role, and each setter on the role that owns its subject.
    function test_setupTREXFactoryRoles_GivesEachSetterToTheRoleThatOwnsItsSubject() public view {
        address factory = address(trexFactory);
        assertEq(
            platformManager.getTargetFunctionRole(factory, ITREXFactory.deployTREXSuite.selector), _suiteDeployerRole()
        );
        assertEq(
            platformManager.getTargetFunctionRole(factory, ITREXFactory.deployTREXSuiteIsolated.selector),
            _suiteDeployerRole()
        );
        assertEq(
            platformManager.getTargetFunctionRole(factory, ITREXFactory.setImplementationAuthority.selector),
            _versionManagerRole(),
            "the code new suites run belongs to the version manager"
        );
        assertEq(
            platformManager.getTargetFunctionRole(factory, ITREXFactory.setTrustedGatewayRegistry.selector),
            _interopManagerRole(),
            "the bridges new tokens trust belong to the interop manager"
        );
        assertEq(
            platformManager.getTargetFunctionRole(factory, ITREXFactory.setIdFactory.selector),
            _platformOwnerRole(),
            "who creates token identities belongs to the platform owner"
        );
    }

    /// @notice The suite deployer role may be none of the three setter roles.
    function test_setupTREXFactoryRoles_RevertWhen_SuiteDeployerIsASetterRole() public {
        uint64 deployerRole = _suiteDeployerRole();

        vm.expectRevert(ErrorsLib.SuiteDeployerCannotConfigureFactory.selector);
        this.setupFactoryRolesExternally(deployerRole, deployerRole, _interopManagerRole(), _platformOwnerRole());

        vm.expectRevert(ErrorsLib.SuiteDeployerCannotConfigureFactory.selector);
        this.setupFactoryRolesExternally(deployerRole, _versionManagerRole(), deployerRole, _platformOwnerRole());

        vm.expectRevert(ErrorsLib.SuiteDeployerCannotConfigureFactory.selector);
        this.setupFactoryRolesExternally(deployerRole, _versionManagerRole(), _interopManagerRole(), deployerRole);
    }

    /// @notice A suite deployer that is a manager admin could grant itself every setter role.
    function test_setupTREXFactoryRoles_RevertWhen_SuiteDeployerIsAdmin() public {
        vm.expectRevert(ErrorsLib.SuiteDeployerCannotConfigureFactory.selector);
        this.setupFactoryRolesExternally(
            AccessManagerSetupLib.ADMIN_ROLE, _versionManagerRole(), _interopManagerRole(), _platformOwnerRole()
        );
    }

    /// @notice An admin can do everything anyway, so a setter role may be the admin role.
    function test_setupTREXFactoryRoles_AcceptsAdminAsASetterRole() public {
        this.setupFactoryRolesExternally(
            _suiteDeployerRole(), _versionManagerRole(), _interopManagerRole(), AccessManagerSetupLib.ADMIN_ROLE
        );

        assertEq(
            platformManager.getTargetFunctionRole(address(trexFactory), ITREXFactory.setIdFactory.selector),
            AccessManagerSetupLib.ADMIN_ROLE
        );
    }

    function test_setupTREXFactoryRoles_RevertWhen_AnyRoleIsPublic() public {
        uint64 publicRole = AccessManagerSetupLib.PUBLIC_ROLE;

        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupFactoryRolesExternally(publicRole, _versionManagerRole(), _interopManagerRole(), _platformOwnerRole());

        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupFactoryRolesExternally(_suiteDeployerRole(), publicRole, _interopManagerRole(), _platformOwnerRole());

        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupFactoryRolesExternally(_suiteDeployerRole(), _versionManagerRole(), publicRole, _platformOwnerRole());

        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupFactoryRolesExternally(_suiteDeployerRole(), _versionManagerRole(), _interopManagerRole(), publicRole);
    }

    /// @notice Every platform setup function takes its role as data and refuses the public role.
    function test_platformSetupFunctions_RevertWhen_RoleIsPublic() public {
        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupIARolesExternally(AccessManagerSetupLib.PUBLIC_ROLE);
        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupGatewayRolesExternally(AccessManagerSetupLib.PUBLIC_ROLE);
        vm.expectRevert(ErrorsLib.PlatformRoleCannotBePublic.selector);
        this.setupIdentityFactoryPolicyExternally(AccessManagerSetupLib.PUBLIC_ROLE);
    }

    /// @notice A platform may pick any id, including a role it names itself.
    function test_platformSetupFunctions_AcceptNamedRoles() public {
        uint64 publisher = RolesLib.platform(bytes32("RELEASE_MANAGER"));
        uint64 bridgeOps = RolesLib.platform(bytes32("BRIDGE_OPS"));
        address authority = address(trexImplementationAuthority);

        AccessManagerSetupLib.setupTREXImplementationAuthorityRoles(platformManager, authority, publisher);
        AccessManagerSetupLib.setupTrustedGatewayRegistryRoles(
            platformManager, address(trustedGatewayRegistry), bridgeOps
        );

        assertEq(
            platformManager.getTargetFunctionRole(authority, TREXImplementationAuthority.publish.selector), publisher
        );
        assertEq(
            platformManager.getTargetFunctionRole(
                address(trustedGatewayRegistry), TrustedGatewayRegistry.setTrustedGateway.selector
            ),
            bridgeOps
        );
    }

    /// @notice An account holding only the suite deployer role deploys through both entry points and is refused
    ///         on every factory setter.
    function test_setupTREXFactoryRoles_SuiteDeployerDeploysButCannotConfigure() public {
        address issuer = makeAddr("issuer");
        _grantSuiteDeployerRole(issuer);
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        vm.prank(issuer);
        trexFactory.deployTREXSuite("issuer-shared", tokenDetails, claimDetails);
        assertNotEq(trexFactory.getToken("issuer-shared"), address(0), "suite deployer must deploy a shared suite");

        vm.prank(issuer);
        trexFactory.deployTREXSuiteIsolated("issuer-isolated", tokenDetails, claimDetails);
        assertNotEq(trexFactory.getToken("issuer-isolated"), address(0), "suite deployer must deploy an isolated suite");

        // Deploy the replacements first: a `new` inside the gated call would absorb the expected revert.
        TREXImplementationAuthority newIA = _deployTREXImplementationAuthority();
        IdentityFactory newIdFactory = _newIdentityFactory();
        TrustedGatewayRegistry newRegistry = new TrustedGatewayRegistry(address(platformManager));

        vm.prank(issuer);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, issuer));
        trexFactory.setImplementationAuthority(address(newIA));

        vm.prank(issuer);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, issuer));
        trexFactory.setIdFactory(address(newIdFactory));

        vm.prank(issuer);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, issuer));
        trexFactory.setTrustedGatewayRegistry(address(newRegistry));
    }

    /// @notice The version manager repoints the implementation authority, and nothing else on the factory.
    function test_setImplementationAuthority_OnlyByTheVersionManager() public {
        address versionManager = makeAddr("versionManager");
        _grantVersionManagerRole(versionManager);
        TREXImplementationAuthority newIA = _deployTREXImplementationAuthority();
        TrustedGatewayRegistry newRegistry = new TrustedGatewayRegistry(address(platformManager));

        vm.prank(versionManager);
        trexFactory.setImplementationAuthority(address(newIA));
        assertEq(trexFactory.getImplementationAuthority(), address(newIA));

        vm.prank(versionManager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, versionManager));
        trexFactory.setTrustedGatewayRegistry(address(newRegistry));
    }

    /// @notice The interop manager repoints the trusted gateway registry, and nothing else on the factory.
    function test_setTrustedGatewayRegistry_OnlyByTheInteropManager() public {
        address interopManager = makeAddr("interopManager");
        _grantInteropManagerRole(interopManager);
        TrustedGatewayRegistry newRegistry = new TrustedGatewayRegistry(address(platformManager));
        IdentityFactory newIdFactory = _newIdentityFactory();

        vm.prank(interopManager);
        trexFactory.setTrustedGatewayRegistry(address(newRegistry));
        assertEq(trexFactory.getTrustedGatewayRegistry(), address(newRegistry));

        vm.prank(interopManager);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, interopManager));
        trexFactory.setIdFactory(address(newIdFactory));
    }

    /// @notice The platform owner repoints the identity factory, and nothing else on the factory.
    function test_setIdFactory_OnlyByThePlatformOwner() public {
        address platformOwner = makeAddr("platformOwner");
        _grantPlatformOwnerRole(platformOwner);
        IdentityFactory newIdFactory = _newIdentityFactory();
        TREXImplementationAuthority newIA = _deployTREXImplementationAuthority();

        vm.prank(platformOwner);
        trexFactory.setIdFactory(address(newIdFactory));
        assertEq(trexFactory.getIdFactory(), address(newIdFactory));

        vm.prank(platformOwner);
        vm.expectRevert(abi.encodeWithSelector(IAccessManaged.AccessManagedUnauthorized.selector, platformOwner));
        trexFactory.setImplementationAuthority(address(newIA));
    }

    function setupFactoryRolesExternally(
        uint64 suiteDeployerRole,
        uint64 versionManagerRole,
        uint64 interopManagerRole,
        uint64 platformOwnerRole
    ) external {
        AccessManagerSetupLib.setupTREXFactoryRoles(
            platformManager,
            address(trexFactory),
            suiteDeployerRole,
            versionManagerRole,
            interopManagerRole,
            platformOwnerRole
        );
    }

    function setupIARolesExternally(uint64 versionManagerRole) external {
        AccessManagerSetupLib.setupTREXImplementationAuthorityRoles(
            platformManager, address(trexImplementationAuthority), versionManagerRole
        );
    }

    function setupGatewayRolesExternally(uint64 interopManagerRole) external {
        AccessManagerSetupLib.setupTrustedGatewayRegistryRoles(
            platformManager, address(trustedGatewayRegistry), interopManagerRole
        );
    }

    function setupIdentityFactoryPolicyExternally(uint64 assetDeployerRole) external {
        AccessManagerSetupLib.setupIdentityFactoryPolicy(
            platformManager, idFactory, address(trexFactory), assetDeployerRole
        );
    }

    // ============ deployTREXSuite() branch Tests ============

    /// @notice Should revert when tokenDetails.accessManager is the zero address
    function test_deployTREXSuite_RevertWhen_AccessManagerZeroAddress() public {
        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.accessManager = address(0);
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        vm.prank(deployer);
        vm.expectRevert(ErrorsLib.ZeroAddress.selector);
        trexFactory.deployTREXSuite("salt-zero-am", tokenDetails, claimDetails);
    }

    /// @notice Should revert when a reused IRS is governed by a different AccessManager than the suite
    function test_deployTREXSuite_RevertWhen_ReusedIRS_UnderForeignAuthority() public {
        // Deploy a standalone IRS proxy governed by a DIFFERENT AccessManager than the suite's suiteManager
        AccessManager otherAccessManager = new AccessManager(address(this));
        address foreignIRS = address(
            new BeaconProxy(
                trexImplementationAuthority.beacons().irsBeacon,
                abi.encodeCall(
                    IdentityRegistryStorage.init, (address(otherAccessManager), address(0), address(idFactory))
                )
            )
        );

        ITREXFactory.TokenDetails memory tokenDetails = _createEmptyTokenDetails();
        tokenDetails.irs = foreignIRS;
        ITREXFactory.ClaimDetails memory claimDetails = _createEmptyClaimDetails();

        // The storage reports another manager as its authority, so the suite could never be bound to
        // it: the factory rejects the combination up front.
        vm.prank(deployer);
        vm.expectRevert(
            abi.encodeWithSelector(
                ErrorsLib.StorageAuthorityMismatch.selector,
                foreignIRS,
                address(suiteManager),
                address(otherAccessManager)
            )
        );
        trexFactory.deployTREXSuite("salt-authority-mismatch", tokenDetails, claimDetails);

        assertEq(trexFactory.getToken("salt-authority-mismatch"), address(0));
        assertEq(IdentityRegistryStorage(foreignIRS).linkedIdentityRegistries().length, 0);
        (bool binder,) = otherAccessManager.hasRole(_role(RolesLib.Role.IRS_BINDER), address(trexFactory));
        assertFalse(binder);
    }

    /// @dev The `moduleTypes` answer of a plain rule, for the mocked modules above.
    function _ruleOnly() private pure returns (IModule.ModuleType[] memory types) {
        types = new IModule.ModuleType[](1);
        types[0] = IModule.ModuleType.TRANSFER_CHECK;
    }

}

/// @dev An authority-shaped contract whose beacons are all zero, used to exercise the factory's
///      `InvalidImplementationAuthority` guard. A real authority cannot reach this state.
contract EmptyBeaconsAuthority {

    function beacons() external pure returns (ITREXImplementationAuthority.SuiteBeacons memory) {
        return ITREXImplementationAuthority.SuiteBeacons({
            tokenBeacon: address(0),
            trexRegistryBeacon: address(0),
            irsBeacon: address(0),
            mcBeacon: address(0),
            accessManagerBeacon: address(0)
        });
    }

}
