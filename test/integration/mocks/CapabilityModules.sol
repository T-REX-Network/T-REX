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

import { IComplianceLedger } from "contracts/compliance/modular/IComplianceLedger.sol";
import { MovementKindLib } from "contracts/compliance/modular/MovementKindLib.sol";
import { AbstractModuleUpgradeable } from "contracts/compliance/modular/modules/AbstractModuleUpgradeable.sol";
import { IModule } from "contracts/compliance/modular/modules/IModule.sol";

/// @dev Base for the dispatch fixtures: it counts what the compliance called and remembers the last context,
///      so a test asserts on what a module was actually asked rather than on a mock's internals.
abstract contract RecordingModule is AbstractModuleUpgradeable {

    uint256 public transferActionCalls;
    uint256 public mintActionCalls;
    uint256 public burnActionCalls;

    /// @dev What the fixture answers from `checkTransfer`. Set in `initialize`, not through a field
    ///      initializer: those run in the implementation's constructor and never reach proxy storage.
    uint256 internal _allowed;

    /// @dev Whether the fixture allows a spender. Same reason.
    bool internal _spenderAllowed;

    /// @dev The last context and amount that reached one of the action hooks.
    TransferContext public lastContext;
    uint256 public lastAmount;

    function initialize() external initializer {
        __AbstractModule_init();
        _allowed = type(uint256).max;
        _spenderAllowed = true;
    }

    /// @dev `true` allows everything, `false` refuses everything: both the amount a rule answers and the
    ///      verdict a spender policy gives, so one call covers whichever types the fixture names.
    function setAllow(bool allow) external {
        _allowed = allow ? type(uint256).max : 0;
        _spenderAllowed = allow;
    }

    function setAllowedAmount(uint256 allowed) external {
        _allowed = allowed;
    }

    function setSpenderAllowed(bool allowed) external {
        _spenderAllowed = allowed;
    }

    /// @dev Total invocations across the three action hooks, for a single "never called" assertion.
    function totalHookCalls() external view returns (uint256) {
        return transferActionCalls + mintActionCalls + burnActionCalls;
    }

    function canComplianceBind(address) external pure returns (bool) {
        return true;
    }

    function isPlugAndPlay() external pure returns (bool) {
        return true;
    }

    function name() external pure virtual returns (string memory);

    function _authorizeUpgrade(address) internal override { }

    /// @dev Counts the movement under the hook it would have been before the three merged into one, so the
    ///      suites keep asserting "the mint hook fired" rather than "a hook fired".
    function _countAndRecord(TransferContext calldata ctx) internal {
        if (ctx.fromWallet == bytes32(0)) mintActionCalls++;
        else if (ctx.toWallet == bytes32(0)) burnActionCalls++;
        else transferActionCalls++;
        lastContext = ctx;
        lastAmount = ctx.amountMax;
    }

}

/// @dev A post-state veto: an `AFTER` module that refuses every movement once `setAllow(false)`, by reverting
///      with its own error, which is how a check on the state a movement leaves behind is written.
contract RevertingAfterModule is RecordingModule {

    error AfterRefused();

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        require(_allowed != 0, AfterRefused());
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "RevertingAfterModule";
    }

}

/// @dev A `TRANSFER_CHECK` that reads `kind`: it refuses every mint and allows everything else.
contract NoMintModule is RecordingModule {

    function checkTransfer(TransferContext calldata ctx) external pure override returns (uint256) {
        return ctx.kind == MovementKindLib.MINT ? 0 : type(uint256).max;
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.TRANSFER_CHECK;
    }

    function name() external pure override returns (string memory) {
        return "NoMintModule";
    }

}

/// @dev A rule and nothing else.
contract RuleOnlyModule is RecordingModule {

    function checkTransfer(TransferContext calldata) external view override returns (uint256) {
        return _allowed;
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.TRANSFER_CHECK;
    }

    function name() external pure override returns (string memory) {
        return "RuleOnlyModule";
    }

}

/// @dev A rule that caps only delegated movements: what moves through `transferFrom` or a named spender.
contract DelegatedCapRuleModule is RecordingModule {

    function checkTransfer(TransferContext calldata ctx) external view override returns (uint256) {
        if (ctx.spender.length == 0) return type(uint256).max;
        return _allowed;
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.TRANSFER_CHECK;
    }

    function name() external pure override returns (string memory) {
        return "DelegatedCapRuleModule";
    }

}

/// @dev A spender policy and nothing else.
contract SpenderOnlyModule is RecordingModule {

    function checkSpender(TransferContext calldata) external view override returns (bool) {
        return _spenderAllowed;
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.SPENDER;
    }

    function name() external pure override returns (string memory) {
        return "SpenderOnlyModule";
    }

}

/// @dev A tracker and nothing else: records each of the three actions separately, so a test can tell a mint
///      from a burn from a transfer.
contract TrackerOnlyModule is RecordingModule {

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "TrackerOnlyModule";
    }

}

/// @dev Both vets a movement and keeps a count of it, the shape of a rule with a counter of its own.
contract RuleAndTrackerModule is RecordingModule {

    function checkTransfer(TransferContext calldata) external view override returns (uint256) {
        return _allowed;
    }

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure virtual returns (ModuleType[] memory types) {
        types = new ModuleType[](2);
        types[0] = ModuleType.TRANSFER_CHECK;
        types[1] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "RuleAndTrackerModule";
    }

}

/// @dev The same two types as {RuleAndTrackerModule}, listed in the other order.
contract TrackerAndRuleModule is RuleAndTrackerModule {

    function moduleTypes() external pure override returns (ModuleType[] memory types) {
        types = new ModuleType[](2);
        types[0] = ModuleType.AFTER;
        types[1] = ModuleType.TRANSFER_CHECK;
    }

}

/// @dev Names all three types, so a compliance routes every question at it.
contract AllTypesModule is RecordingModule {

    function checkTransfer(TransferContext calldata) external view override returns (uint256) {
        return _allowed;
    }

    function checkSpender(TransferContext calldata) external view override returns (bool) {
        return _spenderAllowed;
    }

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](3);
        types[0] = ModuleType.TRANSFER_CHECK;
        types[1] = ModuleType.SPENDER;
        types[2] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "AllTypesModule";
    }

}

/// @dev Names no type at all: binding it must be refused.
contract NoTypeModule is RecordingModule {

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](0);
    }

    function name() external pure override returns (string memory) {
        return "NoTypeModule";
    }

}

/// @dev Names the same type twice: binding it must be refused.
contract DuplicateTypeModule is RecordingModule {

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](2);
        types[0] = ModuleType.TRANSFER_CHECK;
        types[1] = ModuleType.TRANSFER_CHECK;
    }

    function name() external pure override returns (string memory) {
        return "DuplicateTypeModule";
    }

}

/// @dev Writes to its own storage inside `allowedAmount`. It cannot inherit the base, where the function is a
///      view, so it reproduces the plumbing by hand; the compliance calls it under `staticcall`, so every
///      movement it is consulted on must revert.
contract WritingRuleModule {

    uint256 public writes;

    mapping(address => bool) private _bound;

    function bindCompliance(address compliance) external {
        _bound[compliance] = true;
    }

    function unbindCompliance(address compliance) external {
        _bound[compliance] = false;
    }

    function checkTransfer(IModule.TransferContext calldata) external returns (uint256) {
        writes++;
        return type(uint256).max;
    }

    function moduleTypes() external pure returns (IModule.ModuleType[] memory types) {
        types = new IModule.ModuleType[](1);
        types[0] = IModule.ModuleType.TRANSFER_CHECK;
    }

    function isComplianceBound(address compliance) external view returns (bool) {
        return _bound[compliance];
    }

    function canComplianceBind(address) external pure returns (bool) {
        return true;
    }

    function isPlugAndPlay() external pure returns (bool) {
        return true;
    }

    function name() external pure returns (string memory) {
        return "WritingRuleModule";
    }

}

/// @dev Reads the ledger: refuses a recipient whose position plus pending reaches the cap. The shape of a
///      distribution rule with no ledger of its own.
/// @dev A rule keyed on the sender: the identity class every lockup, holding floor and outflow limit
///      belongs to. It exists to prove such a rule is asked at all, so a wallet the registry no longer
///      attributes cannot walk past it by presenting a zero sender.
contract LockedSenderModule is RecordingModule {

    /// Identities that may not send. Keyed by compliance, as every module setting is.
    mapping(address compliance => mapping(address identity => bool)) public lockedOf;

    function setLocked(address identity, bool locked) external onlyComplianceCall {
        lockedOf[msg.sender][identity] = locked;
    }

    function checkTransfer(TransferContext calldata ctx) external view override returns (uint256) {
        if (ctx.fromIdentity == address(0)) return type(uint256).max;
        return lockedOf[ctx.compliance][ctx.fromIdentity] ? 0 : type(uint256).max;
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.TRANSFER_CHECK;
    }

    function name() external pure override returns (string memory) {
        return "LockedSenderModule";
    }

}

/// @dev A lockup: an identity always keeps a locked amount. What it may send is its position less what it already
///      promised out and less that locked amount.
contract LockedAmountModule is RecordingModule {

    /// What each identity must keep. Keyed by compliance, as every module setting is.
    mapping(address compliance => mapping(address identity => uint256 amount)) public lockedAmountOf;

    function setLockedAmount(address identity, uint256 amount) external onlyComplianceCall {
        lockedAmountOf[msg.sender][identity] = amount;
    }

    function checkTransfer(TransferContext calldata ctx) external view override returns (uint256) {
        if (ctx.fromIdentity == address(0) || ctx.fromIdentity == ctx.toIdentity) return type(uint256).max;
        IComplianceLedger ledger = IComplianceLedger(ctx.compliance);
        uint256 position = ledger.positionOf(ctx.fromIdentity);
        uint256 notFree = ledger.pendingOutOf(ctx.fromIdentity) + lockedAmountOf[ctx.compliance][ctx.fromIdentity];
        if (notFree >= position) return 0;
        return position - notFree;
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.TRANSFER_CHECK;
    }

    function name() external pure override returns (string memory) {
        return "LockedAmountModule";
    }

}

contract CappedRecipientModule is RecordingModule {

    /// Zero means no cap.
    mapping(address compliance => uint256) public capOf;

    function setCap(uint256 cap) external onlyComplianceCall {
        capOf[msg.sender] = cap;
    }

    function checkTransfer(TransferContext calldata ctx) external view override returns (uint256) {
        if (ctx.toIdentity == address(0) || ctx.fromIdentity == ctx.toIdentity) return type(uint256).max;
        uint256 cap = capOf[ctx.compliance];
        if (cap == 0) return type(uint256).max;
        IComplianceLedger ledger = IComplianceLedger(ctx.compliance);
        uint256 held = ledger.positionOf(ctx.toIdentity) + ledger.pendingInOf(ctx.toIdentity);
        return held >= cap ? 0 : cap - held;
    }

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](2);
        types[0] = ModuleType.TRANSFER_CHECK;
        types[1] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "CappedRecipientModule";
    }

}

/// @dev A rule that also keeps a count of mints, the shape of a supply-limit rule. Its transfer and burn
///      actions stay at the base default, so a mint is the only movement it records.
contract RuleAndMintTrackerModule is RecordingModule {

    function checkTransfer(TransferContext calldata) external view override returns (uint256) {
        return _allowed;
    }

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](2);
        types[0] = ModuleType.TRANSFER_CHECK;
        types[1] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "RuleAndMintTrackerModule";
    }

}

/// @dev Implements a refusing `allowedAmount` but names only `TRACKER`, so the compliance must never consult
///      it for an amount. Covers the desync direction that would silently drop a rule.
contract UndeclaredRuleModule is RecordingModule {

    function checkTransfer(TransferContext calldata) external pure override returns (uint256) {
        return 0;
    }

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "UndeclaredRuleModule";
    }

}

/// @dev A tracker that keeps its own record of native balances, the shape of a snapshot or a max-balance module
///      that cannot read the token: a native wallet (a key below 2^160) is debited on every departure and credited
///      on every arrival, a `DELEGATION` debits its native wallet alone, a `RECALL` credits it alone, and
///      an optional cap refuses a `TRANSFER` or a `MINT` that leaves the recipient's record above it.
contract NativeLedgerModule is RecordingModule {

    error CapExceeded(bytes32 wallet, uint256 recorded, uint256 cap);

    mapping(bytes32 wallet => uint256 amount) public recorded;
    uint256 public cap;

    function setCap(uint256 newCap) external {
        cap = newCap;
    }

    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        _countAndRecord(ctx);
        if (ctx.kind == MovementKindLib.DELEGATION) {
            _debit(ctx.fromWallet, ctx.amountMax);
            return;
        }
        if (ctx.kind == MovementKindLib.RECALL) {
            _credit(ctx.toWallet, ctx.amountMax);
            return;
        }
        _debit(ctx.fromWallet, ctx.amountMax);
        _credit(ctx.toWallet, ctx.amountMax);
        if (cap == 0 || (ctx.kind != MovementKindLib.TRANSFER && ctx.kind != MovementKindLib.MINT)) return;
        uint256 held = recorded[ctx.toWallet];
        require(held <= cap, CapExceeded(ctx.toWallet, held, cap));
    }

    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](1);
        types[0] = ModuleType.AFTER;
    }

    function name() external pure override returns (string memory) {
        return "NativeLedgerModule";
    }

    function _credit(bytes32 wallet, uint256 amount) private {
        if (_isNative(wallet)) recorded[wallet] += amount;
    }

    function _debit(bytes32 wallet, uint256 amount) private {
        if (_isNative(wallet)) recorded[wallet] -= amount;
    }

    function _isNative(bytes32 wallet) private pure returns (bool) {
        return wallet != bytes32(0) && uint256(wallet) < (1 << 160);
    }

}
