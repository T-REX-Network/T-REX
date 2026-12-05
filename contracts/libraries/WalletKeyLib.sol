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

import { InteroperableAddress } from "@openzeppelin/contracts/utils/draft-InteroperableAddress.sol";

import { ErrorsLib } from "./ErrorsLib.sol";

/// @title WalletKeyLib
/// @notice Canonical ERC-7930 handling for the wallet keys of the bridged ledger.
library WalletKeyLib {

    /// @dev version (2) + chainType (2) + chainReference length (1) + address length (1)
    uint256 private constant HEADER_LENGTH = 6;

    /// @dev The ERC-7930 chain type of EVM chains, whose chain reference is the minimal big-endian chain id.
    bytes2 private constant EVM_CHAIN_TYPE = 0x0000;

    /// @notice Parses a version 1 ERC-7930 envelope, requiring it to be canonical.
    /// @dev One encoding per wallet, so one ledger key per wallet. Any other way of writing a wallet would give
    ///  it a second ledger key, or name no wallet at all, so it is refused.
    /// @param envelope the interoperable address
    /// @return chainType the CAIP-350 chain type
    /// @return chainReference the chain reference bytes
    /// @return addr the address bytes
    function parse(bytes memory envelope)
        internal
        pure
        returns (bytes2 chainType, bytes memory chainReference, bytes memory addr)
    {
        bool canonical;
        (canonical, chainType, chainReference, addr) = tryParse(envelope);
        require(canonical, ErrorsLib.NonCanonicalInteroperableAddress(envelope));
    }

    /// @notice {parse} without the revert, for a caller that must refuse a malformed wallet rather than revert.
    /// @param envelope the interoperable address
    /// @return canonical whether the envelope is a version 1 ERC-7930 envelope that names both a chain and an
    ///  address, written the one standard way
    /// @return chainType the CAIP-350 chain type
    /// @return chainReference the chain reference bytes
    /// @return addr the address bytes
    function tryParse(bytes memory envelope)
        internal
        pure
        returns (bool canonical, bytes2 chainType, bytes memory chainReference, bytes memory addr)
    {
        bool success;
        (success, chainType, chainReference, addr) = InteroperableAddress.tryParseV1(envelope);

        // `tryParseV1` ignores bytes after the address, and they would be the same wallet under another key.
        bool noTrailingBytes = HEADER_LENGTH + chainReference.length + addr.length == envelope.length;
        // `tryParseV1` accepts an envelope with only one of the two, but a wallet is an address on a chain.
        bool namesAChainAndAnAddress = chainReference.length != 0 && addr.length != 0;
        // Only an EVM envelope has one standard spelling this library can rebuild and compare against.
        bool writtenTheStandardWay = chainType != EVM_CHAIN_TYPE || _isCanonicalEvm(envelope);

        canonical = success && noTrailingBytes && namesAChainAndAnAddress && writtenTheStandardWay;
    }

    /// @dev Whether an EVM envelope is written the one standard way: a 20-byte address and the shortest chain
    ///  reference of a real chain id. Rebuilding it from its chain id and address must give back the same bytes. Any
    ///  other spelling (a padded address, an empty or zero-led chain reference) names the same wallet under another
    ///  key, or no wallet at all; chain id 0 is a lone zero byte, and no EVM chain has it.
    function _isCanonicalEvm(bytes memory envelope) private pure returns (bool) {
        (bool success, uint256 chainId, address account) = InteroperableAddress.tryParseEvmV1(envelope);
        bool onARealChain = chainId != 0;
        bool rebuildsTheSameBytes = keccak256(envelope) == keccak256(InteroperableAddress.formatEvmV1(chainId, account));
        return success && onARealChain && rebuildsTheSameBytes;
    }

    /// @notice Returns the ledger key of a wallet: `keccak256` over its canonical envelope.
    /// @param envelope the interoperable address
    function canonicalKey(bytes memory envelope) internal pure returns (bytes32 key) {
        parse(envelope);
        assembly ("memory-safe") {
            key := keccak256(add(envelope, 0x20), mload(envelope))
        }
    }

    /// @notice Returns the ledger key of a satellite wallet: a canonical envelope on any chain but this one.
    /// @param envelope the interoperable address
    function satelliteKey(bytes memory envelope) internal view returns (bytes32 key) {
        parse(envelope);
        (bool isEvm, uint256 chainId,) = InteroperableAddress.tryParseEvmV1(envelope);
        require(!isEvm || chainId != block.chainid, ErrorsLib.NotASatelliteWallet(envelope));
        assembly ("memory-safe") {
            key := keccak256(add(envelope, 0x20), mload(envelope))
        }
    }

    /// @notice The id a wallet has in the compliance's ledger and in a module's context: a native address padded
    ///  on the left, the canonical key of the envelope otherwise.
    /// @param envelope the interoperable address
    function walletId(bytes memory envelope) internal view returns (bytes32) {
        (bool native, address wallet) = isReferenceChain(envelope);
        if (native) return walletId(wallet);
        return canonicalKey(envelope);
    }

    /// @notice The id a native wallet has in the compliance's ledger and in a module's context.
    /// @param wallet the address on this chain
    function walletId(address wallet) internal pure returns (bytes32) {
        return bytes32(uint256(uint160(wallet)));
    }

    /// @notice Tells whether an envelope designates an EVM wallet on this chain.
    /// @param envelope the interoperable address
    /// @return onReferenceChain true when the envelope is a non-zero EVM address on `block.chainid`
    /// @return wallet the unwrapped address, or zero when the envelope is not on this chain
    function isReferenceChain(bytes memory envelope) internal view returns (bool onReferenceChain, address wallet) {
        parse(envelope);
        (bool isEvm, uint256 chainId, address addr) = InteroperableAddress.tryParseEvmV1(envelope);
        onReferenceChain = isEvm && chainId == block.chainid && addr != address(0);
        if (onReferenceChain) wallet = addr;
    }

}
