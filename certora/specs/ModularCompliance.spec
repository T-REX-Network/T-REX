/*
 * Certora CVL spec for ModularCompliance (verified through ModularComplianceHarness).
 *
 * Properties:
 *   - the bound-module set is always capped at 25 (MC-1);
 *   - the transfer/mint/burn notification hooks are callable only by the bound token (MC-2);
 *   - the `restricted` administration surface requires AccessManager authorisation (MC-3, AV-1);
 *   - token (un)binding follows the owner / token-self-bind policy (MC-4).
 *
 * Module callbacks (IModule.*) and the AccessManager (`hasRole`, `canCall`) are summarised; the module set
 * itself is real state inside the EnumerableSet. `moduleTypes` is left NONDET, so a module may land in any
 * of the three type lists and no dispatch point is skipped: these rules are about access control, not
 * about type routing, which the Foundry dispatch suite covers.
 *
 * Run:  certoraRun certora/confs/ModularCompliance.conf
 */

using ModularComplianceHarness as mc;

ghost mapping(address => bool) canCallReturn;
ghost mapping(address => bool) isOwnerReturn;

function canCallGhost(address caller) returns (bool, uint32) {
    return (canCallReturn[caller], 0);
}
function hasRoleGhost(address account) returns (bool, uint32) {
    return (isOwnerReturn[account], 0);
}

methods {
    function getTokenBound()        external returns (address) envfree;
    function isModuleBound(address) external returns (bool)    envfree;
    function isTokenBound(address)  external returns (bool)    envfree;
    function moduleCount()          external returns (uint256) envfree;

    // ----- IModule callbacks: opaque -----
    function _.checkTransfer(IModule.TransferContext)       external => ALWAYS(max_uint256);
    function _.afterTransfer(IModule.TransferContext)        external => NONDET;
    function _.checkSpender(IModule.TransferContext)         external => ALWAYS(true);
    // what a module names is opaque here: binding files it under the types it returns
    function _.moduleTypes()                                 external => NONDET;
    function _.bindCompliance(address)                       external => NONDET;
    function _.unbindCompliance(address)                     external => NONDET;
    function _.isPlugAndPlay()                               external => ALWAYS(true);
    function _.canComplianceBind(address)                    external => ALWAYS(true);

    // ----- AccessManager -----
    function _.canCall(address caller, address, bytes4)      external => canCallGhost(caller) expect (bool, uint32);
    function _.hasRole(uint64, address account)              external => hasRoleGhost(account) expect (bool, uint32);
}

/* MC-1: the module set never exceeds the hard cap of 25. */
invariant moduleSetBounded()
    moduleCount() <= 25
    { preserved { require moduleCount() <= 25; } }

/* MC-2: only the bound token may drive the compliance notification hooks. */
rule onlyBoundedTokenNotifiesTransfer(env e, address from, address to, uint256 value) {
    require e.msg.sender != getTokenBound();
    transferred@withrevert(e, from, to, value);
    assert lastReverted, "non-bound caller drove transferred()";
}
rule onlyBoundedTokenNotifiesCreated(env e, address to, uint256 value) {
    require e.msg.sender != getTokenBound();
    created@withrevert(e, to, value);
    assert lastReverted, "non-bound caller drove created()";
}
rule onlyBoundedTokenNotifiesDestroyed(env e, address from, uint256 value) {
    require e.msg.sender != getTokenBound();
    destroyed@withrevert(e, from, value);
    assert lastReverted, "non-bound caller drove destroyed()";
}
rule onlyBoundedTokenNotifiesAgentTransfer(env e, address from, address to, uint256 value, uint8 kind) {
    require e.msg.sender != getTokenBound();
    agentTransferred@withrevert(e, from, to, value, kind);
    assert lastReverted, "non-bound caller drove agentTransferred()";
}

/* MC-3 (AV-1): the restricted admin surface requires AccessManager authorisation. */
rule restrictedAdminRequiresAuthorisation(method f, env e, calldataarg args)
    filtered { f -> isRestricted(f) }
{
    require !canCallReturn[e.msg.sender];
    f@withrevert(e, args);
    assert lastReverted, "restricted MC method ran without authorisation";
}

definition isRestricted(method f) returns bool =
       f.selector == sig:removeModule(address).selector
    || f.selector == sig:forceRemoveModule(address).selector
    || f.selector == sig:addAndSetModule(address,bytes[]).selector
    || f.selector == sig:addModule(address).selector
    || f.selector == sig:callModuleFunction(bytes,address).selector
    || f.selector == sig:resyncModuleTypes(address).selector
    || f.selector == sig:setValidityWindows(uint64,uint64).selector
    || f.selector == sig:setWaitingTime(bytes32,uint64).selector
    || f.selector == sig:setMeasuredTimes(bytes32,ITickets.MeasuredTimes).selector
    || f.selector == sig:setNewTicketsPaused(bytes32,bool).selector
    || f.selector == sig:setAskLimits(ITickets.AskLimits).selector
    || f.selector == sig:setAskLimitOf(address,uint32).selector
    || f.selector == sig:setTicketLimits(bytes32,uint256,uint256).selector
    || f.selector == sig:blockAwayChain(bytes32).selector
    || f.selector == sig:unblockAwayChain(bytes32).selector
    || f.selector == sig:refuseWaitingReceipt(bytes32).selector
    || f.selector == sig:bringHome(bytes,uint256,address,bytes32).selector
    || f.selector == sig:closeByHand(bytes32,bytes,ITickets.AwayChainReading).selector;

/* MC-4: bindToken is restricted to the owner, or a self-binding token while the slot is empty. */
rule bindTokenAccessControl(env e, address newToken) {
    address boundBefore = getTokenBound();
    require !isOwnerReturn[e.msg.sender];                  // caller is not the owner
    require !(boundBefore == 0 && e.msg.sender == newToken); // nor the self-bind-while-empty case
    bindToken@withrevert(e, newToken);
    assert lastReverted, "unauthorised bindToken succeeded";
}
