// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Handler} from "./Handler.t.sol";

contract Invariants is StdInvariant, Test {
    DSCEngine private dsce;
    DecentralizedStableCoin private dsc;
    Handler private handler;

    function setUp() external {
        DeployDSC deployer = new DeployDSC();
        (dsc, dsce,) = deployer.run();
        handler = new Handler(dsce, dsc);
        targetContract(address(handler));
    }

    /// @dev Prices remain fixed in this handler. Market moves can cause insolvency.
    function invariant_collateralValueCoversSupplyAtFixedMockPrices() public view {
        address[] memory tokens = dsce.getCollateralTokens();
        uint256 totalValue;
        for (uint256 i; i < tokens.length; ++i) {
            totalValue += dsce.getUsdValue(tokens[i], IERC20(tokens[i]).balanceOf(address(dsce)));
        }
        assertGe(totalValue, dsc.totalSupply());
    }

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

    function invariant_trackedBorrowersRemainHealthyAtFixedMockPrices() public view {
        uint256 userCount = handler.getUserCount();
        for (uint256 i; i < userCount; ++i) {
            address user = handler.usersWithCollateralDeposited(i);
            (uint256 debt,) = dsce.getAccountInformation(user);
            if (debt != 0) assertGe(dsce.getHealthFactor(user), dsce.getMinHealthFactor());
        }
    }

    function invariant_gettersShouldNotRevert() public view {
        dsce.getLiquidationBonus();
        dsce.getPrecision();
        dsce.getCollateralTokens();
        dsc.totalSupply();
    }
}
