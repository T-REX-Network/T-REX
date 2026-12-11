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

import { IIdentity, Identity } from "@onchain-id/solidity/contracts/Identity.sol";
import { IdentityFactory } from "@onchain-id/solidity/contracts/factory/IdentityFactory.sol";
import { IdentityTypes } from "@onchain-id/solidity/contracts/libraries/IdentityTypes.sol";
import { KeyPurposes } from "@onchain-id/solidity/contracts/libraries/KeyPurposes.sol";
import { KeyTypes } from "@onchain-id/solidity/contracts/libraries/KeyTypes.sol";
import { KeyApprovalModule } from "@onchain-id/solidity/contracts/modules/executors/KeyApprovalModule.sol";
import { ERC734Validator } from "@onchain-id/solidity/contracts/modules/validators/ERC734Validator.sol";
import { ReputationRegistry } from "@onchain-id/solidity/contracts/reputation/ReputationRegistry.sol";
import { Structs } from "@onchain-id/solidity/contracts/storage/Structs.sol";
import { BeaconProxy } from "@openzeppelin/contracts/proxy/beacon/BeaconProxy.sol";
import { UpgradeableBeacon } from "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";
import { Create3 } from "@openzeppelin/contracts/utils/Create3.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { IERC3643IdentityRegistry } from "contracts/ERC-3643/IERC3643IdentityRegistry.sol";
import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { ITREXFactory, TREXFactory } from "contracts/factory/TREXFactory.sol";
import { TrustedGatewayRegistry } from "contracts/interop/TrustedGatewayRegistry.sol";
import { AccessManagerSetupLib } from "contracts/libraries/AccessManagerSetupLib.sol";
import { RolesLib } from "contracts/libraries/RolesLib.sol";
import { VersionLib } from "contracts/libraries/VersionLib.sol";
import {
    ITREXImplementationAuthority,
    TREXImplementationAuthority
} from "contracts/proxy/beacon/TREXImplementationAuthority.sol";
import { IdentityRegistryStorage } from "contracts/registry/implementation/IdentityRegistryStorage.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";
import { Token } from "contracts/token/Token.sol";
import { TREXAccessManager } from "contracts/utils/TREXAccessManager.sol";
import { IdentityModulesHelper } from "test/helpers/IdentityModulesHelper.sol";
import { OnchainIdDeployHelper } from "test/helpers/OnchainIdDeployHelper.sol";

import { AccessManagerHelper } from "test/integration/helpers/AccessManagerHelper.sol";
import { Countries } from "test/integration/helpers/Countries.sol";
import { SingletonProxyDeployer } from "test/unit/helpers/SingletonProxyDeployer.sol";

contract TREXSuiteTest is AccessManagerHelper {

    uint256 public constant CLAIM_TOPIC_1 = uint256(keccak256(abi.encode("CLAIM_TOPIC_1")));
    uint32 public constant NO_DELAY = 0;

    // OnchainID
    Identity public identityImplementation;
    UpgradeableBeacon public identityBeacon;
    IdentityFactory public idFactory;

    // ONCHAINID module singletons. Identity is a SmartAccount with no native ERC-734/735 surface,
    // so every identity installs these to hold keys and claims. The merged ERC734Validator
    // (`validatorModule`) holds the enshrined key registry and backs the claim + ERC-734 getter surface;
    // it is also the Identity implementation's enshrined registry immutable.
    KeyApprovalModule public keyApprovalModule;
    ERC734Validator public validatorModule;
    ReputationRegistry public reputationRegistry;

    // Implementations
    Token tokenImplementation;
    IdentityRegistryStorage identityRegistryStorageImplementation;
    ModularCompliance modularComplianceImplementation;
    TREXAccessManager accessManagerImplementation;
    TREXRegistry trexRegistryImplementation;

    // Factories
    TREXFactory public trexFactory;
    TREXImplementationAuthority public trexImplementationAuthority;

    // TREX Suite
    Token public token;
    /// @dev A claim issuer is now just an Identity of type CLAIM_ISSUER with the ERC734Validator
    ///      installed; ONCHAINID no longer ships a standalone ClaimIssuer contract.
    Identity public claimIssuer;

    // Admin roles
    TrustedGatewayRegistry public trustedGatewayRegistry;

    address public deployer = makeAddr("deployer");
    address public agent = makeAddr("agent");

    // User roles
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public charlie = makeAddr("charlie");
    address public david = makeAddr("david");
    address public another = makeAddr("another");

    IIdentity public aliceIdentity;
    IIdentity public bobIdentity;
    IIdentity public charlieIdentity;

    Account public claimIssuerSigner = makeAccount("claimIssuerSigner");
    Account public aliceSigner = makeAccount("aliceSigner");
    Account public bobSigner = makeAccount("bobSigner");

    function setUp() public virtual {
        _deployAccessManager();
        _deployOnchainId();
        _deployImplementations();
        _deployFactories();

        _grantOwnerRole(deployer);
        _grantOwnerRole(address(this));
        _grantPlatformRoles(deployer);
        _grantPlatformRoles(address(this));
        _grantManagerRoles(deployer);
        _grantAllAgentRoles(agent);

        token = _deployToken("salt", "Token", "TKN");

        _deployIdentities();
        _registerIdentities(token);
    }

    /// @dev Deploys the ONCHAINID stack: the merged ERC734Validator (enshrined key/claim registry), the
    ///      identity implementation bound to it, the IdentityFactory governed by the suite's AccessManager
    ///      that owns the upgradeable beacon, and the module singletons every identity installs. Identity
    ///      types are registered with the factory here because it rejects unregistered types from both
    ///      deploy paths.
    ///
    ///      Deploy order follows the dependency chain: IdentityFactory (no beacon yet) ->
    ///      KeyApprovalModule (no deps) -> ReputationRegistry (needs the factory) -> ERC734Validator
    ///      (needs factory + registry) -> Identity impl (the validator is its enshrined registry
    ///      immutable) -> factory.initializeBeacon (deploys the beacon at its predetermined CREATE3 slot).
    function _deployOnchainId() internal {
        vm.startPrank(deployer);
        idFactory = OnchainIdDeployHelper.deployIdentityFactory(address(accessManager));
        keyApprovalModule = new KeyApprovalModule();
        reputationRegistry = OnchainIdDeployHelper.deployReputationRegistry(address(accessManager), address(idFactory));
        validatorModule = OnchainIdDeployHelper.deployERC734Validator(
            address(accessManager), address(idFactory), address(reputationRegistry)
        );
        identityImplementation = new Identity(address(validatorModule), address(idFactory));
        vm.stopPrank();

        // Registered after the module singletons exist: the per-type module bundles reference them.
        _registerIdentityTypePolicies(idFactory);
        accessManager.grantRole(_identityIssuerRole(), deployer, NO_EXECUTION_DELAY);

        // The factory's beacon owner is the suite AccessManager, so initializeBeacon is restricted;
        // the test contract is the AM admin and drives it.
        idFactory.initializeBeacon(address(identityImplementation));
        identityBeacon = UpgradeableBeacon(idFactory.beacon());

        claimIssuer = _deployClaimIssuer();
    }

    /// @dev Builds a TREXFactory wired to the suite's IdentityFactory and gateway registry. The ASSET
    ///      module bundle is registered on the IdentityFactory per type (`setIdentityTypeModules`), so
    ///      the TREX factory carries no module configuration of its own.
    function _newTREXFactory(address implementationAuthority, address accessManagerAddress)
        internal
        returns (TREXFactory factory)
    {
        vm.startPrank(deployer);
        factory = SingletonProxyDeployer.deployTREXFactory(
            implementationAuthority, address(idFactory), address(trustedGatewayRegistry), accessManagerAddress
        );
        vm.stopPrank();
    }

    /// @dev Deploys an IdentityFactory governed by the suite's AccessManager and registers the identity
    ///      types the suite mints. The factory owns its own beacon (deployed later via initializeBeacon),
    ///      so no beacon is passed here. Tests that need a second, independent global registry call this
    ///      directly.
    function _newIdentityFactory() internal returns (IdentityFactory factory) {
        vm.startPrank(deployer);
        factory = OnchainIdDeployHelper.deployIdentityFactory(address(accessManager));
        vm.stopPrank();

        _registerIdentityTypePolicies(factory);
    }

    /// @dev Registers the identity types the suite mints; the factory rejects unregistered types from
    ///      both deploy paths. INDIVIDUAL, CORPORATE and CLAIM_ISSUER are self-deployable, but creating one for
    ///      another account takes {_identityIssuerRole}, never `PUBLIC_ROLE`: such an identity binds any
    ///      account set as its only MANAGEMENT key, so an open type would let anyone bind a predicted token
    ///      address before the suite deploys. ASSET is gated behind ASSET_DEPLOYER with self-deploy off,
    ///      mirroring production: only a registered token factory mints token OIDs, and a token cannot sign
    ///      for itself.
    /// @dev Called as the test contract, which is the AccessManager admin (see AccessManagerHelper);
    ///      `setIdentityTypePolicy` is restricted and its selector defaults to ADMIN_ROLE.
    function _registerIdentityTypePolicies(IdentityFactory factory) internal {
        uint64 identityIssuerRole = _identityIssuerRole();
        // Modules are registered per type on the factory; deploy callers pass none.
        Structs.ModuleInstall[] memory standardModules =
            IdentityModulesHelper.legacyQueueModules(address(keyApprovalModule), address(validatorModule));

        factory.setIdentityTypePolicy(IdentityTypes.INDIVIDUAL, identityIssuerRole, true, false);
        factory.setIdentityTypeModules(IdentityTypes.INDIVIDUAL, standardModules);
        factory.setIdentityTypePolicy(IdentityTypes.CORPORATE, identityIssuerRole, true, false);
        factory.setIdentityTypeModules(IdentityTypes.CORPORATE, standardModules);
        factory.setIdentityTypePolicy(IdentityTypes.CLAIM_ISSUER, identityIssuerRole, true, false);
        factory.setIdentityTypeModules(IdentityTypes.CLAIM_ISSUER, standardModules);
        // ASSET is single-binding as in production: a token OID binds to exactly one token.
        factory.setIdentityTypePolicy(
            IdentityTypes.ASSET, RolesLib.platform(RolesLib.PlatformRole.ASSET_DEPLOYER), false, true
        );
        factory.setIdentityTypeModules(IdentityTypes.ASSET, standardModules);
    }

    /// @dev The role that creates INDIVIDUAL, CORPORATE and CLAIM_ISSUER identities for other accounts; the
    ///      deployer holds it, as an onboarding desk would.
    function _identityIssuerRole() internal pure returns (uint64) {
        return RolesLib.platform(bytes32("IDENTITY_ISSUER"));
    }

    /// @dev A claim issuer is an Identity of type CLAIM_ISSUER holding a CLAIM_SIGNER key. The
    ///      MANAGEMENT key satisfies the factory's post-deploy shape check; CLAIM_SIGNER is the key
    ///      ERC734Validator verifies claim signatures against.
    function _deployClaimIssuer() internal returns (Identity) {
        return _deployClaimIssuer(claimIssuerSigner.addr, "claimIssuer");
    }

    /// @dev Deploys a claim issuer whose CLAIM_SIGNER (and management) key is `signer`.
    function _deployClaimIssuer(address signer, string memory salt) internal returns (Identity) {
        Structs.KeyParam[] memory issuerKeys = new Structs.KeyParam[](2);
        issuerKeys[0] = _ecdsaKey(signer, KeyPurposes.MANAGEMENT);
        issuerKeys[1] = _ecdsaKey(signer, KeyPurposes.CLAIM_SIGNER);

        vm.prank(deployer);
        address issuer = idFactory.createIdentityFor(signer, IdentityTypes.CLAIM_ISSUER, salt, issuerKeys);
        return Identity(payable(issuer));
    }

    /// @dev Deploys an INDIVIDUAL identity in the suite's factory whose sole wallet and management
    ///      key is `wallet`.
    function _deployIdentity(address wallet, string memory salt) internal returns (IIdentity) {
        return _deployIdentityIn(idFactory, wallet, salt);
    }

    /// @dev Deploys an INDIVIDUAL identity in `factory`. Separate from {_deployIdentity} so tests can
    ///      register a wallet in a second global registry.
    function _deployIdentityIn(IdentityFactory factory, address wallet, string memory salt)
        internal
        returns (IIdentity)
    {
        Structs.KeyParam[] memory keys = new Structs.KeyParam[](1);
        keys[0] = _ecdsaKey(wallet, KeyPurposes.MANAGEMENT);

        vm.prank(deployer);
        address identity = factory.createIdentityFor(wallet, IdentityTypes.INDIVIDUAL, salt, keys);
        return IIdentity(identity);
    }

    /// @dev Deploys a CORPORATE identity whose sole wallet and management key is `wallet`, for the
    ///      tests that need a business investor rather than a natural person.
    function _deployCorporateIdentity(address wallet, string memory salt) internal returns (IIdentity) {
        Structs.KeyParam[] memory keys = new Structs.KeyParam[](1);
        keys[0] = _ecdsaKey(wallet, KeyPurposes.MANAGEMENT);

        vm.prank(deployer);
        address identity = idFactory.createIdentityFor(wallet, IdentityTypes.CORPORATE, salt, keys);
        return IIdentity(identity);
    }

    /// @dev Resolves a wallet's identity in the global registry. The factory keys wallets by ERC-7930
    ///      interoperable address, so the wallet is wrapped in an EVM envelope for this chain.
    function _identityOf(address wallet) internal view returns (address) {
        return idFactory.getIdentity(InteroperableAddress.formatEvmV1(block.chainid, wallet));
    }

    // Re-derives the factory's CREATE3 address prediction for a given (salt, contractType), mirroring
    // TREXFactory._saltBytes / _predictAddress. Lets tests assert that deployed == predicted.
    function _predictSuiteAddress(string memory salt, string memory contractType) internal view returns (address) {
        bytes32 saltBytes = bytes20(address(trexFactory)) | keccak256(bytes(string.concat(salt, contractType))) >> 168;
        return Create3.computeAddress(saltBytes, address(trexFactory));
    }

    /// @dev Binds the token address the suite `salt` will deploy to a new ASSET identity managed by
    ///      `managementKey`, which is what a deployer does before passing `ONCHAINID` to the factory.
    ///      Creating an ASSET identity for another account needs the ASSET role, so the test contract takes it.
    function _bindTokenIdentity(string memory salt, address managementKey) internal returns (address) {
        address predictedToken = _predictSuiteAddress(salt, "Token");
        _grantTokenOidMinterRole(address(this));
        Structs.KeyParam[] memory keys = new Structs.KeyParam[](1);
        keys[0] = _ecdsaKey(managementKey, KeyPurposes.MANAGEMENT);
        return idFactory.createIdentityFor(predictedToken, IdentityTypes.ASSET, salt, keys);
    }

    function _ecdsaKey(address addr, uint256 purpose) internal pure returns (Structs.KeyParam memory) {
        return Structs.KeyParam({
            keyHash: keccak256(abi.encodePacked(addr)),
            purpose: purpose,
            keyType: KeyTypes.ECDSA,
            signerData: abi.encodePacked(addr),
            clientData: ""
        });
    }

    /// @dev Virtual so a suite can swap the token implementation, e.g. for {TokenLedgerHarness}.
    function _deployImplementations() internal virtual {
        tokenImplementation = new Token();
        identityRegistryStorageImplementation = new IdentityRegistryStorage();
        modularComplianceImplementation = new ModularCompliance();
        trexRegistryImplementation = new TREXRegistry(address(idFactory));
        accessManagerImplementation = new TREXAccessManager();
    }

    function _deployFactories() internal {
        trexImplementationAuthority = _deployTREXImplementationAuthority();

        // Network-level, shared by every suite. Deployed before the factory, which wires it into every token.
        trustedGatewayRegistry = SingletonProxyDeployer.deployTrustedGatewayRegistry(address(accessManager));
        AccessManagerSetupLib.setupTrustedGatewayRegistryRoles(accessManager, address(trustedGatewayRegistry));
        _grantInteropManagerRole(address(this));

        trexFactory = _newTREXFactory(address(trexImplementationAuthority), address(accessManager));

        // The IdentityFactory gates ASSET minting on ASSET_DEPLOYER, resolved against its own
        // authority (the suite AccessManager here). Without this the auto-mint path reverts.
        _grantTokenOidMinterRole(address(trexFactory));

        _setupFactoryRoles(address(trexFactory));
    }

    /// @dev Deploys an authority seeded with version 5.0.0. The initializer deploys the beacons, owned by
    ///      the proxy, so there is no separate version-pinning call; `publish` / `upgrade` are then wired
    ///      to VERSION_MANAGER, which the deployer holds.
    function _deployTREXImplementationAuthority() internal returns (TREXImplementationAuthority) {
        TREXImplementationAuthority ia = SingletonProxyDeployer.deployTREXImplementationAuthority(
            address(accessManager), VersionLib.pack(5, 0, 0), _suiteImplementations()
        );

        _authorizeIAGovernance(address(ia));
        _grantOwnerRole(deployer);
        _grantPlatformRoles(deployer);
        _grantVersionManagerRole(deployer);

        return ia;
    }

    function _suiteImplementations() internal view returns (ITREXImplementationAuthority.SuiteImplementations memory) {
        return ITREXImplementationAuthority.SuiteImplementations({
            tokenImplementation: address(tokenImplementation),
            trexRegistryImplementation: address(trexRegistryImplementation),
            irsImplementation: address(identityRegistryStorageImplementation),
            mcImplementation: address(modularComplianceImplementation),
            accessManagerImplementation: address(accessManagerImplementation)
        });
    }

    function _deployToken(string memory salt, string memory name, string memory symbol) internal returns (Token) {
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: name,
            symbol: symbol,
            decimals: 0,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(accessManager),
            accessManagerAdmin: address(0)
        });

        ITREXFactory.ClaimDetails memory claimDetails = ITREXFactory.ClaimDetails({
            claimTopics: new uint256[](0), issuers: new address[](0), issuerClaims: new uint256[][](0)
        });

        _deploySuite(salt, tokenDetails, claimDetails);

        address tokenAddress = trexFactory.getToken(salt);
        vm.label(tokenAddress, symbol);

        Token deployedToken = Token(tokenAddress);
        _setupTokenSuiteRoles(deployedToken);

        return deployedToken;
    }

    function _deployTokenWithClaimTopic(string memory salt, string memory name, string memory symbol)
        internal
        returns (Token)
    {
        ITREXFactory.TokenDetails memory tokenDetails = ITREXFactory.TokenDetails({
            name: name,
            symbol: symbol,
            decimals: 0,
            irs: address(0),
            ONCHAINID: address(0),
            complianceModules: new address[](0),
            complianceSettings: new bytes[](0),
            accessManager: address(accessManager),
            accessManagerAdmin: address(0)
        });

        uint256[] memory claimTopics = new uint256[](1);
        claimTopics[0] = CLAIM_TOPIC_1;

        address[] memory issuers = new address[](1);
        issuers[0] = address(claimIssuer);

        uint256[][] memory issuerClaims = new uint256[][](1);
        uint256[] memory claims = new uint256[](1);
        claims[0] = CLAIM_TOPIC_1;
        issuerClaims[0] = claims;

        ITREXFactory.ClaimDetails memory claimDetails =
            ITREXFactory.ClaimDetails({ claimTopics: claimTopics, issuers: issuers, issuerClaims: issuerClaims });

        _deploySuite(salt, tokenDetails, claimDetails);

        address tokenAddress = trexFactory.getToken(salt);
        vm.label(tokenAddress, symbol);

        Token deployedToken = Token(tokenAddress);
        _setupTokenSuiteRoles(deployedToken);

        return deployedToken;
    }

    /// @notice Deploys a TREX suite as `deployer`.
    function _deploySuite(
        string memory salt,
        ITREXFactory.TokenDetails memory tokenDetails,
        ITREXFactory.ClaimDetails memory claimDetails
    ) internal {
        vm.prank(deployer);
        trexFactory.deployTREXSuite(salt, tokenDetails, claimDetails);
    }

    /// @notice Wires the selector-to-role mappings on the AccessManager for every contract of `_token`'s suite.
    function _setupTokenSuiteRoles(Token _token) internal {
        // The registry answers topicsRegistry()/issuersRegistry() with its own address, so a single
        // registry wiring covers all three sub-surfaces.
        IERC3643IdentityRegistry ir = _token.identityRegistry();
        _setupSuiteRoles(address(_token), address(ir), address(ir.identityStorage()), address(_token.compliance()));
        _grantAgentRole(address(_token));
        _grantStorageWriterRole(address(ir));
        _grantAgentRole(agent);
    }

    /// @notice Deploys a fresh ModularCompliance proxy with no token bound, managed by the test AccessManager
    ///         (`address(this)` holds the OWNER role). Initializes with a sentinel token then unbinds it so the
    ///         resulting MC is in a clean unbound state, ready to be wired to a token via `setCompliance`
    ///         (Token-self-bind path) by the caller.
    function _newUnboundComplianceProxy(address implementationAuthority_) internal returns (ModularCompliance) {
        address sentinel = address(uint160(uint256(keccak256("trex.test.unboundMC.sentinel"))));
        address[] memory noModules = new address[](0);
        bytes[] memory noSettings = new bytes[](0);
        address mcBeacon = ITREXImplementationAuthority(implementationAuthority_).beacons().mcBeacon;
        BeaconProxy proxy = new BeaconProxy(
            mcBeacon, abi.encodeCall(ModularCompliance.init, (sentinel, address(accessManager), noModules, noSettings))
        );
        ModularCompliance freshCompliance = ModularCompliance(address(proxy));
        AccessManagerSetupLib.setupModularComplianceRoles(accessManager, address(freshCompliance), DOMAIN);
        freshCompliance.unbindToken(sentinel);
        return freshCompliance;
    }

    function _deployIdentities() internal {
        aliceIdentity = _deployIdentity(alice, "alice");
        bobIdentity = _deployIdentity(bob, "bob");
        charlieIdentity = _deployIdentity(charlie, "charlie");
    }

    function _registerIdentities(Token _token) internal {
        vm.startPrank(agent);
        IERC3643IdentityRegistry ir = _token.identityRegistry();
        ir.registerIdentity(alice, aliceIdentity, Countries.FRANCE);
        ir.registerIdentity(bob, bobIdentity, Countries.UNITED_STATES);
        ir.registerIdentity(charlie, charlieIdentity, Countries.SPAIN);
        vm.stopPrank();
    }

    /// @notice Helper function to create and add a claim to an identity
    /// @notice Adds a claim signed now with no expiry. See {_addClaimWithValidity} for the windowed form.
    function _addClaim(
        IIdentity _identity,
        uint256 _claimTopic,
        bytes memory _claimData,
        uint256 _signerPrivateKey,
        address _claimIssuer,
        address _caller
    ) internal {
        _addClaimWithValidity(
            _identity,
            _claimTopic,
            Structs.ClaimData({
                issuedAt: block.timestamp,
                validUntil: 0,
                metadataHash: validatorModule.getMetadataHash(1, "uri"),
                payload: _claimData
            }),
            _signerPrivateKey,
            _claimIssuer,
            _caller
        );
    }

    /// @notice Adds a claim with an explicit validity envelope.
    /// @dev The claim is signed over the issuer's EIP-712 digest rather than a bare hash: the digest
    ///      is fetched from the issuer itself (`getClaimHash`, served by its ERC734Validator) so the
    ///      issuer's domain separator is baked in. The signature is an ERC-7913 envelope,
    ///      `abi.encode(signer, rawSig)`, which is how ERC734Validator dispatches to SignatureChecker.
    function _addClaimWithValidity(
        IIdentity _identity,
        uint256 _claimTopic,
        Structs.ClaimData memory _data,
        uint256 _signerPrivateKey,
        address _claimIssuer,
        address _caller
    ) internal {
        bytes memory signature = _signClaim(_identity, _claimTopic, _data, _signerPrivateKey, _claimIssuer);

        vm.prank(_caller);
        _identity.addClaim(_claimTopic, 1, _claimIssuer, signature, _data, "uri");
    }

    /// @notice Builds the claim signature without submitting it, for tests that need to drive
    ///         `addClaim` themselves (to wrap it in `expectRevert`, or to replay identical bytes).
    function _signClaim(
        IIdentity _identity,
        uint256 _claimTopic,
        Structs.ClaimData memory _data,
        uint256 _signerPrivateKey,
        address _claimIssuer
    ) internal view returns (bytes memory) {
        bytes32 digest = IIdentity(_claimIssuer).getClaimHash(address(_identity), _claimTopic, _data);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(_signerPrivateKey, digest);
        return abi.encode(abi.encodePacked(vm.addr(_signerPrivateKey)), abi.encodePacked(r, s, v));
    }

    /// @dev ERC-7930 envelope of an EVM wallet on `chainId`; a satellite wallet when `chainId` is not this chain.
    function _satelliteEnvelope(uint256 chainId, address wallet) internal pure returns (bytes memory) {
        return InteroperableAddress.formatEvmV1(chainId, wallet);
    }

    /// @dev Address the factory trusts as the ERC-7786 gateway for satellite chains. A bare address: the factory only
    ///      checks that `msg.sender` is trusted for the origin chain of the delivered message.
    address internal constant SATELLITE_GATEWAY = address(uint160(uint256(keccak256("trex.test.satelliteGateway"))));

    /// @dev Links `signer`'s wallet on `chainId` to `identity` in the global registry. A local wallet links through
    ///      the signature path. The factory refuses a foreign-chain envelope there, so a satellite wallet goes through
    ///      the cross-chain path: a trusted gateway delivers the proposal and the identity settles it.
    function _linkSatelliteWallet(IIdentity identity, uint256 chainId, Account memory signer)
        internal
        returns (bytes memory envelope)
    {
        envelope = _satelliteEnvelope(chainId, signer.addr);
        uint256 expiry = block.timestamp + 1 days;

        if (chainId != block.chainid) {
            _proposeCrossChainLink(identity, envelope, expiry);
            vm.prank(address(identity));
            idFactory.settlePendingCrossChainLink(envelope, true);
            return envelope;
        }

        uint256 nonce = idFactory.nonceForAccount(envelope);

        bytes32 structHash = keccak256(
            abi.encode(
                keccak256("LinkAccount(bytes account,address identity,uint256 nonce,uint256 expiry)"),
                keccak256(envelope),
                address(identity),
                nonce,
                expiry
            )
        );
        bytes32 domainSeparator = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("IdentityFactory"),
                keccak256("1"),
                block.chainid,
                address(idFactory)
            )
        );
        (uint8 v, bytes32 r, bytes32 s) =
            vm.sign(signer.key, keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash)));

        vm.prank(address(identity));
        idFactory.linkAccount(envelope, abi.encodePacked(r, s, v), nonce, expiry);
    }

    /// @dev Delivers the ERC-7786 proposal linking `envelope` to `identity`, as a gateway trusted for the envelope's
    ///      chain. The sender of the message must be the wallet itself: that is the factory's proof of control.
    function _proposeCrossChainLink(IIdentity identity, bytes memory envelope, uint256 expiry) internal {
        (, bytes memory chainReference,) = InteroperableAddress.parseV1(envelope);
        idFactory.setTrustedGateway(SATELLITE_GATEWAY, 0x0000, chainReference, true);

        bytes memory payload = abi.encode(envelope, address(identity), expiry);
        vm.prank(SATELLITE_GATEWAY);
        idFactory.receiveMessage(keccak256(payload), envelope, payload);
    }

    /// @dev Revokes `envelope` from `identity` in the global registry: the binding stays, its status flips.
    function _revokeWallet(IIdentity identity, bytes memory envelope) internal {
        vm.prank(address(identity));
        idFactory.revokeAccount(envelope);
    }

    /// @dev A token requiring `CLAIM_TOPIC_1`, with alice, bob and charlie registered and attested: the shape
    ///      for tests that need a holder to stop being verified without losing their identity.
    function _deployTokenWithClaimedHolders(string memory salt, string memory name, string memory symbol)
        internal
        returns (Token claimed)
    {
        claimed = _deployTokenWithClaimTopic(salt, name, symbol);
        _registerIdentities(claimed);

        bytes memory claimData = "Some claim public data.";
        _addClaim(aliceIdentity, CLAIM_TOPIC_1, claimData, claimIssuerSigner.key, address(claimIssuer), alice);
        _addClaim(bobIdentity, CLAIM_TOPIC_1, claimData, claimIssuerSigner.key, address(claimIssuer), bob);
        _addClaim(charlieIdentity, CLAIM_TOPIC_1, claimData, claimIssuerSigner.key, address(claimIssuer), charlie);
    }

    /// @notice Removes the claim `claimIssuer` issued on `_claimTopic`, as the identity's management key.
    function _removeClaim(IIdentity _identity, uint256 _claimTopic, address _caller) internal {
        vm.prank(_caller);
        _identity.removeClaim(keccak256(abi.encode(address(claimIssuer), _claimTopic)));
    }

}
