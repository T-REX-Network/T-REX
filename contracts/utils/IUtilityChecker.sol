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

// T-REX Smart Contracts
// The ERC-3643 token suite of the T-REX ecosystem.
//
// Copyright (C) 2023, Tokeny sàrl.
// Copyright (C) 2026 Digital Asset Operational Services ISAC Ltd. ("T-REX Network")
//
// This file is part of the T-REX smart contract suite. It derives from the
// T-REX v4 smart contracts developed by Tokeny sàrl and released under the
// GNU General Public License v3. All modifications made since then are the
// work of Digital Asset Operational Services ISAC Ltd. ("T-REX Network").
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see <https://www.gnu.org/licenses/>.

pragma solidity 0.8.30;

import { IIdentityFactory } from "@onchain-id/solidity/contracts/factory/IIdentityFactory.sol";
import { IClaimIssuer } from "@onchain-id/solidity/contracts/interface/IClaimIssuer.sol";

interface IUtilityChecker {

    struct ComplianceCheckDetails {
        string moduleName;
        /// The largest amount the module allows for this movement, `type(uint256).max` for no limit.
        uint256 allowedAmount;
        /// Whether the requested amount is within it.
        bool pass;
    }

    struct EligibilityCheckDetails {
        IClaimIssuer issuer;
        uint256 topic;
        bool pass;
    }

    /// @dev This function verifies if the transfer is restricted due to frozen addresses or tokens. A mint is never
    ///      restricted, and a burn only by the whole balance: the token mints to and burns from a frozen wallet.
    /// @param _token The address of the token contract.
    /// @param _from The address of the sender, zero for a mint.
    /// @param _to The address of the recipient, zero for a burn.
    /// @param _amount The amount of tokens to be transferred.
    /// @return _frozen bool Returns true if the transfer is affected by freeze conditions, false otherwise.
    /// @return _availableBalance uint256 Available unfreezed balance, `type(uint256).max` for a mint and the whole
    ///      balance for a burn.
    function getFreezeStatus(address _token, address _from, address _to, uint256 _amount)
        external
        view
        returns (bool _frozen, uint256 _availableBalance);

    /// @dev This function performs a comprehensive check on whether a transfer would succeed:
    ///     - check if token is paused,
    ///     - check freeze conditions,
    ///     - check eligibilty,
    ///     - check compliance.
    ///     A mint, with the zero address as sender, runs while the token is paused, so only eligibility and
    ///     compliance can refuse it. A burn, with the zero address as recipient, is limited by the balance only.
    /// @param _token The address of the token contract.
    /// @param _from The address of the sender, zero for a mint.
    /// @param _to The address of the recipient, zero for a burn.
    /// @param _amount The amount of tokens to be transferred.
    /// @return _freezeStatus bool
    ///      Returns true if the transfer would be successful according to pause/freeze conditions, false otherwise.
    /// @return _eligibilityStatus bool
    ///      Returns true if the transfer would be successful according to eligibilty conditions, false otherwise.
    /// @return _complianceStatus bool
    ///     Returns true if the transfer would be successful according to compliance conditions, false otherwise.
    function getTransferStatus(address _token, address _from, address _to, uint256 _amount)
        external
        view
        returns (bool _freezeStatus, bool _eligibilityStatus, bool _complianceStatus);

    /// @dev Check trade validity and return the status of each module for this transfer. A sender or a recipient
    ///      that resolves to no identity is refused by the compliance before any rule is asked, so every row then
    ///      allows zero. A burn gets no row, since the token asks no rule about it.
    /// @param _token The address of the token contract.
    /// @param _from Address of the sender.
    /// @param _to Address of the receiver.
    /// @param _value Amount of tokens to transfer.
    /// @return _details Array of struct with module name, the amount it allows and whether the value fits.
    function getTransferDetails(address _token, address _from, address _to, uint256 _value)
        external
        view
        returns (ComplianceCheckDetails[] memory _details);

    /// @dev This functions checks whether an identity contract corresponding to the provided user address has the required
    ///      claims or not based on the data fetched from trusted issuers registry and from the claim topics registry. It
    ///      returns the details of each (issuer, topic). No row is returned while the registry's eligibility checks
    ///      are disabled, since no topic is required then; the wallet still needs an active identity, so ask
    ///      `isVerified`, not the absence of a failing row, whether it may hold the token.
    /// @param _token Address of the token contract.
    /// @param _userAddress Address of the user to be verified.
    /// @return _details Array of struct with issuer, topic, and the verified status.
    function getVerifiedDetails(address _token, address _userAddress)
        external
        view
        returns (EligibilityCheckDetails[] memory _details, IIdentityFactory.AccountStatus _walletStatus);

}
