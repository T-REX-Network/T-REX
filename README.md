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

- **[ONCHAINID](https://github.com/T-REX-Network/ONCHAINID)**: A smart contract deployed by a user to interact with the security token or any other application
  where an on-chain identity may be relevant. It stores keys and claims related to a specific identity.

- **Trusted Issuers Registry**: This contract houses the addresses of all trusted claim issuers associated with a specific token.

- **Claim Topics Registry**: This contract maintains a list of all trusted claim topics related to the security token.

- **Identity Registry**: This contract holds the identity contract addresses of all eligible users authorized to hold the token. It is responsible for claim verification.

- **Compliance Smart Contract**: This contract independently operates to check whether a transfer is in compliance with the established rules for the token.

- **Security Token Contract**: This contract interacts with the Identity Registry to check the eligibility status of investors, enabling token holding and transactions.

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
├── scripts/              # Repository checks, such as contract sizes
├── certora/              # Formal verification specs
├── mutation/             # Mutation testing setup
├── foundry.toml          # Foundry configuration
├── soldeer.lock          # Dependency lock file
└── docs/                 # Documentation files
```

### Using the npm package

`@t-rex-network/t-rex` ships the contract sources and the compiled artifacts in `out/`.

- **ABIs** in `out/` work as they are.
- **Bytecode** of a contract that uses external libraries, such as `Token` and `ModularCompliance`, has to be linked
  first: deploy the libraries listed under `linkReferences` in its artifact, then put their addresses in.
- **ONCHAINID's own contracts**, such as `IdentityFactory`, are not in the package: take them from ONCHAINID.
- **Sources** import OpenZeppelin Contracts and ONCHAINID, which the package does not install. Take the versions
  pinned in [foundry.toml](./foundry.toml), with [Soldeer](https://soldeer.xyz) or from git. ONCHAINID is pinned to a
  commit of [T-REX-Network/ONCHAINID](https://github.com/T-REX-Network/ONCHAINID); the npm package
  `@onchain-id/solidity` is an older, different version. Map the imports as [remappings.txt](./remappings.txt) does.

## Documentation

For a detailed understanding of the T-REX protocol, please refer to the [whitepaper](./docs/TREX-WhitePaper.pdf).
All functions of T-REX smart contracts are described in the [T-REX documentation](https://docs.t-rex.network)

## Contributing

We welcome contributions from the community. Please refer to the [CONTRIBUTING](./CONTRIBUTING.md) guide for more details.

## Security and audits

OpenZeppelin audited T-REX v5.0.0. The audit covers the code at the tag
[`audit-2026-09-28`](https://github.com/T-REX-Network/T-REX/tree/audit-2026-09-28); changes made after that tag are not
part of it. Read the [audit report](https://www.openzeppelin.com/news/trex-v5-audit).

Please report security vulnerabilities as described in [SECURITY.md](./SECURITY.md), never in a public issue.

## License

Copyright (C) 2026 Digital Asset Operational Services ISAC Ltd. ("T-REX Network").

This project is licensed under the GNU General Public License v3.0. See [LICENSE.md](./LICENSE.md) for the full license text and [NOTICE.md](./NOTICE.md) for copyright, provenance, and trademark information.

