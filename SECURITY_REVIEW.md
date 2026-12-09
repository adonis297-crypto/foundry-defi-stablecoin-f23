# Security review

This document records a development review of the current DSC implementation. It is not an independent audit, and the listed controls do not establish that the contracts are safe for production use.

## Current controls

- Minting and collateral redemption check the caller's health factor against the configured minimum.
- Liquidation requires an unhealthy borrower, caps repayment at that borrower's debt, checks available collateral, and requires the borrower's health factor to improve.
- Oracle reads used in collateral valuation reject non-positive answers, future timestamps, missing timestamps, and data older than the configured three-hour timeout.
- Price calculations account for the configured collateral token and feed decimals, with supported decimals limited to 18.
- ERC-20 transfers use OpenZeppelin `SafeERC20`; engine entry points that transfer collateral use `ReentrancyGuard`.
- Foundry unit and invariant tests cover selected behaviors. See the README for the precise invariant assumptions.

## Assumptions and known limitations

- **No guarantee of solvency during market moves.** A rapid collateral price decline can make aggregate collateral worth less than DSC supply before positions can be liquidated. The global coverage invariant uses fixed mock prices and must not be presented as a production guarantee.
- **Oracle outage can block position actions.** Valuation-dependent operations revert when a feed is stale or invalid. This protects against using bad prices, but can also prevent minting, redemption, repayment, and liquidation while the feed is unavailable.
- **Collateral tokens must be well behaved.** `SafeERC20` handles return-value irregularities; it does not make fee-on-transfer, rebasing, callback-enabled, or malicious tokens safe. The engine credits the requested deposit amount and is designed for standard, non-rebasing collateral.
- **Risk parameters are fixed.** The collateral list, price feeds, liquidation threshold, and bonus are set in the deployment. There is no governance, emergency pause, feed replacement, or parameter update path.
- **Liquidation incentives may be insufficient.** The fixed 10% bonus and absence of a close factor or auction mechanism may not attract liquidators under congestion or severe market stress. The engine also does not model bad debt recovery when collateral is exhausted.
- **Oracle configuration remains a deployment responsibility.** The constructor checks addresses and decimal ranges, but does not establish that a feed reports the intended asset, has an appropriate heartbeat, or is suitable for a specific chain.
- **No independent audit or production deployment review is represented here.** Deployment addresses, chain-specific oracle behavior, compiler settings, and operational monitoring need separate review.

## Before any production use

Review each supported token and feed for the target chain, define feed-specific staleness and outage behavior, model liquidation under stressed prices and gas conditions, add operational monitoring, and obtain an independent audit. Do not rely on the test invariants as a substitute for those steps.
