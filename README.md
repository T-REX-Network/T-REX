# T-REX : Token for Regulated EXchanges

![GitHub](https://img.shields.io/github/license/T-REX-Network/T-REX?color=green)
![GitHub release (latest by date)](https://img.shields.io/github/v/release/T-REX-Network/T-REX)
![GitHub Workflow Status (branch)](https://img.shields.io/github/actions/workflow/status/T-REX-Network/T-REX/test.yml?branch=develop)
![GitHub repo size](https://img.shields.io/github/repo-size/T-REX-Network/T-REX)
![GitHub Release Date](https://img.shields.io/github/release-date/T-REX-Network/T-REX)

---

<br><br>

<p align="center">
  <a href="./docs/TREX-WhitePaper.pdf">
  <img src="./docs/img/T-REX.png" width="150" title="t-rex">
  </a>
</p>

## Overview

The T-REX (Token for Regulated EXchanges) protocol is a comprehensive suite of Solidity smart contracts,
implementing the [ERC-3643 standard](https://eips.ethereum.org/EIPS/eip-3643) and designed to enable the issuance, management, and transfer of security
tokens in
compliance with regulations. It ensures secure and compliant transactions for all parties involved in the token exchange.

## Key Components

The T-REX protocol consists of several key components:

- **[ONCHAINID](https://github.com/onchain-id/solidity)**: A smart contract deployed by a user to interact with the security token or any other application
  where an on-chain identity may be relevant. It stores keys and claims related to a specific identity.

- **Trusted Issuers Registry**: This contract houses the addresses of all trusted claim issuers associated with a specific token.

- **Claim Topics Registry**: This contract maintains a list of all trusted claim topics related to the security token.

- **Identity Registry**: This contract holds the identity contract addresses of all eligible users authorized to hold the token. It is responsible for claim verification.

- **Compliance Smart Contract**: This contract independently operates to check whether a transfer is in compliance with the established rules for the token.

- **Security Token Contract**: This contract interacts with the Identity Registry to check the eligibility status of investors, enabling token holding and transactions.

### Network singletons and upgrades

`TREXFactory`, `TREXImplementationAuthority` and `TrustedGatewayRegistry` are deployed once per network and shared
by every suite. Each one is deployed behind an ERC-1967 proxy that calls `initialize` in the same transaction, and
is upgraded through UUPS (`upgradeToAndCall`), gated by the AccessManager. The implementations lock their own
initializers. Their state lives in ERC-7201 namespaces (`erc3643.storage.TREXFactory`,
`erc3643.storage.TREXImplementationAuthority`, `erc3643.storage.TrustedGatewayRegistry`), so an upgrade keeps it.

Token and suite addresses derive from the factory's proxy address, and the implementation authority creates its
beacons while its proxy initializes, so they name the proxy as owner. An upgrade of either therefore moves no
suite address and keeps every beacon. Every address handed on (the authority and the gateway registry given to
the factory, the factory given roles on the AccessManager) is the proxy's, never the implementation's.

An upgrade changes what holders and issuers trust:

- **Implementation authority**: the code of every token, registry, compliance and suite access manager on the shared
  beacons, without the forward-only version rule `upgrade` enforces, and ownership of those beacons.
- **Gateway registry**: which gateways every token trusts, isolated suites included.
- **Factory**: what gets deployed at every suite address not used yet, and the use of the ASSET identity role the
  factory holds on the IdentityFactory.

`AccessManagerSetupLib` maps `upgradeToAndCall` on each of the three to VERSION_MANAGER, so an upgrade waits for that
role's execution delay, like publishing a version. Left unmapped it would resolve to `ADMIN_ROLE` and skip it.
Isolated suites own their beacons through their own AccessManager, so an upgrade of the implementation authority
does not reach their code.

Tokens, registries, compliance and access managers are already behind the implementation authority's beacons.

## Getting Started

1. Clone the repository: `git clone https://github.com/T-REX-Network/T-REX.git`
2. Install [Foundry](https://getfoundry.sh/) if you haven't already
3. Install dependencies: `forge soldeer install`
4. Compile the contracts: `forge build`
5. Run tests: `forge test`

## Development

This project uses **Foundry** for development and testing.

### Prerequisites

- **Foundry** - Install from [getfoundry.sh](https://getfoundry.sh/)

### Installation

```bash
# Install Foundry dependencies via Soldeer
forge soldeer install
```

### Build Commands

```bash
forge build              # Compile contracts
```

### Testing

```bash
forge test               # Run tests
forge test --gas-report  # Run tests with gas report
```

### Coverage

```bash
npm run coverage         # terminal summary
npm run coverage:report  # LCOV + HTML report, then opens it
```

`npm run coverage` prints a terminal summary with coverage percentages. Tests, dependencies,
scripts and vendored code are excluded from the report.

`npm run coverage:report` additionally writes an LCOV report to `coverage/lcov.info` for CI/CD
integration and an HTML report to `coverage/report/index.html` for interactive viewing.

**Note:** The HTML report needs `lcov` installed:

```bash
brew install lcov  # macOS
```

### Flatten Contracts

```bash
forge flatten <contract-path>  # Flatten a contract
```

### Project Structure

```
├── contracts/             # Solidity contracts
├── test/                 # Foundry tests (Solidity)
├── foundry.toml          # Foundry configuration
├── soldeer.lock          # Dependency lock file
└── docs/                 # Documentation files
```

## Documentation

For a detailed understanding of the T-REX protocol, please refer to the [whitepaper](./docs/TREX-WhitePaper.pdf).
All functions of T-REX smart contracts are described in the [T-REX documentation](https://docs.t-rex.network)

## Contributing

We welcome contributions from the community. Please refer to the [CONTRIBUTING](./CONTRIBUTING.md) guide for more details.

## Security and audits

T-REX v5 has been audited by OpenZeppelin. Read the [audit report](https://www.openzeppelin.com/news/trex-v5-audit).

Please report security vulnerabilities responsibly to security@t-rex.network rather than opening a public issue.

## License

Copyright (C) 2026 Digital Asset Operational Services ISAC Ltd. ("T-REX Network").

This project is licensed under the GNU General Public License v3.0. See [LICENSE.md](./LICENSE.md) for the full license text and [NOTICE.md](./NOTICE.md) for copyright, provenance, and trademark information.

