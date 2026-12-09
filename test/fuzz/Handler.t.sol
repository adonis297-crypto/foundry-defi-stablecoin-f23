// Handler is going to narrow down the way we call function

// SPDX-License-Identifier: MIT

pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";

contract Handler is Test {
    DSCEngine dsce;
    DecentralizedStableCoin dsc;

    ERC20Mock weth;
    ERC20Mock wbtc;

    uint256 public timesMintIsCalled;
    address[] public usersWithCollateralDeposited;
    mapping(address user => bool known) private s_knownUsers;

    uint256 MAX_DEPOSIT_SIZE = type(uint96).max; // the mazx uint96 value

    constructor(DSCEngine _dsce, DecentralizedStableCoin _dsc) {
        // these are the contracts we want Handler to handle making calls to
        dsce = _dsce;
        dsc = _dsc;

        address[] memory collateralTokens = dsce.getCollateralTokens();
        weth = ERC20Mock(collateralTokens[0]);
        wbtc = ERC20Mock(collateralTokens[1]);

    }

    // redeem collateral <-
    function depositCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);
        amountCollateral = bound(amountCollateral, 1, MAX_DEPOSIT_SIZE);

        vm.startPrank(msg.sender);
        collateral.mint(msg.sender, amountCollateral);
        collateral.approve(address(dsce), amountCollateral);
        dsce.depositCollateral(address(collateral), amountCollateral);
        vm.stopPrank();
        _trackUser(msg.sender);
    }

    function mintDsc(uint256 amount, uint256 addressSeed) public {
        if (usersWithCollateralDeposited.length == 0) {
            return;
        }
        address sender = usersWithCollateralDeposited[addressSeed % usersWithCollateralDeposited.length];
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(sender);
        int256 maxDscToMint = (int256(collateralValueInUsd) / 2) - int256(totalDscMinted);
        if (maxDscToMint < 0) {
            return;
        }
        amount = bound(amount, 0, uint256(maxDscToMint));
        if (amount == 0) {
            return;
        }
        vm.startPrank(sender);
        dsce.mintDsc(amount); // we should only be able to mint dsc if the amount is less than the collateral
        vm.stopPrank();
        timesMintIsCalled++;
    }

    function redeemCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        if (usersWithCollateralDeposited.length == 0) return;
        address sender = usersWithCollateralDeposited[collateralSeed % usersWithCollateralDeposited.length];
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);
        uint256 deposited = dsce.getCollateralBalanceOfUser(sender, address(collateral));
        (uint256 debt, uint256 totalCollateralValue) = dsce.getAccountInformation(sender);
        uint256 maxRedeemable = deposited;
        if (debt != 0) {
            uint256 requiredCollateralValue = debt * 2;
            if (totalCollateralValue <= requiredCollateralValue) return;
            uint256 removableValue = totalCollateralValue - requiredCollateralValue;
            uint256 valueOfSelectedToken = dsce.getUsdValue(address(collateral), deposited);
            if (removableValue < valueOfSelectedToken) {
                maxRedeemable = dsce.getTokenAmountFromUsd(address(collateral), removableValue);
            }
        }
        amountCollateral = bound(amountCollateral, 0, maxRedeemable);
        if (amountCollateral == 0) {
            return;
        }
        vm.prank(sender);
        dsce.redeemCollateral(address(collateral), amountCollateral);
    }

    function burnDsc(uint256 amount, uint256 addressSeed) public {
        if (usersWithCollateralDeposited.length == 0) return;
        address sender = usersWithCollateralDeposited[addressSeed % usersWithCollateralDeposited.length];
        (uint256 debt,) = dsce.getAccountInformation(sender);
        if (debt == 0) return;
        amount = bound(amount, 1, debt);
        vm.startPrank(sender);
        dsc.approve(address(dsce), amount);
        dsce.burnDsc(amount);
        vm.stopPrank();
    }

    function getUserCount() external view returns (uint256) {
        return usersWithCollateralDeposited.length;
    }

    // Helper Functions
    function _getCollateralFromSeed(uint256 collateralSeed) private view returns (ERC20Mock) {
        if (collateralSeed % 2 == 0) {
            return weth;
        }
        return wbtc;
    }

    function _trackUser(address user) private {
        if (!s_knownUsers[user]) {
            s_knownUsers[user] = true;
            usersWithCollateralDeposited.push(user);
        }
    }
}
