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

import { StdInvariant } from "@forge-std/StdInvariant.sol";
import { console } from "@forge-std/console.sol";
import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { Token } from "contracts/token/Token.sol";

import { TREXSuiteTest } from "../integration/helpers/TREXSuiteTest.sol";
import { TokenLedgerHarness } from "../integration/helpers/TokenLedgerHarness.sol";
import { TokenHandler } from "./handlers/TokenHandler.sol";

/// @title Token invariants
/// @notice Stateful fuzzing of the Token transfer/mint/burn/freeze surface and of the away ledger, reusing
///         the full wired suite from TREXSuiteTest with the ledger harness as token implementation. The handler
///         restricts all balance holders to one home wallet of each of three identities, each with two away
///         wallets on two chain ids, so the invariant checker can enumerate every position. A wallet can be
///         revoked, frozen, and replaced through a recovery.
///
/// Invariants:
///   INV-1  totalSupply() == ghostMinted - ghostBurned                 (supply only moves via mint/burn)
///   INV-2  sum(balanceOf(actor)) == totalSupply() - totalAwayBalance() - totalOnHold()  (native balances are the
///          native supply)
///   INV-3  frozenStatus[actor].amount <= balanceOf(actor)             (free balance never negative)
///   INV-4  the token and its compliance name each other, and no owner parts them while tokens circulate
///   INV-5  no transfer ever succeeded while paused                    (pause gate holds)
///   INV-6  no transfer, mint, forced transfer or recovery landed on an unverified recipient
///   INV-7  totalSupply() == Σ free + Σ frozen + Σ bridged             (conservation across buckets)
///   INV-8  totalAwayBalance() + totalOnHold() == ghostBridgedTotal, totalAwayBalance() == Σ awayBalanceOf
///          (bridged total tracks the positions plus the holds, across every transition that crosses the
///          native boundary: delegation, recall, both receipts and an money on hold)
///   INV-9  a frozen wallet never sends: only an agent's forced transfer, recovery or burn takes tokens out of it
contract TokenInvariants is StdInvariant, TREXSuiteTest {

    uint256 internal constant SATELLITE_CHAIN_A = 8453;
    uint256 internal constant SATELLITE_CHAIN_B = 137;

    TokenHandler internal handler;
    TokenLedgerHarness internal ledger;

    function _deployImplementations() internal override {
        super._deployImplementations();
        tokenImplementation = Token(address(new TokenLedgerHarness()));
    }

    function setUp() public override {
        super.setUp();

        // Started, so that the pause is one more thing the fuzzer turns on rather than what refuses most steps.
        vm.prank(agent);
        token.unpause();

        // The proxy is the same as any token's: the implementation behind the beacon is the ledger harness.
        ledger = TokenLedgerHarness(address(token));

        address[] memory actors = new address[](3);
        actors[0] = alice;
        actors[1] = bob;
        actors[2] = charlie;

        bytes[][] memory satellites = new bytes[][](3);
        for (uint256 i = 0; i < 3; i++) {
            satellites[i] = new bytes[](2);
            satellites[i][0] =
                InteroperableAddress.formatEvmV1(SATELLITE_CHAIN_A, makeAddr(string.concat("satA", vm.toString(i))));
            satellites[i][1] =
                InteroperableAddress.formatEvmV1(SATELLITE_CHAIN_B, makeAddr(string.concat("satB", vm.toString(i))));
        }

        address spareCompliance = address(_newUnboundComplianceProxy(address(trexImplementationAuthority)));
        handler = new TokenHandler(ledger, agent, deployer, spareCompliance, actors, satellites);

        // Only fuzz the handler's transitions.
        targetContract(address(handler));
        bytes4[] memory selectors = new bytes4[](18);
        selectors[0] = TokenHandler.mint.selector;
        selectors[1] = TokenHandler.burn.selector;
        selectors[2] = TokenHandler.transfer.selector;
        selectors[3] = TokenHandler.forcedTransfer.selector;
        selectors[4] = TokenHandler.freezePartial.selector;
        selectors[5] = TokenHandler.unfreezePartial.selector;
        selectors[6] = TokenHandler.setAddressFrozen.selector;
        selectors[7] = TokenHandler.togglePause.selector;
        selectors[8] = TokenHandler.delegateOut.selector;
        selectors[9] = TokenHandler.recall.selector;
        selectors[10] = TokenHandler.moveToAwayWallet.selector;
        selectors[11] = TokenHandler.moveToHomeWallet.selector;
        selectors[12] = TokenHandler.putOnHold.selector;
        selectors[13] = TokenHandler.settleHeld.selector;
        selectors[14] = TokenHandler.transferFrom.selector;
        selectors[15] = TokenHandler.revokeWallet.selector;
        selectors[16] = TokenHandler.replaceWallet.selector;
        selectors[17] = TokenHandler.partTheCompliance.selector;
        targetSelector(FuzzSelector({ addr: address(handler), selectors: selectors }));

        // The handler pranks `agent` for restricted calls; exclude the named privileged addresses as senders
        // so only the handler initiates calls. `address(this)` is the AccessManager admin in this harness.
        excludeSender(agent);
        excludeSender(deployer);
        excludeSender(address(this));
    }

    // ------------------------------------------------------------------
    // Sums over the enumerable position set
    // ------------------------------------------------------------------

    function _nativeSum() internal view returns (uint256 sum) {
        uint256 n = handler.actorsLength();
        for (uint256 i = 0; i < n; i++) {
            sum += token.balanceOf(handler.actorAt(i));
        }
    }

    function _bucketSums() internal view returns (uint256 freeSum, uint256 frozenSum, uint256 bridgedSum) {
        uint256 n = handler.actorsLength();
        for (uint256 i = 0; i < n; i++) {
            address a = handler.actorAt(i);
            freeSum += token.freeBalanceOf(a);
            frozenSum += token.getFrozenTokens(a);
            bytes[] memory satellites = handler.satellitesOf(i);
            for (uint256 j = 0; j < satellites.length; j++) {
                bridgedSum += token.awayBalanceOf(satellites[j]);
            }
        }
    }

    // ------------------------------------------------------------------
    // Invariants
    // ------------------------------------------------------------------

    /// INV-1: supply equals the external mint/burn model.
    function invariant_supplyMatchesGhostModel() public view {
        assertEq(token.totalSupply(), handler.ghostMinted() - handler.ghostBurned(), "INV-1 supply drift");
    }

    /// INV-2: the native balances of the actor set are exactly the native supply.
    function invariant_balancesSumToNativeSupply() public view {
        uint256 nativeSupply = token.totalSupply() - token.totalAwayBalance() - token.totalOnHold();
        assertEq(_nativeSum(), nativeSupply, "INV-2 balance sum != native supply");
    }

    /// INV-3: frozen amount never exceeds balance (free balance >= 0).
    function invariant_frozenNeverExceedsBalance() public view {
        uint256 n = handler.actorsLength();
        for (uint256 i = 0; i < n; i++) {
            address a = handler.actorAt(i);
            assertLe(token.getFrozenTokens(a), token.balanceOf(a), "INV-3 frozen > balance");
        }
    }

    /// INV-4: the token keeps the compliance it started with, and that compliance keeps the token, whatever the
    /// owner tries while tokens circulate.
    function invariant_complianceBindingStable() public view {
        assertEq(address(token.compliance()), handler.compliance(), "INV-4 compliance swapped");
        assertEq(token.compliance().getTokenBound(), address(token), "INV-4 compliance unbound");
        assertFalse(handler.compliancePartedLeak(), "INV-4 compliance parted from a circulating token");
    }

    /// INV-5: a transfer never succeeded while the token was paused.
    function invariant_pausedBlocksTransfers() public view {
        assertEq(handler.pausedTransferLeak(), false, "INV-5 transfer succeeded while paused");
    }

    /// INV-6: tokens never landed on an unverified recipient, whichever path brought them.
    function invariant_recipientsAlwaysVerified() public view {
        assertEq(handler.unverifiedRecipientLeak(), false, "INV-6 unverified recipient received tokens");
    }

    /// INV-9: no transfer by a holder or its spender ever took tokens out of a frozen wallet.
    function invariant_frozenWalletsNeverSend() public view {
        assertFalse(handler.frozenSenderLeak(), "INV-9 a frozen wallet sent tokens");
    }

    /// INV-7: the supply is conserved across the free, frozen, bridged and in-transit buckets.
    function invariant_supplyIsConservedAcrossBuckets() public view {
        (uint256 freeSum, uint256 frozenSum, uint256 bridgedSum) = _bucketSums();
        assertEq(
            freeSum + frozenSum + bridgedSum + token.totalOnHold(),
            token.totalSupply(),
            "INV-7 buckets do not sum to the supply"
        );
        assertEq(token.balanceOf(address(token)), 0, "INV-7 the token holds no escrow");
    }

    /// INV-8: the bridged total is the away balances, the money on hold apart, and the two together match the
    /// external model, whichever transition moved them: a delegation-out, a recall, either native-side receipt, or
    /// a hold.
    function invariant_bridgedTotalMatchesPositions() public view {
        (,, uint256 bridgedSum) = _bucketSums();
        uint256 awayAndOnHold = token.totalAwayBalance() + token.totalOnHold();
        assertEq(awayAndOnHold, handler.ghostBridgedTotal(), "INV-8 bridged total drifted from the model");
        assertEq(token.totalOnHold(), handler.ghostOnHold(), "INV-8 in-transit total drifted from the model");
        assertEq(token.totalAwayBalance(), bridgedSum, "INV-8 bridged total != positions");
    }

    /// @notice Prints how often each transition fired (visible with `forge test -vv`).
    function invariant_callSummary() public view {
        console.log("mint           ", handler.callsMint());
        console.log("burn           ", handler.callsBurn());
        console.log("transfer       ", handler.callsTransfer());
        console.log("forcedTransfer ", handler.callsForcedTransfer());
        console.log("freeze         ", handler.callsFreeze());
        console.log("unfreeze       ", handler.callsUnfreeze());
        console.log("pauseToggle    ", handler.callsPauseToggle());
        console.log("delegateOut    ", handler.callsDelegateOut());
        console.log("recall         ", handler.callsRecall());
        console.log("moveToAwayWallet", handler.callsMoveToAwayWallet());
        console.log("moveToHomeWallet ", handler.callsMoveToHomeWallet());
        console.log("putOnHold  ", handler.callsHoldOnHold());
        console.log("settleHeld     ", handler.callsSettleHeld());
        console.log("landed mints, forced transfers", handler.landedMints(), handler.landedForcedTransfers());
        console.log("landed transfers, by a spender", handler.landedTransfers(), handler.landedSpenderTransfers());
        console.log("out of a frozen wallet: forced", handler.landedForcedOutOfAFrozenWallet());
        console.log(
            "recoveries, of a frozen wallet", handler.landedRecoveries(), handler.landedRecoveriesOfAFrozenWallet()
        );
        console.log("revoked wallets", handler.revokedWallets());
        console.log("refused: unverified recipient", handler.refusedForAnUnverifiedRecipient());
        console.log("refused: frozen wallet", handler.refusedForAFrozenWallet());
        console.log("refused: parting the compliance", handler.refusedToPartTheCompliance());
    }

}
