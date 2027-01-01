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

pragma solidity 0.8.31;

import { IERC3643Compliance } from "@openzeppelin/contracts/interfaces/IERC3643.sol";

import { IModule } from "./modules/IModule.sol";

interface IModularCompliance is IERC3643Compliance {

    event ModuleInteraction(address indexed target, bytes data);
    event ModuleAdded(address indexed module);
    event ModuleTypesRecorded(address indexed module, IModule.ModuleType[] moduleTypes);

    error ComplianceNotSuitableForBindingToModule(address module);
    error MaxModulesReached(uint256 maxValue);
    error ModuleAlreadyBound();
    error ModuleHasNoType();
    error DuplicateModuleType(uint8 moduleType);
    error ModuleNotBound();

    /// functions
    /**
     *  @dev adds a module to the list of compliance modules
     *  @param _module address of the module to add
     *  there cannot be more than 25 modules bound to the modular compliance for gas cost reasons
     *  the module must name at least one type in `moduleTypes`, and it is sorted into the list of each type
     *  it names, so the compliance only calls it where it said it answers
     *  allowed while tickets are open; a module of the `APPROVAL` type reverts with `NewTicketsNotPaused` unless new
     *  tickets are paused for the whole token
     *  Restricted to the configured AccessManager role (OWNER).
     *  Emits a ModuleAdded event and a ModuleTypesRecorded event
     */
    function addModule(address _module) external;

    /**
     *  @dev re-reads what a bound module says it is and files it again
     *  @param _module address of the bound module to resynchronise
     *  a module sits behind a proxy, so an implementation upgrade can change what `moduleTypes` answers while
     *  this compliance still routes by what it recorded at binding. A module on `AbstractModuleUpgradeable`
     *  refuses such an upgrade; this is the repair for one that is not, or whose new code dropped that guard.
     *  Until this is called, the compliance keeps
     *  calling the module for a type it dropped, which reverts on every movement, and never calls it for a type
     *  it gained
     *  removing and re-adding the module is not the same thing: an unbind increments the module's bind nonce,
     *  which is how a module scopes its per-compliance settings, so the rebound module comes back unconfigured
     *  allowed while tickets are open; an approval module reverts with `NewTicketsNotPaused` unless new tickets are
     *  paused
     *  Restricted to the configured AccessManager role (OWNER).
     *  Emits a ModuleTypesRecorded event, including when nothing changed
     */
    function resyncModuleTypes(address _module) external;

    /**
     *  @dev removes a module from the list of compliance modules
     *  @param _module address of the module to remove
     *  allowed while tickets are open; an approval module reverts with `NewTicketsNotPaused` unless new tickets are
     *  paused
     *  Restricted to the configured AccessManager role (OWNER).
     *  Emits a ModuleRemoved event
     */
    function removeModule(address _module) external;

    /**
     *  @dev removes a module from the list of compliance modules without calling it, for a module that
     *  reverts on `unbindCompliance` or everywhere. The module keeps its own binding record, so the same
     *  address cannot be added again; a fresh deployment can. Allowed while tickets are open; an approval module
     *  still needs new tickets paused (`NewTicketsNotPaused`).
     *  @param _module address of the module to remove
     *  Restricted to the configured AccessManager role (OWNER).
     *  Emits a ModuleForceRemoved event and no ModuleRemoved, so indexers can tell a forced removal
     *  from a regular one
     */
    function forceRemoveModule(address _module) external;

    /**
     *  @dev calls any function on bound modules
     *  can be called only on bound modules, also while tickets are open
     *  @param callData the bytecode for interaction with the module, abi encoded
     *  @param _module The address of the module
     *  Restricted to the configured AccessManager role (OWNER), or to the role the AccessManager gives the module
     *  function on this compliance: `setTargetFunctionRole(compliance, [moduleFunction], role)`. The role opens
     *  that function on every module bound here, and its holders need it with no execution delay.
     *  Three functions stay with the OWNER whatever role they are given: a module's `multicall` runs any of its
     *  functions, `afterTransfer` writes what a tracker counts, and `approvalRequested` can approve a waiting move.
     *  Any other function a module expects the compliance to call by itself must never be given a role.
     *  emits a `ModuleInteraction` event
     */
    function callModuleFunction(bytes calldata callData, address _module) external;

    /**
     * @dev Adds a module to the modular compliance contract and performs multiple interactions with it in a single transaction.
     *
     * This function allows the contract owner to add a new compliance module and immediately configure it by calling
     * specified functions on the module. This can be useful for setting up the module with initial parameters or configurations
     * right after it is added.
     *
     * @param _module The address of the module to add. The module must either be "plug and play"
     * or be able to bind with the compliance contract.
     * @param _interactions An array of bytecode representing function calls to be made on the module.
     * These interactions are performed after the module is added.
     *
     * Requirements:
     * - The caller must hold the required AccessManager role (OWNER).
     * - The `_module` address must not be a zero address.
     * - The `_module` must not already be bound to the contract.
     * - The total number of modules must not exceed 25 after adding the new module.
     * - The `_interactions` array must contain no more than 5 elements to prevent out-of-gas errors.
     * - An approval module needs new tickets paused (`NewTicketsNotPaused`). Open tickets do not hold it back.
     *
     * Operations:
     * - The function first adds the module using the `addModule` function.
     * - Then, it iterates over the `_interactions` array, performing each
     *   interaction on the module using the `callModuleFunction`.
     *
     * Emits:
     * - A `ModuleAdded` event upon successful addition of the module.
     * - A `ModuleInteraction` event for each function call made to the module during the interaction phase.
     *
     * Reverts if:
     * - Any of the above requirements are not met.
     * - Any of the module interactions fail during execution.
     */
    function addAndSetModule(address _module, bytes[] calldata _interactions) external;

    /**
     *  @dev getter for the modules bound to the compliance contract
     *  returns address array of module contracts bound to the compliance
     */
    function getModules() external view returns (address[] memory);

    /**
     *  @dev checks whether every bound module allows `_spender` to move `_value` from `_from` to `_to`
     *  @param _spender address initiating the transfer on behalf of `_from`
     *  @param _from address of the transfer sender
     *  @param _to address of the transfer receiver
     *  @param _value amount of tokens sent
     *  only the `SPENDER` modules are consulted, and all of them must agree; they receive the same resolved
     *  context as a rule, with the spender as a native ERC-7930 envelope
     *  a direct transfer needs no spender check: the spender is the sender, already covered by
     *  {canTransfer}
     *  returns true when no bound module objects, including when none enforces a spender rule
     *  only the bound token may call it, right before its `transferFrom` moves anything: `_spender` is kept
     *  for the rest of that transfer, so the `TRANSFER_CHECK` and `AFTER` modules see it in their context too
     */
    function canSpenderCall(address _spender, address _from, address _to, uint256 _value) external returns (bool);

    /**
     *  @dev function called whenever the token moves tokens outside a plain transfer: a forced transfer or a
     *  recovery by an agent
     *  the standard `transferred` cannot say what moved the tokens, and a module counting an investor's own
     *  activity must tell these movements apart, so the token reports them here with the kind they were,
     *  `FORCED_TRANSFER` or `RECOVERY` from `MovementKindLib`, and the trackers see them under that kind
     *  no rule is asked: the token checked the movement itself, see the token
     *  the token is trusted with `_kind`: it is the only caller and the kind is its own operation
     *  This function can be called ONLY by the token bound to the compliance
     *  @param _from address of the wallet the tokens left
     *  @param _to address of the wallet the tokens landed on
     *  @param _amount amount of tokens moved
     *  @param _kind which operation moved them, a `MovementKindLib` constant
     */
    function agentTransferred(address _from, address _to, uint256 _amount, uint8 _kind) external;

    /**
     *  @dev getter for the bound modules of one type, in the order they were bound
     *  @param moduleType which modules to list, see {IModule-ModuleType}
     *  a module that named several types appears in each of their lists
     */
    function getModulesByType(IModule.ModuleType moduleType) external view returns (address[] memory);

    /**
     *  @dev checks if a module is bound to the compliance contract
     *  returns true if module is bound, false otherwise
     */
    function isModuleBound(address _module) external view returns (bool);

}
