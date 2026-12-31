# The ERC-3643 bases and OpenZeppelin

`Token` inherits OpenZeppelin's `ERC3643Upgradeable` (v5.8.0-rc.0), and every contract uses
OpenZeppelin's ERC-3643 interfaces from `@openzeppelin/contracts/interfaces/IERC3643.sol`. The local
`contracts/ERC-3643/` folder is gone. OpenZeppelin ships no base for the other five contracts, so they
stay in the T-REX layer. This file records what the swap changed and what is still ours.

## The layering in one paragraph

Each standard contract has one abstract base implementing exactly its ERC-3643 interface over its own
ERC-7201 namespace. The token base is OpenZeppelin's. The other five are ours:
`contracts/registry/base/` holds the identity registry, identity registry storage, trusted issuers
registry and claim topics registry bases, and `contracts/compliance/base/` the compliance base. Their
errors live in `contracts/libraries/ERC3643ErrorsLib.sol`. The T-REX contracts inherit the bases and add
everything T-REX-specific through internal virtual hooks.

Four exceptions to "extensions never change a standard function's semantics":

- `TREXRegistry` reverts the inherited `setClaimTopicsRegistry` and `setTrustedIssuersRegistry` with
  `Deprecated`, because it is its own topics and issuers registry and there is nothing for either setter to
  point at.
- `TREXRegistry` reverts `setIdentityRegistryStorage` with `Deprecated` as well: the storage is fixed at
  `init`, because another storage would not hold the wallets bound in this one.
- `getClaimTopics()` returns the default topics only. An identity type can have its own topics
  (`addClaimTopicForIdentityType`), which replace the defaults for that type, so an integrator must not read
  `getClaimTopics()` as what every investor needs. A type left with no topic of its own follows the defaults
  again.
- Identity bindings are sticky, see below.

One departure from the ERC-3643 text is in the OpenZeppelin base itself: a mint asks the compliance
(`canTransfer` with a zero sender), while the standard says a mint bypasses it.

## What the token keeps from T-REX

`Token` overrides the OpenZeppelin base where T-REX behaviour differs. Each override is a deliberate
T-REX policy, not a gap upstream.

| Behaviour | OpenZeppelin base | T-REX `Token` |
|---|---|---|
| Admin check | `_checkAdmin()` with no selector | Checks the caller's role for the called function; a batch is checked against its single-item function |
| Forced transfer and recovery while paused | Allowed | Revert with `EnforcedPause` |
| Reentrancy | No guard | `nonReentrant` on every transfer, mint, burn, forced transfer and recovery |
| Freeze above the free balance | Clamped silently | Reverts with `ERC20InsufficientBalance` |
| Unfreeze above the frozen amount | Panics on underflow | Reverts with `AmountAboveFrozenTokens` |
| Recovery | Checks the lost wallet's identity, then moves | `TokenRecoveryLib` policy: registers the new wallet before moving tokens, so compliance sees both ends resolve to the same identity (#70) |
| Setting compliance | Writes the address | Prepares and binds the compliance in the same call |
| Forced transfer and recovery: compliance | Calls `transferred` | Calls `agentTransferred(from, to, amount, kind)` with `FORCED_TRANSFER` or `RECOVERY`, so a module can leave an agent's move out of what the investor did |
| Forced transfer: event | `Transfer` only | Also emits `ForcedTransfer(agent)` |
| Recovery: new wallet's country | Copies `investorCountry(lost)` | Registers the new wallet with country 0, because T-REX stores none |
| Recovery: lost wallet | Always deleted | Deleted only when it is registered in this registry's own storage |
| Recovery: address freeze | Moved to the new wallet, the lost one is unfrozen | The lost wallet is always left frozen, since one bound only through the IdentityFactory stays verified; the new wallet is frozen only if the lost one already was |
| Recovery of an empty wallet | Allowed | Reverts with `NoTokenToRecover` |

## Behaviour that changed with the swap

These now come from the OpenZeppelin base. Every one is a revert that already happened before, with a
different error, an extra event, or a different ERC-165 answer.

| Path | Before | After |
|---|---|---|
| Transfer, mint, forced transfer or recovery to an unverified wallet | `UnverifiedIdentity()` | `ERC3643UnverifiedRecipient(to)` |
| Transfer from or to a frozen wallet, move out or cross-chain ask from a frozen home wallet | `FrozenWallet(account)` | `ERC3643FrozenWallet(account)`; the recipient is checked first |
| Forced transfer from the zero address | Reverted with `ERC20InsufficientBalance` when the amount was above 0 | `ERC20InvalidSender(address(0))` for any amount |
| Forced transfer to the zero address | `UnverifiedIdentity()` | `ERC3643UnverifiedRecipient(address(0))`, from the registry check that runs first; `ERC20InvalidReceiver(address(0))` only with a registry that verifies the zero address |
| Transfer above the free balance, within the balance | `ERC20InsufficientBalance(from, free, value)` | `ERC3643InsufficientUnfrozenBalance(from, value, free)` |
| Transfer above the whole balance | `ERC20InsufficientBalance(from, free, value)` | `ERC20InsufficientBalance(from, balance, value)` |
| Compliance refuses a transfer or mint | `ComplianceNotFollowed()` | `ERC3643ComplianceViolation(from, to, value)` |
| Token batch with arrays of different lengths | `ArrayLengthMismatch()` | `ERC3643InvalidArrayLength()` |
| `setIdentityRegistry(address(0))` / `setCompliance(address(0))` | `AuthorityMismatch()` | `ERC3643MissingIdentityRegistry()` / `ERC3643MissingCompliance()` |
| `init` | Emits `UpdatedTokenInformation` | Also emits `IdentityRegistryAdded` |
| `Token.supportsInterface` for `IERC3643` | `0xb97d944c` | `0xe5eacef7`, OpenZeppelin's interface; the old ID now answers false |
| `IdentityRegistryStorage.supportsInterface` for `IERC3643IdentityRegistryStorage` | `0x9fba9d68` | `0x57defe0d`; the linked-registry views moved to `IIdentityRegistryStorage`, which is advertised too |

The registry and compliance errors are unchanged, because those bases are still ours.

## Toolchain

OpenZeppelin 5.8 needs solc 0.8.31 and EVM `osaka`: `Math` uses the `CLZ` opcode. Every target chain
must support Osaka before deployment. Solc 0.8.31 deprecates comparing contract-typed values; the code
compares addresses instead.

## Namespace status

A base's ERC-7201 slot is derived from its namespace string. Nothing is deployed to mainnet, so moving a
namespace means redeploying, not migrating.

| Contract | Namespace | Status |
|---|---|---|
| `ERC3643Upgradeable` (OpenZeppelin) | `openzeppelin.storage.ERC3643` | Upstream. Same namespace and field order as the local base it replaces, which adopted them in #237. |
| `ERC3643IdentityRegistry` | `openzeppelin.storage.ERC3643IdentityRegistry` | Ours. OpenZeppelin's namespace and field order from openzeppelin-community-contracts#305 (open), adopted in #237. |
| `ERC3643IdentityRegistryStorage` | `openzeppelin.storage.ERC3643IdentityRegistryStorage` | Ours. OpenZeppelin's namespace and field order from #305, adopted in #237. |
| `ERC3643TrustedIssuersRegistry` | `openzeppelin.storage.ERC3643TrustedIssuersRegistry` | Ours. OpenZeppelin's namespace and field order from #305, adopted in #237. |
| `ERC3643ClaimTopicsRegistry` | `openzeppelin.storage.ERC3643ClaimTopicsRegistry` | Ours. OpenZeppelin's namespace and field order from #305, adopted in #237. |
| `ERC3643Compliance` | `erc3643.storage.Compliance` | Ours. No upstream counterpart, so it keeps its namespace. |

Extension namespaces are T-REX's own and did not move.

### Migration the split itself incurred

Every contract's layout changed when standard state moved into the bases, so every namespace string
changed with it. Reusing a namespace over a changed struct does not fail loudly: it relocates every field
after the one that moved, and the contract reads neighbouring data as if it were its own. The
`TREXRegistry` case was the dangerous one: `checksDisabled` would have been read from the low byte of the
old identity-storage address, silently disabling eligibility checks.

| Contract | Before | After |
|---|---|---|
| Token | `token.storage.main` | `openzeppelin.storage.ERC3643` for standard state (first `erc3643.storage.ERC3643Token`, renamed by #237), `erc3643.storage.TREXToken` for `decimals` and the away ledger; name and symbol live in the ERC-20 base |
| IdentityRegistryStorage | `ERC3643.storage.IdentityRegistryStorage` | `openzeppelin.storage.ERC3643IdentityRegistryStorage` (first `erc3643.storage.IdentityRegistryStorage`, renamed by #237) |
| TREXRegistry | `erc3643.storage.TREXRegistry` | `erc3643.storage.TREXEligibility` |
| ModularCompliance | `ERC3643.storage.ModularCompliance` | `erc3643.storage.TREXCompliance` |

Any proxy deployed from an earlier commit must be redeployed, not upgraded in place.

`test/standard/Namespaces.t.sol` pins the expected slot for every namespace, and
`test/unit/token/TokenStorageLocationUnitTests.t.sol`, `test/unit/registries/RegistryStorageLayout.t.sol`
and a layout test in `test/unit/compliance/ModularComplianceInitUnitTest.t.sol` read real storage with
`vm.load`. `test/standard/NamespaceFields.t.sol` writes each field of every namespaced struct at the real
slot and asserts where it lands, so a field removed, reordered, retyped or inserted fails.
`forge inspect <Contract> storage-layout` cannot do this: namespaced structs are not part of a contract's
storage layout.

### Mutable name and symbol

OpenZeppelin 5.8 gives `ERC20Upgradeable` internal `_setName` / `_setSymbol`, and the ERC-3643 base
overrides them to emit `UpdatedTokenInformation`. The hardcoded-slot copy of the ERC-20 struct is gone.
Changing the name still rotates the EIP-712 domain separator and invalidates outstanding ERC-2612 permit
signatures, which is why `Token._setName` carries that note.

### Typed getters (#54) are not provided

`compliance()` and `identityRegistry()` return the standard interfaces. The only casts to T-REX types are
internal (`Token.transferFrom` and `UtilityChecker`), so typed getters are deliberately skipped.

### Caps are T-REX's, not the standard's

`MAX_CLAIM_TOPICS`, `MAX_TRUSTED_ISSUERS` and `MAX_ISSUER_CLAIM_TOPICS` come from T-REX v4, not from
ERC-3643. The bases expose `_maxClaimTopics`, `_maxTrustedIssuers` and `_maxIssuerClaimTopics`,
defaulting to unlimited; `TREXRegistry` overrides them with the v4 values.

### Identity bindings are sticky (#117)

`IdentityRegistryStorage` follows the ONCHAINID IdentityFactory: a wallet is never moved to another
identity, and a revoked wallet is never bound again. This changes three standard functions. Integrators
that rebuild the registry from events, or fix a binding by deleting and registering again, must know it.

| Call | ERC-3643 | T-REX |
|---|---|---|
| `updateIdentity` / `modifyStoredIdentity` | Replaces the identity | Always reverts |
| `deleteIdentity` / `removeIdentityFromStorage` | Removes the wallet, emits `IdentityRemoved` / `IdentityUnstored` | Revokes it, emits `IdentityRevoked` from both contracts |
| `registerIdentity` / `addIdentityToStorage` | Any identity | Refuses a revoked wallet, or a wallet the factory links to another identity |

After `deleteIdentity`, `contains` and `identity` keep answering, `isVerified` is false, and
`localAccountStatus` is `Revoked`. A wrong binding is never corrected: register a new wallet of the right
identity, then recover or force transfer the tokens to it. The bases keep the standard behaviour; the
departure lives in the T-REX layer only.

## Upstream status

OpenZeppelin v5.8.0-rc.0 (2026-12-07) ships the token base and the interfaces. `IERC3643Identity` holds
only `keyHasPurpose` and `IERC3643ClaimIssuer` is an empty marker, so the registry casts to ONCHAINID's
`IIdentity` where it reads claims. The pin moves to the final 5.8.0 tag once it is released; rerun
`test/standard/*` and the full suite when it does.

The test suite under `test/standard/` runs the token tests against OpenZeppelin's base directly
(`TokenMock`), and the other five against our bases.

The four registries are proposed in openzeppelin-community-contracts#305 (open). Our registry bases use
its `openzeppelin.storage.<ContractName>` namespaces and match its structs field for field, so swapping
to them once #305 ships reads live state in place. Re-check the structs when #305 merges.
