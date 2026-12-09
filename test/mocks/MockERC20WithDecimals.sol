// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title Configurable-decimals ERC20 mock
/// @notice Provides a mintable ERC20 token with test-specific decimal precision.
contract MockERC20WithDecimals is ERC20 {
    uint8 private immutable i_decimals;

    constructor(uint8 tokenDecimals) ERC20("Mock Collateral", "MCOL") {
        i_decimals = tokenDecimals;
    }

    function decimals() public view override returns (uint8) {
        return i_decimals;
    }

    function mint(address account, uint256 amount) external {
        _mint(account, amount);
    }
}
