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
// Copyright (C) 2026 Digital Asset Operational Services ISAC Ltd. ("T-REX Network")
//
// This file is part of the T-REX smart contract suite.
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

import { IERC3643 } from "../ERC-3643/IERC3643.sol";
import { MessageTypesLib } from "../libraries/MessageTypesLib.sol";

/// @title IToken
/// @notice The T-REX token surface beyond ERC-3643: the ledger views the standard does not define.
///  Free and frozen are native and `balanceOf` is their sum, plain ERC-20. The away balance is the part on away
///  chains, per ERC-7930 wallet, outside `balanceOf`. Money on hold is a separate number again: the money of a move
///  between its two halves, kept against its ticket, which no wallet holds and its sender still owns.
///  `totalSupply = native + totalAwayBalance + totalOnHold`.
interface IToken is IERC3643 {

    event ReservedForTicket(bytes32 indexed walletKey, bytes wallet, uint256 amount);
    event ReleasedFromTicket(bytes32 indexed walletKey, bytes wallet, uint256 amount);
    event PutOnHold(bytes32 indexed fromKey, bytes32 indexed ticketId, bytes fromWallet, uint256 amount);
    event MovedToAwayWallet(
        bytes32 indexed fromKey, bytes32 indexed toKey, bytes32 indexed ticketId, bytes from, bytes to, uint256 amount
    );

    error InsufficientAwayBalance(bytes wallet, uint256 balance, uint256 needed);
    error PeerChanged(bytes32 chainKey);
    error UnverifiedWallet(bytes wallet);
    error NonCanonicalInteroperableAddress(bytes envelope);
    error NotAnAwayWallet(bytes wallet);
    error AlreadyOnHold(bytes32 ticketId);
    error NoTokenToRecover();
    error RecoveryNotPossible();
    error SameWalletRecovery();
    error TokenCirculating();
    error InvalidIdentityRegistry();
    error InvalidCompliance();
    error ComplianceAlreadyBoundToToken();

    /// @notice Returns the part of a wallet's balance that is movable on this chain: `balanceOf` minus frozen.
    /// @param wallet the wallet to read
    function freeBalanceOf(address wallet) external view returns (uint256);

    /// @notice Moves tokens out of a wallet on behalf of the investor's own identity.
    /// @dev The caller must be the identity the registry names for `from`, reverts with `NotLinkedIdentity`
    ///  otherwise. It is an ERC-7579 account, so the call already carries the account's own authentication; a key
    ///  holder calling the token directly is just another caller. Emits `Transfer`, then `IdentityTransfer`.
    ///
    ///  The registry names an identity from the agent's binding first, which the wallet never signs. Binding a
    ///  wallet to an identity therefore lets that identity's keys spend what the wallet holds.
    ///
    ///  No allowance is read or written, and the spender check never runs: it vets third-party spenders, and the
    ///  owner's own identity is not one. A revoked wallet still names its identity here, and can still `transfer`
    ///  out: revoked wallets are a token-wide question, not this function's.
    /// @param from wallet the tokens are taken from, linked to the calling identity
    /// @param to address the tokens are sent to
    /// @param amount number of tokens moved
    /// @return true when the transfer succeeded
    function identityTransfer(address from, address to, uint256 amount) external returns (bool);

    /// @notice Returns the away balance of an away wallet.
    /// @dev A non-canonical envelope reverts rather than reading a key no transition ever wrote.
    /// @param wallet the ERC-7930 envelope of the away wallet
    function awayBalanceOf(bytes calldata wallet) external view returns (uint256);

    /// @notice Returns the sum of every away balance, money on hold not included. The native float, what the
    ///  ERC-20 balances on this chain add up to, is `totalSupply() - totalAwayBalance() - totalOnHold()`.
    function totalAwayBalance() external view returns (uint256);

    /// @notice Returns the money on hold for a move between its two halves. Zero once the move ended, or for a
    ///  ticket that never held anything.
    /// @param ticketId the ticket of the move
    function onHoldOf(bytes32 ticketId) external view returns (uint256);

    /// @notice Returns the sum of all money on hold: the part of `totalSupply` no wallet currently holds.
    function totalOnHold() external view returns (uint256);

    /// @notice Ends a move on the ledger, once, by the shape of its wallets: `amount` leaves the ticket's hold when it
    ///  has one, `from`'s away balance otherwise; a home `to` is minted to, an away `to` credited. A hold may be
    ///  released in parts.
    /// @dev Callable by the bound compliance only, which classified the receipt against the ticket it issued; reverts
    ///  with `OnlyBoundCompliance` otherwise. Reverts with `InsufficientAwayBalance` when `from`'s away balance no
    ///  longer covers `amount`, which leaves the receipt deliverable again. Reverts with `EnforcedPause` while the
    ///  token is paused. Bypasses `_update`, like every ledger transition.
    /// @param from the ERC-7930 envelope of the sender: an away wallet, or the home wallet of a move out
    /// @param to the ERC-7930 envelope of the wallet the move ends on
    /// @param amount the exact amount that moved
    /// @param ticketId the ticket of the move
    function finishMove(bytes calldata from, bytes calldata to, uint256 amount, bytes32 ticketId) external;

    /// @notice Takes `amount` out of `from`'s away balance and puts it on hold against `ticketId`: the away chain
    ///  burned it for the first half of a move, and the second half has not landed. The amount leaves
    ///  `totalAwayBalance` for `totalOnHold`, `totalSupply` does not move; the amount is still the sender's. `finishMove` for the same ticket later takes
    ///  it from the hold. A hold the ticket already has grows by `amount`.
    /// @dev Callable by the bound compliance only; reverts with `OnlyBoundCompliance` otherwise. Reverts with
    ///  `InsufficientAwayBalance` when `from`'s away balance no longer covers `amount`, and with `EnforcedPause`
    ///  while the token is paused.
    /// @param from the ERC-7930 envelope of the sender, an away wallet
    /// @param amount the exact amount the away chain burned
    /// @param ticketId the ticket of the move
    function putOnHold(bytes calldata from, uint256 amount, bytes32 ticketId) external;

    /// @notice Burns `amount` of the home wallet `from` and puts it on hold against `ticketId`: a home wallet that
    ///  moves out to an away wallet. The native balance is burned (`Transfer(holder, 0x0)`), the hold joins
    ///  `totalOnHold`, `totalSupply` does not move; `finishMove` later takes it from the hold.
    /// @dev Callable by the bound compliance only, which checked the free balance, the freeze and the rules at the
    ///  ask; reverts with `OnlyBoundCompliance` otherwise. Reverts with `ZeroAddress` when `from` is not a home
    ///  wallet, `AlreadyOnHold`, `ERC20InsufficientBalance` and `EnforcedPause`.
    /// @param from the ERC-7930 envelope of the home wallet
    /// @param amount the amount burned
    /// @param ticketId the ticket of the move
    function burnOntoHold(bytes calldata from, uint256 amount, bytes32 ticketId) external;

    /// @dev What open tickets may still draw from `wallet`, an open bring home included. The compliance reserves
    ///  this when a ticket is written and gives it back when the ticket leaves its open row.
    /// @param wallet the away wallet, ERC-7930
    function reservedOf(bytes calldata wallet) external view returns (uint256);

    /// @dev What `wallet` can still send: its away balance less what open tickets may draw from it, an open bring
    ///  home included. Floors at zero. The compliance bounds every new ask and every bring home by this, so none
    ///  draws on tokens another ticket reserved.
    /// @param wallet the away wallet, ERC-7930
    function availableOf(bytes calldata wallet) external view returns (uint256);

    /// @dev Reserves `amount` of `wallet`'s away balance for a ticket being issued. Callable by the
    ///  bound compliance alone.
    function reserveForTicket(bytes calldata wallet, uint256 amount) external;

    /// @dev Gives back `amount` of what was reserved against `wallet`. Callable by the bound compliance alone.
    function releaseFromTicket(bytes calldata wallet, uint256 amount) external;

    /// @dev The uncounted credit of an away wallet: tokens it holds on its away chain that home does not count for it
    ///  yet, from receipts with no ticket that named it as the receiver. Never part of its away balance, so never
    ///  asked to move.
    /// @param walletKey the canonical key of the away wallet, see {WalletKeyLib-canonicalKey}
    function uncountedCreditOf(bytes32 walletKey) external view returns (uint256);

    /// @dev Sets the uncounted credit of an away wallet to `amount`. Callable by the bound compliance alone, which
    ///  books the receipts with no ticket and their cancels. Emits `UncountedCreditSet`.
    /// @param walletKey the canonical key of the away wallet
    /// @param amount the wallet's uncounted credit from now on
    function setUncountedCredit(bytes32 walletKey, uint256 amount) external;

    /// @dev Initializes a token behind its beacon proxy. Called once, by the factory.
    ///
    ///  The factory binds the compliance to the token's address before the token exists, so `init` does not check
    ///  it. A token deployed any other way must be bound with `bindToken` on its compliance before the first mint:
    ///  until then every mint reverts.
    function init(
        string calldata tokenName,
        string calldata tokenSymbol,
        uint8 tokenDecimals,
        address identityRegistryAddress,
        address complianceAddress,
        address trustedGatewayRegistryAddress,
        address onchainIdAddress,
        address accessManagerAddress
    ) external;

    /// @dev Sends a ticket the compliance put on the ticket bridge, or an ask for its receipt, to this token's peer on
    ///  `chainKey`, on the ticket bridge; on the receipt bridge when its ticket bridge is no longer trusted. Callable
    ///  by the bound compliance alone.
    function sendOnTicketBridge(bytes32 chainKey, bytes32 ticketId, bytes calldata body) external returns (bytes32);

    /// @dev Sends a message for one half of a move, a `MOVE_OUT`, a `BRING_HOME`, or a `TICKET` the compliance put on
    ///  the receipt bridge, to this token's peer on `chainKey` on the receipt bridge, at full finality, and pins
    ///  `halfKey` to that route and peer at its first send. A ticket sent again goes as on the ticket bridge, see
    ///  {sendOnTicketBridge}: to the pinned pair, the former pair inside its window, or the current pair. Any other
    ///  half goes again only to the peer it was pinned to: through its pinned bridge while that is a receipt bridge,
    ///  else through the current route while that peer is still the chain's; otherwise reverts with `PeerChanged`.
    ///  Reverts with
    ///  `ChainNotOpen` when the chain has no receipt bridge set, and with `WrongFinality` when the bridge it leaves
    ///  through does not request full finality for what it sends. Callable by the bound
    ///  compliance alone; reverts with `OnlyBoundCompliance` otherwise. Emits `HalfPinned` at the first send and
    ///  `ProtocolMessageSent`.
    /// @param chainKey the away chain the half goes to
    /// @param halfKey the half, see {MessageTypesLib-halfKeyOf}
    /// @param messageType what the message is
    /// @param body the encoded message
    /// @return the gateway's id for the message
    function sendOnReceiptBridge(
        bytes32 chainKey,
        bytes32 halfKey,
        MessageTypesLib.Message messageType,
        bytes calldata body
    ) external returns (bytes32);

}
