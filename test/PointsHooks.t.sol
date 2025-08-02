// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import 'forge-std/console.sol';

import {Test} from "forge-std/Test.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {PoolSwapTest} from "@uniswap/v4-core/src/test/PoolSwapTest.sol";

import {PointsHooks} from "../src/PointsHooks.sol";

import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {ERC1155TokenReceiver} from "solmate/src/tokens/ERC1155.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

contract PointsHooksTest is Test, Deployers, ERC1155TokenReceiver {

    uint160 POINTS_HOOK_FLAG = Hooks.AFTER_SWAP_FLAG;

    PointsHooks public pointsHooks;

    MockERC20 token;

    PoolKey poolKey;
    PoolId poolId;

    function setUp() public {
        // Determined the hook address
        address hookAddress = address(POINTS_HOOK_FLAG);
        console.log("hookAddress", hookAddress);

        // Deploy the Uniswap V4 PoolManager
        // PoolManager - Facilitate swaps
        // SwapRouter - Facilitate swaps
        // ModifyPositionRouter - Facilitate liquidity management
        deployFreshManagerAndRouters();

        // Deploy the ERC20 token
        token = new MockERC20("TOKEN", "TKN", 18);

        // Mint a bunch of TOKEN to test with
        token.mint(address(this), 1000 ether);
        token.mint(address(1), 1000 ether);

        // Deploy the PointsHooks contract
        deployCodeTo('PointsHooks.sol', abi.encode(manager), hookAddress);
        pointsHooks = PointsHooks(hookAddress);

        // Approve our TOKEN for spending on the swap router and modify liquidity router
        token.approve(address(swapRouter), type(uint256).max);
        token.approve(address(modifyLiquidityRouter), type(uint256).max);

        // Initialize the pool (ETH <> TOKEN)
        (poolKey, poolId) = initPool(
            Currency.wrap(address(0)),     // Currency0 = ETH
            Currency.wrap(address(token)), // Currency1 = TOKEN
            pointsHooks,                   // Hook Contract
            3000,                          // Swap Fee (0.3%)
            Constants.SQRT_PRICE_1_1       // Initial Sqrt(P) value = 1
        );

        // Add liquidity to the pool
        uint160 sqrtPriceAtTickLower = TickMath.getSqrtPriceAtTick(-60);
        uint160 sqrtPriceAtTickUpper = TickMath.getSqrtPriceAtTick(60);
        
        uint256 ethToAdd = 0.003 ether;
        uint128 liquidityDelta = LiquidityAmounts.getLiquidityForAmount0(
            Constants.SQRT_PRICE_1_1,
            sqrtPriceAtTickUpper,
            ethToAdd
        );
        uint256 tokenToAdd = LiquidityAmounts.getAmount1ForLiquidity(
            sqrtPriceAtTickLower,
            Constants.SQRT_PRICE_1_1,
            liquidityDelta
        );

        modifyLiquidityRouter.modifyLiquidity{value: ethToAdd}(
            poolKey,
            ModifyLiquidityParams({
                tickLower: -60,
                tickUpper: 60,
                liquidityDelta: int256(uint256(liquidityDelta)),
                salt: bytes32(0)
            }),
            ZERO_BYTES
        );

    }

    function test_swap() public {
        uint256 poolIdUint = uint256(PoolId.unwrap(poolKey.toId()));
        uint256 pointsBalanceOriginal = pointsHooks.balanceOf(
            address(this),
            poolIdUint
        );

        // Empty our TOKEN balance
        deal(address(token), address(this), 0);

        // Pass in this testers address to be allocated points
        bytes memory hookData = abi.encode(address(this));

        // Call our swap router to make a 0.001 ETH swap
        swapRouter.swap{value: 0.001 ether}(
            poolKey,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -0.001 ether, // Exact input for output swap
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );

        uint256 pointsBalanceAfterSwap = pointsHooks.balanceOf(
            address(this),
            poolIdUint
        );

        // Confirm my points balance (20% of 0.001 ETH => 0.0002 POINTS)
        assertEq(pointsBalanceAfterSwap - pointsBalanceOriginal, 0.0002 ether, 'Invalid user points balance');

        // Confirm my TOKEN holdings
        assertGt(token.balanceOf(address(this)), 0, 'User should have TOKEN');
    }
}