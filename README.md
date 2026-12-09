# 🪙 Decentralized Stablecoin (DSC)

![Smart Contract Development](https://img.shields.io/badge/Focus-Smart%20Contract%20Development-blue)
![Education](https://img.shields.io/badge/Learning-Cyfrin%20Updraft-orange)
![License](https://img.shields.io/badge/License-MIT%20License-yellow)
![Framework](https://img.shields.io/badge/Framework-Foundry-black)

A decentralized, overcollateralized stablecoin system built with Solidity and Foundry. DSC targets a 1:1 USD peg and is backed by exogenous WETH and WBTC collateral. The protocol has no governance token or protocol fees: minting, redemption, account health, and liquidation are enforced by the contracts and Chainlink-compatible price feeds.

> **Educational project:** This repository demonstrates stablecoin accounting, oracle validation, health-factor enforcement, and liquidations. It is not production-ready financial infrastructure.

---

## Table of Contents

- [Overview](#overview)
- [How It Works](#how-it-works)
- [Architecture](#architecture)
- [Contract Flow](#contract-flow)
- [Getting Started](#getting-started)
- [Testing](#testing)
- [Makefile Commands](#makefile-commands)
- [Invariants](#invariants)
- [Security Notes](#security-notes)
- [License](#license)

---

## Overview

| Property | Value |
|---|---|
| Peg | 1 DSC = $1 USD |
| Collateral | Exogenous (WETH, WBTC) |
| Stability Mechanism | Algorithmic (overcollateralized) |
| Liquidation Threshold | 50% of collateral USD value |
| Minimum Health Factor | 1.00 |
| Liquidation Bonus | 10% |
| Oracle Timeout | 3 hours |
| Framework | Foundry |

DSC is inspired by MakerDAO's DAI but is intentionally minimal — no governance token, no stability fees, and no admin keys.

The protocol's on-chain accounting is intentionally simple:

- **Debt** is tracked by `DSCEngine` in units of DSC.
- **Collateral** is tracked separately for each user and allowed token.
- **Health Factor** is `(collateral USD value * 50%) / DSC debt`, expressed with 18 decimals.
- **Minting and redemption** revert if the resulting position would have a Health Factor below `1e18`.
- **Liquidations** are available only below the minimum Health Factor and remain restricted by the user's deposited collateral.

---

## How It Works

1. **Configure** — `DeployDSC` deploys the DSC token and `DSCEngine`, then registers allowed collateral tokens and Chainlink price feeds.
2. **Deposit Collateral** — A user transfers WETH or WBTC into `DSCEngine` and receives protocol credit for that amount.
3. **Mint DSC** — The engine increases the user's debt, checks their Health Factor, and asks the DSC contract to mint the requested amount.
4. **Redeem or Burn** — Users can redeem collateral, burn DSC, or combine both operations while maintaining a healthy position.
5. **Liquidate** — If a user's Health Factor drops below `1`, another account can repay DSC debt and receive the user's collateral plus the 10% liquidation bonus.

> Minting and withdrawals enforce a per-user collateralization threshold using the configured oracle prices. A market price decline can still make the protocol undercollateralized; this is not an unconditional system-wide guarantee.

---

## Architecture

```
src/
├── DecentralizedStableCoin.sol   # ERC20 DSC token with owner-restricted mint/burn operations
├── DSCEngine.sol                 # Collateral, account debt, Health Factor, redemption, and liquidation logic
└── libraries/
    └── OracleLib.sol             # Chainlink round and price staleness validation

test/
├── unit/
│   ├── DSCEngineTest.t.sol       # DSCEngine behavior and getter tests
│   ├── DecentralizedStableCoinTest.t.sol
│   └── OracleLibTest.t.sol
└── fuzz/
    ├── Invariants.t.sol          # Invariant test suite
    └── Handler.t.sol             # Fuzzing handler (bounds + actor tracking)

script/
├── DeployDSC.s.sol               # Deployment and contract ownership setup
└── HelperConfig.s.sol            # Network-specific collateral and price-feed configuration
```

### Key Contracts

**`DecentralizedStableCoin.sol`**
- ERC20 token with `mint` and `burn` restricted to the contract owner, which is the deployed `DSCEngine`.

**`DSCEngine.sol`**
- Accepts WETH and WBTC as collateral through configured Chainlink price feeds.
- Enforces the liquidation threshold before minting or redeeming.
- Exposes `depositCollateral`, `mintDsc`, `redeemCollateral`, `burnDsc`, and `liquidate`.
- Health Factor calculation determines liquidation eligibility.

**`OracleLib.sol`**
- Rejects missing round answers, stale prices older than three hours, future timestamps, and zero or negative answers.

---

## Contract Flow

### Deposit and mint

1. Approve WETH or WBTC for `DSCEngine`.
2. Call `depositCollateral(token, amount)` or `depositCollateralAndMintDsc(token, collateralAmount, dscAmount)`.
3. The engine credits collateral and, for a combined transaction, increases DSC debt.
4. The resulting Health Factor must remain at or above `1e18`.

### Burn and redeem

1. Approve the engine to spend DSC.
2. Call `burnDsc(amount)`, `redeemCollateral(token, amount)`, or `redeemCollateralForDsc(token, collateralAmount, dscAmount)`.
3. The engine returns collateral only if the user's resulting Health Factor remains healthy.

### Liquidate

1. Find a position with Health Factor below `1e18`.
2. Approve DSC and call `liquidate(collateralToken, user, debtToCover)`.
3. The engine burns the liquidator's DSC against the user's debt and transfers collateral equal to the covered debt plus a 10% bonus.
4. Repayment is rejected if it exceeds the user's debt or if the requested collateral is unavailable.

---

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- [Git](https://git-scm.com/)

### Installation

```bash
git clone https://github.com/stash21x-crypto/foundry-defi-stablecoin-f23.git
cd foundry-defi-stablecoin-f23
forge install
```

### Build

```bash
make build
```

### Deploy (local Anvil)

```bash
make anvil
```

In a second terminal:

```bash
make deploy-local
```

The local deployment is managed by `HelperConfig`: it creates mock WETH, WBTC, and Chainlink-style feeds when the active chain is Anvil.

### Deploy to a configured network

Set `RPC_URL` and `PRIVATE_KEY` for the target network, then run:

```bash
make deploy RPC_URL="$RPC_URL"
```

The Sepolia configuration reads `PRIVATE_KEY` from the environment. Never commit private keys or `.env` secrets.

---

## Testing

### Run all tests

```bash
make test
```

### Run unit tests only

```bash
make unit
```

### Run invariant tests

```bash
make fuzz
```

### Run with verbosity

```bash
forge test -vvvv
```

The fuzz suite uses 128 invariant runs and 128 calls per run by default, as configured in `foundry.toml`.

---

## Makefile Commands

| Command | Purpose |
|---|---|
| `make help` | Display all available commands |
| `make build` | Compile contracts |
| `make test` | Run the complete Foundry suite |
| `make unit` | Run unit tests |
| `make fuzz` | Run fuzz and invariant tests |
| `make fmt` | Format Solidity files |
| `make check` | Check formatting and run tests |
| `make clean` | Remove Foundry build artifacts |
| `make anvil` | Start a local Anvil node |
| `make deploy-local` | Deploy to Anvil |
| `make deploy RPC_URL=<url>` | Broadcast a deployment to a configured RPC |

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

## Security Notes

- DSC is minted only through `DSCEngine`; the engine owns and controls the DSC ERC20 contract.
- User positions remain collateralized at the 50% liquidation threshold enforced by Health Factor calculations.
- Oracle reads reject stale, missing, future-dated, zero, and negative price data.
- Fixed mock prices provide deterministic testing but do not represent live market behavior.
- Stateful fuzzing is not a substitute for independent audits, formal verification, or adversarial review.

Review [SECURITY_REVIEW.md](SECURITY_REVIEW.md) for assumptions, scope, and known limitations.

---

## Acknowledgements

Built following the [Cyfrin Updraft](https://updraft.cyfrin.io/) Foundry DeFi course by Patrick Collins.

---

## License

[MIT](LICENSE)
