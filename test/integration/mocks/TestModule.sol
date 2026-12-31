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

import { AbstractModuleUpgradeable } from "contracts/compliance/modular/modules/AbstractModuleUpgradeable.sol";

contract TestModule is AbstractModuleUpgradeable {

    /// @dev raised when a caller other than the upgrade admin tries to move upgrade authority
    error NotUpgradeAdmin();

    /// @dev address authorized to upgrade this test module
    address private _upgradeAdmin;

    /// state variables
    mapping(address => uint256) private _complianceData;
    mapping(address => bool) private _blockedTransfers;

    /// functions

    /**
     * @dev initializes the contract and sets the initial state.
     * @notice This function should only be called once during the contract deployment.
     */
    function initialize() external initializer {
        __AbstractModule_init();
        _upgradeAdmin = msg.sender;
    }

    /// @dev Transfers upgrade authority to a pending admin (two-step: pendingAdmin must call acceptUpgradeAdmin).
    address private _pendingUpgradeAdmin;

    function transferUpgradeAdmin(address newAdmin) external {
        require(msg.sender == _upgradeAdmin, NotUpgradeAdmin());
        _pendingUpgradeAdmin = newAdmin;
    }

    function acceptUpgradeAdmin() external {
        require(msg.sender == _pendingUpgradeAdmin, NotUpgradeAdmin());
        _upgradeAdmin = _pendingUpgradeAdmin;
        _pendingUpgradeAdmin = address(0);
    }

    function upgradeAdmin() external view returns (address) {
        return _upgradeAdmin;
    }

    function doSomething(uint256 _value) external onlyComplianceCall {
        _complianceData[msg.sender] = _value;
    }

    function blockModule(bool _blocked) external onlyComplianceCall {
        _blockedTransfers[msg.sender] = _blocked;
    }

    function getComplianceData(address _compliance) external view returns (uint256) {
        return _complianceData[_compliance];
    }

    function getBlockedTransfers(address _compliance) external view returns (bool) {
        return _blockedTransfers[_compliance];
    }

    /**
     *  @dev See {IModule-checkTransfer}.
     *  no limit unless the compliance blocked transfers through `blockModule` (just a test module)
     */
    function checkTransfer(TransferContext calldata ctx) external view override returns (uint256) {
        if (_blockedTransfers[ctx.compliance]) {
            return 0;
        }
        return type(uint256).max;
    }

    /**
     *  @dev See {IModule-canComplianceBind}.
     */
    function canComplianceBind(address) external pure returns (bool) {
        return true;
    }

    /**
     *  @dev See {IModule-isPlugAndPlay}.
     */
    function isPlugAndPlay() external pure returns (bool) {
        return true;
    }

    /**
     *  @dev See {IModule-name}.
     */
    function name() public pure returns (string memory _name) {
        return "TestModule";
    }

    /**
     *  @dev Test function to cover onlyBoundCompliance modifier: true once the modifier let the body run
     */
    function invokeOnlyBoundCompliance(address _compliance)
        external
        view
        onlyBoundCompliance(_compliance)
        returns (bool)
    {
        return true;
    }

    /// @dev Upgrade guard: only the upgrade admin may authorize an upgrade.
    function _authorizeUpgrade(address) internal virtual override {
        require(msg.sender == _upgradeAdmin, NotUpgradeAdmin());
    }

    // Fallback function to accept any callData (used for testing _selector with short callData)
    fallback() external { }

    /// @dev See {IModule-moduleTypes}.
    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.TRANSFER_CHECK;
    }

}
