// SPDX-License-Identifier: MIT

pragma solidity ^0.8.19;

import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {Test, console} from "forge-std/Test.sol";
import {StdCheats} from "forge-std/StdCheats.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title DecentralizedStableCoin unit tests
/// @notice Verifies minting and burning authorization, zero-value guards, and balance checks.
contract DecentralizedStablecoinTest is StdCheats, Test {
    DecentralizedStableCoin dsc;

    /// @notice Deploys a fresh DSC token for each test.
    function setUp() public {
        dsc = new DecentralizedStableCoin();
    }

    /*//////////////////////////////////////////////////////////////
                                MINTTEST
    //////////////////////////////////////////////////////////////*/

    /// @notice Verifies minting zero DSC reverts.
    function testMustMintMoreThanZero() public {
        vm.prank(dsc.owner());
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector);
        dsc.mint(address(this), 0);
    }

    /// @notice Verifies minting to the zero address reverts.
    function testCantMintToZeroAddress() public {
        vm.startPrank(dsc.owner());
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__NotZeroAddress.selector);
        dsc.mint(address(0), 100);
        vm.stopPrank();
    }

    /// @notice Verifies only the owner can mint DSC.
    function testCannotMintIfNotOwner() public {
        address unauthorizedUser = address(1);

        vm.startPrank(unauthorizedUser);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, unauthorizedUser));
        dsc.mint(unauthorizedUser, 100);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                                BURNTEST
    //////////////////////////////////////////////////////////////*/

    /// @notice Verifies burning zero DSC reverts.
    function testMustBurnMoreThanZero() public {
        vm.startPrank(dsc.owner());
        dsc.mint(address(this), 100);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector);
        dsc.burn(0);
        vm.stopPrank();
    }

    /// @notice Verifies users cannot burn more DSC than their balance.
    function testCantBurnMoreThanYouHave() public {
        vm.startPrank(dsc.owner());
        dsc.mint(address(this), 100);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__BurnAmountExceedsBalance.selector);
        dsc.burn(101);
        vm.stopPrank();
    }

    /// @notice Verifies only the owner can burn DSC.
    function testCannotBurnIfNotOwner() public {
        address unauthorizedUser = address(1);

        vm.startPrank(dsc.owner());
        dsc.mint(address(this), 100);
        vm.stopPrank();

        vm.startPrank(unauthorizedUser);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, unauthorizedUser));
        dsc.burn(50);
        vm.stopPrank();
    }
}
