# 🪙 Decentralized Stablecoin (DSC)

![Smart Contract Development](https://img.shields.io/badge/Focus-Smart%20Contract%20Development-blue)
![Education](https://img.shields.io/badge/Learning-Cyfrin%20Updraft-orange)
![License](https://img.shields.io/badge/License-MIT%20License-yellow)

A decentralized, algorithmic, overcollateralized stablecoin system built with Solidity and Foundry. DSC is pegged 1:1 to USD and backed entirely by exogenous crypto collateral (WETH & WBTC) — no governance, no fees, fully on-chain.

---

## Table of Contents

- [Overview](#overview)
- [How It Works](#how-it-works)
- [Architecture](#architecture)
- [Getting Started](#getting-started)
- [Testing](#testing)
- [Invariants](#invariants)
- [License](#license)

---

## Overview

| Property | Value |
|---|---|
| Peg | 1 DSC = $1 USD |
| Collateral | Exogenous (WETH, WBTC) |
| Stability Mechanism | Algorithmic (overcollateralized) |
| Minimum Collateral Ratio | 200% |
| Framework | Foundry |

DSC is inspired by MakerDAO's DAI but is intentionally minimal — no governance token, no stability fees, and no admin keys.

---

## How It Works

1. **Deposit Collateral** — Users deposit WETH or WBTC as collateral into the `DSCEngine`.
2. **Mint DSC** — Users can mint up to 50% of their collateral's USD value in DSC (200% collateralization ratio enforced).
3. **Redeem Collateral** — Users burn DSC to unlock and withdraw their collateral.
4. **Liquidation** — If a user's Health Factor drops below 1 (collateral value falls too close to minted DSC value), anyone can liquidate them and receive a 10% liquidation bonus.

> Minting and withdrawals enforce a per-user collateralization threshold using the configured oracle prices. A market price decline can still make the protocol undercollateralized; this is not an unconditional system-wide guarantee.

---

## Architecture

```
src/
├── DecentralizedStableCoin.sol   # ERC20 DSC token (mintable/burnable by DSCEngine only)
└── DSCEngine.sol                 # Core logic: collateral, minting, liquidation, health factor

test/
├── unit/
│   └── DSCEngineTest.t.sol       # Unit tests
└── fuzz/
    ├── Invariants.t.sol          # Invariant test suite
    └── Handler.t.sol             # Fuzzing handler (bounds + actor tracking)
```

### Key Contracts

**`DecentralizedStableCoin.sol`**
- ERC20 token with `mint` and `burn` restricted to the `DSCEngine` owner.

**`DSCEngine.sol`**
- Accepts WETH and WBTC as collateral via Chainlink price feeds.
- Enforces a 200% collateralization ratio at all times.
- Exposes `depositCollateral`, `mintDsc`, `redeemCollateral`, `burnDsc`, and `liquidate`.
- Health Factor calculation determines liquidation eligibility.

---

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- [Git](https://git-scm.com/)

### Installation

```bash
git clone https://github.com/adonis297-crypto/foundry-defi-stablecoin-f23
cd foundry-defi-stablecoin-f23
forge install
```

### Build

```bash
forge build
```

### Deploy (local Anvil)

```bash
anvil
forge script script/DeployDSC.s.sol --rpc-url http://localhost:8545 --broadcast
```

---

## Testing

### Run all tests

```bash
forge test
```

### Run unit tests only

```bash
forge test --match-path test/unit/**
```

### Run invariant tests

```bash
forge test --match-path test/fuzz/Invariants.t.sol -vv
```

### Run with verbosity

```bash
forge test -vvvv
```

---

## Invariants

Foundry's stateful fuzzing checks the following properties under fixed mock prices and supported handler actions:

- Aggregate collateral value covers DSC supply under the test's fixed prices.
- DSC total supply equals the sum of tracked borrower debt.
- Engine collateral balances equal the sum of collateral credited to tracked users.
- Tracked borrowers remain above the minimum health factor after successful handler actions.
- Selected read-only getters remain callable.

These checks do not simulate market price changes, oracle outages, non-standard collateral behavior, or adversarial token contracts. They are regression properties, not a security proof or audit. See [SECURITY_REVIEW.md](SECURITY_REVIEW.md) for assumptions and known limitations. The `Handler` contract:

- Bounds all inputs to valid ranges to avoid meaningless reverts.
- Tracks addresses that have deposited collateral so `mintDsc` always operates on a valid actor.
- Calls collateral deposit, mint, burn, and health-preserving redemption actions across randomized actors and amounts.

---

## Acknowledgements

Built following the [Cyfrin Updraft](https://updraft.cyfrin.io/) Foundry DeFi course by Patrick Collins.

---

## License

[MIT](LICENSE)
