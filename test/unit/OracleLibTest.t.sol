// SPDX-License-Identifier: MIT

pragma solidity ^0.8.19;

import {MockV3Aggregator} from "../mocks/MockV3Aggregator.sol";
import {Test, console} from "forge-std/Test.sol";
import {StdCheats} from "forge-std/StdCheats.sol";
import {OracleLib, AggregatorV3Interface} from "../../src/libraries/OracleLib.sol";

/// @title OracleLib unit tests
/// @notice Verifies oracle timeout and stale, invalid, incomplete, and future-dated round handling.
contract OracleLibTest is StdCheats, Test {
    using OracleLib for AggregatorV3Interface;

    MockV3Aggregator public aggregator;
    uint8 public constant DECIMALS = 8;
    int256 public constant INITAL_PRICE = 2000 ether;

    /// @notice Deploys a mock Chainlink aggregator with eight decimals.
    function setUp() public {
        aggregator = new MockV3Aggregator(DECIMALS, INITAL_PRICE);
    }

    /// @notice Verifies the oracle stale timeout is three hours.
    function testGetTimeout() public view {
        uint256 expectedTimeout = 3 hours;
        assertEq(OracleLib.getTimeout(AggregatorV3Interface(address(aggregator))), expectedTimeout);
    }

    /// @notice Verifies stale oracle updates revert after the timeout.
    /// @dev Requires staleCheckLatestRoundData to be public for direct Foundry testing.
    function testPriceRevertsOnStaleCheck() public {
        vm.warp(block.timestamp + 4 hours + 1 seconds);
        vm.roll(block.number + 1);

        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        AggregatorV3Interface(address(aggregator)).staleCheckLatestRoundData();
    }

    /// @notice Verifies malformed rounds with an unanswered round identifier revert.
    function testPriceRevertsOnBadAnsweredInRound() public {
        uint80 _roundId = 0;
        int256 _answer = 0;
        uint256 _timestamp = 0;
        uint256 _startedAt = 0;
        aggregator.updateRoundData(_roundId, _answer, _timestamp, _startedAt);

        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        AggregatorV3Interface(address(aggregator)).staleCheckLatestRoundData();
    }

    /// @notice Verifies a zero oracle answer reverts as invalid.
    function testPriceRevertsOnZeroAnswer() public {
        aggregator.updateAnswer(0);

        vm.expectRevert(OracleLib.OracleLib__InvalidPrice.selector);
        AggregatorV3Interface(address(aggregator)).staleCheckLatestRoundData();
    }

    /// @notice Verifies a negative oracle answer reverts as invalid.
    function testPriceRevertsOnNegativeAnswer() public {
        aggregator.updateAnswer(-1);

        vm.expectRevert(OracleLib.OracleLib__InvalidPrice.selector);
        AggregatorV3Interface(address(aggregator)).staleCheckLatestRoundData();
    }

    /// @notice Verifies oracle data timestamped in the future reverts.
    function testPriceRevertsWhenTimestampIsInFuture() public {
        aggregator.updateRoundData(2, INITAL_PRICE, block.timestamp + 1, block.timestamp + 1);

        vm.expectRevert(OracleLib.OracleLib__StalePrice.selector);
        AggregatorV3Interface(address(aggregator)).staleCheckLatestRoundData();
    }
}
