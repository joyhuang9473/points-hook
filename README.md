# Building your first hook #

Let’s say there’s an existing ETH/TOKEN pool. We want to create a hook that can be linked to such pools so that whenever someone swaps ETH for TOKEN (i.e., spends ETH to buy TOKEN), they are rewarded with some 'points.

See [https://github.com/haardikk21/points-hook] for reference.

```
$ # forge install https://github.com/Uniswap/v4-periphery
$ # forge remappings > remappings.txt
$ forge build
$ forge test -vvvvv
```
