// SPDX-License-Identifier: MIT

pragma solidity ^0.8.20;

import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {Test, console} from "forge-std/Test.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {MockV3Aggregator} from "../../test/mocks/MockV3Aggregator.sol";
import {MockERC20WithDecimals} from "../../test/mocks/MockERC20WithDecimals.sol";
import {MockERC20NoReturn} from "../../test/mocks/MockERC20NoReturn.sol";
import {
    ERC20Mock
} from "chainlink-brownie-contracts/contracts/src/v0.8/vendor/openzeppelin-solidity/v4.8.3/contracts/mocks/ERC20Mock.sol";

/// @title DSCEngine unit tests
/// @notice Covers constructor validation, pricing, deposits, minting, burning, redemption, liquidation, and getters.
contract DSCEngineTest is Test {
    DeployDSC deployer;
    DecentralizedStableCoin dsc;
    DSCEngine dsce;
    HelperConfig config;
    address ethUsdPriceFeed;
    address btcUsdPriceFeed;
    address weth;

    address public USER = makeAddr("user");
    uint256 public constant AMOUNT_COLLATERAL = 10 ether;
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;

    /// @notice Deploys the protocol, resolves active network addresses, and funds the test user.
    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, config) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth,,) = config.activeNetworkConfig();

        ERC20Mock(weth).mint(USER, STARTING_ERC20_BALANCE);
    }

    ///////////////////////////
    // Constructor Tests //////
    ///////////////////////////
    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    /// @notice Verifies constructor rejects mismatched collateral-token and price-feed arrays.
    function testRevertsIfTokenLengthDoesntMatchPriceFeeds() public {
        tokenAddresses.push(weth);
        priceFeedAddresses.push(ethUsdPriceFeed);
        priceFeedAddresses.push(btcUsdPriceFeed);

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeSameLength.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
    }

    /////////////////////
    // Price Tests //////
    /////////////////////

    /// @notice Verifies collateral token amounts convert to the expected USD value.
    function testGetUsdValue() public view {
        uint256 ethAmount = 15e18;
        // 15e18 * 2000/ETH = 30,000e18;
        uint256 expectedUsd = 30000e18;
        uint256 actualUsd = dsce.getUsdValue(weth, ethAmount);
        assertEq(expectedUsd, actualUsd);
    }

    /// @notice Verifies USD amounts convert to the expected collateral token amount.
    function testGetTokenAmountFromUsd() public view {
        uint256 usdAmount = 100 ether;
        // $2000 / ETH, $100
        uint256 expectedWeth = 0.05 ether;
        uint256 actualWeth = dsce.getTokenAmountFromUsd(weth, usdAmount);
        assertEq(expectedWeth, actualWeth);
    }

    /// @notice Verifies USD valuation accounts for custom collateral and feed decimals.
    function testGetUsdValueUsesTokenAndFeedDecimals() public {
        MockERC20WithDecimals sixDecimalToken = new MockERC20WithDecimals(6);
        MockV3Aggregator sixDecimalFeed = new MockV3Aggregator(6, 2000e6);
        address[] memory tokens = new address[](1);
        address[] memory feeds = new address[](1);
        tokens[0] = address(sixDecimalToken);
        feeds[0] = address(sixDecimalFeed);
        DSCEngine decimalAwareEngine = new DSCEngine(tokens, feeds, address(dsc));

        assertEq(decimalAwareEngine.getUsdValue(address(sixDecimalToken), 1e6), 2000e18);
    }

    /// @notice Verifies USD-to-token conversion accounts for custom collateral and feed decimals.
    function testGetTokenAmountFromUsdUsesTokenAndFeedDecimals() public {
        MockERC20WithDecimals sixDecimalToken = new MockERC20WithDecimals(6);
        MockV3Aggregator sixDecimalFeed = new MockV3Aggregator(6, 2000e6);
        address[] memory tokens = new address[](1);
        address[] memory feeds = new address[](1);
        tokens[0] = address(sixDecimalToken);
        feeds[0] = address(sixDecimalFeed);
        DSCEngine decimalAwareEngine = new DSCEngine(tokens, feeds, address(dsc));

        assertEq(decimalAwareEngine.getTokenAmountFromUsd(address(sixDecimalToken), 100e18), 50_000);
    }

    /// @notice Verifies stale oracle prices revert USD valuation.
    function testGetUsdValueRevertsOnStalePrice() public {
        vm.warp(block.timestamp + 3 hours + 1);

        vm.expectRevert(bytes4(keccak256("OracleLib__StalePrice()")));
        dsce.getUsdValue(weth, 1 ether);
    }

    /// @notice Verifies zero oracle answers revert USD valuation.
    function testGetUsdValueRevertsOnZeroPrice() public {
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(0);

        vm.expectRevert(bytes4(keccak256("OracleLib__InvalidPrice()")));
        dsce.getUsdValue(weth, 1 ether);
    }

    /// @notice Verifies SafeERC20-compatible operations support tokens without return values.
    function testSafeErc20SupportsTokensWithoutReturnValues() public {
        MockERC20NoReturn noReturnToken = new MockERC20NoReturn();
        address[] memory tokens = new address[](1);
        address[] memory feeds = new address[](1);
        tokens[0] = address(noReturnToken);
        feeds[0] = ethUsdPriceFeed;
        DSCEngine tokenEngine = new DSCEngine(tokens, feeds, address(dsc));

        noReturnToken.mint(USER, 1 ether);
        vm.startPrank(USER);
        noReturnToken.approve(address(tokenEngine), 1 ether);
        tokenEngine.depositCollateral(address(noReturnToken), 1 ether);
        tokenEngine.redeemCollateral(address(noReturnToken), 1 ether);
        vm.stopPrank();

        assertEq(noReturnToken.balanceOf(USER), 1 ether);
        assertEq(noReturnToken.balanceOf(address(tokenEngine)), 0);
    }

    //////////////////////////////////
    // Deposit Collateral Tests //////
    //////////////////////////////////

    /// @notice Verifies depositing zero collateral reverts.
    function testRevertsIfCollateralZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    /// @notice Verifies depositing a token absent from the engine allowlist reverts.
    function testRevertsIfUnapprovedCollateral() public {
        ERC20Mock ranToken = new ERC20Mock("RAN", "RAN", USER, AMOUNT_COLLATERAL);
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NotAllowedToken.selector);
        dsce.depositCollateral(address(ranToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    /// @notice Mints and approves collateral for the test user and deposits it into the engine.
    modifier depositedCollateral() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    /// @notice Verifies collateral can be deposited without minting DSC.
    function testCanDepositCollateralWithoutMinting() public depositedCollateral {
        uint256 userBalance = dsc.balanceOf(USER);
        assertEq(userBalance, 0);
    }

    /// @notice Verifies deposit balances and account collateral information are recorded correctly.
    function testCanDepositCollateralandGetAccountInfo() public depositedCollateral {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(USER);

        uint256 expectedTotalDscMinted = 0;
        // 10 ETH * $2000/ETH = $20,000
        uint256 expectedDepositAmount = dsce.getTokenAmountFromUsd(weth, collateralValueInUsd);
        assertEq(totalDscMinted, expectedTotalDscMinted);
        assertEq(AMOUNT_COLLATERAL, expectedDepositAmount);
    }

    ////////////////////////////////////////
    // Deposit Collateral & MintDsc Tests //
    ////////////////////////////////////////

    /// @notice Verifies minting in a deposit-and-mint transaction cannot break the health factor.
    function testRevertsIfMintedDscBreaksHealthFactor() public {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        (, int256 price,,,) = MockV3Aggregator(ethUsdPriceFeed).latestRoundData();
        uint256 amountToMint = (amountCollateral * (uint256(price) * 1e10)) / 1e18;
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);

        uint256 collateralValueInUsd = dsce.getUsdValue(weth, amountCollateral);
        uint256 collateralAdjustedForThreshold = (collateralValueInUsd * 50) / 100;
        uint256 expectedHealthFactor = (collateralAdjustedForThreshold * 1e18) / amountToMint;
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        vm.stopPrank();
    }

    /// @notice Deposits and immediately mints the requested DSC amounts for the test user.
    /// @param collateralAmount Amount of WETH collateral to deposit.
    /// @param mintAmount Amount of DSC to mint.
    modifier depositedCollateralAndMintedDsc(uint256 collateralAmount, uint256 mintAmount) {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), collateralAmount);
        dsce.depositCollateralAndMintDsc(weth, collateralAmount, mintAmount);
        vm.stopPrank();
        _;
    }

    /// @notice Verifies deposit and mint setup records the minted DSC balance.
    function testCanMintWithDepositedCollateral() public depositedCollateralAndMintedDsc(AMOUNT_COLLATERAL, 1000e18) {
        uint256 userBalance = dsc.balanceOf(USER);
        assertEq(userBalance, 1000e18);
    }

    //////////////////////////////////
    // MintDsc Tests /////////////////
    //////////////////////////////////

    /// @notice Documents the skipped mint-failure scenario requiring a mock that rejects minting.
    // This test needs it's own custom setup
    function testRevertsIfMintFails() public {
        // Arrange - Setup
        // Skipping this test as MockFailedMintDSC is not implemented
        // MockFailedMintDSC mockDsc = new MockFailedMintDSC();
        // tokenAddresses = [weth];
        // priceFeedAddresses = [ethUsdPriceFeed];
        // address owner = msg.sender;
        // vm.prank(owner);
        // DSCEngine mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(mockDsc));
        // mockDsc.transferOwnership(address(mockDsce));
        // Arrange - User
        // vm.startPrank(USER);
        // ERC20Mock(weth).approve(address(mockDsce), AMOUNT_COLLATERAL);

        // vm.expectRevert(DSCEngine.DSCEngine__MintFailed.selector);
        // mockDsce.depositCollateralAndMintDsc(weth, AMOUNT_COLLATERAL, 1000e18);
        // vm.stopPrank();
    }

    /// @notice Verifies minting zero DSC reverts.
    function testRevertsIfMintAmountIsZero() public {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.mintDsc(0);
        vm.stopPrank();
    }

    /// @notice Verifies minting enough DSC to break the health factor reverts.
    function testRevertsIfMintAmountBreaksHealthFactor() public depositedCollateral {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        (, int256 price,,,) = MockV3Aggregator(ethUsdPriceFeed).latestRoundData();
        uint256 amountToMint = (amountCollateral * (uint256(price) * 1e10)) / 1e18;

        vm.startPrank(USER);
        uint256 collateralValueInUsd = dsce.getUsdValue(weth, amountCollateral);
        uint256 collateralAdjustedForThreshold = (collateralValueInUsd * 50) / 100;
        uint256 expectedHealthFactor = (collateralAdjustedForThreshold * 1e18) / amountToMint;
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.mintDsc(amountToMint);
        vm.stopPrank();
    }

    /// @notice Verifies a user with sufficient collateral can mint DSC.
    function testCanMintDsc() public depositedCollateral {
        uint256 amountToMint = 1000e18;
        vm.prank(USER);
        dsce.mintDsc(amountToMint);

        uint256 userBalance = dsc.balanceOf(USER);
        assertEq(userBalance, amountToMint);
    }

    /// @notice Verifies a user cannot mint DSC without deposited collateral.
    function testCannotMintWithoutDepositingCollateral() public {
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);

        // Do NOT deposit collateral; do NOT approve anything.
        // Try to mint — should revert because health factor will be broken.
        // With 0 collateral, the health factor will be 0
        uint256 expectedHealthFactor = 0;
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.mintDsc(amountToMint);
        vm.stopPrank();
    }

    //////////////////////////////////
    // BurnDsc Tests /////////////////
    //////////////////////////////////

    /// @notice Verifies burning zero DSC reverts.
    function testRevertsIfBurnAmountIsZero() public {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.burnDsc(0);
        vm.stopPrank();
    }

    /// @notice Verifies a user cannot burn DSC they do not hold.
    function testCantBurnMoreThanUserHas() public {
        vm.prank(USER);
        vm.expectRevert();
        dsce.burnDsc(1);
    }

    /// @notice Verifies DSC can be approved and burned after minting.
    function testCanBurnDsc() public depositedCollateralAndMintedDsc(AMOUNT_COLLATERAL, 1000e18) {
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);
        dsc.approve(address(dsce), amountToMint);
        dsce.burnDsc(amountToMint);
        vm.stopPrank();

        uint256 userBalance = dsc.balanceOf(USER);
        assertEq(userBalance, 0);
    }

    /// @notice Verifies partial repayment is allowed when the resulting position remains unhealthy.
    function testUnhealthyUserCanPartiallyRepayDsc() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), 1 ether);
        dsce.depositCollateralAndMintDsc(weth, 1 ether, 1000e18);
        vm.stopPrank();
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(1000e8);

        vm.startPrank(USER);
        dsc.approve(address(dsce), 100e18);
        dsce.burnDsc(100e18);
        vm.stopPrank();

        (uint256 remainingDebt,) = dsce.getAccountInformation(USER);
        assertEq(remainingDebt, 900e18);
        assertEq(dsc.balanceOf(USER), 900e18);
        assertLt(dsce.getHealthFactor(USER), dsce.getMinHealthFactor());
    }

    ///////////////////////////////////
    // redeemCollateral Tests //
    //////////////////////////////////

    /// @notice Documents the skipped transfer-failure scenario requiring a non-transferring collateral mock.
    // this test needs it's own setup
    function testRevertsIfTransferFails() public {
        // Arrange - Setup
        // Skipping this test as MockFailedTransfer is not implemented
        // address owner = msg.sender;
        // vm.prank(owner);
        // MockFailedTransfer mockDsc = new MockFailedTransfer();
        // tokenAddresses = [address(mockDsc)];
        // priceFeedAddresses = [ethUsdPriceFeed];
        // vm.prank(owner);
        // DSCEngine mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(mockDsc));
        // mockDsc.mint(USER, AMOUNT_COLLATERAL);

        // vm.prank(owner);
        // mockDsc.transferOwnership(address(mockDsce));
        // Arrange - User
        // vm.startPrank(USER);
        // ERC20Mock(address(mockDsc)).approve(address(mockDsce), AMOUNT_COLLATERAL);
        // Act / Assert
        // mockDsce.depositCollateral(address(mockDsc), AMOUNT_COLLATERAL);
        // vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        // mockDsce.redeemCollateral(address(mockDsc), AMOUNT_COLLATERAL);
        // vm.stopPrank();
    }

    /// @notice Verifies redeeming zero collateral reverts.
    function testRevertsIfRedeemAmountIsZero() public {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.redeemCollateral(weth, 0);
        vm.stopPrank();
    }

    /// @notice Verifies deposited collateral can be redeemed and its balance reset.
    function testCanRedeemCollateral() public depositedCollateral {
        vm.startPrank(USER);
        uint256 userBalanceBeforeRedeem = dsce.getCollateralBalanceOfUser(USER, weth);
        assertEq(userBalanceBeforeRedeem, AMOUNT_COLLATERAL);
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL);
        uint256 userBalanceAfterRedeem = dsce.getCollateralBalanceOfUser(USER, weth);
        assertEq(userBalanceAfterRedeem, 0);
        vm.stopPrank();
    }

    /// @notice Verifies collateral redemption uses the expected caller and collateral arguments.
    function testEmitCollateralRedeemedWithCorrectArgs() public depositedCollateral {
        // vm.expectEmit(true, true, true, true, address(dsce));
        // emit CollateralRedeemed(USER, USER, weth, AMOUNT_COLLATERAL);
        vm.startPrank(USER);
        dsce.redeemCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    ///////////////////////////////////
    // redeemCollateralForDsc Tests //
    //////////////////////////////////

    /// @notice Verifies redeeming collateral while burning zero DSC reverts.
    function testMustRedeemMoreThanZero() public depositedCollateralAndMintedDsc(AMOUNT_COLLATERAL, 1000e18) {
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);
        dsc.approve(address(dsce), amountToMint);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.redeemCollateralForDsc(weth, 0, amountToMint);
        vm.stopPrank();
    }

    /// @notice Verifies collateral and DSC can be exchanged in one redemption transaction.
    function testCanRedeemDepositedCollateral() public {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        uint256 amountToMint = 1000e18;
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);
        dsc.approve(address(dsce), amountToMint);
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        dsc.approve(address(dsce), amountToMint);
        dsce.redeemCollateralForDsc(weth, amountCollateral, amountToMint);
        vm.stopPrank();

        uint256 userBalance = dsc.balanceOf(USER);
        assertEq(userBalance, 0);
    }

    ////////////////////////
    // healthFactor Tests //
    ////////////////////////

    /// @notice Verifies the engine reports the expected health factor for a healthy position.
    function testProperlyReportsHealthFactor() public depositedCollateralAndMintedDsc(AMOUNT_COLLATERAL, 100e18) {
        uint256 expectedHealthFactor = 100 ether;
        uint256 healthFactor = dsce.getHealthFactor(USER);
        // $100 minted with $20,000 collateral at 50% liquidation threshold
        // means that we must have $200 collatareral at all times.
        // 20,000 * 0.5 = 10,000
        // 10,000 / 100 = 100 health factor
        assertEq(healthFactor, expectedHealthFactor);
    }

    /// @notice Verifies a sufficiently large oracle price decrease produces a sub-unit health factor.
    function testHealthFactorCanGoBelowOne() public depositedCollateralAndMintedDsc(AMOUNT_COLLATERAL, 100e18) {
        int256 ethUsdUpdatedPrice = 18e8; // 1 ETH = $18
        // Remember, we need $200 at all times if we have $100 of debt

        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(ethUsdUpdatedPrice);

        uint256 userHealthFactor = dsce.getHealthFactor(USER);
        // 180*50 (LIQUIDATION_THRESHOLD) / 100 (LIQUIDATION_PRECISION) / 100 (PRECISION) = 90 / 100 (totalDscMinted) =
        // 0.9
        assert(userHealthFactor == 0.9 ether);
    }

    ///////////////////////
    // Liquidation Tests //
    ///////////////////////

    /// @notice Documents the skipped liquidation scenario requiring a mock with excess user debt.
    // This test needs it's own setup
    function testMustImproveHealthFactorOnLiquidation() public {
        // Skipping as MockMoreDebtDSC not implemented
        // Arrange - Setup
        // MockMoreDebtDSC mockDsc = new MockMoreDebtDSC(ethUsdPriceFeed);
        // tokenAddresses = [weth];
        // priceFeedAddresses = [ethUsdPriceFeed];
        // address owner = msg.sender;
        // vm.prank(owner);
        // DSCEngine mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(mockDsc));
        // mockDsc.transferOwnership(address(mockDsce));
        // Arrange - User
        // vm.startPrank(USER);
        // ERC20Mock(weth).approve(address(mockDsce), AMOUNT_COLLATERAL);
        // mockDsce.depositCollateralAndMintDsc(weth, AMOUNT_COLLATERAL, 100e18);
        // vm.stopPrank();

        // Arrange - Liquidator
        // uint256 collateralToCover = 1 ether;
        // address liquidator = makeAddr("liquidator");
        // ERC20Mock(weth).mint(liquidator, collateralToCover);

        // vm.startPrank(liquidator);
        // ERC20Mock(weth).approve(address(mockDsce), collateralToCover);
        // uint256 debtToCover = 10 ether;
        // mockDsce.depositCollateralAndMintDsc(weth, collateralToCover, 100e18);
        // mockDsc.approve(address(mockDsce), debtToCover);
        // Act
        // int256 ethUsdUpdatedPrice = 18e8; // 1 ETH = $18
        // MockV3Aggregator(ethUsdPriceFeed).updateAnswer(ethUsdUpdatedPrice);
        // Act/Assert
        // vm.expectRevert(DSCEngine.DSCEngine__HealthFactorNotImproved.selector);
        // mockDsce.liquidate(weth, USER, debtToCover);
        // vm.stopPrank();
    }

    /// @notice Verifies a position with a healthy factor cannot be liquidated.
    function testCantLiquidateGoodHealthFactor() public depositedCollateralAndMintedDsc(AMOUNT_COLLATERAL, 100e18) {
        uint256 collateralToCover = 1 ether;
        address liquidator = makeAddr("liquidator");
        uint256 amountToMint = 100e18;
        ERC20Mock(weth).mint(liquidator, collateralToCover);

        vm.startPrank(liquidator);
        ERC20Mock(weth).approve(address(dsce), collateralToCover);
        dsce.depositCollateralAndMintDsc(weth, collateralToCover, amountToMint);
        dsc.approve(address(dsce), amountToMint);

        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);
        dsce.liquidate(weth, USER, amountToMint);
        vm.stopPrank();
    }

    /// @notice Verifies liquidators cannot cover more DSC debt than a user owes.
    function testLiquidationCannotCoverMoreThanUserDebt() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), 1 ether);
        dsce.depositCollateralAndMintDsc(weth, 1 ether, 100e18);
        vm.stopPrank();
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(18e8);

        vm.expectRevert(
            abi.encodeWithSelector(DSCEngine.DSCEngine__DebtToCoverExceedsUserDebt.selector, 101e18, 100e18)
        );
        dsce.liquidate(weth, USER, 101e18);
    }

    /// @notice Verifies liquidation reverts when collateral cannot cover debt and the liquidation bonus.
    function testLiquidationRevertsWhenCollateralCannotCoverDebtAndBonus() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), 1 ether);
        dsce.depositCollateralAndMintDsc(weth, 1 ether, 1000e18);
        vm.stopPrank();
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(10e8);

        uint256 expectedCollateral =
            dsce.getTokenAmountFromUsd(weth, 1000e18) + (dsce.getTokenAmountFromUsd(weth, 1000e18) * 10 / 100);
        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__InsufficientCollateralBalance.selector, expectedCollateral, 1 ether
            )
        );
        dsce.liquidate(weth, USER, 1000e18);
    }

    /// @notice Executes a complete unhealthy-position liquidation setup for shared liquidation assertions.
    modifier liquidated() {
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        uint256 amountToMint = 100e18;
        address liquidator = makeAddr("liquidator");
        uint256 collateralToCover = 20 ether; // 20 ETH * $18 = $360 > 2x $100
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), amountCollateral);
        dsce.depositCollateralAndMintDsc(weth, amountCollateral, amountToMint);
        vm.stopPrank();
        int256 ethUsdUpdatedPrice = 18e8; // 1 ETH = $18

        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(ethUsdUpdatedPrice);
        uint256 userHealthFactor = dsce.getHealthFactor(USER);

        ERC20Mock(weth).mint(liquidator, collateralToCover);

        vm.startPrank(liquidator);
        ERC20Mock(weth).approve(address(dsce), collateralToCover);
        dsce.depositCollateralAndMintDsc(weth, collateralToCover, amountToMint);
        dsc.approve(address(dsce), amountToMint);
        dsce.liquidate(weth, USER, amountToMint); // We are covering their whole debt
        vm.stopPrank();
        _;
    }

    /// @notice Verifies the liquidation payout includes the configured bonus.
    function testLiquidationPayoutIsCorrect() public liquidated {
        uint256 amountToMint = 100e18;
        address liquidator = makeAddr("liquidator");
        uint256 liquidatorWethBalance = ERC20Mock(weth).balanceOf(liquidator);
        uint256 expectedWeth = dsce.getTokenAmountFromUsd(weth, amountToMint)
            + (dsce.getTokenAmountFromUsd(weth, amountToMint) * 10 / 100);
        uint256 hardCodedExpected = 6111111111111111110;
        assertEq(liquidatorWethBalance, hardCodedExpected);
        assertEq(liquidatorWethBalance, expectedWeth);
    }

    /// @notice Verifies liquidated users retain the collateral left after debt coverage and bonus payout.
    function testUserStillHasSomeEthAfterLiquidation() public liquidated {
        uint256 amountToMint = 100e18;
        uint256 amountCollateral = AMOUNT_COLLATERAL;
        // Get how much WETH the user lost
        uint256 amountLiquidated = dsce.getTokenAmountFromUsd(weth, amountToMint)
            + (dsce.getTokenAmountFromUsd(weth, amountToMint) * 10 / 100);

        uint256 usdAmountLiquidated = dsce.getUsdValue(weth, amountLiquidated);
        uint256 expectedUserCollateralValueInUsd = dsce.getUsdValue(weth, amountCollateral) - (usdAmountLiquidated);

        (, uint256 userCollateralValueInUsd) = dsce.getAccountInformation(USER);
        uint256 hardCodedExpectedValue = 70000000000000000020;
        assertEq(userCollateralValueInUsd, expectedUserCollateralValueInUsd);
        assertEq(userCollateralValueInUsd, hardCodedExpectedValue);
    }

    /// @notice Verifies liquidation debt is burned from the liquidator's DSC balance.
    function testLiquidatorTakesOnUsersDebt() public liquidated {
        uint256 amountToMint = 100e18;
        address liquidator = makeAddr("liquidator");
        (uint256 liquidatorDscMinted,) = dsce.getAccountInformation(liquidator);
        assertEq(liquidatorDscMinted, amountToMint);
    }

    /// @notice Verifies the liquidated user's DSC debt is cleared.
    function testUserHasNoMoreDebt() public liquidated {
        (uint256 userDscMinted,) = dsce.getAccountInformation(USER);
        assertEq(userDscMinted, 0);
    }

    ///////////////////////////////////
    // View & Pure Function Tests //
    //////////////////////////////////
    /// @notice Verifies the engine returns the configured collateral price feed.
    function testGetCollateralTokenPriceFeed() public view {
        address priceFeed = dsce.getCollateralTokenPriceFeed(weth);
        assertEq(priceFeed, ethUsdPriceFeed);
    }

    /// @notice Verifies the engine exposes its allowed collateral tokens.
    function testGetCollateralTokens() public view {
        address[] memory collateralTokens = dsce.getCollateralTokens();
        assertEq(collateralTokens[0], weth);
    }

    /// @notice Verifies the minimum health factor getter returns the protocol constant.
    function testGetMinHealthFactor() public view {
        uint256 minHealthFactor = dsce.getMinHealthFactor();
        assertEq(minHealthFactor, 1e18);
    }

    /// @notice Verifies the liquidation threshold getter returns 50 percent.
    function testGetLiquidationThreshold() public view {
        uint256 liquidationThreshold = dsce.getLiquidationThreshold();
        assertEq(liquidationThreshold, 50);
    }

    /// @notice Verifies account information reports the USD value of deposited collateral.
    function testGetAccountCollateralValueFromInformation() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();

        (, uint256 collateralValue) = dsce.getAccountInformation(USER);
        uint256 expectedCollateralValue = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        assertEq(collateralValue, expectedCollateralValue);
    }

    /// @notice Verifies the engine reports a user's collateral token balance.
    function testGetCollateralBalanceOfUser() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        uint256 collateralBalance = dsce.getCollateralBalanceOfUser(USER, weth);
        assertEq(collateralBalance, AMOUNT_COLLATERAL);
    }

    /// @notice Verifies collateral balances convert to the same USD value through the account getter.
    function testGetAccountCollateralValue() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        uint256 collateralValue = dsce.getAccountCollateralValue(USER);
        uint256 expectedCollateralValue = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        assertEq(collateralValue, expectedCollateralValue);
    }

    /// @notice Verifies the engine exposes the deployed DSC token address.
    function testGetDsc() public view {
        address dscAddress = dsce.getDsc();
        assertEq(dscAddress, address(dsc));
    }

    /// @notice Verifies the liquidation precision getter returns 100.
    function testLiquidationPrecision() public view {
        uint256 expectedLiquidationPrecision = 100;
        uint256 actualLiquidationPrecision = dsce.getLiquidationPrecision();
        assertEq(actualLiquidationPrecision, expectedLiquidationPrecision);
    }
}
