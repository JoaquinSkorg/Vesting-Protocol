# Boris Vesting Contract

A token vesting protocol. The project ships two contracts — **BorisToken** (a minimal ERC-20) and **BorisVester** (a linear, cliff-based vesting contract) — together with a suite of unit and stateful fuzz (invariant) tests.

## How it works

The **owner** (deployer) creates vesting schedules for recipients by calling `addBeneficiary`. Each schedule defines a total token amount, a start time, a cliff, and a duration. The tokens are pulled from the owner's wallet and locked in the vester contract.

A **beneficiary** (e.g. employee or investor) calls `claim()` to receive tokens that have vested so far. Nothing is claimable before the cliff elapses. After the cliff, tokens unlock linearly until the full duration is reached.

The owner can optionally mark a schedule as **revocable**. If revoked, any already-vested tokens are paid out to the beneficiary immediately, and the remaining unvested tokens are returned to the owner.

Any tokens that end up in the contract outside of an active schedule (e.g. sent by mistake) can be recovered by the owner via `sweep()`.

## Vesting formula

```
vested(t) = 0                                        before cliff
            totalAmount * (t - startTime) / duration  during vesting
            totalAmount                               after duration
```

## Usage

```shell
forge build       # compile
forge test        # run unit + invariant tests
make deploy-protocol-sepolia  # deploy to Sepolia
```
