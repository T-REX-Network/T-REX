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

pragma solidity 0.8.31;

import { ErrorsLib } from "../../../libraries/ErrorsLib.sol";
import { WalletKeyLib } from "../../../libraries/WalletKeyLib.sol";
import {
    AccessManagedOwnableBase,
    AccessManagedOwnableUpgradeable
} from "../../../utils/AccessManagedOwnableUpgradeable.sol";
import { ComplianceLedgerLib } from "../ComplianceLedgerLib.sol";
import { ITickets } from "../ITickets.sol";
import { MovementKindLib } from "../MovementKindLib.sol";
import { AbstractModuleUpgradeable } from "./AbstractModuleUpgradeable.sol";
import { IApprovalModule } from "./IApprovalModule.sol";
import { IModule } from "./IModule.sol";

/// @dev Told by {AsyncApprovalModule} that a request waits for this approver's answer. Optional: an approver
///  without code, or one that does not implement it, is simply not told and reads the module's events.
interface IAsyncApprover {

    /// @dev `ticketId`, requested on `compliance`, now waits for the caller's approver. An FHE rule starts
    ///  its computation here and answers from its decryption callback.
    function approvalAsked(address compliance, bytes32 ticketId) external;

}

/// @dev Decides, for a token, whether a requested cross-chain movement is issued, through answers that may come
///  later: an institution's backend, a rule computed with FHE that answers from its decryption callback, any
///  address. The compliance keeps the request `WaitingForApproval`, reserved, while the approvers answer.
///
///  The compliance owner lists the approvers with {setApprovers}. They answer in that order, each on the request
///  id, never on terms of their own: approve, possibly with a lower maximum, or refuse. Nobody can change the
///  recipient or the spender, or widen the range. Once the last approver approved, anyone calls {finalize}, which
///  answers the compliance: it opens the ticket at the lowest maximum approved, and anyone sends it there. The first refusal refuses
///  it at once. A request nobody finished answering is cancelled by anyone past its deadline, on the compliance.
///
///  A relocation between one identity's own wallets changes no position, so it is approved at once, in the
///  request's own transaction, and nobody is asked.
///
///  Changing the approvers stops the requests already waiting, fully approved ones included: their answers so
///  far were given under the old list, so they can no longer progress and are cancelled at their deadline.
///
///  A native transfer cannot wait: the investor executes it in one call. An approver stores an approval of that
///  exact transfer instead, with an expiry, under an id of its own so a decision delivered twice approves one
///  transfer; {checkTransfer} answers from it and {afterTransfer} uses it up. Any one approver can approve a
///  native transfer, so the native path is as strong as the weakest approver: a rule that can only answer
///  later, such as one computed with FHE, never sees native transfers.
///
///  Not judged: mints, the issuer's own action; relocations between one identity's wallets, which change no
///  position; and every agent movement, which never reaches a `TRANSFER_CHECK` module.
contract AsyncApprovalModule is AbstractModuleUpgradeable, AccessManagedOwnableUpgradeable, IApprovalModule {

    /// @dev Where a request awaiting approval stands in this module.
    struct Request {
        /// How many approvers approved so far: the next one to answer is `approvers[approved]`.
        uint64 approved;
        /// The version of the approver list the request was asked under; answers stop when it changes.
        uint64 approversVersion;
        /// Every approver approved: waiting for {finalize}.
        bool fullyApproved;
        /// The requested minimum: an approver's maximum below it refuses.
        uint256 amountMin;
        /// The lowest maximum approved so far, the requested maximum to start with.
        uint256 amountMax;
    }

    /// @dev How many identical native transfers are approved, and until when.
    struct Approval {
        uint64 count;
        /// Unix seconds; the approval is usable strictly before it.
        uint64 expiry;
    }

    /// @custom:storage-location erc7201:erc3643.storage.AsyncApprovalModule
    struct AsyncApprovalStorage {
        /// The approvers per compliance, in the order they answer, scoped by the bind nonce.
        mapping(address compliance => mapping(uint256 nonce => address[])) approvers;
        /// The requests awaiting approval per compliance, by ticket id. Deleted once answered.
        mapping(address compliance => mapping(bytes32 ticketId => Request)) requests;
        /// Native-transfer approvals per compliance, scoped by the bind nonce, keyed by
        /// `keccak256(abi.encode(fromWallet, toWallet, amount))` with the wallet keys the compliance builds.
        mapping(address compliance => mapping(uint256 nonce => mapping(bytes32 transferKey => Approval))) approvals;
        /// Every native approval id each approver used, per compliance. Not scoped by the bind nonce, so a
        /// decision retried after a rebind is still refused.
        mapping(address compliance => mapping(address approver => mapping(bytes32 approvalId => bool))) usedApprovalIds;
        /// How many times each compliance set its approvers. Not scoped by the bind nonce, so a request asked
        /// before a rebind never matches a list set after it.
        mapping(address compliance => uint64) approversVersion;
    }

    // keccak256(abi.encode(uint256(keccak256("erc3643.storage.AsyncApprovalModule")) - 1)) & ~bytes32(uint256(0xff))
    bytes32 private constant _ASYNC_APPROVAL_STORAGE_LOCATION =
        0x8e132769c339aa4b7063edecd97a34a6fcabe204f7e6adaf81c9a125d1e53f00;

    event ApproversSet(address indexed compliance, address[] approvers);
    event ApprovalRequested(address indexed compliance, bytes32 indexed ticketId, address indexed approver);
    event ApprovalGiven(
        address indexed compliance, bytes32 indexed ticketId, address indexed approver, uint256 amountMax
    );
    event ApprovalRefused(address indexed compliance, bytes32 indexed ticketId, address indexed approver);
    event AllApprovalsGiven(address indexed compliance, bytes32 indexed ticketId, uint256 amountMax);
    event TransferApproved(
        address indexed compliance,
        address indexed from,
        address indexed to,
        bytes32 approvalId,
        uint256 amount,
        uint64 expiry,
        uint64 count
    );
    event ApprovalRevoked(
        address indexed compliance, address indexed from, address indexed to, uint256 amount, uint64 count
    );
    event ApprovalUsed(
        address indexed compliance, bytes32 indexed fromWallet, bytes32 indexed toWallet, uint256 amount, uint64 count
    );

    constructor() {
        _disableInitializers();
    }

    /// @dev Initializes the module behind its proxy.
    /// @param accessManagerAddress authority gating the implementation upgrade
    function initialize(address accessManagerAddress) external initializer {
        require(accessManagerAddress != address(0), ErrorsLib.ZeroAddress());

        __AbstractModule_init();
        __AccessManaged_init(accessManagerAddress);
    }

    /* ----- The compliance owner ----- */

    /// @dev Sets who answers the calling compliance's requests, in the order they answer. Requests already
    ///  waiting stop: they were answered so far under the old list, and are cancelled at their deadline.
    ///  Emits `ApproversSet`.
    /// @param approvers backend keys, approver contracts, any address; at least one, none zero
    function setApprovers(address[] calldata approvers) external onlyComplianceCall {
        require(approvers.length != 0, ErrorsLib.ApproversNotSet());
        for (uint256 i = 0; i < approvers.length; i++) {
            require(approvers[i] != address(0), ErrorsLib.ZeroAddress());
        }
        AsyncApprovalStorage storage store = _getAsyncApprovalStorage();
        store.approvers[msg.sender][getNonce(msg.sender)] = approvers;
        store.approversVersion[msg.sender]++;
        emit ApproversSet(msg.sender, approvers);
    }

    /// @dev The approvers of `compliance`, in the order they answer.
    function approversOf(address compliance) public view returns (address[] memory) {
        return _getAsyncApprovalStorage().approvers[compliance][getNonce(compliance)];
    }

    /* ----- The compliance ----- */

    /// @inheritdoc IApprovalModule
    /// @dev Approves a relocation at once, since it changes no position. Otherwise keeps the request and tells
    ///  the first approver. Reverts with no approver set, which refuses the request: a request nobody could
    ///  approve would only hold its reservation until the deadline.
    function approvalRequested(bytes32 ticketId, IModule.TransferContext calldata ctx, uint64)
        external
        onlyComplianceCall
    {
        if (ComplianceLedgerLib.isRelocation(ctx.fromIdentity, ctx.toIdentity)) {
            // The compliance already records it `WaitingForApproval`, so this answer opens it inside the request.
            ITickets(msg.sender).answerApproval(ticketId, ctx.amountMax);
            return;
        }
        AsyncApprovalStorage storage store = _getAsyncApprovalStorage();
        address[] storage approvers = store.approvers[msg.sender][getNonce(msg.sender)];
        require(approvers.length != 0, ErrorsLib.ApproversNotSet());
        store.requests[msg.sender][ticketId] = Request({
            approved: 0,
            approversVersion: store.approversVersion[msg.sender],
            fullyApproved: false,
            amountMin: ctx.amountMin,
            amountMax: ctx.amountMax
        });
        _ask(msg.sender, ticketId, approvers[0]);
    }

    /* ----- The approvers ----- */

    /// @dev Approves a request awaiting approval, at most at `amountMax`. Only the approver whose turn it is
    ///  may answer. A maximum below the requested minimum refuses. The last approval only records the request
    ///  as fully approved, so an approver answering from a callback never pays for, nor reverts on, the
    ///  answer; {finalize} gives it. Emits `ApprovalGiven`, and `AllApprovalsGiven` on the last.
    function approveTicket(address compliance, bytes32 ticketId, uint256 amountMax)
        external
        onlyBoundCompliance(compliance)
    {
        (Request storage request, address[] storage approvers) = _requestForCaller(compliance, ticketId);
        if (amountMax < request.amountMax) request.amountMax = amountMax;
        if (request.amountMax == 0 || request.amountMax < request.amountMin) {
            _refuse(compliance, ticketId);
            return;
        }
        request.approved++;
        emit ApprovalGiven(compliance, ticketId, _msgSender(), request.amountMax);

        if (request.approved < approvers.length) {
            _ask(compliance, ticketId, approvers[request.approved]);
            return;
        }
        request.fullyApproved = true;
        emit AllApprovalsGiven(compliance, ticketId, request.amountMax);
    }

    /// @dev Opens a request every approver approved, at the lowest maximum approved, by answering the
    ///  compliance; anyone then sends the ticket with `sendTicket` there. Anyone may call it. A failure reverts and
    ///  leaves the request fully approved, so it can be tried again before the deadline.
    ///  Refused once the approvers changed: a replaced approver, its key leaked for example, opens nothing.
    function finalize(address compliance, bytes32 ticketId) external {
        AsyncApprovalStorage storage store = _getAsyncApprovalStorage();
        Request storage request = store.requests[compliance][ticketId];
        require(request.fullyApproved, ErrorsLib.NotFullyApproved(ticketId));
        require(request.approversVersion == store.approversVersion[compliance], ErrorsLib.ApproversChanged(ticketId));
        uint256 approvedMax = request.amountMax;
        delete store.requests[compliance][ticketId];
        ITickets(compliance).answerApproval(ticketId, approvedMax);
    }

    /// @dev Refuses a request awaiting approval. Only the approver whose turn it is may answer. Emits
    ///  `ApprovalRefused`.
    function refuseTicket(address compliance, bytes32 ticketId) external onlyBoundCompliance(compliance) {
        _requestForCaller(compliance, ticketId);
        _refuse(compliance, ticketId);
    }

    /// @dev Approves one native transfer of exactly `amount` from `from` to `to`, usable until `expiry`, by
    ///  any approver of `compliance`. Approving the same transfer again, under another `approvalId`, adds one
    ///  to its count, and the newest expiry applies to all of them. Approvals already expired are dropped
    ///  first, so a new one never brings them back. Emits `TransferApproved`.
    /// @param approvalId the approver's own id for this decision, refused if it was used before, so a decision
    ///  delivered twice approves one transfer, not two
    function approveTransfer(
        address compliance,
        bytes32 approvalId,
        address from,
        address to,
        uint256 amount,
        uint64 expiry
    ) external onlyBoundCompliance(compliance) {
        _requireApprover(compliance);
        require(amount != 0, ErrorsLib.ZeroValue());
        require(expiry > block.timestamp, ErrorsLib.ExpiryInPast(expiry));
        mapping(bytes32 => bool) storage usedIds = _getAsyncApprovalStorage().usedApprovalIds[compliance][_msgSender()];
        require(!usedIds[approvalId], ErrorsLib.ApprovalIdAlreadyUsed(approvalId));
        usedIds[approvalId] = true;

        Approval storage approval =
            _approval(compliance, WalletKeyLib.walletId(from), WalletKeyLib.walletId(to), amount);
        bool earlierApprovalsExpired = approval.expiry <= block.timestamp;
        if (earlierApprovalsExpired) approval.count = 0;
        approval.count++;
        approval.expiry = expiry;

        emit TransferApproved(compliance, from, to, approvalId, amount, expiry, approval.count);
    }

    /// @dev Withdraws one approval of a native transfer, expired or not, by any approver of `compliance`. Read
    ///  {approvalOf} first: a newer approval already dropped the expired ones, so this would withdraw the newer
    ///  one. Emits `ApprovalRevoked`.
    function revokeApproval(address compliance, address from, address to, uint256 amount)
        external
        onlyBoundCompliance(compliance)
    {
        _requireApprover(compliance);
        Approval storage approval =
            _approval(compliance, WalletKeyLib.walletId(from), WalletKeyLib.walletId(to), amount);
        require(approval.count != 0, ErrorsLib.TransferNotApproved(from, to, amount));
        approval.count--;

        emit ApprovalRevoked(compliance, from, to, amount, approval.count);
    }

    /// @dev Where a request awaiting approval stands in this module; all zeros once answered.
    function requestOf(address compliance, bytes32 ticketId) external view returns (Request memory) {
        return _getAsyncApprovalStorage().requests[compliance][ticketId];
    }

    /// @dev The approvals stored for a native transfer of exactly `amount` from `from` to `to`.
    function approvalOf(address compliance, address from, address to, uint256 amount)
        external
        view
        returns (Approval memory)
    {
        return _approval(compliance, WalletKeyLib.walletId(from), WalletKeyLib.walletId(to), amount);
    }

    /// @dev Whether `approver` already used `approvalId` with `compliance`, so a service can tell a retry from
    ///  a new decision.
    function isApprovalIdUsed(address compliance, address approver, bytes32 approvalId) external view returns (bool) {
        return _getAsyncApprovalStorage().usedApprovalIds[compliance][approver][approvalId];
    }

    /* ----- Native transfers ----- */

    /// @inheritdoc IModule
    /// @dev A native transfer between two identities passes on an unexpired approval for its exact amount. An
    ///  issuance is not judged here: it waits for the approvers instead.
    function checkTransfer(TransferContext calldata ctx) external view override returns (uint256) {
        if (!_needsStoredApproval(ctx)) return type(uint256).max;
        Approval storage approval = _approval(ctx.compliance, ctx.fromWallet, ctx.toWallet, ctx.amountMax);
        if (approval.count == 0 || approval.expiry <= block.timestamp) return 0;
        return type(uint256).max;
    }

    /// @inheritdoc IModule
    /// @dev Uses up one approval of the native transfer that just moved. Never reverts: on a transfer a revert
    ///  here is a veto, and {checkTransfer} already decided.
    function afterTransfer(TransferContext calldata ctx) external override onlyComplianceCall {
        if (!_needsStoredApproval(ctx)) return;
        Approval storage approval = _approval(msg.sender, ctx.fromWallet, ctx.toWallet, ctx.amountMax);
        if (approval.count == 0) return;
        approval.count--;

        emit ApprovalUsed(msg.sender, ctx.fromWallet, ctx.toWallet, ctx.amountMax, approval.count);
    }

    /// @inheritdoc IModule
    function moduleTypes() external pure returns (ModuleType[] memory types) {
        types = new ModuleType[](3);
        types[0] = ModuleType.TRANSFER_CHECK;
        types[1] = ModuleType.AFTER;
        types[2] = ModuleType.APPROVAL;
    }

    /// @inheritdoc IModule
    /// @dev Nothing to verify: the approvers are set with `addAndSetModule`.
    /// @return always true
    function canComplianceBind(address) external pure returns (bool) {
        return true;
    }

    /// @inheritdoc IModule
    /// @dev Binds anywhere, in any order. Bound without approvers, it refuses every cross-chain request and
    ///  every native transfer between two identities until they are set.
    /// @return always true
    function isPlugAndPlay() external pure returns (bool) {
        return true;
    }

    /// @inheritdoc IModule
    /// @return _name the name of the module
    function name() external pure returns (string memory _name) {
        return "AsyncApprovalModule";
    }

    /// @inheritdoc AccessManagedOwnableBase
    /// @param interfaceId the interface identifier, as specified in ERC-165
    /// @return true if the contract implements `interfaceId`
    function supportsInterface(bytes4 interfaceId)
        public
        view
        virtual
        override(AbstractModuleUpgradeable, AccessManagedOwnableBase)
        returns (bool)
    {
        return interfaceId == type(IApprovalModule).interfaceId
            || AbstractModuleUpgradeable.supportsInterface(interfaceId)
            || AccessManagedOwnableBase.supportsInterface(interfaceId);
    }

    /// @dev Gated through the shared authority.
    function _authorizeUpgrade(address) internal override restricted { }

    /// @dev The waiting request, and the approvers of `compliance`, once checked that the caller is the
    ///  approver whose turn it is.
    function _requestForCaller(address compliance, bytes32 ticketId)
        private
        view
        returns (Request storage request, address[] storage approvers)
    {
        AsyncApprovalStorage storage store = _getAsyncApprovalStorage();
        request = store.requests[compliance][ticketId];
        // A request is only kept once `setApprovers` ran, so its version is at least one: zero means none is
        // waiting here, never asked or already answered.
        require(request.approversVersion != 0, ErrorsLib.UnknownApprovalRequest(ticketId));
        require(request.approversVersion == store.approversVersion[compliance], ErrorsLib.ApproversChanged(ticketId));
        require(!request.fullyApproved, ErrorsLib.AlreadyFullyApproved(ticketId));
        approvers = store.approvers[compliance][getNonce(compliance)];
        // Past the end only after a rebind left the list empty: then nobody's turn comes.
        address expected = request.approved < approvers.length ? approvers[request.approved] : address(0);
        require(_msgSender() == expected, ErrorsLib.NotTheNextApprover(_msgSender(), expected));
    }

    /// @dev Forgets the request and refuses it on the compliance, which releases its reservation.
    function _refuse(address compliance, bytes32 ticketId) private {
        delete _getAsyncApprovalStorage().requests[compliance][ticketId];
        emit ApprovalRefused(compliance, ticketId, _msgSender());
        ITickets(compliance).answerApproval(ticketId, 0);
    }

    /// @dev Announces whose turn it is, and tells that approver when it is a contract. Telling is best
    ///  effort: an approver that does not implement {IAsyncApprover} reads the event instead, and its failure
    ///  never refuses the request.
    function _ask(address compliance, bytes32 ticketId, address approver) private {
        emit ApprovalRequested(compliance, ticketId, approver);
        if (approver.code.length == 0) return;
        try IAsyncApprover(approver).approvalAsked(compliance, ticketId) { } catch { }
    }

    function _requireApprover(address compliance) private view {
        address[] storage approvers = _getAsyncApprovalStorage().approvers[compliance][getNonce(compliance)];
        address caller = _msgSender();
        for (uint256 i = 0; i < approvers.length; i++) {
            if (approvers[i] == caller) return;
        }
        revert ErrorsLib.NotAnApprover(caller);
    }

    /// @dev A native transfer between two identities: the one movement an approval is stored for.
    function _needsStoredApproval(TransferContext calldata ctx) private pure returns (bool) {
        return ctx.kind == MovementKindLib.TRANSFER && !ctx.isIssuance && ctx.fromIdentity != ctx.toIdentity;
    }

    function _approval(address compliance, bytes32 fromWallet, bytes32 toWallet, uint256 amount)
        private
        view
        returns (Approval storage)
    {
        bytes32 transferKey = keccak256(abi.encode(fromWallet, toWallet, amount));
        return _getAsyncApprovalStorage().approvals[compliance][getNonce(compliance)][transferKey];
    }

    function _getAsyncApprovalStorage() private pure returns (AsyncApprovalStorage storage store) {
        assembly ("memory-safe") {
            store.slot := _ASYNC_APPROVAL_STORAGE_LOCATION
        }
    }

}
