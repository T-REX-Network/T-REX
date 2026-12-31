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

import { Test } from "@forge-std/Test.sol";

import { ErrorsLib } from "contracts/libraries/ErrorsLib.sol";
import { EventsLib } from "contracts/libraries/EventsLib.sol";
import { IToken } from "contracts/token/IToken.sol";

/// @dev Events and errors raised inside `TokenLedgerLib`, `TokenRecoveryLib` and `TokenGuardsLib` are
///  redeclared on `IToken` to stay in the token's ABI. This pins each redeclaration to the definition
///  the libraries actually use.
contract TokenLibrariesAbiUnitTest is Test {

    function test_events_MatchTheLibraryDefinitions() public pure {
        assertEq(IToken.ReservedForTicket.selector, EventsLib.ReservedForTicket.selector);
        assertEq(IToken.ReleasedFromTicket.selector, EventsLib.ReleasedFromTicket.selector);
        assertEq(IToken.PutOnHold.selector, EventsLib.PutOnHold.selector);
        assertEq(IToken.MovedToAwayWallet.selector, EventsLib.MovedToAwayWallet.selector);
    }

    function test_errors_MatchTheLibraryDefinitions() public pure {
        assertEq(IToken.InsufficientAwayBalance.selector, ErrorsLib.InsufficientAwayBalance.selector);
        assertEq(IToken.NonCanonicalInteroperableAddress.selector, ErrorsLib.NonCanonicalInteroperableAddress.selector);
        assertEq(IToken.NotAnAwayWallet.selector, ErrorsLib.NotAnAwayWallet.selector);
        assertEq(IToken.AlreadyOnHold.selector, ErrorsLib.AlreadyOnHold.selector);
        assertEq(IToken.PeerChanged.selector, ErrorsLib.PeerChanged.selector);
        assertEq(IToken.UnverifiedWallet.selector, ErrorsLib.UnverifiedWallet.selector);
        assertEq(IToken.NoTokenToRecover.selector, ErrorsLib.NoTokenToRecover.selector);
        assertEq(IToken.RecoveryNotPossible.selector, ErrorsLib.RecoveryNotPossible.selector);
        assertEq(IToken.SameWalletRecovery.selector, ErrorsLib.SameWalletRecovery.selector);
        assertEq(IToken.TokenCirculating.selector, ErrorsLib.TokenCirculating.selector);
        assertEq(IToken.InvalidIdentityRegistry.selector, ErrorsLib.InvalidIdentityRegistry.selector);
        assertEq(IToken.InvalidCompliance.selector, ErrorsLib.InvalidCompliance.selector);
        assertEq(IToken.ComplianceAlreadyBoundToToken.selector, ErrorsLib.ComplianceAlreadyBoundToToken.selector);
    }

}
