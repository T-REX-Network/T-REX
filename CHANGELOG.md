# Change Log
All notable changes to this project will be documented in this file.

## [Unreleased] - v5

### Changed

- **Home Decides: cross-chain moves go through home, as tickets and receipts.** This replaces the validations,
  settlements, parked legs, delegations and recalls described in the entries below. What integrators see:
  - *The four messages, format version 2.* `TICKET` (`TicketMessage`): home lets one move happen on the sender's
    away chain, once, before its valid until. `RECEIPT` (`ReceiptMessage`): the away token says what it did, for the
    ticket (half 0) or for one half, with an answer `Executed`, `Expired` or `StillOpen`. `MOVE_OUT`
    (`MoveOutMessage`): home mints on an away chain, the second half of a move. `BRING_HOME` (`BringHomeMessage`):
    home burns an away wallet's tokens to bring them home. Every message carries version 2; any other version is
    refused on both sides. Away tokens never talk to each other: a move between two away chains is a ticket to the
    sender's chain, the money on hold at home, then a `MOVE_OUT` to the receiver, or back to the sender when the
    rules refuse the receiver. A ticket id is built from the whole request, its kind included, with a spender key of
    zero when the move names no spender, and starts with the first four bytes of the sender's chain key: the same ask
    mined again after a home reorg keeps its id, and home refuses another chain's receipt under it; the `TICKET`
    carries the `kind` (0, a move) so the away token hashes it; the ask block hash names which
    copy the away token executed. `docs/satellite-lite.md` is the away token's contract.
  - *New functions.* On the compliance: `askToMove`, `sendTicket` (the first send of an approved
    ticket, at any time or, for a home wallet's move out, before its valid until; a resend before valid until, or an
    ask for the receipt, three at most),
    `cancelTickets`, `sendSecondHalf`, `bringHome`, `cancelHold`, `closeByHand`, `applyWaitingReceipt`,
    `refuseWaitingReceipt`, `blockAwayChain`, `unblockAwayChain`, `setValidityWindows`, `setWaitingTime`,
    `setMeasuredTimes`, `setAskLimits`, `setAskLimitOf`, `setNewTicketsPaused`, `setTicketLimits`, `receiveReceipt`, and
    the views `ticketOf`, `waitingReceiptOf`, `isAwayChainBlocked`, `validityWindows`,
    `waitingTimeOf`, `measuredTimesOf`, `askLimits`, `askLimitOf`, `areNewTicketsPaused`, `ticketLimitsOf`. On the token:
    `setReceiptBridge`, `removeReceiptBridge`, `setTicketBridge`, `sendOnTicketBridge`,
    `sendOnReceiptBridge`, `checkReceiptOrigin`, `putOnHold`, `burnOntoHold`, `finishMove`, `reserveForTicket`,
    `releaseFromTicket`, `setUncountedCredit`, and the views `awayBalanceOf`, `totalAwayBalance`, `onHoldOf`,
    `totalOnHold`, `uncountedCreditOf` (by wallet key),
    `receiptBridgeFor`, `ticketBridgeFor`, `pinOf`, `hostileChangeEndsAt`. `totalSupply` is the native supply plus
    `totalAwayBalance` (away balances only) plus `totalOnHold`. On `TrustedGatewayRegistry`:
    `depthOf`, which never reverts (an unknown bridge reads zero, so a caller asks `isTrusted` first), and
    `setTrustedGateway(bridge, trusted, depth)` takes the depth the bridge waits for. Zero is full finality: a token
    takes its receipt bridge, and every money message and receipt, only from a trusted bridge at depth zero. A ticket
    rides the ticket bridge at that bridge's own depth, which the token does not check. A depth may be set again and
    is read on every use, and a distrusted bridge is never trusted again. A receipt bridge's receiving policy is
    immutable at full finality for every source, so home never needs to know which away bridge sent a receipt. Every
    money message, and every ticket on the receipt bridge, reads the receipt bridge's own `requestedFinality()`
    (`IRequestedFinality`) and reverts `WrongFinality` unless it is full finality; a receiving policy that admits less
    than full finality reverts `WrongFinality` too. `setReceiptBridge(chainType, chainReference, bridge,
    awayChainSelector, awayReceiptBridge)` records the away side the bridge's receiving policy is asked about, per away
    chain and bridge. `answerApproval` and `statusOf` stay, on `ITickets`. On the compliance's ledger:
    `onHoldForwardOf(chainKey)` and `reservedFromOf(chainKey)`.
  - *Changed functions, and the rules of the new ones.* `setPeer(chainKey, peer, replacesAHostilePeer)` takes a
    third parameter. A planned change (`false`) keeps the former pair for four waiting times of the away chain; a
    second planned change of the route or the peer inside that window would drop the former pair, so
    `setReceiptBridge` and `setPeer` refuse it with `RouteChangedTooRecently(chainKey, allowedAt)`. Moving to a new
    bridge and a new away token is therefore two planned changes, four waiting times apart. The same bridge or the
    same peer set again is no change: it is never refused and keeps the former pair (`setReceiptBridge` still writes
    the bridge's away side). A removed bridge is set again at once, and the pair open at the close is dropped. A hostile
    replacement (`true`) keeps no former pair and freezes asks, ticket sends, asks for
    receipts and cancels for that chain for four waiting times (`hostileChangeEndsAt`); receipts land, halves and
    bring homes go out, and every close by hand but the cancel of an open move or of one waiting for approval runs.
    After either change, a half that is not a ticket goes again only to the peer it was pinned to, through its pinned
    bridge for as long as the half is owed and that bridge is a receipt bridge, then through the current route while
    that peer is still the chain's (`PeerChanged` otherwise).
    `removeReceiptBridge` on a chain with no receipt bridge emits again. `cancelHold(ticketId)` only starts the cancel;
    `sendSecondHalf(ticketId, wallet)` sends every half of it, the first one included, and the cancel's `BRING_HOME`
    goes out even when the receiver's uncounted credit is zero. The `Ticket` that `ticketOf` returns ends with
    `cancelReturnsToTheSender`, the cancel's stage: a wallet that moved to itself is both the wallet the bring home
    burns and the one the return mints to. `closeByHand` mints money on hold with no ticket whose tokens left the closed
    chain to the sender's identity contract, after the carried part of an earlier hold. For money on hold with no ticket
    that moved inside the closed chain, once its cancel's bring home burned some of it and the `MOVE_OUT` of that part
    back to the sender is past its valid until on that chain's clock, or never left, `closeByHand` mints only what
    burned to the sender's identity contract and keeps the rest on hold, short. A late zero answer (`Expired`) to a
    `MOVE_OUT` back to the sender that close by hand already returned is applied and changes nothing, once the route is
    set again: it blocks no chain and owes no new half. `closeByHand` reads only an away chain: a home wallet's ticket
    reads home, which has no receipt bridge, and reverts `ReceiptBridgeNotRemoved`; it ends through `cancelTickets` at
    its valid until. With no stored receipt in the read, a receipt waiting at home on the removed bridge no longer holds
    `closeByHand` (no `ApplyWaitingReceiptFirst` there): the away chain's own clock decides. `askToMove` is refused
    while asks are paused on the sender's or the receiver's chain (`setNewTicketsPaused(chainKey, ...)` covers both),
    checks that the chain its first message goes to is open at the ask, also when an approval module is bound
    (`ChainNotOpen`), needs a receiver's other away chain unblocked, under no hostile change, with a waiting time and
    open (`WaitingTimeNotSet`, `ChainNotOpen`; the first send of an approved ticket, a resend or an ask for the receipt
    needs that chain only unblocked, so it still goes out once that chain's receipt bridge was removed or its peer was
    replaced as hostile), counts a take of money on hold in the identity's asks per window (`AskLimitReached`), and
    refuses a spender on a home sender with `SpenderNotAllowed(spender, from, to, value)`, declared on `ITickets`.
    `cancelTickets` refuses a ticket waiting for approval while a receipt for it waits and can be applied
    (`ApplyWaitingReceiptFirst`), and cancels a home wallet's move the approver opened and nobody sent once past its
    valid until, as a ticket waiting for approval: it has no ask, and a holder that spent or froze the tokens left it
    unsendable. A bring home's burn receipt above the away wallet's away balance waits (`ReceiptWaiting`), as a ticket's
    receipt does, instead of reverting its delivery; anyone applies it with `applyWaitingReceipt` once the balance
    covers it. Unbinding the compliance from its token reverts `StillWaitingForTickets` while the reserved total is
    above zero, as before, and also before `latestStopWaitingAt`, the latest `stopWaitingAt` of any ticket.
  - *Interfaces.* `ITransferValidation` is replaced by `ITickets` (the `TransferValidation` contract by `Tickets`),
    and `ISettlementHandler.handleSettlement` by `IReceiptHandler.receiveReceipt(originChainKey, bridge,
    senderPeerKey, receipt)`. New: `IReceivingPolicy` (`getCCVsAndFinalityConfig`, a bridge's receiving policy) and
    `IRequestedFinality` (`requestedFinality`, the finality a bridge requests for what it sends). `IComplianceLedger`,
    `IToken`, `ITREXMessaging` and `ITrustedGatewayRegistry` change as listed here, so their interface ids change.
    `IModularCompliance` loses `syncOwner`. The wire structs are `TicketMessage`, `ReceiptMessage`,
    `MoveOutMessage` and `BringHomeMessage`; `SettlementNotification` and the delegation and recall bodies are gone.
  - *Events.* New: `TicketWritten`, `TicketWaitingForApproval`, `TicketCancelled`, `TicketStillOpen`,
    `ReceiptAsked`, `ReceiptReceived`, `ReceiptApplied`, `ReceiptDuplicate`, `ReceiptOnOlderTerms`,
    `ReceiptRefused(ticketId, chainKey, amount, askBlockHash, reason)`, `ReceiptUnknown`, `ReceiptWaiting`,
    `ReceiptWithoutTicket`, `WaitingReceiptApplied`, `WaitingReceiptRefused`, `SecondHalfSent`,
    `SecondHalfNotSent`, `HalfPinned`, `HoldTaken`, `CancelHoldShort`, `ClosedByHand`, `MoveBreachedRule`,
    `AwayChainBlockSet`, `NewTicketsPausedSet`, `AskLimitsSet`, `AskLimitOfSet`, `TicketLimitsSet`, `ValidityWindowsSet`,
    `WaitingTimeSet`, `MeasuredTimesSet`, `ReceiptBridgeSet`, `ReceiptBridgeRemoved`, `TicketBridgeSet`,
    `VolumeLimitSet`. Changed: `TrustedGatewaySet(bridge, trusted,
    depth)`. Deleted: `TransferValidationIssued`, `TransferValidationAwaitingApproval`, `ValidationResent`,
    `ValidationDiscarded`, `ValidationResolved`, `ValidationSettled`, `ValidationLegConfirmed`, `ValidationOrphaned`,
    `ValidationRoutePinned`, `ValidationIssuancePaused`, `ValidationIssuanceUnpaused`, `SettlementNotified`,
    `SettlementDuplicate`, `SettlementRejected`, `SettlementParked`, `SettlementBodyDiverged`, `ParkedLegSettled`,
    `ReplayedSettlement`, `LateReconciliation`, `ReconciliationWindowSet`, `DefaultValidityWindowSet`, `RouteSet`,
    `FastRouteSet`, `InboundPaused`, `InboundUnpaused`, `InstructionResent`, `ReturnedInTransit`, `DelegatedOut`,
    `RecallInstructed`, `RecallSettled`, `Recalled`, `BurnProofReceived`, `BurnProofDuplicate`, `ReplayedBurnProof`.
  - *Errors.* New: `ApplyWaitingReceiptFirst`, `AskLimitReached`, `NewTicketsNotPaused`, `NewTicketsPaused`,
    `AwayChainBlocked`, `AwayChainNotBlocked`, `AwayClockBeforeValidUntil`, `BelowMinimumAmount`,
    `BridgeDistrusted`, `BridgeNotOnRoute`, `BridgeNotTrusted`, `BringHomeAlreadyOpen`, `CancelNotDue`,
    `HeldReceiptBreaksItsTerms`, `HostileChangeNotOver`, `LaterHoldStillCarries`, `NoAsksLeft`, `NoNewHalfLeft`,
    `NoWaitingReceipt`, `NotACrossChainMove`, `NotAReceiptBridge`, `NotAnAwayChain`,
    `NotEnoughGasForTheSecondHalf`, `NotWaitingForApproval`, `ReceiptBridgeNotRemoved`, `RequestAboveBalance`,
    `RouteChangedTooRecently`, `SecondHalfNotOwed`, `SendNotDue`,
    `TicketAlreadyWritten`, `TicketNotCancellable`, `TooManyOpenTickets`, `UnknownTicket`, `ValidityWindowOutOfRange(duration,
    mustBeAtMost)`, `WaitingTimeNotSet`, `WaitingTimeTooShort`, `WrongFinality(bridge, chainKey)`. Deleted:
    `ChainInboundPaused`, `ChainNotPartOfValidation`, `DelegationMismatch`, `InvalidRequestedRange` (an ask with
    `requestedMin` above `requestedMax` reverts `EmptyAmountRange(requestedMin, requestedMax)`), `FastRouteIsFinalRoute`,
    `GatewayIsFastRoute`, `GatewayNotPinned`, `GatewayNotRouted`, `GatewayNotTrusted`, `NothingInTransit`,
    `ParkedLegAwaitsSettlement`, `ParkedLegNotSettleable`, `RecallAmountExceeded`, `RecallMismatch`,
    `RecallNotPending`, `RecallPending`, `ReconciliationWindowNotSet`, `SenderNotOnSatellite`,
    `SettlementAmountMismatch`, `TransitAmountMismatch`, `UnknownResendKind`, `UnknownValidation`,
    `ValidationAlreadyRequested`, `ValidationAlreadyRouted`, `ValidationIssuancePaused`,
    `ValidationNotAwaitingApproval`, `ValidationNotDiscardable`, `ValidationNotPubliclyDiscardable`,
    `ValidationNotReleasable`, `ValidationNotStuck`, `ValidationNotYetResolvable`. The errors
    that keep their name take a `ticketId` where they took a `validationId`, with the same types.
  - *Renamed, with the same arguments.* Errors: `ValidationExpired` is `TicketExpired`, `ValidationBodyMismatch`
    `TicketMismatch`, `ValidationNotResendable` `TicketNotResendable`, `ValidationSpenderRefused` `SpenderRefused`,
    `EmptyValidationRange` `EmptyAmountRange`, `ValidationsPending` `StillWaitingForTickets`,
    `InsufficientBridgedBalance` `InsufficientAwayBalance`, `NotASatelliteWallet` `NotAnAwayWallet` and
    `TransitAlreadyHeld` `AlreadyOnHold`. Events: `ReservedForValidation` is `ReservedForTicket`,
    `ReleasedFromValidation` `ReleasedFromTicket`, `HeldInTransit` `PutOnHold`, `BridgedTransfer`
    `MovedToAwayWallet`, `SettledToNative` `MovedToHomeWallet` and `ValidationApprovalRefused` `TicketRefused`. On
    `AsyncApprovalModule`: `approveValidation` is `approveTicket`, `refuseValidation` `refuseTicket`, and the events
    `ValidationApproved`, `ValidationRefused` and `ValidationFullyApproved` are `ApprovalGiven`, `ApprovalRefused` and
    `AllApprovalsGiven`. Every renamed error has a new selector and every renamed event a new topic.
  - *Deleted functions.* `requestTransferValidation`, `resendValidation`, `discardExpiredValidations`,
    `resolveStuckValidation`, `settleParkedLeg`, `parkedLegOf`, `validationOf`, `handleSettlement`,
    `setReconciliationWindow`, `reconciliationWindowOf`, `setDefaultValidityWindow`, `defaultValidityWindow`,
    `setIssuancePaused`, `isIssuancePaused`, `setInboundPaused`, `isInboundPaused`, `applyVerdict`, `delegateOut`,
    `instructRecall`, `pendingRecall`, `syncOwner`, `resend`, `holdInTransit`, `returnHeldInTransit`,
    `settleValidation`, `reserveForValidation`, `releaseFromValidation`, `dispatchComplianceValidation`, `setRoute`,
    `routeFor`, `setFastRoute`, `fastRouteFor`, `pinnedRouteFor`, `bridgedBalanceOf`, `totalBridged`, `inTransitOf`,
    `totalInTransit`, and `setTrustedGateway(gateway, trusted)` on the registry (now with a depth).
  - *Roles.* The agent asks to move any wallet's tokens (`askToMove`; the identity linked to the sender, or a home
    sender itself, asks too) and brings home (`bringHome`). The agent pauser blocks and unblocks an away chain and
    refuses a waiting receipt. The compliance manager sets the validity windows, waiting times, measured times, ask
    limits, the pause of new tickets and the ticket caps. The identity manager sets and removes bridges and sets peers
    on the token, a hostile peer's replacement included. A new role, `AWAY_CHAIN_ATTESTER` (appointed by `SUITE_ADMIN`,
    last in `RolesLib.Role`), closes by hand on the compliance: grant it with an execution delay. The interop manager
    trusts and distrusts bridges.
    Asking for a receipt, cancelling a ticket, sending a second half again, cancelling money on hold and applying a
    waiting receipt are open to anyone. `VALIDATION_KEEPER` is deleted from `RolesLib.Role` and from the access
    manager: cancelling is open to anyone.
  - *Settings, with OpenZeppelin's values for Base.* Measured times per away chain (`setMeasuredTimes`): clock lead
    30 s, full finality delivery 1,148 s, reorg slot shift 60 s. On chain, a waiting time must be at least one hour
    and above the full finality delivery plus the clock lead; a validity window at most one day, a product bound
    rather than a sizing result, until the owner gives another. The other sizing
    conditions (OpenZeppelin's shortest validity window 372 s and shortest waiting time 5,485 s, its clock lag of
    120 s with the reorg slot shift inside it) are checked off chain. Validity windows
    (`setValidityWindows`): 25 minutes for every ticket, on the ticket bridge and on the receipt bridge. The ticket
    bridge's window must cover a delivery at full finality (above 24.6 minutes on Base) whenever the ticket bridge can
    run at full finality: before the rollout gates are live, and during a health gate trip. Waiting time per away
    chain (`setWaitingTime`): 95 minutes. OpenZeppelin gives no values for the ask limits (`setAskLimits`: open
    tickets and asks per identity, the ask window, the smallest amount) or the ticket caps (`setTicketLimits`: per
    ticket and per window): the operator sizes them. After the per-ticket cap is lowered, copies from
    dropped home blocks and money on hold are still judged against the former cap for the longest validity window plus
    four waiting times: an honest receipt of a copy sent under it would echo a maximum above the new cap. A receipt whose delivery sends a second
    half reverts unless 550,000 gas is left for that send (449,545 gas at most measured with the test bridge), so a
    receipt bridge needs a delivery gas limit of at least about 1,250,000 gas; measure it again with the production
    bridge.
  - *Storage: four namespaces change shape, with no migration.* No v5 proxy is deployed, so the fields the design no
    longer uses are gone instead of kept: a proxy of an earlier v5 commit cannot be upgraded to this version, deploy a
    new suite. The compliance's `erc3643.storage.TransferValidation` is replaced by `erc3643.storage.Tickets`, at
    another slot, which starts with `validityWindows`, `waitingTimes` and `tickets` (the `ITickets.Ticket` records).
    `erc3643.storage.TREXMessaging` (the token) reads `routes` as `receiptBridges` and `fastRoutes` as `ticketBridges`,
    loses `pinnedRoutes`, `pinnedPeers` and `inboundPaused`, and gains `pins` (one pin per half: its bridge, its peer's
    key, then the peer itself), `awayReceiptBridges`, `formerReceiptBridges` and `hostileChangedAt`.
    `erc3643.storage.TREXToken` (the token) reads `bridgedBalance` as `awayBalance`, `inTransit` as `onHold` (keyed by
    ticket id), `totalInTransit` as `totalOnHold` and `reservedForValidations` as `reservedForTickets`, loses
    `totalBridged`, `recalls`, `lastRecallId`, `openRecall`, `settledProofs`, `lastDelegationId` and `delegations`, and
    gains `totalAwayBalance` (away balances only) and `uncountedCredit`, each away wallet's uncounted credit.
    The new
    `erc3643.storage.AwayChainVolumeModule` belongs to a new module. `erc3643.storage.ComplianceLedger` loses its
    unused gap field and gains `onHoldForward` and `reservedFrom` at its end; `IComplianceLedger` gains `onHoldForwardOf`
    and `reservedFromOf`, so its interface id changes. `TREXCompliance`, `TREXEligibility`, `TREXIdentityRegistryStorage`, `TREXAccessManager` and the other modules' namespaces are
    unchanged.
  - *Fixes to money on hold, receipts and wallets.* A short cancel that resumes once carried credit comes back
    counts its new halves from zero again, so its next bring home is never refused with `NoNewHalfLeft`. A suite
    deployed with an approval module among its first modules binds it: `ModularCompliance.init` pauses new tickets while it
    adds them, since no ask exists yet, and runs them again after. `cancelTickets` judges a waiting receipt that
    answers no ticket home sent as `applyWaitingReceipt` does, by the sender's away balance plus the uncounted credit
    it may carry, and refuses the cancel with `ApplyWaitingReceiptFirst` when that covers it. A receipt naming no
    sender for a half that burns (any half of an open bring home, or the latest half of a hold's cancel while its
    bring home is out) is refused as `WrongMoveOut` and blocks its chain, a zero answer included: no move out was sent
    under that number. Taking money on hold and closing it by hand use the sender's identity of now, written on the
    record, so a sender linked only after its receipt was booked moves its own position and gets the return at its
    identity contract, instead of reverting. A wallet envelope must name both a chain and an address, and an EVM
    chain id of zero is not canonical (`NonCanonicalInteroperableAddress`; a receipt naming such a wallet is refused
    and blocks its chain instead of reverting its delivery). Close by hand tells the trackers of the carried earlier
    move only once the hold it closes is settled, then of the hold's own move. `AwayChainVolumeModule` starts the
    window of a chain never counted at its first move counted. A mint receipt for a half is good only while its money
    is still on hold: once close by hand ended the money, a mint for the half it read as expired is refused as
    `WrongMoveOut` and blocks its chain, instead of taking the amount from the sender a second time. A receipt naming
    a burned wallet for the latest half of money on hold with no bring home out (a move out, sent or not) is refused
    as `AboveTheBringHome` and blocks its chain, a zero answer included: no burn was sent under that number. Close by
    hand applies the earlier move a hold carries from the identity that earlier hold's sender has now, so a carry two
    holds deep no longer reverts on a sender booked with no identity. `setPeer` compares the
    peer receipts come from, so writing a chain's default peer out in full, or emptying a peer equal to the default,
    is no change and starts no window. A receipt another away chain parked under a ticket's id before the ask was mined
    no longer gets the ticket's own chain blocked as `AnotherBody`, nor holds the ticket's cancel;
    `applyWaitingReceipt` judges a receipt before it reads the sender's balance, so a bad one is always cleared and
    blocks the chain that sent it. A burn receipt's chain is read off the burned wallet.
  - *Docs and the away token the tests run against.* `docs/satellite-lite.md` names the `AnotherValidUntil` refusal
    (a still open answer on home's own ask block hash echoing another valid until: nothing applied, its chain
    blocked) and why home need not know a receipt's away bridge. `docs/compliance-modules.md` states `DELEGATION`
    as told at Done for a home wallet's move out to its own identity, a move out to another identity being told as
    the `CROSS_CHAIN` the rules were asked about, and a bring home whose funded home
    wallet the ledger counts under another identity as sent back to the away wallet, not refused. The test
    `SatelliteLiteMock` has two receivers, an away ticket bridge and an away receipt bridge, takes a `MOVE_OUT` or a
    `BRING_HOME` only from the receipt bridge and sends every receipt through it; its constructor takes both.

  - *Who may ask, and what is announced.* An agent moves a home wallet's tokens only to a wallet of the same identity,
    otherwise `WalletsNotLinked`: giving them to somebody else is a forced transfer. Only the holder's identity takes
    money on hold with no ticket by asking again, otherwise `NotAuthorizedForWallet`. Money on hold going forward to
    another identity is reserved against the sender's identity too, so a rule on the sender counts it. New events:
    `HoldCancelStarted`, `TicketApproved` and, on the token, `UncountedCreditSet`.

### Added

- **A module function can have a role of its own.** Every module setting goes through
  `ModularCompliance.callModuleFunction`, which only the OWNER could call, so an account that only changes one
  setting could also add and remove modules. The AccessManager admin can now give a module function a role with
  the compliance as target (`setTargetFunctionRole(compliance, [moduleFunction], role)`), and its holders may
  call that function and no other. The OWNER keeps every function. Three functions never open to a role: a module's
  `multicall`, `afterTransfer` and `approvalRequested`. A suite that gives no such role is unchanged,
  unless a bound module shares a function signature with a compliance function that already has a role; no module
  shipped here does. A holder with an execution delay is refused. The authority must answer
  `getTargetFunctionRole`, as `bindToken` already required. `docs/compliance-modules.md` gains the "Who may
  change a module's settings" section.
- **`AwayChainVolumeModule`: a limit on what may leave one away chain in a window.** A `TRANSFER_CHECK` and
  `AFTER` module, per compliance. The compliance owner sets `setVolumeLimit(chainKey, limitPerWindow, window)`
  (`VolumeLimitSet`, read with `volumeLimitOf(compliance, chainKey)`); home's own key is refused. `checkTransfer`
  answers the room left on the chain the money leaves, less the money on hold forward from it (`onHoldForwardOf`)
  and less what its open tickets reserve (`reservedFromOf`); `afterTransfer` counts a move once, when it is done.
  Its storage is the new `erc3643.storage.AwayChainVolumeModule` namespace. See `docs/compliance-modules.md`.

- **Reorg-stable validation ids, parked legs, and the hash in the settlement.** A validation may now be
  attested to a satellite before the reference chain's finality. `validationId` is `bytes32`,
  `keccak256(abi.encode(canonicalKey(from), salt))` for a `salt` the requester supplies to
  `requestTransferValidation`, so the same request lands under the same id whatever block or order it lands in;
  a salt reused for the same wallet, a replayed request included, reverts `ValidationAlreadyRequested`.
  `lastValidationId` is gone. `SettlementNotification` carries `hash`, the `hashValidation` of the body the Lite
  executed under, and `hashValidation` commits to the terms alone (id, wallets, spender, range, token), leaving
  `expiry` and `reconciliationWindow` out so a body re-issued after a reorg dropped the first issuance hashes
  the same. The body carries the `salt`, as does `TransferValidationIssued`, so an agent can send a dropped
  request again from the Lite's copy. The settlement path never reverts on the leg itself and never halts the
  token any more: a leg for an id nothing is issued under is parked (`SettlementParked`, `parkedLegOf`) and the
  chain's inbound paused; the request sent again with the same salt issues the same id and sends no leg to the
  chain that already executed, and `settleParkedLeg(validationId, chainKey)`, for anyone, then judges the leg as
  a delivery would (`ParkedLegSettled`, or its verdict through `IToken.applyVerdict`); a leg that reverts there
  stays parked and is tried again. A leg outside the issued terms is consumed with the chain paused: under the
  issued hash, or from a chain the validation does not involve, the Lite broke a rule (`SettlementRejected`, the
  validation stands); under another hash from an involved chain the satellite executed a body this chain never
  canonically issued (`ValidationOrphaned`), and a `Pending` validation ends in the new terminal status
  `Orphaned` with its reservation released. A leg inside the terms settles whatever hash
  it carries, `SettlementBodyDiverged` on record when it is not the issued one. `SettlementLegMismatch` and
  `SettlementOutOfBounds` are removed. `docs/satellite-lite.md` gains the "Lanes" section: which types may ride
  before finality, and what a Lite does with a second body under a known id.

- **Cross-chain requests can wait for an approval** (#127). A new module type, `APPROVAL`, one at most per
  compliance. While one is bound, `requestTransferValidation` narrows and reserves as before but records the
  validation as `AwaitingApproval` (`TransferValidationAwaitingApproval`) instead of issuing it, and tells the
  module (`IApprovalModule.approvalRequested`). The request's `expiry` is the deadline for the answer and
  stays the satellite's deadline once issued, so the rules are never older than one validity window when it
  executes. `answerApproval(validationId, approvedMax)`, from the module alone, issues it, narrowed when
  lower, or refuses it (`ValidationApprovalRefused`); `discardExpiredValidations` discards an unanswered one
  past its deadline, for anyone, and `statusOf` reads it `Expired` from then on. A settlement for a validation
  never sent (waiting, refused or unanswered) is parked, as one for an id never taken is. Errors
  `NotWaitingForApproval`, `NotTheApprovalModule`,
  `OneApprovalModuleOnly`. `AsyncApprovalModule` is the `APPROVAL` module: approvers set per compliance answer
  in order on the validation id and can only approve, narrow or refuse (`approveValidation`,
  `refuseValidation`); the last approval marks the request fully approved and anyone issues it with
  `finalize`, so a callback approver never reverts on a paused chain. Approver contracts are told through
  `IAsyncApprover.approvalAsked`, so a rule computed with FHE answers from its decryption callback.
  Relocations are approved at once; a new approver list stops the requests already waiting, fully approved ones
  included (`finalize` reverts with `ApproversChanged`). Native transfers
  use stored approvals of an exact transfer with an expiry, under an approver's `approvalId`
  (`approveTransfer`, `revokeApproval`, `approvalOf`, `isApprovalIdUsed`); a new approval never brings expired ones
  back. Errors `ApproversNotSet`,
  `ApproversChanged`, `NotAnApprover`, `NotTheNextApprover`, `NotFullyApproved`, `AlreadyFullyApproved`, `UnknownApprovalRequest`,
  `ApprovalIdAlreadyUsed`, `ExpiryInPast`, `TransferNotApproved`.
- **`resendValidation(validationId, chainKey, to, spender)`** sends the leg of an issued validation again, byte
  for byte, through the gateway the issuance pinned. Before it, a validation leg the transport lost could only be
  waited out: the reservation stayed locked until `releaseAt` and a new validation had to be requested. Callable by
  the sender's identity, by the recipient's identity for the leg toward the recipient's chain, or by AGENT: either
  leg while `Pending` and before `expiry`, and the recipient's leg once the burn landed (`AwaitingMint`) before
  `releaseAt`, since the receiving Lite checks the burn message against that leg, and a leg sent later could land
  after the pair was resolved, when the ledger has already returned the burned amount to the sender. `to` and
  `spender` come from `TransferValidationIssued` and must rebuild the stored hash (`ValidationBodyMismatch`
  otherwise). Refused otherwise (`ValidationNotResendable`), past the
  deadline (`ValidationExpired`), toward a chain the validation does not involve (`ChainNotPartOfValidation`),
  while issuance toward the chain is paused (`ValidationIssuancePaused`), and by the token after a route switch
  or a peer change (`ValidationAlreadyRouted`). Emits `ValidationResent`. Rebuild lives in `TransferValidationLib`.
- **A module upgrade cannot change what the module names.** A compliance reads `moduleTypes()` once, at
  binding, so an upgrade that changed it left every bound compliance calling the module by the old types until
  its owner called `resyncModuleTypes`, and a module shared by several issuers needed every one of them to
  notice. `AbstractModuleUpgradeable.upgradeToAndCall` now compares the list of types before and after the
  upgrade, order included, and reverts with `ModuleTypesChanged` when they differ. A module that needs other types is deployed
  as a new module and bound in place of the old one. `resyncModuleTypes` stays as the owner's repair for a
  module the guard does not cover: one not built on the base, or upgraded to code that dropped the override.
- **Delegation-out and recall, end to end, retryable** (`Token.delegateOut`, `Token.instructRecall`,
  `Token.resend`, the burn proof):
  - `delegateOut(holder, toWallet, amount)` burns `amount` of `holder`'s free native balance and credits
    `toWallet`, a satellite wallet of the same identity, under a sequential `delegationId`; `totalSupply` is
    unchanged. A `MINT_INSTRUCTION { delegationId, toWallet, amount, holder }` goes to the Lite, and
    `keccak256(chainKey, peerKey, toWallet, amount, holder)` is stored so a resend can prove it repeats it. Callable
    by the holder, the holder's identity, or AGENT. The compliance is told as `DELEGATION`
    (`MovementKindLib.DELEGATION = 7`) so it follows a registry relink of the holder; no rule is asked.
  - `instructRecall(wallet, amount, nativeWallet)` (AGENT, not pause-gated) records a `PendingRecall` with the
    gateway and peer it is dispatched to, one open recall per wallet (`RecallPending`), bounded by the bridged
    position, and sends a `RECALL_INSTRUCTION`. `pendingRecall(recallId)` exposes the record.
  - A `BURN_PROOF { recallId, burnedWallet, amount }` for an open recall is admitted only from that recall's peer and
    gateway, so a later route or peer change cannot strand it; a distrusted gateway is still refused. It must name the
    instructed wallet and chain and prove at most the instructed amount, possibly zero. Before the credit,
    `ModularCompliance.syncOwner(nativeWallet)` follows any relink of the native wallet. The bridged position is
    debited (`Recalled`, `RecallSettled`) and the native wallet the instruction recorded is minted to. The compliance
    is then told as `RECALL` (`MovementKindLib.RECALL = 8`), native wallet to the same native wallet, the inverse of
    the `DELEGATION`, so an `AFTER` module sees both legs of a round trip; no rule is asked, and a zero proof reports
    nothing. The settled proof's hash is kept: the same proof again is a no-op (`BurnProofDuplicate`); a different
    proof for a settled recall, or one for a recall never issued, pauses the token (`ReplayedBurnProof`).
  - `resend(kind, id, data)` (AGENT) sends a mint (`kind` 0) or recall (`kind` 1) instruction again, byte for byte,
    under its id, through the current route, to the same peer (`PeerChanged` otherwise). A recall resend moves the
    admitted gateway to the current route.
  - New linked library `TokenDelegationLib`; `TokenStorage` gains `recalls`, `lastRecallId`, `openRecall`,
    `settledProofs`, `lastDelegationId`, `delegations` after `reservedForValidations`.
  - `docs/satellite-lite.md`: the rules a Lite must follow, the retry table, and the accepted limitations.

- **The suite AccessManager lays its own roles out** (`TREXAccessManager.initializeSuite`,
  `TREXAccessManager.setupSuite`): a fresh suite's manager is initialized in its proxy constructor with the
  issuer's admin and the four CREATE3-predicted suite addresses, and writes which role opens which function,
  who hands out which role, and the two service grants (`AGENT` to the token, `IRS_WRITER` to the registry)
  from there. The factory never holds `ADMIN_ROLE` on a suite manager: no transient grant, no revoke, no
  renounce. An issuer running their own manager calls `createDomain` then `setupSuite(domainId, token)`,
  which reads the registry, storage and compliance from the token so the four always belong to one suite,
  and is also how one manager hosts several suites in one or several domains. Binding a registry to a
  reused storage stays with `IRS_BINDER`; a fresh storage binds its first registry at init as before.
  - Removed: `TREXAccessManager.assign`, both forms of `AccessManagerSetupLib.commissionSuite`, the suite
    tables and per-contract wrappers of the library, and the error `NotAssigned`.
  - `AccessManagerSetupLib` keeps the platform wiring only (factory, implementation authority, gateway
    registry, identity factory policy).
  - An issuer's own setup is one transaction: `multicall([createDomain(name), setupSuite(domainCount() + 1,
    token)])` on the manager. Deploying and setting up stay two transactions, because the factory never
    writes into a manager it is given (audit #77) and the two are usually signed by different parties.
  - `setupSuite` runs once per token and reverts with `SuiteAlreadySetUp` afterwards: a second run would
    reset every role mapping the admin changed since, and a run into another domain would move the suite
    while its storage and the token's old `AGENT` grant stay behind. A contract's rows are written the first
    time it joins a domain and never again, so a registry, storage or compliance shared by a second token
    keeps every row its admin changed. A registry, storage or compliance already in another domain is
    refused with the same error, see the entries on the storage and on a shared registry below. Who hands
    out which role is set once, in `createDomain`, so a second suite in a domain no longer puts the default
    appointers back. The library reset rows and appointers on every run.
  - **Breaking, deployment order:** the factory initializes a fresh suite manager with `initializeSuite`,
    which only the new `TREXAccessManager` implementation has. Publish it in the same implementation
    authority version as this factory (`publishAndUpgrade`, one transaction for all five implementations);
    a factory deployed against an authority still serving the previous manager reverts every
    fresh-manager deploy, with nothing half-deployed. Scripts that called `commissionSuite` or
    `TREXAccessManager.assign` call `setupSuite` instead.
- **Every namespaced struct's layout is pinned** (`test/standard/NamespaceFields.t.sol`). A namespace's slot
  comes from its string alone, so a struct that changes shape under an unchanged string makes an upgraded
  proxy read old bytes under new names, with no revert and no failing deployment test. The test points each
  of the 17 namespaced structs at its real slot, writes every field and asserts the slot and byte it lands
  in. Removing, reordering, retyping or inserting a field fails; appending one at the end does not.
- **Identity-type-aware claim requirements** (per-type claim topics with default fallback):
  - The `TREXRegistry` can hold an alternative set of required claim topics per ONCHAINID identity
    type (`IdentityTypes`: ASSET, INDIVIDUAL, CORPORATE, IOT, CLAIM_ISSUER, SMART_CONTRACT,
    PUBLIC_AUTHORITY, AI_AGENT), on top of the default ERC-3643 set managed by
    `addClaimTopic` / `removeClaimTopic` / `getClaimTopics`.
  - New OWNER-gated functions on `ITREXRegistry`: `addClaimTopicForIdentityType`,
    `removeClaimTopicForIdentityType`, and the view `getClaimTopicsForIdentityType`. Identity type 0
    is rejected, as it means "no type" and always resolves to the default topics. Each per-type set
    is capped at 15 topics, like the default set.
  - `isVerified()` resolves the investor's identity type and evaluates the topic set registered
    for that type. **Override semantics, not additive**: a
    non-empty set for a type fully replaces the default set for identities of that type; a type that
    should require the default topics plus extras must list the default topics in its set
    explicitly. Adding a topic to the default set later does not reach types holding an override.
  - The identity type is read from the ONCHAINID IdentityFactory's creation-time record
    (`identityTypeOf`), never from the identity contract itself: the record is written once at
    minting with no update path, so a hostile identity can neither lie about its type nor block
    resolution by reverting. The factory is a constructor immutable of the registry implementation
    (exposed via `identityFactory()`), so repointing it takes a new implementation published
    through the beacon rather than a runtime call.
  - Default fallback always applies: type 0 (including identities the factory did not mint) or a
    type without a configured set is evaluated against the default ERC-3643 claim topics. A
    deployment that never touches the new functions behaves exactly as before.
  - `UtilityChecker.getVerifiedDetails` resolves the same per-type topics, so its diagnostics match
    `isVerified`.
  - New events: `ClaimTopicAddedForIdentityType`, `ClaimTopicRemovedForIdentityType`. New custom
    error: `InvalidIdentityType`.
- **Compliance ledger and typed modules** (#81, PR #83): the compliance keeps the numbers every
  distribution rule needs, once, and a module is one of three kinds.
  - `IComplianceLedger` on `ModularCompliance`: `positionOf(identity)` (free, frozen and bridged over
    every linked wallet), `pendingInOf(identity)` and `pendingOutOf(identity)` (what open validations
    promise to and from it, at `amountMax`), `pendingOutOfWallet(walletKey)` (what open validations may
    still draw from one satellite wallet). Written from the hooks the token already calls and from the
    issuance, settlement and discard paths; nothing outside the compliance writes them. A movement
    between two wallets of one identity changes none of them. Own ERC-7201 namespace
    `erc3643.storage.ComplianceLedger`.
  - The compliance follows its token from the first mint. Once the token has supply, `setCompliance`,
    `setIdentityRegistry` and the compliance's `bindToken` revert with `TokenCirculating`: a new
    compliance would start every position at zero, a new registry could attribute wallets to identities
    that hold none. A circulating token's compliance is upgraded in place, never replaced.
  - A wallet keeps its identity after the investor revokes it: the identity storage's global fallback
    asks the IdentityFactory with `getIdentityIncludingRevoked`, the lookup satellite wallets already
    used, so `identity` and `contains` keep attributing a revoked wallet's holdings and the ledger
    debits the right position on a burn, a recovery or a forced transfer. Admission is unchanged:
    `isVerified` still refuses a revoked wallet (#69).
  - `UtilityChecker.getVerifiedDetails` also returns the wallet's `IIdentityFactory.AccountStatus`, so a
    revoked wallet whose identity passes every claim reads `Revoked` instead of looking verified. A
    registry without an IdentityFactory reports `None`. Callers decode a second return value.
  - While a `TRANSFER_CHECK` is bound, `canTransfer` refuses a sender that resolves to no identity, as it already
    refused such a recipient: a zero sender would read as a mint and escape every rule about leaving.
  - The ledger remembers which identity it credited each native wallet to (`ownerOf`). An empty wallet the
    registry relinked takes its new owner on its next movement (`WalletOwnerChanged`), a wallet the registry
    no longer names keeps its remembered owner, and a funded wallet never changes owner (see the entry on
    relinked wallets below). No owner call, no underflow, no stale position.
  - What no lookup can place is counted, not floored away. `positionGap()` is signed: a
    credit that lands on no identity adds to it, a debit that finds no identity or too small a position
    subtracts from it, so `sum(positions) + positionGap == totalSupply` holds through any registry
    change. `PositionUnresolved(wallet, amount)` and `PositionUnderflow(identity, missing)` name the
    amount, and `fixPosition(from, to, amount)`, owner only, moves it, a zero side being the pool.
    The ledger invariant harness holds the pool to zero under every transition that is not an agent
    action. One rule now governs the ledger's writes: the compliance's own bookkeeping reverts, a write
    the registry made impossible is counted for repair.
  - `refundValidation(validationId)`, keeper only, is the way out of a two-leg validation of which one
    leg never came, a second reconciliation window past `releaseAt`. Burn leg in: the held amount goes
    back to the wallet it left through `Token.returnInTransit`, the reservation is released, the status is
    `Refunded`, and a mint leg arriving afterwards halts the token as a replay would. Mint leg in: the
    chain that owes the burn is paused for issuance and `ValidationStuck` is emitted, since nothing on
    this chain can be returned.
  - While a `TRANSFER_CHECK` is bound, `canTransfer` refuses a sender that resolves to no identity: a zero sender
    would read as a mint and escape every rule about leaving.
  - The ledger follows the registry on its own. It remembers which identity it credited each native
    wallet to (`ownerOf`); the next movement through a wallet an agent relinked moves the wallet's
    balance to the new owner before counting the movement (`WalletOwnerChanged`), and a wallet the
    registry no longer names keeps its remembered owner. No owner call, no underflow, no stale position.
  - `TransferContextLib` builds the three shapes a movement takes, `native`, `issuance` and
    `settlement`, each filled where it is built. The ledger no longer knows modules exist.
    `WalletKeyLib.walletId` is the one place a wallet's ledger id is computed. `LedgerAttribution.t.sol` pins the separation of the two reads, and the ledger
    invariant harness now revokes native wallets mid-sequence, so the fuzzer explores movements out of a
    revoked wallet rather than only registry-stable ones.
  - `IModule.moduleTypes()` returns the `ModuleType`s a module is (`TRANSFER_CHECK`, `SPENDER`, `AFTER`),
    read once at binding. `ModularCompliance` keeps one list per type and dispatches to it only:
    `TRANSFER_CHECK` answers `checkTransfer(ctx)`, the largest amount it allows, and the compliance keeps
    the smallest answer (`type(uint256).max` is no limit, 0 is refused; the rule must be monotonic);
    `SPENDER` answers `checkSpender`, all must agree; `AFTER` is told `afterTransfer(ctx)` after
    the positions moved. One action, not three: a mint is a movement with a zero sender side and a burn one
    with a zero recipient side, the convention `checkTransfer` already uses, so the tracker sorts them
    itself and the compliance keeps one dispatch loop.
  - `IModule.TransferContext`: the compliance asking, both identities resolved once, both wallet keys,
    `amountMin` / `amountMax`, `kind`, `isIssuance`, `spender` and `data`. Every rule, spender policy and
    tracker receives it, built in one place, so a module never resolves a wallet itself. On an action
    `amountMax` is the exact amount that moved, so there is no second amount beside it.
  - `TransferContext.kind` says what produced the movement, a `MovementKindLib` constant: `TRANSFER`,
    `MINT`, `BURN`, `FORCED_TRANSFER`, `RECOVERY` or `CROSS_CHAIN`. The zero sides already told a mint and
    a burn apart; a forced transfer and a recovery looked exactly like a transfer, so a tracker counting an
    investor's own activity counted an agent's intervention too. The token now reports those two through
    `IModularCompliance.agentTransferred(from, to, amount, kind)`, bound token only, instead of
    `transferred`, from its own `_forcedTransfer` and `_recoveryAddress`, which carry the base bodies with
    the compliance call swapped; `ERC3643Token` is untouched. `kind` is a `uint8` and not an enum on purpose: an enum is range-checked on
    calldata decoding, so a module compiled against today's kinds would revert on one added later and block
    every movement of that kind until upgraded.
  - Module types are the three methods every module implements, and a type says which the compliance calls:
    `TRANSFER_CHECK` (`checkTransfer(ctx)`, a view answering the largest amount allowed, was `RULE` /
    `allowedAmount`), `SPENDER` (`checkSpender`, a view, was `moduleCheckSpender`) and `AFTER`
    (`afterTransfer(ctx)`, was `TRACKER`). Two questions and one notice: the two views are called under
    `staticcall`, so nothing is recorded before the move; `afterTransfer` is where a module counts. A check
    on the state a movement leaves behind is an `AFTER` module that reverts, on `TRANSFER` and `MINT` only: a
    settlement, a burn and an agent's movement run `afterTransfer` too, and a revert there is no veto. The issuance
    of a validation reaches `TRANSFER_CHECK` and `SPENDER` only; a settlement moves, then tells `AFTER`.
  - `TransferContext.data`, empty today, is room for a later compliance to pass a fact this struct does
    not carry, decoded by the modules that know it and ignored by the rest, so the struct keeps its shape
    and no deployed module needs an upgrade for it.
  - `resyncModuleTypes(address)` re-reads a bound module's declaration, for a module whose types changed
    outside the upgrade guard, OWNER. `getModulesByType(ModuleType)` lists the modules of one kind.
    `ModuleTypesRecorded(module, moduleTypes)` on bind and resync. `ModuleHasNoType` and
    `DuplicateModuleType` refuse a declaration the compliance cannot route.
  - `MaxBalancePerIdentityModule`: the first rule over the ledger, a cap per identity over every
    wallet and every chain, plug and play, one function for a native transfer, an issuance, two
    validations racing for the same cap and a late reconciliation.
  - `UtilityChecker.getTransferDetails` reports each `TRANSFER_CHECK` module's `checkTransfer` answer next to the
    pass verdict (`ComplianceCheckDetails.allowedAmount`).
  - `docs/compliance-modules.md` is the one-page guide to writing a module.
- **Spender compliance check**: `IModule.checkSpender(ctx)` and
  `IModularCompliance.canSpenderCall(...)`, with AND semantics across the modules naming
  `SPENDER`. The spender travels in `TransferContext.spender` as an ERC-7930 envelope, so one policy
  covers the caller of `transferFrom` and the operator a validation names on a satellite.
  `SpenderVerificationModule` asks `isWalletVerified` on it; `SpenderWhitelistModule` lists wallets by
  canonical key (`allowSpender(bytes)`, `disallowSpender(bytes)`, `isSpenderAllowed(compliance, bytes)`,
  `SpenderAllowed` / `SpenderDisallowed` carry the key and the envelope, `SpenderAlreadyAllowed` and
  `SpenderNotListed` take the envelope). The context is only built, and the wallets resolved, when a
  `SPENDER` module is bound.
  - `Token.transferFrom` consults it before spending the allowance and reverts
    `SpenderNotAllowed(address spender, address from, address to, uint256 value)` when a module
    refuses the caller — the whole call is reported, since a module may accept a spender in general
    and still refuse the specific transfer. A refused call leaves the allowance and the balances
    untouched.
  - Only `transferFrom` is concerned. A direct `transfer` has no spender to vet and pays nothing for
    the check; `mint`, `burn` and `forcedTransfer` stay gated by roles alone, since agent
    permissioning is not investor-facing compliance.
  - A deployment binding no `SPENDER` module is unaffected: the check returns true across an
    empty set.
- **Role domains** (OZ H-02, #55): role ids on a shared AccessManager were one set for every
  suite, so an `AGENT_MINTER` of token A satisfied token B's `mint` as well.
  - A role id is a domain id in the upper 32 bits and a role number below:
    `RolesLib.forDomain(domainId, role)`. The standard roles are the `RolesLib.Role` enum; the
    plain `uint64` constants are gone and an enum value cannot be passed to `grantRole` by accident, so
    no unscoped role is reachable by omission. `forDomain(domainId, bytes32 customName)` derives
    a custom role by hashing the name into the upper half of the role number, so `RolesLib.decode`
    tells standard from custom without a lookup. Role numbers start at `ROLE_NUMBER_OFFSET` (1).
    Domain 0 is rejected (`InvalidDomain`) and the platform domain holds three roles only,
    so neither OpenZeppelin sentinel is reachable. Ids are reversible: tooling reads `domainId = id >> 32` off
    `RoleGranted` events, no labels pass needed.
  - The interop roles from the ERC-7786 work map onto the same scheme: `COMPLIANCE_MANAGER` (under
    `SUITE_ADMIN`) and `VALIDATION_KEEPER` (under `AGENT_ADMIN`) are suite roles in `RolesLib.Role`,
    `INTEROP_MANAGER` is a platform role, and `setupTrustedGatewayRegistryRoles` takes no domain.
  - Platform roles, the factory `OWNER`, `VERSION_MANAGER`, `ASSET_DEPLOYER` and `INTEROP_MANAGER`, are
    the `RolesLib.PlatformRole` enum in the reserved `PLATFORM_DOMAIN` (`type(uint32).max`),
    derived with `RolesLib.platform(role)`. `forDomain` rejects that domain, so no suite role
    can land on a platform id. They are governance roles, not issuer roles, so
    `setupTREXFactoryRoles`, `setupTREXImplementationAuthorityRoles` and `setupIdentityFactoryPolicy`
    take no domain.
  - A domain is an issuer, or a fund: one team across every token in it. Two tokens in one
    domain share their agents; two domains are isolated from each other.
  - Storage writes (`addIdentityToStorage`, `modifyStoredIdentity`, `removeIdentityFromStorage`) are
    gated by `IRS_WRITER`, which only registries hold. `IRS_WRITER` stays under `ADMIN_ROLE`, no
    domain administrator can hand it out, so this holds by construction. Agents edit investor
    records through a registry, never directly, and a storage is never shared across domains: one
    record per wallet serves every registry bound to it, so whoever writes it can admit and revoke any
    of its holders.
    Binding stays `IRS_BINDER` and unbinding `OWNER`, both in the storage's domain: whoever owns the
    storage's domain owns its bindings. A registry of another domain bound by hand writes nothing, as
    it holds `IRS_WRITER` in its own domain only. The isolation is between the domains' roles, not
    from the manager's admin: every domain of one manager shares its `ADMIN_ROLE`, which can grant
    `IRS_WRITER` of any domain by hand.
  - `TREXAccessManager` keeps the registry, in its own ERC-7201 slot: `createDomain(name)` returns
    the next id, `setupSuite(domainId, token)` records the domain of the suite's four contracts,
    `domainOf(target)`, `domainName(id)` and `domainCount()` read it back. Both writers use
    OpenZeppelin's `onlyAuthorized`: on the manager itself an unmapped selector resolves to
    `ADMIN_ROLE`, so they are admin-only by default, honour the admin's execution delay, compose with
    `schedule` and `execute`, show up in `getTargetFunctionRole(manager, selector)`, and can be
    delegated to another role with `setTargetFunctionRole` on the manager itself. No OpenZeppelin
    internal is overridden. Events `DomainCreated` and
    `DomainAssigned`. `IdentityRegistryStorage.isIdentityRegistryBound(registry)` is a new O(1) view
    on the T-REX storage.
     `domainOf` is a registry, not the authorization boundary: authorization is the
    role id on each selector and the grants behind it, which the manager checks without consulting
    `domainOf`. Only suite setup writes and reads it, to keep a storage, a registry and a compliance
    in one domain.
  - Suite setup is `TREXAccessManager.setupSuite(domainId, token)`, once per token: it reads the registry,
    storage and compliance from the token and writes the four contracts into one domain, the storage
    included. A storage, registry or compliance already in another domain is refused (`SuiteAlreadySetUp`),
    so every registry bound to a storage writes with the storage's own `IRS_WRITER`. Tokens of one domain
    still share a storage, and a registry. The platform `AccessManagerSetupLib` functions take the role
    ids they map to and are pure. Suite setup needs `ADMIN_ROLE`: it maps selectors and grants
    `IRS_WRITER` to the registry, and attaching a registry to a storage is a governance act. Binding a
    second registry to a mapped storage needs `IRS_BINDER` in the storage's domain.
  - `AccessManagerSetupLib` keeps the platform wiring only, and no state of its own: no markers, no
    "already configured" checks.
- **Upgradeable suite AccessManager** (OZ M-10): `TREXAccessManager` is OpenZeppelin's
  `AccessManagerUpgradeable` behind a beacon proxy, published and upgraded through
  `TREXImplementationAuthority` like the four suite contracts. The manager's address never changes,
  so the token identity's MANAGEMENT key, every `authority()` and all role state survive an upgrade.
  Key rotation is role rotation inside the manager. Replacing the manager is not supported; the
  ERC-173 `transferOwnership` shim reverts (`UseUpdateAuthority`), and `updateAuthority` does not move
  the identity key.
  - `deployTREXSuite` with `TokenDetails.accessManager == address(0)` deploys a manager under the
    suite salt, initialized with `TokenDetails.accessManagerAdmin` as its admin: it creates a domain
    named after the token and sets the suite up in it, and the factory holds no role on it at any
    point. The admin must be a real external account (`InvalidAccessManagerAdmin`); a
    supplied manager must have code (`AccessManagerNotAContract`); a reused storage must already
    report the suite manager as its authority (`StorageAuthorityMismatch`).
  - `deployTREXSuiteIsolated` clones the manager beacon too, owned by `accessManagerAdmin` so a broken
    manager can be repaired from outside. Rotating that administrator is two steps: `ADMIN_ROLE` in
    the manager and `transferOwnership` on the beacon.
  - Trust statement: the shared manager beacon is owned by `TREXImplementationAuthority`, so
    `VERSION_MANAGER` can replace the code behind every factory-deployed manager on it. Issuers who do
    not accept that use `deployTREXSuiteIsolated` or supply their own manager.
  - Breaking: `TokenDetails` gains `accessManagerAdmin`, `SuiteImplementations` and `SuiteBeacons`
    gain a fifth entry, `TREXImplementationAuthority` requires a manager implementation. ABI changes
    on `deployTREXSuite`, `deployTREXSuiteIsolated`, `publish`, `publishAndUpgrade`, `beacons`,
    `implementations`, `implementationsFor` and the `BeaconsDeployed`, `VersionPublished`,
    `SuiteUpgraded`, `IsolatedSuiteDeployed` events.
- **The factory no longer writes into a supplied AccessManager** (OZ Critical, #77; closes M-05):
  `TokenDetails.irAgents` and `tokenAgents` are gone, a deploy against a supplied manager makes no
  call into it, and a reused storage is no longer bound by the factory. Before, any factory `OWNER`
  could name another issuer's manager and receive `AGENT` there through the factory's `AGENT_ADMIN`
  grant. Now the issuer sets the suite up on their own manager with `setupSuite` and grants
  agent roles themselves. A deploy naming a foreign manager is not rejected: it changes nothing on that
  manager. `MaxAgentsReached` is removed.
  - Rollout: this stops new grants. It does not revoke `AGENT_ADMIN` that issuers granted to earlier
    factories on their managers; revoke it on every manager that holds it.
- **Module removal never depends on the module** (OZ M-11, L-13): a module upgraded to revert
  everywhere can no longer hold the token hostage.
  - `removeModule` is unchanged and strict: it deletes the entry, then calls `unbindCompliance` and
    reverts if that call fails for any reason, a module revert or a caller who starved the subcall of
    gas alike. A best-effort call was considered and rejected: with the 63/64 gas rule any caller can
    make the subcall fail while the outer call succeeds, so a tolerant path would let anyone skip a
    healthy module's unbind at will.
  - `forceRemoveModule(address)`, restricted to OWNER, deletes the entry without any call to the
    module and e`mits `ModuleForceRemoved(address indexed module)` and no `ModuleRemoved`, so an indexer
    can tell a forced removal from a regular one. The module keeps its own binding record, so the same
    proxy address cannot be re-added afterwards; a fresh deployment can.
  - `AbstractModuleUpgradeable.unbindCompliance` reverts `ModuleStillBound` while the calling
    compliance still lists the module, so an unbind forwarded through `callModuleFunction`, directly
    or nested in `multicall`, cannot leave the compliance routing to a module that considers itself
    unbound. Only the two removal paths unbind.
  - Deployments upgrading an existing `ModularCompliance` must register the `forceRemoveModule`
    selector for OWNER on their AccessManager; `AccessManagerSetupLib` does it for new deployments.
- **Forced transfers and recovery respect the pause** (OZ M-09): `forcedTransfer`, `batchForcedTransfer`
  and `recoveryAddress` reached `_forceUpdate` without a pause check, so a forced-transfer agent could
  move balances during an incident halt and pausing alone could not contain that agent. `_forcedTransfer`
  and `_recoveryAddress` now use `whenNotPaused`, in the ERC-3643 base and in the T-REX override, so
  single and batch forms revert with `EnforcedPause` while paused and work again after
  `unpause`. Recovery is not an exception: it moves a balance like any transfer and waits for the halt to
  be lifted.
  - Pause policy, written down: the pause halts every balance movement between wallets, native or
    satellite. Paths through `_update` (transfers) check it there; paths that bypass `_update` check it
    at their entry: `_forcedTransfer`, `_recoveryAddress`, `_handleSettlement`, and now the two ledger
    entries the compliance calls back, `settleValidation` and `holdInTransit`, so the halt holds at the
    token boundary whatever routed the settlement. Mints and burns stay allowed while paused, unchanged.
    The `_delegateOut` and `_recall` transitions have no entry point yet; the flow that lands them must
    check the pause first, and the ledger section says so.
  verified identity in the token's registry — the rule an issuer would otherwise have to hardcode.
  It declares `CHECK_SPENDER` alone, keeps no state and resolves the registry through the compliance
  on every call, so it is plug and play and binds in any order. Investors are unaffected: a direct
  `transfer` never consults it.
- **`SpenderWhitelistModule`**: per-compliance allowlist of the operators an issuer trusts to call
  `transferFrom` — marketplaces, settlement contracts, custodians, none of which eligibility can
  describe. `allowSpender` / `disallowSpender` run through `callModuleFunction` and revert
  `SpenderAlreadyAllowed` / `SpenderNotListed` on a redundant call. **Default closed**: a freshly
  bound module blocks every `transferFrom` until an operator is listed, so bind it with
  `addAndSetModule` to list several at once. Entries are scoped by the bind nonce, so an unbind
  discards the list rather than resurrecting it on rebind.
- **ERC-7786 messaging endpoint**: the T-REX side of the interop boundary, developed and tested
  against a mocked gateway so production adapters plug in later behind the same interface.
  - `TrustedGatewayRegistry`: the network's vetted gateway set, a non-upgradeable singleton gated by
    the new `INTEROP_MANAGER` role. Tokens re-read it on every send and receive, so
    `setTrustedGateway(gateway, false)` severs every route through that gateway with no further call.
  - `TREXMessaging`, inherited by `Token`: issuer-managed routes and peers, in their own ERC-7201
    namespace. `setRoute(chainType, chainReference, gateway)` opens a chain through a registry-trusted
    gateway (zero removes it) and records the ERC-7930 prefix behind `chainKey`, which is what lets
    the peer default to the token's own address on an EVM chain; `setPeer(chainKey, peer)` registers a
    Lite elsewhere, refusing a padded envelope or one on another chain. Both sit with the
    `IDENTITY_MANAGER` role. `isChainOpen`, `routeFor`, `peerFor`, `chainOf` and `pinnedRouteFor`
    expose the state.
  - **Single author per side.** The bound compliance dispatches validations through
    `Token.dispatchComplianceValidation(chainKey, validationId, body)` with no role of its own;
    `delegateOut` is the holder's delegation-out, answered by nothing. Inbound, the token proves
    the gateway is trusted, is the one it expects for that message, and that the ERC-7930 author is its
    peer on the origin chain, then forwards a settlement to `ISettlementHandler.handleSettlement` on
    the compliance and a burn proof to its own recall path. `ModularCompliance` implements the handler,
    callable by the bound token only; classifying the notification is the slot lifecycle's work.
  - **Routes are snapshot at dispatch.** Each validation leg pins the gateway it went out through,
    per `(validationId, chainKey)`, announced by `ValidationRoutePinned`. Its settlements from that
    chain are accepted from the pinned gateway and no other, so a route switch affects new validations
    only; a re-dispatch through the pinned gateway is allowed, through another one refused with
    `ValidationAlreadyRouted`. An id the token never dispatched, and every burn proof, follows the
    current route. Removing a pinned gateway from the registry orphans its legs, which the lifecycle
    will then expire and discard.
  - `MessageTypesLib`: the four message types as the enum `Message` (`COMPLIANCE_VALIDATION`,
    `MINT_INSTRUCTION`, `SETTLEMENT_NOTIFICATION`, `BURN_PROOF`) in a versioned
    `abi.encode(type, version, body)` envelope, plus the typed `SettlementNotification` and
    `BurnProof` bodies with their codecs and the `chainKey` derivation. A `chainKey` is
    `keccak256` of ERC-7930's canonical chain identifier, the interoperable address of that chain
    with a zero-length address, so a counterpart derives the same key from the standard alone.
    - **The ABI decoder enforces the range.** `decode` reads the type slot as a `Message`, so a value
      above the last member is refused before the body is looked at, and `encode` cannot be handed an
      undefined type at all. There is no `isKnownType` helper and no `UnknownMessageType` error: an
      undefined type now reverts without data, the range being the compiler's to state. A valid but
      outbound-only type arriving inbound is a different matter and still reverts
      `MessageTypeNotInbound`, which names it.
    - **Wire codes are `0..3`**, the member positions, rather than the `1..4` of the constants they
      replace. Appending a member is the only backward-compatible way to grow the surface: reordering
      or inserting one reassigns a code. Event topics and the `MessageTypeNotInbound` selector are
      unchanged, an enum canonicalising to `uint8` in the ABI.
  - Transport-level replay protection per `(gateway, receiveId)`, distinct from the semantic replay the
    slot lifecycle detects: a fresh id carrying consumed content is passed through untouched.
  - Events: `TrustedGatewaySet`, `TrustedGatewayRegistrySet`, `ChainRegistered`, `RouteSet`, `PeerSet`,
    `ValidationRoutePinned`, `ProtocolMessageSent` and `ProtocolMessageReceived` carrying the type,
    the chain key and the gateway's id, `SettlementNotified` on the compliance and `BurnProofReceived`
    on the token.
  - `ERC7786GatewayMock`, a test asset: a same-chain loopback that queues on send and delivers on an
    explicit `relay`, so ordering, duplication and loss are controllable, presenting every delivery as
    coming from its configured origin chain.
- **Balance model: free / frozen / bridged ledger.** A holder's position has three buckets. Free and
  frozen are native and `balanceOf` keeps its exact ERC-20 meaning over them; bridged is the part
  delegated to satellites, accounted per ERC-7930 wallet in a ledger of its own inside the token's
  ERC-7201 namespace, the native mapping untouched.
  - Accessors: `freeBalanceOf(wallet)`, `bridgedBalanceOf(envelope)` and `totalBridged()` on `IToken`.
    `totalSupply()` counts the whole issuance, native supply plus `totalBridged`, so a delegation or a
    recall never moves it; only a mint or a burn does.
  - **`totalSupply` reports the issuance, not the native float.** A delegation-out, a recall or a
    native-side settlement leg leaves it unmoved while emitting a native `Transfer` to or from `0x0`, which
    is what makes `balanceOf` drop visibly and keeps every ERC-20 balance indexer correct. The price: a
    consumer deriving supply by summing `Transfer` events under-reports by `totalBridged`, and reconciles on
    `DelegatedOut`, `Recalled` and `SettledToNative`. The native figure is
    `totalSupply() - totalBridged()`. An escrow address holding the delegated float would have kept
    Transfer-summing whole and was rejected: it would show the token holding its own supply. `INV-7` asserts
    the balance at the token's own address is always zero, and sums the three buckets to `totalSupply()`.
  - `WalletKeyLib`: canonical ERC-7930 parsing with the strict-length rule from the ONCHAINID M-08
    finding, refusing as well a zero-led EVM chain reference (which decodes to the same chain id);
    `canonicalKey` and `satelliteKey`, the latter refusing a wallet on this chain, which holds a native
    balance and never a bridged one.
  - Internal transitions, one per movement type, applied when the movement is final on the register:
    `_delegateOut(holder, toWallet, amount)` burns natively (`Transfer(holder, 0x0)`) and credits the
    satellite wallet; `_recall(fromWallet, holder, amount)` is its mirror; `_bridgedTransfer(from, to,
    amount, validationId)` applies a settled satellite movement, same-chain or cross-chain, in one
    atomic touch. They check buckets and envelopes only and fire no compliance hook: the calling flows
    (delegation-out, recall on burn proof, settlement) own pause, freeze, eligibility, compliance and
    the identity link, and arrive with the movement-type and settlement work.
  - Events with the full envelopes: `DelegatedOut`, `Recalled`, `BridgedTransfer` (with the
    `validationId`). Errors: `NotASatelliteWallet`, `InsufficientBridgedBalance`.
  - Invariants `INV-7` (conservation across buckets) and `INV-8` (bridged total tracks the positions)
    join the stateful suite, with `TokenLedgerHarness` exposing the transitions to tests.
- **Compliance validation object and its issuance.** A satellite executes a transfer only against a
  `ComplianceValidation` the reference chain issued for that exact transfer; `ModularCompliance` now
  issues them.
  - `MessageTypesLib.ComplianceValidation`: single-use `validationId`, `keccak256(canonicalKey(from), salt)`
    for the salt the requester supplies, ERC-7930 `from` / `to` (equal
    chains mean a same-chain transfer, different chains a burn on `from`'s and a mint on `to`'s),
    `spender` (empty means only `from` executes), inclusive `amountMin` / `amountMax`, the
    reference-chain `token` address as canonical identifier, `expiry` (the satellite's hard deadline)
    and `reconciliationWindow` (how long T-REX keeps the slot past `expiry`). With its EIP-712
    `COMPLIANCE_VALIDATION_TYPEHASH`, `hashValidation` and the `encodeValidation` / `decodeValidation`
    codec.
  - `ITransferValidation.requestTransferValidation(from, to, requestedMin, requestedMax, spender, salt)`.
    Callable by the identity `from` is linked to, or by an `AGENT`. `from` must be a satellite wallet
    (`SenderNotOnSatellite`): the Lite executing a validation has to physically hold the position it
    moves, where a native balance stays free to leave between issuance and settlement; a native
    position reaches a satellite through delegation-out, which burns before it instructs. `from` must
    resolve to an identity (revoked included), `to` must pass `isWalletVerified`, every envelope must
    be canonical. The range is capped at `from`'s bridged position less what is already pending out of
    it, then at the smallest `checkTransfer` any `TRANSFER_CHECK` module answers (skipped when both wallets belong
    to one identity); an empty range reverts with `EmptyValidationRange`, a zero maximum with
    `ZeroValue`, and nothing is written. The record (`validationOf`) is stored for the lifecycle,
    `TransferValidationIssued` carries the full envelopes, and one leg per involved satellite chain
    leaves through `Token.dispatchComplianceValidation` under the same id. The spender is parsed and
    carried on the wire for the satellite to enforce; no rule here reads it.
  - `TREXRegistry.resolveIdentity(bytes)` and `isWalletVerified(bytes)`, backed by the registry's
    IdentityFactory: the first attributes (revoked bindings included), the second admits (active
    binding, then the same claim check as `isVerified`).
  - `COMPLIANCE_MANAGER`, administered by `SUITE_ADMIN`, over `setDefaultValidityWindow`,
    `setReconciliationWindow(chainKey, duration)` and `setIssuancePaused(chainKey, paused)`. Windows are
    snapshot at issuance; a cross-chain validation takes the larger of its two chains' windows;
    issuance refuses to run without them (`ValidityWindowNotSet`, `ReconciliationWindowNotSet`).
  - Late-reconciliation surface: `LateReconciliation(validationId, chainKey)` on every late leg, and
    an automatic pause of that chain only when the recorded state breaches a rule, lifted by the
    manager only. Recording the late settlement and judging the breach belong to the slot lifecycle.
  - Storage in `ERC3643.storage.TransferValidation`, a namespace of its own on the compliance. Events:
    `TransferValidationIssued`, `DefaultValidityWindowSet`, `ReconciliationWindowSet`,
    `ValidationClampSet`, `ValidationIssuancePaused`, `ValidationIssuanceUnpaused`,
    `LateReconciliation`. Errors: `ZeroDuration`, `ValidationIssuancePaused`,
    `ValidationIssuanceNotPaused`, `ValidityWindowNotSet`, `ReconciliationWindowNotSet`,
    `InvalidRequestedRange`, `EmptyValidationRange`, `NotAuthorizedForWallet`, `UnverifiedWallet`,
    `SenderNotOnSatellite`.
  - Test assets: `BoundsModule`, `TransferValidationHarness`, `ModularComplianceBaseUnitTest`, and
    the satellite-wallet fixtures on `TREXSuiteTest`.
- **Pending reservation, settlement and discard lifecycle.** Once a validation is issued the compliance
  counts it as executed at `amountMax` for every distribution rule, so concurrent validations cannot
  jointly breach a cap; ownership hard-commits only when the settlement comes back.
  - The reservation is two writes into the ledger, `pendingIn` / `pendingOut` of the identities and
    `pendingOutOfWallet` of the sender, and involves no module. Settlement releases it and moves the
    positions at the executed amount; a discard releases it. Relocating between two wallets of one
    identity reserves nothing against the identity, only against the wallet. A rule bound after
    issuance sees the settlement through the ledger, since the position belongs to the compliance.
  - `ITransferValidation.ValidationStatus` (`Pending`, `LegConfirmed`, `Settled`, `Expired`,
    `Discarded`, `LateReconciled`) and `ValidationState` (status, the two per-leg consumption flags,
    the executed amount, the wallet the first of two legs carried), read through `statusOf` and
    `stateOf`. `Expired` is derived, never written: a stored `Pending` past `releaseAt`. Records and
    states are kept forever, since classifying an incoming notification depends on them.
    `ValidationRecord` gained `fromKey`, `toKey` and `twoLegs`.
  - Settlement classification in `handleSettlement`: the token and the wallets must be the issued ones,
    the leg must come from the chain recorded for its side, and the amount must sit inside the issued
    bounds; a leg outside them is consumed with the chain's inbound paused (`SettlementRejected`,
    `ValidationOrphaned`, see the first entry of this section). A same-chain movement, or one with a
    native side, settles on one leg carrying both wallets. A cross-chain movement takes two legs under
    one id, the burn leg with `to` empty from the sender's chain and the mint leg with `from` empty from
    the recipient's chain: the first to arrive, whichever it is, pins the validation as `LegConfirmed`
    (`ValidationLegConfirmed`), the second must repeat its amount (`SettlementAmountMismatch`) and
    settles the pair. A first burn leg also takes the burned amount out of the sender's position into
    transit on the token (`IToken.holdInTransit`, `HeldInTransit`), timely or late, so nothing can be
    issued or recalled against tokens the satellite already burned; a first mint leg moves nothing and
    the pair is applied atomically when the burn leg lands. A leg for a `Pending` validation settles
    whatever the clock says.
  - `IToken.settleValidation(from, to, amount, validationId)`: the ledger entry, callable by the bound
    compliance only (`OnlyBoundCompliance`), routing by wallet shape to a native credit (native
    recipient, `SettledToNative`) or a bridged transfer. Both debit a satellite position, `from` never
    being a native wallet, and both carry the `validationId`, where `DelegatedOut` and `Recalled` move
    one identity's own position between two locations. A bridged transfer under an id that holds an
    amount in transit credits the recipient from the hold, which must be the settled amount exactly
    (`TransitAmountMismatch`), instead of debiting the sender again.
  - `IToken.holdInTransit(from, amount, validationId)`, `inTransitOf(validationId)` and
    `totalInTransit()`: the in-transit bucket inside the bridged one. A hold debits the sender's
    position, leaves `totalBridged` and `totalSupply` untouched, and is taken once per validation
    (`TransitAlreadyHeld`). The sender named by the validation still owns the amount.
  - `VALIDATION_KEEPER`, administered by `AGENT_ADMIN`, over
    `discardExpiredValidations(uint256[])`: each id must be stored `Pending` and past `releaseAt`
    (`UnknownValidation`, `ValidationNotDiscardable`, `ValidationNotReleasable`); the batch is atomic.
    A discard releases the slots and emits `ValidationDiscarded`; `LegConfirmed` is never discardable.
    The role is restricted by design: `RolesLib` names the discard front-running vector a permissionless
    keeper would open, against the liveness dependency a restricted one carries.
  - Late reconciliation: a leg for a `Discarded` validation is applied anyway, the status becomes
    `LateReconciled` and `LateReconciliation` fires. Issuance for that chain pauses only when the
    executed amount is above the smallest `checkTransfer` the rules answer once the reservation is
    released, forcing a late delivery being cheap enough that pausing on every one would be a denial
    of service. A late first leg of two consults no rule, so it stays `Discarded` with its flag set and
    only warns for its own chain.
  - Emergencies: a leg already consumed, or an id never issued, applies nothing, emits
    `ReplayedSettlement` and halts the whole token through its pause (`handleSettlement` returns
    `haltToken`); only `AGENT_PAUSER` lifts it through `unpause`. While the token is paused every
    settlement delivery reverts with `EnforcedPause` and stays deliverable.
  - Events: `ValidationLegConfirmed`, `ValidationSettled`, `ValidationDiscarded`, `ReplayedSettlement`,
    `HeldInTransit`. Errors: `OnlyBoundCompliance`, `UnknownValidation`, `ValidationNotDiscardable`,
    `ValidationNotReleasable`, `SettlementTokenMismatch`, `SettlementAmountMismatch`, `TransitAlreadyHeld`,
    `TransitAmountMismatch`.
  - Test assets: `CappedRecipientModule` (a cap over the ledger), the settlement-leg builders on
    `InteropSuiteTest`, and `ComplianceLedger.invariants.t.sol`, which holds the four ledger numbers
    to a recount of the token's buckets under fuzzed mints, burns, transfers, issuances, settlements
    and discards.
- **`TREXRegistry`**: one eligibility registry replacing `IdentityRegistry`, `TrustedIssuersRegistry`
  and `ClaimTopicsRegistry`. Registered identities, trusted issuers and required claim topics share a
  single namespaced storage, so `isVerified` resolves the rule set without a cross-contract hop.
  - `ITREXRegistry` inherits `IERC3643IdentityRegistry`, `IERC3643TrustedIssuersRegistry` and
    `IERC3643ClaimTopicsRegistry`; `supportsInterface` answers for all four ids. An integration
    holding an `IERC3643IdentityRegistry` reference keeps working against the merged address.
  - `issuersRegistry()` and `topicsRegistry()` return `address(this)`, so code that hops from the
    identity registry to the other two lands back on the same contract.
  - A suite deploys one registry proxy instead of three. Claim topics and trusted issuers are seeded
    through the initializer called atomically at deployment, so the factory never needs an OWNER role
    on the registry it just deployed.
- Per-token opt-out is deploy-time only, via `TREXFactory.deployTREXSuiteIsolated(...)`, which clones
  the four beacons under the issuer's own AccessManager so later `publish` / `upgrade` calls on the
  shared authority never reach that suite.
- **Indexer events**: two events in `EventsLib` and one extra emit, so the graph can read state that
  was in no log. A value another log of the same transaction already carries is not repeated.
  - `InvestorIdentityChanged(address indexed investor)`, emitted by
    `IdentityRegistryStorage.modifyStoredIdentity` right after the standard
    `IdentityModified(oldIdentity, newIdentity)`, which names the identities but not the wallet.
  - `ForcedTransfer(address indexed agent)`, emitted as the very next log after the standard
    `Transfer` of every `forcedTransfer` / `batchForcedTransfer` item, before the compliance hook so
    no module log can land between the two. A forced transfer was indistinguishable from a regular
    one in the logs and the agent (`_msgSender()`) appeared nowhere.
  - `IdentityRegistryStorage.addIdentityToStorage` now emits the standard
    `CountryModified(investor, country)` after `IdentityStored`; before, only
    `modifyStoredInvestorCountry` did, so the country given at registration was in no log.

### Changed

- **The token runs on OpenZeppelin's ERC-3643 base.** `Token` inherits `ERC3643Upgradeable` from OpenZeppelin
  Contracts Upgradeable 5.8.0-rc.0, and every contract uses the ERC-3643 interfaces from
  `@openzeppelin/contracts/interfaces/IERC3643.sol`. `contracts/ERC-3643/` is deleted: the five bases
  OpenZeppelin does not ship move to `contracts/registry/base/` and `contracts/compliance/base/`, and their
  errors to `contracts/libraries/ERC3643ErrorsLib.sol`. The compiler is solc 0.8.31 with EVM `osaka`, which
  5.8 needs. The token's standard state stays in the namespace `openzeppelin.storage.ERC3643`, with the same
  field order. `Token` keeps T-REX's per-function admin check,
  the pause on forced transfers and recovery, the reentrancy guard, the named freeze and unfreeze errors and
  its recovery order. Paths the base now runs revert with OpenZeppelin's errors: `ERC3643UnverifiedRecipient`,
  `ERC3643FrozenWallet`, `ERC3643InsufficientUnfrozenBalance`, `ERC3643ComplianceViolation`,
  `ERC3643InvalidArrayLength`, and `ERC3643MissingIdentityRegistry` / `ERC3643MissingCompliance` for a zero
  address. Forced transfer and recovery use the same `ERC3643UnverifiedRecipient`, and an ask from a frozen home
  wallet the same `ERC3643FrozenWallet`, which `ITickets` declares in place of `FrozenWallet`. A forced transfer from the zero address reverts with `ERC20InvalidSender` as in the base;
  one to the zero address is refused by the registry check with `ERC3643UnverifiedRecipient`, and with
  `ERC20InvalidReceiver` if a registry verified it. `ErrorsLib` drops `ComplianceNotFollowed`, `FrozenWallet` and
  `UnverifiedIdentity`. `init` also emits `IdentityRegistryAdded`. The ERC-165 IDs follow OpenZeppelin's interfaces:
  the token answers `0xe5eacef7` for `IERC3643` (was `0xb97d944c`), and the identity registry storage
  `0x57defe0d` for `IERC3643IdentityRegistryStorage` (was `0x9fba9d68`). `IIdentityRegistryStorage` declares
  `linkedIdentityRegistryCount` and `linkedIdentityRegistries`, which OpenZeppelin's interface does not have,
  and the storage advertises it. Trusted issuer functions take and return `IERC3643ClaimIssuer`.
  `docs/erc3643-oz-swap.md` lists every difference.

- **The compliance's cross-chain flows live in linked libraries.** `ModularCompliance` was 35 bytes under the
  EIP-170 limit and is now 15,663 bytes, 8,913 under. The questions `requestTransferValidation` asks moved into
  `TransferValidationLib`, next to the issuance they lead to; settlement, discard and the resolution of a stuck
  pair moved into a new linked library, `TransferSettlementLib`. No function, event, error or storage slot
  changes: the compliance's ABI is the same entry for entry, the events and errors those libraries raise being
  declared again on `ITransferValidation`. A native transfer, mint or burn reaches no library, as before. A
  deployment links one more library, which `scripts/deploy-and-record.sh` records as `transferSettlementLib`.
- **Breaking, `RecoverySuccess` and `UpdatedTokenInformation`**: no argument is `indexed` anymore, matching
  the ERC-3643 specification. `RecoverySuccess(address lostWallet, address newWallet, address investorOnchainID)`
  and `UpdatedTokenInformation(string, string, uint8, string, address newOnchainID)` keep their topic hash but
  carry every argument in the data field. Consumers filtering these events by wallet or ONCHAINID topic must
  decode the data instead.
- **The token shares its repeated call sites.** `Token` was 212 bytes under the EIP-170 limit and is now 641
  under, with no change in what it does. The compiler emits every call into the compliance or a linked library
  in full, so the three places that report an agent's movement (`agentTransferred`) and the two that check the
  ONCHAINID now go through one private function each, and the refusal of a message from a chain whose inbound is
  paused moved to the end of `TREXMessagingLib.acceptMessage`, where it runs in the same order as before.
- **A replayed leg pauses its chain, not the token.** A settlement leg already accounted for, including one arriving
  after `resolveStuckValidation`, and a burn proof differing from the one that settled its recall, used to pause the
  token: every native transfer and every other chain stopped because one satellite misbehaved. The compliance and
  `TokenDelegationLib.consumeBurnProof` now return an `ISettlementHandler.Verdict`: `PauseChain` on those, and the
  token stops taking that chain's messages (`InboundPaused`; deliveries revert with `ChainInboundPaused` and stay
  deliverable); `HaltToken`, the token pause as before, only for an id the token never issued. The pauser lifts a
  chain pause with `setInboundPaused(chainKey, false)` and can set one ahead of an incident; `isInboundPaused` reads
  it, `isChainOpen` does not. A delegation toward a paused chain is refused with `ChainInboundPaused`, and the
  compliance reads the pause too: nothing is issued or resent toward a paused chain (`ChainInboundPaused`), and a
  validation still awaiting that chain's leg is neither discarded nor resolved while it lasts, since the reports
  held at the gateway may answer it. Recall instructions and instruction resends still go out.
  `TREXMessagingLib.MessagingStorage` gains `inboundPaused` after `pinnedPeers`. Upgrade order is free: an old
  compliance answering a new token reads `true` as `PauseChain`, a new compliance answering an old token fails to
  decode and the delivery waits.
- **License headers and copyright.** Every GPL-3.0 Solidity file carries the T-REX Network header, in the
  form used by the ONCHAINID repository, with the copyright held by Digital Asset Operational Services ISAC
  Ltd. ("T-REX Network"). The dual proprietary or GPL v3 notice of the Tokeny era is gone. Files that still
  derive from the Tokeny v4 contracts keep the line `Copyright (C) 2023, Tokeny sàrl.` next to the T-REX
  Network line. `NOTICE.md` states the copyright, the provenance and the GPL v3 section 5(a) modification
  notice, and ships in the npm package. `package.json` declares `GPL-3.0-or-later` and names the company as
  author. The ASCII T-REX logo heads every Solidity file.

- **`setOnchainID` accepts only the token's own identity.** The setter took any address, so an issuer could
  point its token at another token's ONCHAINID and investors would see the wrong asset behind it. The token now
  asks the IdentityFactory of its identity registry which identity it binds to the token's address, and reverts
  with `TokenIdentityNotBound` for any other value, the same rule `TREXFactory` applies at deploy. `init` runs
  the same check, so a token deployed outside the factory cannot start out on another token's identity either.
  Zero is accepted only while the factory binds no identity to the token. The check lives in `TokenGuardsLib`.
  `setIdentityRegistry` holds the new registry to the same rule: a registry built on another IdentityFactory
  is refused with `TokenIdentityNotBound` unless that factory binds the token to the ONCHAINID the token
  holds, so the token and its registry agree whichever of the two changes.
  For factory tokens the ONCHAINID is fixed at deploy: the factory binds it before the token exists, and an
  ASSET binding can be neither revoked nor moved, so the setter only accepts the identity the token already
  has. Moving a token to a new identity is no longer possible.

- **Every recovery leaves the lost wallet frozen.** `recoveryAddress` copied the lost wallet's address freeze onto the
  new wallet and lifted it from the lost one. Since the IdentityFactory fallback, a lost wallet bound only through
  the factory is not deleted by recovery and stays verified, so whoever held its key had an unfrozen wallet
  that could receive and move tokens as the investor. `Token` now freezes the
  lost wallet on every recovery, whether or not the agent froze it first; the new wallet is frozen only if the lost
  one already was. The agent lifts the freeze with `setAddressFrozen` when the wallet should be used again.
  Recovery now emits `AddressFrozen(lostWallet, true, token)` when the lost wallet was not frozen, and never
  `AddressFrozen(lostWallet, false, token)`.
- **Recovery checks that the named investor owns the lost wallet.** `recoveryAddress` took the investor's
  identity from the agent and never compared it with the lost wallet's owner. An agent could name another
  identity: the tokens landed in a new wallet registered to it, skipping the destination check a forced
  transfer makes, and were reported to the compliance as a recovery, which trackers leave out of what they
  count. An agent holding only the recovery role could also map a wallet to any identity through the
  token's own AGENT grant. `TokenRecoveryLib.checkRecovery` now requires every wallet the registry knows to
  belong to the named identity, and reverts with `RecoveryNotPossible` otherwise. A wallet never changes
  identity, so moving an investor to a new identity is a forced transfer to a wallet of that identity. The v4.2
  decision that the new wallet need not be a key on the identity is unchanged. `Token`'s size is unchanged.
- **Recovery requires the new wallet to be verified, as a forced transfer does.** Minting, transfers and
  forced transfers all require the recipient to pass `isVerified`; `recoveryAddress` did not. A wallet revoked
  in ONCHAINID keeps its binding while `isVerified` refuses it, so a recovery agent could move the lost
  wallet's whole balance onto it, and the revoked wallet could then transfer it out.
  `TokenRecoveryLib.registerRecoveredWallet` now requires `isVerified(newWallet)` once the new wallet is
  registered, and reverts with `UnverifiedIdentity` otherwise. **Behaviour change**: a fresh wallet is judged
  on the identity's claims, so recovering an investor whose identity lacks the token's required claims is
  now refused; restore the claims first.
- **An EVM peer must be a 20-byte account** (`setPeer`). The peer check accepted any non-empty account, so a
  left-padded or truncated EVM address was stored as the Lite. A gateway reports an EVM sender as its 20 bytes and
  inbound messages are matched to the peer byte for byte, so such a peer refused every message from the real Lite.
  An EVM peer whose account is not 20 bytes now reverts with `InvalidPeer`; non-EVM peers are unchanged.
- **An EVM wallet is accepted only as a 20-byte address on a named chain** (`WalletKeyLib.parse`). An EVM
  envelope with a left-padded address, an empty chain reference or no address was accepted. A padded address names
  the same wallet yet hashes to a second ledger key, and a native wallet written that way was read as a satellite.
  Such envelopes now revert with `NonCanonicalInteroperableAddress`; non-EVM envelopes are unchanged.
- **The issuance rules see the spender a validation names.** `requestTransferValidation` asked the `TRANSFER_CHECK` modules
  with an empty spender, while the spender modules got the named one, so a rule could not see who would execute
  the validation. The named spender is now in the rule context.
- **The implementation authority requires code at its access manager.** The `TREXImplementationAuthority`
  constructor rejected only the zero address, so a codeless address could become the authority every publish and
  upgrade asks, and such an address refuses every restricted call. The constructor now reverts with
  `AccessManagerNotAContract`, as the factory and `setAuthority` already do; the zero address reverts the same way.
- **A predicted suite address cannot be the access manager administrator.** `deployTREXSuite` refused the zero
  address, the factory and the predicted access manager as `accessManagerAdmin`, but accepted the predicted token,
  identity registry, identity storage and compliance. None of them ever acts as the administrator, so such a suite
  had none. All of them now revert with `InvalidAccessManagerAdmin`.
- **Documented: delisting a spender leaves issued validations to expire.** `SpenderWhitelistModule.disallowSpender`
  takes effect on the next `transferFrom` and the next validation. A validation already issued to that spender is on
  the satellite and may execute until its expiry; the validity window bounds that exposure.
- **Documented: only gateways paid out of band carry token traffic.** A token calls `sendMessage` with no value and
  no attributes, so a gateway that must be paid with the call cannot carry its messages (`ITrustedGatewayRegistry`).
- **A settlement tells the trackers the spender the validation names.** `afterTransfer` on a settlement always
  received an empty `TransferContext.spender`, since the validation record did not keep it. The record now keeps
  the spender it was issued with (`Validation.spender`) and the settlement context carries it.
- **Rules and trackers see the caller of `transferFrom`.** The ERC-3643 hooks carry no spender, so `checkTransfer`
  and `afterTransfer` always received it empty on a native movement, and a rule capping delegated transfers could
  not tell one from a direct transfer. `canSpenderCall`, which the token asks right before every `transferFrom`
  moves anything, now keeps the spender in transient storage for the rest of that transfer, and the native
  context carries it. `canSpenderCall` is no longer a `view` and only the bound token may call it, so no one
  else can name a spender for a transfer. The ERC-3643 hook signatures are unchanged.
- **Closing a chain stops the settlements already on their way** (audit L-10). A settlement for a validation
  already dispatched was checked against its pinned gateway only, so it still landed after the chain's route was
  set to zero, although `isChainOpen` said no message could be accepted. Every settlement from a closed chain,
  pinned or not, now reverts with `ChainNotOpen`; it can be delivered again once a route is set.
- **A relocation validation keeps the compliance bound too.** `pendingTotal`, which must be zero before a
  compliance leaves a token or takes another, counted only the validations that promise something to the
  identities. A relocation between two wallets of one identity promises nothing there, so with the supply at
  zero the compliance could leave with one open: the sending wallet's reservation stayed on the token for good,
  the discard reverted, and the Lite's leg reached the new compliance as never issued and halted the token. The
  total now counts every open validation; the identities' rows still skip relocations.
- **A wallet that holds tokens never changes identity in the ledger** (audit L-27). No suite role can relink a
  funded wallet any more, but an admin upgrading the registry beacon to an implementation on another
  IdentityFactory still can, and the ledger then moved the wallet's balance to the new identity on its next
  movement, a position no rule had checked: a holder could stand at 160 against a cap of 100. The ledger now
  refuses every movement through such a wallet, transfers, burns, forced transfers, recoveries, delegations and
  the credit of a recall alike, with `WalletBoundToAnotherIdentity(wallet, creditedIdentity)`, until the registry
  names the credited identity again. An empty wallet still follows the registry. `WalletOwnerChanged` keeps its
  shape and always carries a zero amount.
- **`TREXFactory` and `TrustedGatewayRegistry` refuse an access manager with no code**, as the implementation
  authority already did: an address with no code answers no to every `restricted` call, so the contract would
  deploy dead. Both constructors revert with `AccessManagerNotAContract` instead of `ZeroAddress`.
- **CI builds the ONCHAINID `IdentityFactory` with its own via-IR profile and checks its size.** The size gate
  listed T-REX contracts only; under T-REX's non-via-IR profile the factory is over EIP-170, so a T-REX script
  deploying it that way would fail on chain. The gate now shows it under the profile ONCHAINID deploys with.
- **`getVerifiedDetails` reads a revoked wallet as `isVerified` does.** The checker took the wallet status from
  the IdentityFactory alone and evaluated the claims of whichever identity the registry still names, so after
  `deleteIdentity`, which revokes the wallet in the registry's own storage, it reported `Active` and every topic
  passing while `isVerified` was false; a wallet revoked in the factory read `Revoked` with passing rows. The
  checker now makes the three reads `isVerified` makes, the local revocation, the factory's status and whether the
  factory links the wallet to the identity the storage binds it to, and a wallet that may not act has no identity
  for its rows: no issuer, `pass` false, whoever revoked it or wherever the factory linked it.
- **Closing a chain stops its burn proofs too.** The proof of an open recall was checked against the gateway and
  peer the recall was dispatched to, so it still landed and credited the native wallet after the chain's route was
  set to zero. A burn proof from a closed chain now reverts with `ChainNotOpen`, like a settlement, and can be
  delivered again once a route is set.
- **A peer change no longer strands the validations sent to the previous peer** (audit L-18). A validation leg
  pinned its gateway at dispatch but not its peer, and every settlement was checked against the chain's current
  peer, so after `setPeer` the previous Lite's settlements reverted with `SenderNotPeer` and the ledger stayed
  unreconciled. The peer is now pinned with the gateway, a pinned settlement is checked against it, and a
  re-dispatch to a different peer reverts with `ValidationAlreadyRouted`. Burn proofs and settlements for ids this
  token never dispatched still follow the current peer.
- **A zero-value transfer, mint or burn goes through** (audit L-02). The token lets a zero amount pass every
  check and notifies compliance with it, as an ERC-20 hook should, but `ERC3643Compliance.transferred`,
  `created` and `destroyed` reverted it with `ZeroValue`, so `transfer`, `transferFrom`, `mint` and `burn` of 0
  all failed. The three guards are removed: a zero amount reaches the modules and moves nothing.
  `agentTransferred`, which replaces `transferred` on the forced, recovery and delegation paths, drops its zero
  amount guard too, so an agent's movement of 0 reaches the modules like any other.
  `ERC3643ErrorsLib.ZeroValue` had no other use and is removed. The token does not skip compliance on 0, since a
  zero-value transfer still emits `Transfer` and the modules should see it.
- **A settlement to a native wallet credits the identity the registry names when it lands** (audit L-34). The
  settlement path re-resolved a native recipient's owner, but from the identity stored at issuance instead of the
  registry, so a wallet relinked in between was credited to its old identity, and when the ledger had already
  followed the relink, the wallet's balance was moved back to the old identity. The owner is now resolved through
  the registry's native lookup, as every native movement does; a wallet the registry no longer names keeps the
  identity it was issued to.
- **An owner granted with a delay can bind and unbind a compliance's token** (audit L-13). `bindToken` and
  `unbindToken` were authorized through one synthetic selector, `RolesLib.BIND_UNBIND_TOKEN`, asked for immediate
  permission only. An owner granted with an execution delay could not schedule either call: the AccessManager
  schedules by the real selector, which had no row and fell back to `ADMIN_ROLE`. The compliance table of
  `AccessManagerSetupLib` now maps `bindToken` and `unbindToken` to `OWNER` like every other owner function, and
  the compliance checks them the way `restricted` does, consuming a scheduled operation. A caller without the role
  now reverts with `AccessManagedUnauthorized` instead of `OnlyOwnerOrTokenCanCall`. Removed:
  `RolesLib.BIND_UNBIND_TOKEN` and the error `OnlyOwnerOrTokenCanCall`. The token's own bind and unbind paths are
  unchanged. A suite set up before this change needs the two rows added to its manager.
- **`UtilityChecker` predictions follow the registry and the compliance** (audit L-32). `getVerifiedDetails` let
  the last trusted issuer holding a claim for a topic overwrite the row, so a valid claim from a first issuer was
  reported as failing when a later issuer's claim did not validate, while `isVerified` accepts the first valid
  one. The row now keeps the first valid claim. `getTransferDetails` asked every rule even when the sender
  resolves to no identity, which the compliance refuses outright while a rule is bound; every row now
  reports `allowedAmount` zero and `pass` false in that case, for any amount, zero included, so
  `getTransferStatus` agrees with `canTransfer`.
- **`UtilityChecker.getVerifiedDetails` answers for a wallet with no identity** (audit L-09). It asked the zero
  identity for its claims, and a call to an address with no code reverts, so the diagnostic for the one wallet
  most likely to need it failed outright. A wallet with no identity now gets one unmatched row per required topic
  (the `topic` filled, `issuer` zero, `pass` false) and its wallet status, as `isVerified` refuses it. A topic no
  trusted issuer matches is reported the same way, so every row names the topic it stands for.
- **Each registry resolves wallets through its own IdentityFactory** (L-08 #153, L-15 #156, L-16 #157,
  L-26 #162). The storage resolved a wallet it did not bind by asking the IdentityFactory of every bound
  registry in turn, in an order an unbind could change, while each registry judged revocation and identity
  type in its own factory. A registry could resolve a wallet to another factory's identity and admit it, and
  unbinding a registry changed who wallets were in the others or left its own wallets with no identity.
  `IdentityRegistryStorage.storedIdentity` now returns the storage's own binding only. `TREXRegistry` resolves a wallet the storage does not bind through its own factory,
  revoked bindings included, and refuses in `registerIdentity` a binding that contradicts that factory
  (`WalletBoundToAnotherIdentity`). `IdentityRegistryStorage.init` now takes the storage's IdentityFactory,
  which never changes, and the TREXFactory passes its own. The storage binds that first registry before it
  has code, so without asking its factory: the TREXFactory checks it instead and refuses a suite whose
  registry beacon is on another IdentityFactory (`IdentityFactoryMismatch`). Upgrading the registry beacon to
  an implementation on another factory stays an admin decision; the registry's own check above still refuses
  a contradicting binding then. `bindIdentityRegistry` refuses a registry on
  another IdentityFactory (`IdentityFactoryMismatch`), so that check covers every registry sharing the storage:
  otherwise one registry's agent could bind a wallet another registry's factory links elsewhere, and move that
  wallet's tokens to another owner there. Since the writer role is not tied to the bound set,
  `addIdentityToStorage` also checks every write against the storage's factory (`WalletBoundToAnotherIdentity`),
  so neither a registry on another factory that holds the role without being bound, nor an account granted it
  by hand, can bind a wallet that factory links elsewhere. Since the factory belongs to the storage, unbinding
  every registry neither lifts the write check nor lets a registry on another factory in.
  Unbinding no longer changes any resolution. `MAX_BOUND_REGISTRIES` now only caps the cost of enumerating the
  set. With every relink path closed, a funded wallet never changes identity, so a holding cap is never priced
  against a position its balance has not reached yet (L-27 #163). **Upgrade:** upgrade the storage and the
  registries sharing it together. A registry still on the old code resolves a wallet only it knows through the
  storage's old global fallback, which the new storage no longer has, so it would lose those wallets. A storage
  deployed before this change has no IdentityFactory set, so it refuses every write and bind: deploy a new one.
- **A registry keeps its identity storage for life** (L-30 #164). `setIdentityRegistryStorage` let the owner
  point a registry at a storage that does not hold its local bindings, so every wallet bound only in the old
  one lost its identity while its tokens circulated. `TREXRegistry.setIdentityRegistryStorage` now always
  reverts with `Deprecated`, like `setClaimTopicsRegistry` and `setTrustedIssuersRegistry`; the storage is
  set at `init` only. To change storage, point the token at a new registry, which the token allows only while
  nothing circulates. `InvalidIdentityRegistryStorage` and `RegistryNotBoundToStorage` are removed, and
  the suite role layout no longer maps the setter. **Breaking** for any integration that
  moved a registry to another storage.
- **`OwnershipTransferred` is emitted on every owner change** (ERC-173). The owner of every T-REX contract is
  its AccessManager, and the AccessManager's own `updateAuthority` changes it without going through
  `transferOwnership`, so explorers and indexers that follow `OwnershipTransferred` kept showing the old
  owner. Creation emitted nothing either. The event now comes from `_setAuthority`, which every owner change
  passes through: the constructor or initializer, and `updateAuthority` (`transferOwnership` reverts, see
  below). Upgradeable contracts on the AccessManagedOwnable layer grow by 1 byte, constructor based ones by 5
  to 10 bytes.
- **`transferOwnership` always reverts** (#166, L-33). The ERC-173 shim called `setAuthority` on the
  contract itself and was mapped to no role, so it fell to `ADMIN_ROLE` with none of the target admin delay
  the AccessManager applies to `updateAuthority`. An admin with no execution delay could replace a
  contract's authority at once through the manager's `execute`, leaving no window to notice or cancel it.
  `transferOwnership` now reverts with `UseUpdateAuthority` for every caller; the authority changes only
  through `AccessManager.updateAuthority`. `owner()` is unchanged. **Breaking** for any integration that
  wrote ownership through ERC-173.
- **Every token batch function has a role row of its own** (#149, L-04). A batch without a row is
  authorized through its single-item function's role, and `_checkCanCallSelector` detects "no row" as a zero
  `getTargetFunctionRole`. `ADMIN_ROLE` is also zero, so mapping a batch to `ADMIN_ROLE` changed nothing:
  `AGENT_MINTER` holders could still call `batchMint`. The suite role layout now maps
  `batchMint`, `batchBurn`, `batchFreezePartialTokens`, `batchUnfreezePartialTokens`, `batchSetAddressFrozen`
  and `batchForcedTransfer` to the role of their single-item function, as `batchRegisterIdentity` already was
  on the registry, so a batch takes the full check, scheduled operations included. The AccessManager still
  cannot tell an unset selector from one set to `ADMIN_ROLE`, so `_checkCanCallSelector` now states that a
  batch can be restricted only through a nonzero role. Existing suites get the rows by calling
  `setTargetFunctionRole` for the six selectors.
- **An identity storage belongs to one domain** (OZ H-01). Suite setup used to keep a reused
  storage in the domain of its first suite and grant the next domain's registry `IRS_WRITER` there, so
  a storage could serve suites of two domains. The storage holds one record per wallet whichever
  registry wrote it, so an agent of the second domain could, through their own registry, register a
  wallet under any holder of the first domain's token, rebind a holder's wallet and move its balance
  with `identityTransfer`, or revoke it: the isolation the domains promised did not hold.
  `setupSuite` now refuses a storage of another domain (`SuiteAlreadySetUp(storage, domainId)`). A fresh
  storage joins the suite's own domain, and `IRS_WRITER` is granted in that domain only. Tokens of one
  domain still share a storage. The migration helpers `moveSuitesToDomains` and `migrateSuitesToDomains`
  are removed: they moved a suite without its storage, which left the same shared storage behind, and
  they never ran outside tests. With them go `RoleAssignment`, `RoleRevocation` and the errors
  `RoleNotHeld`, `PendingRoleGrant`, `PendingDelayChange`. Moving a suite between domains is a script
  if the need appears.
- **A shared registry or compliance stays in its first domain** (OZ L-28). Suite setup mapped the
  registry's and the compliance's functions to the token's domain every time, so a second token that
  shared a registry, set up in another domain, moved that registry to the second domain: the
  first domain's agents lost their own registry, and the second domain's agents could edit the
  identities every token on it relies on. The same check now covers the three contracts a token can
  share: `setupSuite` lets a fresh storage, registry or compliance, or one already in the token's
  domain, through, and refuses one set up in another domain with `SuiteAlreadySetUp(target, domainId)`.
  Two tokens of one domain still share a registry.
- **Over-freezing a partly frozen wallet reports the missing balance** (audit N-09). `freezePartialTokens` added
  the amount to the frozen part under checked math, so a large enough amount reverted with `Panic(0x11)` instead
  of `ERC20InsufficientBalance`. It now compares the amount with the balance minus the frozen part, which cannot
  underflow because the frozen part never exceeds the balance.
- **A trusted issuer that burns its gas no longer blocks verification** (audit L-12). `isVerified` gave each
  trusted issuer's `isClaimValid` all remaining gas, so an issuer that burned it left 1/64 for the rest of the
  loop and a holder with a valid claim from another issuer could not be verified. Each call now gets at most
  `IS_CLAIM_VALID_GAS` (500,000), and a call that runs out reads as an invalid claim. The heaviest honest check
  measured, an ONCHAINID issuer with a WebAuthn signer verified without the P-256 precompile, needs 314,207.
  `UtilityChecker.getVerifiedDetails` uses the same cap, so the two still agree.
- **A trusted issuer that answers nothing no longer validates a claim.** `isVerified` read the issuer's
  `isClaimValid` answer with `LowLevelCall.staticcallReturn64Bytes`, which reads memory without checking that
  anything was returned. A call to a wallet, or to a contract that answers nothing, still succeeds, so leftover
  memory read as `true`: with such an issuer trusted, an identity reporting a claim from it passed `isVerified`.
  The registry now counts an answer only when it is exactly one word equal to `true`. An issuer that reverts,
  answers nothing or answers something else is skipped like an invalid claim, never a revert, so one broken
  issuer cannot halt transfers and another trusted issuer for the same topic can still verify the holder.
  `addTrustedIssuer` also refuses an issuer without code (`TrustedIssuerHasNoCode`), as an early signal for a
  wrong address; the check runs at trust time only, so an issuer must be deployed before a suite that trusts
  it, and a registry that already holds a codeless issuer keeps working, with that issuer validating nothing.
  `UtilityChecker.getVerifiedDetails` applies the same rule and asks the trusted issuer itself, ignoring a
  claim that names another issuer as the registry already did, so the two report the same result.
- **A stuck pair whose burn leg moved nothing resolves** (OZ N-10, #170): a validation issued with a zero minimum
  may burn 0, which holds nothing in transit, and `resolveStuckValidation` then reverted `NothingInTransit`, leaving
  the validation and both identities' pending amounts in place for good. Resolution now skips the hold return when
  the executed amount is 0. Issuance still accepts a zero minimum.
- **A zero receive id is not recorded** (OZ L-19, #158): ERC-7786 lets a gateway pass `bytes32(0)`, and recording
  `(gateway, 0)` refused every later message from that gateway with `MessageAlreadyReceived`. A zero id now skips
  the transport record. Every inbound type keeps its own replay protection: a settlement or a leg delivered again
  finds its validation already past that leg and pauses its chain's inbound (`ReplayedSettlement`); the proof that
  settled a recall delivered again changes nothing (`BurnProofDuplicate`), and any other proof for it pauses the
  chain's inbound too (`ReplayedBurnProof`). Nonzero ids are recorded and refused on repeat as before.
- **A late report for a discarded validation is documented** (OZ L-06, #151): a keeper discard cannot know whether
  the satellite already executed, so it may release a reservation whose settlement is still in flight. When that
  report lands, its debit is applied, and a newer validation that reserved the same balance can see its own
  settlement wait with `InsufficientBridgedBalance` until an inbound credit lands; it stays deliverable. No code
  changes: `discardExpiredValidations` states the limit, and each chain's reconciliation window should be set above
  the longest delivery delay of its gateway.
- **Identity bindings in the registry storage are sticky, as in the ONCHAINID IdentityFactory** (#117).
  The local book let an agent move a wallet to another identity with `updateIdentity`, or delete it and
  register it to someone else, even over a wallet the factory links elsewhere. The factory forbids both.
  - `modifyStoredIdentity`, and so `updateIdentity`, always reverts: `WalletBoundToAnotherIdentity` for
    another identity, `WalletAlreadyLinkedToIdentity` for the same one, `WalletAlreadyRevoked` for a
    revoked wallet.
  - `removeIdentityFromStorage`, and so `deleteIdentity`, revokes instead of deleting. The wallet keeps its
    identity for `identity` and `contains`, `isVerified` turns false, and the wallet can never be
    registered again. Revoking twice reverts with `WalletNotActive`. The storage and the registry emit
    `IdentityRevoked` instead of the standard `IdentityUnstored` and `IdentityRemoved`, which mean the
    wallet left the registry. See docs/erc3643-oz-swap.md for integrators.
  - `registerIdentity` reverts with `WalletBoundToAnotherIdentity` when the registry's factory links the
    wallet, actively or revoked, to a different identity, and with `WalletAlreadyRevoked` for a revoked
    wallet. Registering the identity the factory names still works. The storage's `addIdentityToStorage`
    checks the revocation, and the factory of its bound registries.
  - The storage records the status in a new namespace, `erc3643.storage.TREXIdentityRegistryStorage`.
    Bindings stored before the upgrade read as `Active`.
  - Removed: `IIdentityRegistryStorage.isLocallyRegistered`, replaced by `localAccountStatus`, which returns
    the factory's `AccountStatus`. `ITREXRegistry.isLocallyRegistered` stays and now counts active local
    bindings only. Also removed are the events `InvestorIdentityChanged`, `IdentityOverridden` and
    `IdentityOverrideReleased`, which no write can produce any more.
  - Moving an investor to a new identity is now a forced transfer to a wallet of that identity, reported
    to the compliance as `FORCED_TRANSFER` rather than `RECOVERY`.
  - `isVerified` and `isWalletVerified` return false when the IdentityFactory links a wallet to another
    identity than the storage does, even if that link was revoked. The wallet keeps its owner for
    `identity` and `contains`. Recovery to a fresh wallet of the local identity is the way out.
  - The compliance ledger still follows the registry. Registry writes no longer relink a wallet, so the
    ledger only follows when the owner swaps the registry's storage or unbinds a registry from it.

- **`discardExpiredValidations` opens to anyone after the second reconciliation window.** It was keeper-only, so
  a keeper that stopped running left every expired reservation locked until an admin found a new one. From
  `releaseAt` the keeper discards as before; from `releaseAt + reconciliationWindow`, the point where
  `resolveStuckValidation` already opens, any caller may, and is refused `ValidationNotPubliclyDiscardable` before
  it. The `restricted` modifier is gone; the keeper is recognised through the selector's role binding.
- `BurnProof` is `{ recallId, burnedWallet, amount }`; the token credits the native wallet the instruction recorded.
  `MessageTypesLib` gains `MintInstruction` and `RecallInstruction`. No token or Lite was live at this change, so
  `MessageTypesLib.VERSION` stays 1.
- `DelegatedOut` carries the `delegationId`; `BurnProofReceived` carries `(originChainKey, recallId, burnedWallet,
  amount)`.
- `DelegatedOut` gains an indexed `delegationId`, so its topic hash changed; consumers of the old event need an
  ABI update.

- **Disabling the eligibility checks no longer admits a wallet without an identity** (#119). In 4.2,
  `disableEligibilityChecks` made `isVerified` return true for every address, so tokens could be minted to and
  moved between wallets no identity owns, and they stayed there after the checks were enabled again. The switch
  now skips the claim checks only, required topics and trusted issuers: `isVerified` and `isWalletVerified`
  still need an active identity, so an unbound or revoked wallet is refused in every mode. Every holder of an
  open-mode token needs an ONCHAINID, contracts that hold tokens (pools, escrows, vaults) included; the agent
  registers them like any investor. `disableEligibilityChecks` is part of `ITREXRegistry`, not of the ERC-3643
  interfaces, so the standard is unaffected.
  - Every token now has an owner, so the compliance ledger drops its repair path: `sum(positions) ==
    totalSupply` always holds and a debit the position cannot cover reverts. Removed: `positionGap`,
    `fixPosition` and its AccessManager row, the events `PositionUnresolved`, `PositionUnderflow` and
    `PositionFixed`, the errors `InsufficientPosition` and `FromAndToAreTheSame`. The ledger's `gap` field
    is gone from `erc3643.storage.ComplianceLedger`.
  - Nothing repairs a position any more. A debit that reverts means the invariant is broken, and the agent's
    calls on that identity revert with it; the fix is a compliance implementation upgrade.
  - `canTransfer` no longer refuses a recipient with no identity itself, since the token's `isVerified`
    refuses it first. A sender with no identity is still refused while a rule is bound: a holding wallet can
    resolve to nobody after the registry's storage is swapped.

- **A compliance is bound to another token only once the previous token has no supply and no validation open** (#152).
  `_authorizeTokenBinding` checked only that the incoming token had no supply, so a token with no supply could
  leave its compliance with validations still open, and their `pendingIn` and `pendingOut` amounts counted
  against the next token's holders, in `MaxBalancePerIdentityModule` for one. The ledger now keeps
  `pendingTotal`, what every open validation promises, and both an unbind and a bind revert with
  `ValidationsPending` until it is zero: settle or discard the validations while the token is still bound,
  since releasing a reservation calls the bound token and would revert once it has left. An `ownerOf` entry left
  behind moves nothing when the wallet is first credited.
  `pendingTotal` is appended after `ownerOf` in `erc3643.storage.ComplianceLedger`, so a deployed proxy keeps
  its layout. Upgrade a deployed compliance only when no validation is open: one issued before the upgrade is
  not in `pendingTotal`, and releasing it would underflow and revert.

- **A revoked wallet is no longer verified when registered locally** (#69). `isVerified` (and the
  same-chain path of `isWalletVerified`) returned true for a wallet the ONCHAINID IdentityFactory had
  revoked whenever that wallet held a local entry in the `IdentityRegistryStorage`, while the same
  wallet resolved through the factory fallback returned false: the fallback asks `getIdentity`, which
  only answers active bindings, but a local entry is a plain mapping and knew nothing of revocation.
  `ERC3643IdentityRegistry` now reads the identity behind `isVerified` through a new
  `_activeIdentityOf` hook, which defaults to `_identityOf`; `TREXRegistry` overrides it to return the
  zero identity when the factory reports the wallet as `Revoked`. The attribution reads are untouched:
  `storedIdentity`, `contains`, `identity` and `resolveIdentity` keep answering for a revoked wallet,
  so recovery (which relies on `contains(lostWallet)`) and position attribution still work. A locally
  registered wallet the factory never linked is unaffected; only the `Revoked` status denies.
- **`recoveryAddress` now notifies compliance**: recovery moves the balance through `_forceUpdate`,
  which skips `_update` and therefore its compliance hooks, so `Token.recoveryAddress` now calls
  `compliance.transferred(lostWallet, newWallet, investorTokens)` after the balance / frozen /
  address-frozen migrations and before `RecoverySuccess`, the same way `forcedTransfer` does. The
  identity migration is split around that hook: the new wallet is registered before the move and the
  lost wallet's entry is deleted only after compliance has been notified, so that during the hook both
  wallets still resolve to the identities that hold and receive the tokens. A module keying its state by
  identity can therefore debit and credit through the registry; had the lost wallet been deleted first,
  it would have resolved to the zero identity (or to a shadowed global one) and the debit would have
  been lost (#70). In `ERC3643Token`, `_migrateIdentity` is replaced by `_registerRecoveredWallet`,
  which performs the registration and returns whether the lost wallet must be deleted. Previously
  (v4 behaviour) a recovery was invisible to bound modules: a module tracking balances through the
  `transferred` / `created` / `destroyed` callbacks kept crediting the lost wallet, and since the lost
  wallet is removed from the identity registry by the same call, the drift could not be corrected
  afterwards. Modules that count transfer operations rather than track balances now see a recovery as
  one transfer.
- **ONCHAINID dependency synced** to the latest develop (audit fixes and the factory identity-type
  record). Breaking ripples absorbed here: `Structs.ClaimData` gained `metadataHash` (binds scheme
  and uri to the claim signature), `createIdentityFor` no longer takes a module bundle (modules are
  registered per identity type on the IdentityFactory via `setIdentityTypeModules`), and
  `setIdentityTypePolicy` gained a `singleBinding` flag (ASSET registers as single-binding).
- **An identity resolves to itself** (ONCHAINID dependency repinned from `edcc9f3` to `4c6d074`, the
  merge of T-REX-Network/ONCHAINID#97). The registry attributes positions through
  `getIdentityIncludingRevoked`, which previously answered nothing for an identity's own address, so
  an identity could not hold the token on that address: `identity()`, `contains()` and `isVerified()`
  returned the zero identity and a mint or transfer to it reverted with `UnverifiedIdentity`. The
  factory now answers `(identity, Active)` on every resolution view, so an identity is attributed and
  admitted on its own address with no local registration, and `getVerifiedDetails` reports it as
  `Active`. The self-resolution entry is seeded outside the identity's account set, so it can never be
  revoked; T-REX now pins that, since the attribution depends on it.
  - The range is 26 commits and carries five more upstream PRs than the fix itself: ONCHAINID #88
    (`caller` on the observability events), #89 (unused imports and errors removed), #91 (trusted
    issuers add claims through `addClaim`), #92 (`getIdentity` self-resolution), #93 (deployment
    tooling) and #97 (the remaining resolution views).
  - **Event signatures break.** ONCHAINID #88 appends a `caller` (or `deployer` / `executor` /
    `approver`) argument to the observability events, which changes their topic0: `AccountLinked`,
    `AccountRevoked`, `IdentityTypePolicySet`, `IdentityTypePolicyRemoved`, `IdentityTypeModulesSet`,
    `TrustedGatewaySet`, `TrustedVerifierSet`, `BeaconInitialized`, `PendingCrossChainLinkProposed`
    (also gains `gateway` and `receiveId`), `BeaconUpgraded` (also gains `version`), `ClaimRevoked`,
    `ClaimAddedTo`, `TopicAdded` / `TopicUpdated` / `TopicRemoved`, `Approved` and `Executed`.
    `IdentityDeployed` is new. No T-REX contract consumes these, so nothing here changed, but the
    Identity SDK and any indexer do: a filter built against the old signatures silently stops matching
    rather than failing. Rebuild those filters when taking this version.
  - Ripple absorbed here: ONCHAINID folded `addClaimByTrustedIssuer` into `addClaim`, so the test
    module bundle drops that selector.
- **`TREXFactory` module plumbing removed**: identity module configuration now belongs to the
  ONCHAINID IdentityFactory, so `setIdentityModules` / `getIdentityModules`, the constructor's
  module parameters, the `IdentityModulesSet` event and the `IdentityModulesLib` library are gone.
  Token OIDs mint with the per-type bundle the IdentityFactory holds for ASSET.

- **Breaking, registries merged**: `IdentityRegistry`, `TrustedIssuersRegistry` and
  `ClaimTopicsRegistry` are gone, together with `IIdentityRegistry`, `ITrustedIssuersRegistry`,
  `IClaimTopicsRegistry` and their proxies.
- **Breaking, `ITREXImplementationAuthority`**: `SuiteImplementations` replaces `ctrImplementation`,
  `irImplementation` and `tirImplementation` with a single `trexRegistryImplementation`. A version is
  complete with four implementations instead of six.
- **Breaking, `TREXSuiteDeployed`**: now `(address indexed token, address registry, address irs,
  address mc, string salt)`. The `tir` and `ctr` addresses are gone and `registry` is the merged
  registry.
- Suite contracts are now stock OZ `BeaconProxy` instances pointing at four per-type
  `UpgradeableBeacon`s: Token, TREXRegistry, IdentityRegistryStorage and ModularCompliance. The beacon
  address lives at the standard ERC-1967 beacon slot.
- `TREXImplementationAuthority` owns the four beacons and is the single upgrade entry point.
  `publish(version, implementations)` archives a version without touching a beacon; `upgrade(version)`
  rotates all four in one transaction; `publishAndUpgrade(...)` does both. All three are gated by the
  new `VERSION_MANAGER` role rather than `OWNER`.
- A version is a packed `uint24` (`major << 16 | minor << 8 | patch`) rather than a
  `(uint8, uint8, uint8)` tuple, exposed as the `Version` user-defined value type in
  `contracts/libraries/VersionLib.sol`. This changes the selectors of `publish`, `upgrade`,
  `publishAndUpgrade`, `implementationsFor` and `currentVersion`, and the payloads of
  the `VersionPublished` and `SuiteUpgraded` events.
- `upgrade(version)` only moves forward: the target must rank above the active version, comparing major
  then minor then patch, and otherwise reverts with `VersionNotNewer()`. Rolling a beacon back onto an
  older implementation is no longer possible; recovery is a forward publish.
- `setClaimTopicsRegistry` and `setTrustedIssuersRegistry` stay for ERC-3643 conformance but revert
  `Deprecated()`: the registry is its own topics and issuers registry and cannot point elsewhere.
- `getTrustedIssuerClaimTopics` returns an empty array for an unregistered issuer instead of
  reverting, and `TrustedIssuerDoesNotExist` is removed. `updateIssuerClaimTopics` still rejects an
  empty set, so stripping an issuer of every topic means `removeTrustedIssuer`.
- `batchRegisterIdentity` is `restricted` and bound to AGENT. No role was bound to its selector
  before, so the AccessManager fell back to admin-only on a function meant for agents.
- **Breaking, `IModule`**: `moduleTypes()` replaces `moduleCapabilities()`, `checkTransfer(ctx)`
  replaces `moduleCheck` and `validationBounds`, and one `afterTransfer(ctx)` replaces
  `moduleTransferAction`, `moduleMintAction` and `moduleBurnAction`.
  `reserveSlot`, `commitSlot` and `releaseSlot` are gone: the reservation lives in the ledger.
  `AbstractModuleUpgradeable` ships the neutral default for every question, so a module implements
  only what it enforces. What a module names is read at binding, and an upgrade may not change it; a module
  outside that guard is refiled with `resyncModuleTypes`.
- **Breaking, `ITransferValidation`**: `Validation` replaces `ValidationRecord` and `ValidationState`,
  read through `validationOf` alone (`stateOf` is gone); it carries the identities resolved at
  issuance and the two reservation flags. `setIssuancePaused(chainKey, paused)`, idempotent, replaces
  `pauseValidationIssuance` / `unpauseValidationIssuance` (`ValidationIssuanceNotPaused` is gone).
  `setValidationClamp` and `validationClamp` are gone: a ceiling on what may be issued is a rule, not
  a setting. A validation that names a spender is refused when a `SPENDER` module objects
  (`ValidationSpenderRefused`): no module runs on the satellite, so issuance is the only place that
  spender can be judged, as `validationBounds` allowed before.
- **Breaking, interface ids**: `type(IModule).interfaceId`, `type(IModularCompliance).interfaceId`,
  `type(ITransferValidation).interfaceId`, `type(IUtilityChecker).interfaceId` and
  `type(IComplianceLedger).interfaceId` change with the above.
- **Build**: the legacy pipeline, `via_ir = false`, in the default and mutation profiles and in the Certora
  confs. #85 switched to via-IR to keep `ModularCompliance` under EIP-170 with the validation refund and the
  position repair in; moving the module set and the compliance ledger into linked libraries (93fba03)
  brought it back under without it, so via-IR is off again.
- `ModularCompliance` holds its bound modules in one `EnumerableSet.AddressSet` plus one per type, so
  a dispatch is a loop over exactly the modules that answer it. Ordering follows binding order within a
  type. Binding validates fully before writing state, so `canComplianceBind` sees the module as not
  yet bound.
- Every hook now resolves both identities through the registry and writes the position, whether or
  not a rule is bound. Measured warm with no module bound: a transfer costs about 26k gas more than
  before, a burn about 37k, a mint about 14k. A rule that used to keep its own position no longer
  resolves anything, which is where the cost comes back with an identity-aware rule bound.
- **Breaking, `ModuleInteraction`**: now `(address indexed target, bytes data)` instead of
  `(address indexed target, bytes4 selector)`. `data` is the full calldata sent to the module
  through `callModuleFunction`; its first 4 bytes are the former `selector`. Only the selector was
  logged, so a module's configuration could not be rebuilt from logs. The event topic changes.
- **Suite deployment is no longer gated by the role that configures the factory** (#100).
  `AccessManagerSetupLib.setupTREXFactoryRoles` mapped the five restricted functions of `TREXFactory`
  to the platform `OWNER` role, so every issuer or tokenization provider allowed to deploy a token
  could also repoint the factory's implementation authority, identity factory or trusted gateway
  registry, which every later suite is wired to. The function now takes four role ids chosen by
  governance: a suite deployer role for `deployTREXSuite` and `deployTREXSuiteIsolated`, and for each setter
  the role that already owns its subject. `setImplementationAuthority` goes to the version manager role,
  which decides the code new suites run; `setTrustedGatewayRegistry` to the interop manager role, which
  decides the bridges new tokens trust; `setIdFactory` to the platform owner role. No role exists only to
  configure the factory, so nobody can go around the version manager or the interop manager by repointing
  it. The function refuses the suite deployer role as any setter role, and the manager's `ADMIN_ROLE` as the
  suite deployer role (`SuiteDeployerCannotConfigureFactory`). The three other platform
  setup functions follow the same rule: `setupTREXImplementationAuthorityRoles`,
  `setupTrustedGatewayRegistryRoles` and `setupIdentityFactoryPolicy` each take the role id they map to,
  instead of reading a `RolesLib.PlatformRole` constant. All of them refuse the public role
  (`PlatformRoleCannotBePublic`). No role is hardcoded at the platform layer any more: a platform picks
  any id of its manager, including a named platform role through the new
  `RolesLib.platform(bytes32 name)`, which hashes the name the same way custom suite roles do. The
  `PlatformRole` enum stays as the default vocabulary and every existing id is unchanged. A named
  platform role whose hash would pack to the manager's public role is refused (`PlatformRoleCannotBePublic`).
  The role split alone needs no redeploy of an existing factory: remap the two deploy selectors with
  `setTargetFunctionRole`, grant the suite deployer role to current deployers and revoke the platform
  `OWNER` from them.
- **The suite role layout is no longer compiled into the factory.** `deployTREXSuite` and
  `deployTREXSuiteIsolated` applied `AccessManagerSetupLib.commissionSuite` from inside the factory, so the
  role layout of every future suite was a constant of the factory's bytecode. The layout now lives in
  `TREXAccessManager` itself, which writes it when it is initialized, and changes with a new manager
  version. The factory no longer links `AccessManagerSetupLib`.
- **`UtilityChecker` is gated by the AccessManager, not by a single owner** (#103). It was the only
  upgradeable contract of the suite on `OwnableUpgradeable`. It is now `AccessManagedOwnableUpgradeable`
  like the compliance modules: `initialize(address accessManager)` replaces `initialize()`,
  `_authorizeUpgrade` is `restricted`, and `owner()` reports the authority. `DeployUtilityChecker`
  reads the manager from the manifest's `accessManager` key (override with
  `UTILITY_CHECKER_ACCESS_MANAGER`) and, on `upgrade()`, checks that the deployer may call
  `upgradeToAndCall` through that manager instead of comparing owners.
- **A supplied token ONCHAINID must already be bound to the token address** (OZ L-24, #161). With
  `TokenDetails.ONCHAINID` set, `_deployToken` accepted an IdentityFactory slot that bound nothing to the
  predicted token address and never bound it either, so any holder of the ASSET role could later bind the live
  token to an identity of its own, and the token and the IdentityFactory would name different identities.
  The factory now refuses a supplied identity unless the IdentityFactory already resolves the predicted
  token address to it: an unbound slot, a revoked one, or one bound to another identity reverts with
  `TokenIdentityNotBound`. A deployer that supplies the identity creates it first with
  `IdentityFactory.createIdentityFor(predictedToken, IdentityTypes.ASSET, salt, keys)`, holding the role the
  ASSET policy names, and passes the returned address. The deploy must then come from a MANAGEMENT key of
  that identity, or it reverts with `TokenIdentityNotManagedByCaller`: binding and deploying are two
  transactions and the salt is not tied to the caller, so without it another suite deployer could deploy the
  salt in between with the issuer's identity and its own admin. Leaving `ONCHAINID` at zero is unchanged.
  One consequence to know before pre-binding: the key must be one the deployer holds at deploy time. An
  identity whose only MANAGEMENT key is the predicted suite AccessManager can never be supplied, since that
  address has no code before the deploy, and the salt is lost.
- **INDIVIDUAL and CORPORATE identity creation stays off the public role** (OZ L-05, #150). The token address
  of a suite is predictable from the salt, and `createIdentityFor` binds an INDIVIDUAL or CORPORATE identity
  to any account that is its only MANAGEMENT key without a signature from it. With those types open to
  `PUBLIC_ROLE`, anyone could bind a predicted token address first and make that salt unusable on the chain.
  `TREXFactory` now documents that every type that is not single-binding must stay off `PUBLIC_ROLE` for
  `createIdentityFor` on the IdentityFactory it uses; self-deploy may stay open. The reference policy in the
  test fixture gates INDIVIDUAL, CORPORATE and CLAIM_ISSUER behind a named platform role. No contract logic
  changes; proof of account control for third-party bindings belongs to ONCHAINID.
- **A token claims an unbound compliance only if the compliance's AccessManager governs it** (L-35): the token path
  of `bindToken` also requires that the compliance's manager gives the token's `setCompliance` a role. Before, any
  contract with no supply could bind itself and write positions through a registry it chose.
- **A compliance keeps a bound token that has supply** (L-31): `unbindToken`, and a `bindToken` that would replace
  the bound token, revert with `TokenCirculating` while the bound token has supply. Detaching it made every mint,
  burn, transfer, recovery and settlement revert, and no path could bind it back.
- **`setCompliance` requires every interface the token calls** (L-22): the new compliance must advertise
  `IModularCompliance` and `ISettlementHandler` through ERC-165, besides `IERC3643Compliance`, or the call reverts
  with `InvalidCompliance`. A base ERC-3643 compliance was accepted, then every `transferFrom` and settlement
  delivery reverted, and once tokens were minted the compliance could not be replaced.
- **`setIdentityRegistry` requires `ITREXRegistry`** (N-06): the new registry must advertise `ITREXRegistry` through
  ERC-165, besides `IERC3643IdentityRegistry`, or the call reverts with `InvalidIdentityRegistry`. The
  `SpenderVerificationModule` calls `isWalletVerified` on every `transferFrom`, and the token's recovery and
  delegation call other T-REX registry methods; a standard-only registry made those revert.

### Removed

- `Token.dispatchMintInstruction`, which let an agent instruct a satellite to mint with no native burn, and
  `Token.dispatchRecallInstruction`; `delegateOut`, `instructRecall` and `resend` are the only senders of those types.
  `TREXMessagingLib.announceBurnProof` is replaced by `TokenDelegationLib.consumeBurnProof`.

- `ModuleCapabilitiesLib` and the capability bitmask, `refreshModuleCapabilities`,
  `getModuleCapabilities`, `getModulesByCapability`, `ModuleCapabilitiesRecorded`,
  `InvalidModuleCapabilities`, `ModuleHasNoCapabilities`; `IModule.moduleCheck`, `validationBounds`,
  `reserveSlot`, `commitSlot`, `releaseSlot`; `ITransferValidation.stateOf`, `setValidationClamp`,
  `validationClamp`, `pauseValidationIssuance`, `unpauseValidationIssuance`, `ValidationClampSet`,
  `ValidationIssuanceNotPaused`. Test fixtures `SlotsModule`, `SlotsOnlyModule`, `BoundsModule`.

- Custom `AbstractProxy` / `IProxy`-based `TREXImplementationAuthority` / `IAFactory` stack removed.
  The per-type wrapper proxies (`TokenProxy`, `IdentityRegistryStorageProxy`, `TREXRegistryProxy`,
  `ModularComplianceProxy`) and the `IProxy` / `IIAFactory` interfaces are deleted.
- Public ABI break: `setImplementationAuthority(address)` and `getImplementationAuthority()` selectors
  are removed from every suite proxy, and `changeImplementationAuthority(...)` /
  `changeImplementationAuthorityOfToken(...)` are removed from the upgrade path.

## [4.2.0]

### Added

- Introduced **Token Listing Restrictions Module**: Investors can determine which tokens they can receive by whitelisting or blacklisting them
  Token issuers can choose the listing type they prefer for their tokens:
  WHITELISTING: investors must whitelist/allow the token address in order to receive it.
  BLACKLISTING: investors can receive the token by default. If they do not want to receive it, they need to blacklist/disallow it.

- Introduced **Investor Country Cap Module**: to limit the number of identities per country.
  - The module allows the token owner to set a maximum number of identities per country.

- **Default Allowance Mechanism**:
  - Introduced a new feature allowing the contract owner to set certain addresses as trusted external smart contracts, enabling them to use `transferFrom` without requiring an explicit allowance from users. By default, users are opted in, allowing these contracts to have an "infinite allowance". Users can opt-out if they prefer to control allowances manually.
  - Added custom errors and events to provide better feedback and traceability:
    - Custom errors: `DefaultAllowanceAlreadyEnabled`, `DefaultAllowanceAlreadyDisabled`, `DefaultAllowanceAlreadySet`.
    - Events: `DefaultAllowance`, `DefaultAllowanceDisabled`, `DefaultAllowanceEnabled`.
  - Enhanced the `allowance` function to return `type(uint256).max` for addresses with default allowance enabled, unless the user has opted out.

- **Eligibility Checks Toggle**:
  - Added the ability for the token owner to enable or disable eligibility checks on the `IdentityRegistry` contract.
  - **`disableEligibilityChecks`**: Allows the token owner to disable eligibility checks, making all addresses automatically verified by the `isVerified` function.
  - **`enableEligibilityChecks`**: Allows the token owner to re-enable eligibility checks, restoring the full verification process.
  - Introduced custom errors and events:
    - Custom errors: `EligibilityChecksDisabledAlready`, `EligibilityChecksEnabledAlready`.
    - Events: `EligibilityChecksDisabled`, `EligibilityChecksEnabled`.
  - This feature provides flexibility for issuers to launch tokens with or without eligibility checks, based on their needs.

- **ERC-165 Interface Implementation**:
  - Implemented ERC-165 support across all major contracts in the suite, allowing them to explicitly declare the interfaces they support. This enhancement improves interoperability and makes it easier for external contracts and tools to interact with T-REX contracts.
  - Each contract now implements the `supportsInterface` function to identify the supported interfaces, ensuring compliance with ERC-165 standards.
  - In addition to implementing ERC-165, the ERC-3643 interfaces were organized into a new directory, with each interface inheriting from the original ERC-3643 standard interface. This setup allows for future expansion and maintains uniformity across the suite:
    - `IERC3643`, `IERC3643IdentityRegistry`, `IERC3643Compliance`, `IERC3643ClaimTopicsRegistry`, `IERC3643TrustedIssuersRegistry`, `IERC3643IdentityRegistryStorage`
  - For contracts that extend the ERC-3643 standard with new functions, `supportsInterface` now checks for both the new interface ID and the original ERC-3643 interface ID.
  - For interfaces that did not change, `supportsInterface` checks for the ERC-3643 interface ID directly, omitting the empty version-specific interface to avoid redundancy.

- **Add and Set Module in a Single Transaction**:
  - Introduced the `addAndSetModule` function in the `ModularCompliance` contract, allowing the contract owner to add a new compliance module and interact with it in a single transaction.
  - This function supports adding a module and performing up to 5 interactions with the module in one call, streamlining the setup process for compliance modules.

- **Granular Agent Permissioning**:
  - Introduced a new system to provide more granular control over agent roles on the token contract.
  - **Default Behavior**: By default, agents can perform all actions (mint, burn, freeze tokens, freeze wallets, recover tokens, pause, unpause).
  - **Restricting Permissions**: Token owners can now restrict specific roles for agents using the `setAgentRestrictions` function.
    - Permissions can be restricted on actions like minting, burning, freezing, recovering, etc.
    - Custom restrictions are stored in the `TokenRoles` struct.
    - The `AgentRestrictionsSet` event is emitted whenever restrictions are updated for an agent.
  - All agent-scoped functions (e.g., mint, burn) now check the agent’s permissions before executing the transaction, ensuring proper enforcement of these restrictions.

- **Ethers.js Version Upgrade**:
  - The project was upgraded from **Ethers v5** to **Ethers v6**, introducing several changes to the API and syntax.
  - **Key Changes**:
    - Adjusted syntax for contract deployments, interactions, and function calls to comply with Ethers v6.
    - Replaced deprecated features from v5 with the new Ethers v6 equivalents, ensuring compatibility and future-proofing the project.
    - Updated test suites and helper functions to use the Ethers v6 `Interface` and `Contract` classes, ensuring smooth testing of the updated code.
  - This upgrade ensures better performance, enhanced security, and improved developer experience moving forward.

- **Solidity Version Upgrade to 0.8.27**:
  - Upgraded Solidity version from **0.8.17** to **0.8.27** across all contracts, bringing in multiple new features and improvements:
    - **File-Level Event Declaration**: Events are now declared at the file level, simplifying code structure and improving readability.
    - **Custom Errors for Require Statements**: All `require` clauses that previously returned a string reason for failure have been updated to use **custom errors**, making debugging easier and more efficient.
  - This upgrade provides a cleaner, more efficient error handling process and improves overall code structure without affecting backward compatibility.

- **Utility checker**:
  - Add a new utility contract to check for freeze status, eligibility and compliance of an address for a token:
    - Test if the transfer of tokens will fail
    - Test the eligibility of an address for a token
    - Test the compliance of an address for a token
    - Test the freeze status of an address for a token

### Updated

- **Token Recovery Function**:
  - The `recoveryAddress` function was significantly improved to handle more complex scenarios and prevent potential bugs:
    - Removed the requirement for the `newWallet` to be a key on the `onchainID`, simplifying the process and reducing potential errors.
    - Enhanced compatibility with shared identity registry storage, ensuring the function works correctly even when multiple tokens share the same identity registry storage.
    - Added logic to handle recovery to an existing wallet that is already linked to the investor's identity, addressing scenarios where the `newWallet` is an existing wallet.
    - The function now accurately updates the identity registry, preventing errors related to attempting to add or remove identities that are already present or absent.
    - Improved overall logic to ensure smooth and error-free recovery operations, with events (`RecoverySuccess`, `TokensFrozen`, `TokensUnfrozen`, etc.) emitted to provide detailed feedback.

- **Ownership Transfer**:
  - Implemented a two-step ownership transfer process across all relevant contracts in the suite, using OpenZeppelin's implementation `Ownable2StepUpgradeable`.
  - This change enhances security by requiring the new owner to accept ownership explicitly, preventing accidental transfers to incorrect or inaccessible addresses.
  - Added new functions:
    - `transferOwnership(address newOwner)`: Initiates the ownership transfer process.
    - `acceptOwnership()`: Allows the pending owner to accept and finalize the ownership transfer.
  - Introduced a `_pendingOwner` state variable to track the address of the pending new owner.
  - Updated relevant events to reflect the two-step process:
    - `OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner)`
    - `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)`
  - This change affects all contracts that previously used a single-step ownership transfer, ensuring consistent and secure ownership management across the entire suite.

## [4.1.5]

### Update
- DvA Transfer Manager contract proxified
- The DvA manager contract freezes the tokens to be transferred instead of being a vault (so it must be a token agent)
- Only the token owner (rather than agents) can call setApprovalCriteria, as it is part of the main token settings.

## [4.1.4]

### Added

- Introduced **AbstractModuleUpgradeable**: Enables compliance modules to be compatible with ERC-1967 and ERC-1822 standards.
- Introduced **ModuleProxy**: ERC-1967 compliant proxy contract for Upgradeable compliance modules.

### Update
- Upgraded all compliance modules to inherit from `AbstractModuleUpgradeable` and made them Upgradeable.

## [4.1.3]

### Update

- **AbstractProxy**: updated the storage slot for `TREXImplementationAuthority` from 
  `0xc5f16f0fcc639fa48a6947836d9850f504798523bf8c9a3a87d5876cf622bcf7` to 
  `0x821f3e4d3d679f19eacc940c87acf846ea6eae24a63058ea750304437a62aafc` to avoid issues with blockchain explorers 
  confusing the proxy pattern of T-REX for an ERC-1822 proxy (old storage slot was the slot used by ERC-1822) which 
  caused errors in displaying the right ABIs for proxies using this implementation.  

## [4.1.2]
- **Compliance Modules**:
  - Removed `_compliance` parameter from `setSupplyLimit` function of the `SupplyLimitModule`

## [4.1.1]

No changes, republishing package.

## [4.1.0]

### Breaking Changes

- **TREXFactory Constructor**: Now requires the address of the Identity Factory.
  - Reason: The Identity Factory is used to deploy ONCHAINIDs for tokens.

### Added

- **Compliance Modules**:
  - Introduced `Supply Limit Module`: Restricts minting tokens beyond a specified limit.
  - Introduced `Time Transfers Limits`: Prevents holders from transferring tokens beyond a set limit within a specified timeframe.
  - Introduced `Max Balance Module`: Ensures an individual holder doesn't exceed a certain percentage of the total supply.
  - Added two exchange-specific modules:
    - `Time Exchange Limits`: Limits token transfers on trusted exchanges within a set timeframe.
    - `Monthly Exchange Limits`: Restricts the amount of tokens that can be transferred on trusted exchanges each month.
  - Introduced `Transfer Fees` : Collects fees from transfers (issuers determine fee rates).

- **IModule Enhancement**:
  - Added a new function: `function name() external pure returns (string memory _name);`. This mandates all compliance modules to declare a constant variable, e.g., `function name() public pure returns (string memory _name) { return "CountryRestrictModule"; }`.
  - New function `isPlugAndPlay`: Added to the `IModule` interface. This function, `function isPlugAndPlay() external pure returns (bool)`, indicates whether a compliance module can be bound without presetting. It is now mandatory for all compliance modules to declare this function.
  - New function `canComplianceBind`: Also added to the `IModule` interface. Compliance modules must implement `function canComplianceBind(address _compliance) external view returns (bool)`, which checks if presetting is required before binding a compliance module.

- **TREXFactory Enhancements**:
  - New function `setIdFactory`: Sets the Identity Factory responsible for deploying token ONCHAINIDs.
  - New function `getIdFactory`: Retrieves the address of the associated Identity Factory.

- **TREXGateway Contract**:
  - Deployed as a central interface for the TREX ecosystem, facilitating various crucial operations:
    - **Factory Management**: Manages the Factory contract address, enabling updates and ownership transfers.
    - **Public Deployment Control**: Toggles the ability for public entities to deploy TREX contracts, enhancing security and flexibility.
    - **Fee Management**: Sets and adjusts deployment fee details, including amount, token type, and collector address, and enables or disables fee requirements.
    - **Deployer Management**: Adds or removes approved deployers and applies fee discounts, including batch operations for efficiency. Ensures streamlined deployment processes for TREX contracts.
    - **Suite Deployment**: Directly deploys TREX suites of contracts using provided token and claim details, with support for batch deployments. Incorporates fee collection and deployment status checks for each deployment, emphasizing security and compliance.
    - **Status and Fee Queries**: Provides functions to retrieve current public deployment status, Factory contract address, deployment fee details, and deployment fee status.
    - **Fee Calculation**: Dynamically calculates deployment fees for deployers, considering applicable discounts.

- **DvATransferManager Contract**:
  - Introduced the `DvATransferManager` contract to streamline the process of internal fund transfers needing multi-party intermediate approvals.
    - Token owners define the transfer authorization criteria, including recipient approval, agent approval, and potential additional approvers.
    - Investors submit transfer requests.
    - Approvers are empowered to either sanction or reject these requests.
    - Transfers are executed only upon receiving unanimous approval from all designated approvers.

### Updates

#### Smart Contract Enhancements
- **TREXFactory**:
  - Modified the `deployTREXSuite` function to now auto-deploy a Token ONCHAINID if it's not already available (i.e., if the onchainid address in _tokenDetails is the zero address).

- **ModularCompliance**:
  - Updated the `addModule` function to invoke the new `isPlugAndPlay` and `canComplianceBind` functions, ensuring compatibility checks before binding any compliance module.

#### Code Quality Improvements
- Enhanced the GitHub Actions workflow by adding TypeScript linting (`lint:ts`) for test files, ensuring higher code quality and adherence to coding standards.
- Executed a comprehensive linting pass on all test files, addressing and resolving any linting issues. This ensures a consistent code style and improved readability across the test suite.
- Updated the `push_checking.yml` GitHub Actions workflow to include automatic TypeScript linting checks on pull requests. This addition enforces coding standards and helps maintain high-quality code submissions from all contributors.

## [4.0.1]

### Update

- Compliance module view methods no longer require the modifier `onlyComplianceBound`.

### Added

- script for flattening contracts with hardhat 

## [4.0.0]

Version 4.0.0 of TREX has been successfully audited by Hacken [more details here](https://tokeny.com/hacken-grants-tokenization-protocol-erc3643-a-10-10-security-audit-score/)

### Breaking changes
 
- Token Interface :
  - transferOwnershipOnTokenContract() function was removed and cannot be called anymore, call transferOwnership() instead, the function was a duplicate of transferOwnership() and was removed to simplify the interface and increase coherence.
  - addAgentOnTokenContract() function was removed and cannot be called anymore, call addAgent() instead, the function was a duplicate of addAgent() and was removed to simplify the interface and increase coherence.
  - removeAgentOnTokenContract()  function was removed and cannot be called anymore, call removeAgent() instead, the function was a duplicate of removeAgent() and was removed to simplify the interface and increase coherence.
- Identity Registry Interface :
  - transferOwnershipOnIdentityRegistryContract() function was removed and cannot be called anymore, call transferOwnership() instead, the function was a duplicate of transferOwnership() and was removed to simplify the interface and increase coherence.
  - addAgentOnIdentityRegistryContract() function was removed and cannot be called anymore, call addAgent() instead, the function was a duplicate of addAgent() and was removed to simplify the interface and increase coherence.
  - removeAgentOnIdentityRegistryContract()  function was removed and cannot be called anymore, call removeAgent() instead, the function was a duplicate of removeAgent() and was removed to simplify the interface and increase coherence.
- Identity Registry Storage Interface :
  - transferOwnershipOnIdentityRegistryStorage() function was removed and cannot be called anymore, call transferOwnership() instead, the function was a duplicate of transferOwnership() and was removed to simplify the interface and increase coherence.
- Trusted Issuers Registry Interface : 
  - transferOwnershipOnIssuersRegistryContract() function was removed and cannot be called anymore, call transferOwnership() instead, the function was a duplicate of transferOwnership() and was removed to simplify the interface and increase coherence.
- Claim Topics Registry Interface : 
  - transferOwnershipOnClaimTopicsRegistryContract() function was removed and cannot be called anymore, call transferOwnership() instead, the function was a duplicate of transferOwnership() and was removed to simplify the interface and increase coherence.
- Compliance Interface :
  - Compliance contract becomes Modular Compliance, the features used by legacy compliance contracts have to be translated under the form of modules. 
  - TokenAgentAdded event was removed from the interface, as there is no more need to add the Token agent list on the compliance contract, the new compliance, in v4, is capable to fetch directly the list of Token agents from the Token smart contract, without any need to store that list in its own memory. 
  - TokenAgentRemoved event was removed from the interface, for the same reason as TokenAgentAdded.
  - transferOwnershipOnComplianceContract() function was removed and cannot be called anymore, call transferOwnership() instead, the function was a duplicate of transferOwnership() and was removed to simplify the interface and increase coherence.
  - addTokenAgent()  function was removed and cannot be called anymore, the new compliance, in v4, is capable of fetching directly the list of Token agents from the Token smart contract, without any need to store that list in its own memory.
  - removeTokenAgent() function was removed and cannot be called anymore, the new compliance, in v4, is capable of fetching directly the list of Token agents from the Token smart contract, without any need to store that list in its own memory.
  - isTokenBound() function was removed from the interface, as there is only one token bound to a compliance contract, the existence of a function such as isTokenBound() was not necessary, the preferred option was to provide a getter, getTokenBound(), for the token address bound to the compliance instead. 
  - tokenBound is no longer a public variable and has to be accessed by its getter, getTokenBound()
  - 

### Update
- TREXImplementationAuthority has been modified to allow token issuers to change the ImplementationAuthority to 
  manage it by themselves, the interfaces and implementation of the contract changed, but the functions used by the 
  proxies to fetch the implementation contracts addresses remain the same. 
- The change of TREXImplementationAuthority has to follow rules to ensure safety of the migration, these rules are 
  enforced by smart contracts directly onchain. Tokeny's IA contract is the reference contract, other IA contracts 
  are considered as auxiliary contracts and can only update implementations to the versions of implementation 
  contracts listed on the reference IA by Tokeny, this is done to ensure security of the deployed tokens and prevent 
  any malicious use of the upgradeability functions. 
- a factory contract has been added, to deploy new TREXImplementationAuthority smart contracts, only the IA 
  contracts deployed by that factory or the reference IA are allowed to be used by TREX contracts, it is not 
  possible to come with your own implementation of the TREXImplementationAuthority contract and use it for contracts 
  already deployed by the TREX factory. 
- TREX Factory Contract has been added to the repository, this contract allows to deploy and set TREX tokens in 1 single transaction (deploys all contracts, initialize them and complete settings of contracts) 
- Trusted Issuers Registry Storage now maintains a mapping of truster issuers addresses allowed for a given claim topic.
  - This means adding/removing/updating a trusted issuer now cost more gas (especially removing and updating when removing topics).
- Trusted Issuers Registry now implements a `getTrustedIssuersForClaimTopic(uint256 claimTopic)` method to query trusted issuers allowed for a given claim topic.
- Identity Registry `isVerified` method now takes advantage of the new `getTrustedIssuersForClaimTopic`.
  - Verifying an identity should now cost less gas, as the registry now only attempts to fetch claims that would be allowed.
  - Identity can therefore no longer be blocked because it contains too many claims of a given topic.
- update solhint and adapt all contracts to the standards 
- Modular Compliance, new functions and events :
  - ModuleAdded event was added to the interface, as the compliance contract becomes modular, this event is used to track the list of Modules added to a Modular compliance contract. 
  - ModuleRemoved event was added to the interface, as the compliance contract becomes modular, this event is used to track the list of Modules removed from a Modular compliance contract.
  - ModuleInteraction event was added to the interface, this event is used to track all interactions done with bound modules and is emitted by the callModuleFunction() function.
  - getTokenBound() function was added to the interface, to help standardize the contract, the previously public variable tokenBound was set as private and this getter was added to retrieve the bound token address. 
  - addModule() function was added to the interface, as part of the modularization of the compliance contract. This function allows you to add/bind a new module to the compliance. 
  - removeModule() function was added to the interface, as part of the modularization of the compliance contract. This function allows you to remove/unbind a module previously added to the compliance. 
  - callModuleFunction() function was added to the interface, as part of the modularization of the compliance contract. This function allows you to interact with any bound module.
  - getModules() function was added to the interface, as part of the modularization of the compliance contract. This function allows you to fetch the list of Modules currently bound to the Modular Compliance Contract
  - isModuleBound() function was added to the interface, as part of the modularization of the compliance contract. This function allows you to check if a module is bound or not to the Compliance Contract. 
- updated licenses from 2021 to 2022 
- All contracts proxification 
- Lint all contracts following best practices for smart contract development, update of solhint file to automate checks regarding this 
- Complete NatSpec for all functions and events 

### Fix
- Update storage slot for ImplementationAuthority address on proxy contract to avoid storage collision 

## [3.5.1]

### Update 
- updated licenses from 2019 to 2021

### Fix 
- fix bug on the try/catch of `isVerified` function to return false if the verification of the claim returns an 
  error on the last claim checked on the ONCHAINID


## [3.5.0]

### Update
- Updated solidity to version 0.8.0
- Update comments in contracts code
- Update ONCHAINID imports with the proxified version (version 1.4.0)
- Update all dependencies to the latest stable version



### Added
- **DVDTransferManager** contract
- Tests for DVDTransferManager functions (100% test coverage)
- **callComplianceFunction** on OwnerManager to interact with any custom compliance function
- complianceManager role on OwnerManager
- exports for all contracts to be used in SDK
- flat contract for DVDTransferManager
- ONCHAINID proxified contract deployer for tests


### Fix

- flat contracts script : fix typo in token flattener command

### Changed

- Release & pre release flows (yarn -> npm)
- removed useless lines on `removeClaimTopics` function
- add try/catch in `isVerified` function to avoid errors with incompatible claims
- removed useless lines on `removeTrustedIssuer` function
- changed required key for roles on AgentManager contract (MANAGEMENT key -> EXECUTION key)
- changed required key for roles on OwnerManager contract (MANAGEMENT key -> EXECUTION key)
- import interfaces from openzeppelin instead of local copy
- contract name : **Storage** -> **TokenStorage**