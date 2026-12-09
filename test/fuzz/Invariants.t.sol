// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Handler} from "./Handler.t.sol";

/// @title DSCEngine invariant tests
/// @notice Checks protocol solvency, accounting consistency, health factors, and basic getter safety.
contract Invariants is StdInvariant, Test {
    DSCEngine private dsce;
    DecentralizedStableCoin private dsc;
    Handler private handler;

    /// @notice Deploys the protocol and directs the invariant runner to the fuzz handler.
    function setUp() external {
        DeployDSC deployer = new DeployDSC();
        (dsc, dsce,) = deployer.run();
        handler = new Handler(dsce, dsc);
        targetContract(address(handler));
    }

    /// @notice Verifies collateral engine balances cover tracked DSC supply at fixed mock prices.
    /// @dev Prices remain fixed in this handler. Market moves can cause insolvency.
    function invariant_collateralValueCoversSupplyAtFixedMockPrices() public view {
        address[] memory tokens = dsce.getCollateralTokens();
        uint256 totalValue;
        for (uint256 i; i < tokens.length; ++i) {
            totalValue += dsce.getUsdValue(tokens[i], IERC20(tokens[i]).balanceOf(address(dsce)));
        }
        assertGe(totalValue, dsc.totalSupply());
    }

    /// @notice Verifies aggregate tracked user debt equals DSC total supply.
    function invariant_supplyMatchesTrackedUserDebt() public view {
        uint256 totalDebt;
        uint256 userCount = handler.getUserCount();
        for (uint256 i; i < userCount; ++i) {
            address user = handler.usersWithCollateralDeposited(i);
            (uint256 userDebt,) = dsce.getAccountInformation(user);
            totalDebt += userDebt;
        }
        assertEq(totalDebt, dsc.totalSupply());
    }

    /// @notice Verifies engine collateral balances equal tracked per-user collateral balances.
    function invariant_engineBalancesMatchTrackedCollateral() public view {
        address[] memory tokens = dsce.getCollateralTokens();
        uint256 userCount = handler.getUserCount();
        for (uint256 i; i < tokens.length; ++i) {
            uint256 trackedCollateral;
            for (uint256 j; j < userCount; ++j) {
                trackedCollateral += dsce.getCollateralBalanceOfUser(handler.usersWithCollateralDeposited(j), tokens[i]);
            }
            assertEq(IERC20(tokens[i]).balanceOf(address(dsce)), trackedCollateral);
        }
    }

    /// @notice Verifies every tracked borrower remains at or above the minimum health factor.
    function invariant_trackedBorrowersRemainHealthyAtFixedMockPrices() public view {
        uint256 userCount = handler.getUserCount();
        for (uint256 i; i < userCount; ++i) {
            address user = handler.usersWithCollateralDeposited(i);
            (uint256 debt,) = dsce.getAccountInformation(user);
            if (debt != 0) assertGe(dsce.getHealthFactor(user), dsce.getMinHealthFactor());
        }
    }

    /// @notice Verifies core protocol getters execute without reverting.
    function invariant_gettersShouldNotRevert() public view {
        dsce.getLiquidationBonus();
        dsce.getPrecision();
        dsce.getCollateralTokens();
        dsc.totalSupply();
    }
}
