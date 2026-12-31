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

import { ModularCompliance } from "contracts/compliance/modular/ModularCompliance.sol";
import { ModuleProxy } from "contracts/compliance/modular/modules/ModuleProxy.sol";
import { TREXRegistry } from "contracts/registry/implementation/TREXRegistry.sol";
import { UtilityChecker } from "contracts/utils/UtilityChecker.sol";
import { UtilityCheckerProxy } from "contracts/utils/UtilityCheckerProxy.sol";

import { TestModule } from "../mocks/TestModule.sol";
import { Countries } from "test/integration/helpers/Countries.sol";
import { TREXSuiteTest } from "test/integration/helpers/TREXSuiteTest.sol";

contract TransferCheckTest is TREXSuiteTest {

    UtilityChecker public utilityChecker;
    ModularCompliance public compliance;
    TREXRegistry public identityRegistry;
    TestModule public testModule;

    function setUp() public override {
        super.setUp();

        token = _deployTokenWithClaimTopic("salt2", "Dino Token", "DINO");

        testModule =
            TestModule(address(new ModuleProxy(address(new TestModule()), abi.encodeCall(TestModule.initialize, ()))));
        compliance = ModularCompliance(address(token.compliance()));
        vm.prank(deployer);
        compliance.addModule(address(testModule));

        // Get IdentityRegistry
        identityRegistry = TREXRegistry(address(token.identityRegistry()));

        // Register alice and bob in IdentityRegistry
        vm.prank(agent);
        identityRegistry.registerIdentity(alice, aliceIdentity, Countries.FRANCE);
        vm.prank(agent);
        identityRegistry.registerIdentity(bob, bobIdentity, Countries.SPAIN);

        // The issuer is minted with claimIssuerSigner as its CLAIM_SIGNER key, so claims are signed
        // with that key rather than one added here.
        bytes memory claimData = "Some claim public data.";
        _addClaim(aliceIdentity, CLAIM_TOPIC_1, claimData, claimIssuerSigner.key, address(claimIssuer), alice);
        _addClaim(bobIdentity, CLAIM_TOPIC_1, claimData, claimIssuerSigner.key, address(claimIssuer), bob);

        vm.startPrank(agent);
        token.mint(alice, 1000);
        token.mint(bob, 500);

        token.unpause();
        vm.stopPrank();

        // Deploy UtilityChecker via proxy
        UtilityChecker utilityCheckerImpl = new UtilityChecker();
        bytes memory utilityCheckerInitData = abi.encodeCall(UtilityChecker.initialize, (address(suiteManager)));
        UtilityCheckerProxy utilityCheckerProxy =
            new UtilityCheckerProxy(address(utilityCheckerImpl), utilityCheckerInitData);
        utilityChecker = UtilityChecker(address(utilityCheckerProxy));
    }

    // ============ getTransferStatus() Tests ============

    /// @notice Should return false when sender is frozen
    function test_getTransferStatus_ReturnsFalse_WhenSenderIsFrozen() public {
        vm.prank(agent);
        token.setAddressFrozen(alice, true);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertFalse(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice Should return false when recipient is frozen
    function test_getTransferStatus_ReturnsFalse_WhenRecipientIsFrozen() public {
        vm.prank(agent);
        token.setAddressFrozen(bob, true);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertFalse(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice Should return false when unfrozen balance is insufficient
    function test_getTransferStatus_ReturnsFalse_WhenUnfrozenBalanceInsufficient() public {
        uint256 initialBalance = token.balanceOf(alice);
        vm.prank(agent);
        token.freezePartialTokens(alice, initialBalance - 10);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertFalse(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice Should return true in nominal case
    function test_getTransferStatus_ReturnsTrue_WhenNominalCase() public {
        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertTrue(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice Should return false when no identity is registered
    function test_getTransferStatus_ReturnsFalse_WhenNoIdentityRegistered() public view {
        // `another` has no identity registered locally AND no identity in the global IdFactory fallback,
        // so eligibility must fail regardless of the fallback semantics.
        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, another, 100);

        assertTrue(freezeStatus);
        assertFalse(eligibilityStatus);
        // The registry refuses a recipient with no identity; the compliance preview reports what the compliance answers.
        assertEq(complianceStatus, token.compliance().canTransfer(alice, another, 100));
    }

    /// @notice Should return false when identity is registered with topics but no claims
    function test_getTransferStatus_ReturnsFalse_WhenIdentityRegisteredWithTopics() public {
        // Register charlie (but no claims)
        vm.prank(agent);
        identityRegistry.registerIdentity(charlie, charlieIdentity, Countries.FRANCE);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, charlie, 100);

        assertTrue(freezeStatus);
        assertFalse(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice Should return true after TREXFactorySetup
    function test_getTransferStatus_ReturnsTrue_AfterSetup() public {
        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertTrue(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice Should return false when token is paused
    function test_getTransferStatus_ReturnsFalse_WhenTokenPaused() public {
        // Pause the token
        vm.prank(agent);
        token.pause();

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertFalse(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus);
    }

    /// @notice A mint preview answers what the mint does: neither the pause nor a freeze of the recipient stops it
    function test_getTransferStatus_ReturnsTrue_ForAMintToAFrozenWalletWhileTheTokenIsPaused() public {
        uint256 mintedAmount = 100;
        uint256 balanceBefore = token.balanceOf(bob);
        vm.startPrank(agent);
        token.pause();
        token.setAddressFrozen(bob, true);
        vm.stopPrank();

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), address(0), bob, mintedAmount);

        assertTrue(freezeStatus, "neither the pause nor the freeze stops a mint");
        assertTrue(eligibilityStatus, "bob is verified");
        assertTrue(complianceStatus, "no rule refuses the mint");

        vm.prank(agent);
        token.mint(bob, mintedAmount);
        assertEq(token.balanceOf(bob), balanceBefore + mintedAmount, "the mint does what the preview said");
    }

    /// @notice A burn preview answers what the burn does: the pause, the freezes and the rules stop none of it
    function test_getTransferStatus_ReturnsTrue_ForABurnOfAFrozenBalanceWhileTheTokenIsPaused() public {
        uint256 wholeBalance = token.balanceOf(alice);
        vm.startPrank(agent);
        token.freezePartialTokens(alice, wholeBalance);
        token.setAddressFrozen(alice, true);
        token.pause();
        vm.stopPrank();
        vm.prank(address(compliance));
        testModule.blockModule(true);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, address(0), wholeBalance);

        assertTrue(freezeStatus, "neither the pause nor a freeze stops a burn");
        assertTrue(eligibilityStatus, "a burn has no recipient to verify");
        assertTrue(complianceStatus, "no rule is asked about a burn");

        vm.prank(agent);
        token.burn(alice, wholeBalance);
        assertEq(token.balanceOf(alice), 0, "the burn does what the preview said");
    }

    /// @notice A mint the rules refuse is still previewed as refused
    function test_getTransferStatus_ReturnsFalse_ForAMintTheComplianceRefuses() public {
        vm.prank(address(compliance));
        testModule.blockModule(true);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), address(0), bob, 100);

        assertTrue(freezeStatus, "no freeze or pause applies");
        assertTrue(eligibilityStatus, "bob is verified");
        assertFalse(complianceStatus, "the module refuses the mint");
    }

    /// @notice Should return false when compliance check fails
    function test_getTransferStatus_ReturnsFalse_WhenComplianceCheckFails() public {
        vm.prank(address(compliance));
        testModule.blockModule(true);

        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertTrue(freezeStatus, "freezeStatus");
        assertTrue(eligibilityStatus, "eligibilityStatus");
        assertFalse(complianceStatus, "complianceStatus");
    }

    /// @notice Should return true when all checks pass including compliance
    function test_getTransferStatus_ReturnsTrue_WhenAllChecksPass() public {
        (bool freezeStatus, bool eligibilityStatus, bool complianceStatus) =
            utilityChecker.getTransferStatus(address(token), alice, bob, 100);

        assertTrue(freezeStatus);
        assertTrue(eligibilityStatus);
        assertTrue(complianceStatus); // Should be true when all modules pass
    }

}
