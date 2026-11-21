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

> The protocol is designed so that it is **always** worth more in collateral than the total DSC supply — this is the core invariant.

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
forge test --mt invariant_protocolMustHaveMoreValueThanTotalSupply -vv
```

### Run with verbosity

```bash
forge test -vvvv
```

---

## Invariants

The protocol enforces one critical invariant, verified via Foundry's stateful fuzzing:

> **The total collateral value (in USD) held by the protocol must always exceed the total DSC supply.**

This is tested in `Invariants.t.sol` using a `Handler` contract that:

- Bounds all inputs to valid ranges to avoid meaningless reverts.
- Tracks addresses that have deposited collateral so `mintDsc` always operates on a valid actor.
- Calls `depositCollateral`, `mintDsc`, and `redeemCollateral` across randomized actors and amounts.

**Key invariant function:**

```solidity
function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
    uint256 totalSupply = dsc.totalSupply();
    uint256 totalWethDeposited = IERC20(weth).balanceOf(address(dsce));
    uint256 totalWbtcDeposited = IERC20(wbtc).balanceOf(address(dsce));

    uint256 wethValue = dsce.getUsdValue(weth, totalWethDeposited);
    uint256 wbtcValue = dsce.getUsdValue(wbtc, totalWbtcDeposited);

    assert(wethValue + wbtcValue >= totalSupply);
}
```

---

## Acknowledgements

Built following the [Cyfrin Updraft](https://updraft.cyfrin.io/) Foundry DeFi course by Patrick Collins.

---

## License

[MIT](LICENSE)
