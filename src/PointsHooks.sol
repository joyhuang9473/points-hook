// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {ERC1155} from "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import {BaseHook} from "v4-periphery/src/utils/BaseHook.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolId} from "@uniswap/v4-core/src/types/PoolId.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";

contract PointsHooks is BaseHook, ERC1155 {

    uint POINTS_PER_ETH = 0.2 ether;

    constructor(IPoolManager _poolManager) BaseHook(_poolManager) ERC1155("https://api.example.com/token/{id}") {

    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: false,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    /**
    EOA -> Router -> PoolManager -> Hook

    msg.sender is PoolManager
    tx.origin is EOA
    _sender is Router
     */
    function _afterSwap(
        address _sender,
        PoolKey calldata _poolKey,
        SwapParams calldata _swapParams,
        BalanceDelta _delta,
        bytes calldata _hookData
    )
        internal
        override
        returns (bytes4, int128)
    {
        // Make sure this an ETH <> TOKEN pool
        if (!_poolKey.currency0.isAddressZero()) {
            return (this.afterSwap.selector, 0);
        }

        // Make sure the swap is to BUY TOKEN in exchange for ETH
        if (!_swapParams.zeroForOne) {
            return (this.afterSwap.selector, 0);
        }

        // Mint points equal to 20% of the amount of ETH being swapped in

        // if amountSpecified < 0:
        //   "exact input for output" swap
        //   amount of ETH they spent is equal to `amountSpecified`
        // if amountSpecified > 0:
        //   "exact output for input" swap
        //   amount of ETH they spent is equal to BalanceDelta.amount0()
        uint ethSpendAmount = uint(int(-_delta.amount0()));
        uint pointsForSwap = ethSpendAmount * POINTS_PER_ETH / 1 ether;

        _assignPoints(_poolKey.toId(), _hookData, pointsForSwap);

        return (this.afterSwap.selector, 0);
    }

    function _assignPoints(PoolId _poolId, bytes calldata _hookData, uint _points) internal {
        if (_hookData.length == 0) return;

        address user = abi.decode(_hookData, (address));

        if (user == address(0)) return;

        uint poolIdUint = uint(PoolId.unwrap(_poolId));
        _mint(user, poolIdUint, _points, "");
    }

}
