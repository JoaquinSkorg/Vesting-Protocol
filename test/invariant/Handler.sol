// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {BorisVester} from "src/BorisVester.sol";
import {BorisToken} from "src/BorisToken.sol";

/**
 * @dev Bounded handler that wraps BorisVester for invariant fuzzing.
 *
 *  - Deploys BorisVester in its constructor so it IS the Ownable owner.
 *  - Receives the full BorisToken supply from the test's setUp.
 *  - Exposes addBeneficiary / claim / revoke / warpTime with safe bounds.
 *  - Tracks ghost variables used by the invariant assertions.
 */
contract Handler is Test {
    BorisVester public vester;
    BorisToken public token;

    address[5] public beneficiaryPool;
    address[] public registeredBeneficiaries;
    mapping(address => bool) public isRegistered;

    uint256 public ghost_totalDeposited; // total tokens sent INTO the vester
    uint256 public ghost_totalOut; // total tokens that LEFT the vester

    // -------------------------------------------------------------------------
    // Constructor
    // -------------------------------------------------------------------------
    constructor(BorisToken _token) {
        token = _token;

        // Handler becomes the Ownable owner because it deploys the vester
        vester = new BorisVester(address(token));

        // Infinite approval so addBeneficiary can pull from this contract
        token.approve(address(vester), type(uint256).max);

        // Deterministic beneficiary addresses
        beneficiaryPool[0] = makeAddr("ben0");
        beneficiaryPool[1] = makeAddr("ben1");
        beneficiaryPool[2] = makeAddr("ben2");
        beneficiaryPool[3] = makeAddr("ben3");
        beneficiaryPool[4] = makeAddr("ben4");
    }

    /**
     * @dev Register a new beneficiary with a bounded vesting schedule.
     *      Picks the first unused slot from beneficiaryPool (rotated by seed).
     */
    function addBeneficiary(uint256 seed, uint256 amount, uint256 cliffSeed, uint256 durationSeed) external {
        // Find an unregistered slot
        address beneficiary;
        for (uint256 i = 0; i < beneficiaryPool.length; i++) {
            address candidate = beneficiaryPool[(seed % beneficiaryPool.length + i) % beneficiaryPool.length];
            if (!isRegistered[candidate]) {
                beneficiary = candidate;
                break;
            }
        }
        if (beneficiary == address(0)) return; // all 5 slots occupied

        uint256 balance = token.balanceOf(address(this));
        if (balance == 0) return; // handler is out of tokens

        amount = bound(amount, 1, balance);
        uint256 cliff = bound(cliffSeed, 0, 15 days);
        uint256 duration = bound(durationSeed, cliff + 1, cliff + 30 days);

        // Update ghost BEFORE the external call
        ghost_totalDeposited += amount;

        vester.addBeneficiary(beneficiary, amount, block.timestamp, cliff, duration, true);

        registeredBeneficiaries.push(beneficiary);
        isRegistered[beneficiary] = true;
    }

    /**
     * @dev Claim available tokens on behalf of a registered beneficiary.
     */
    function claim(uint256 seed) external {
        if (registeredBeneficiaries.length == 0) return;

        address beneficiary = registeredBeneficiaries[seed % registeredBeneficiaries.length];
        uint256 claimableAmt = vester.claimable(beneficiary);
        if (claimableAmt == 0) return;

        ghost_totalOut += claimableAmt;

        vm.prank(beneficiary);
        vester.claim();
    }

    /**
     * @dev Revoke a non-revoked schedule as the vester owner (this contract).
     *      Unvested tokens return to the handler; vested-but-unclaimed go to beneficiary.
     */
    function revoke(uint256 seed) external {
        if (registeredBeneficiaries.length == 0) return;

        address beneficiary = registeredBeneficiaries[seed % registeredBeneficiaries.length];

        (uint256 totalAmount,,,, uint256 released,, bool revoked) = vester.schedules(beneficiary);
        if (revoked) return; // already revoked, skip

        // All tokens leaving the vester on revoke = totalAmount - released
        // (split between beneficiary and owner, but both leave the vester)
        ghost_totalOut += totalAmount - released;

        vester.revoke(beneficiary);
    }

    /**
     * @dev Advance block time by a bounded amount.
     */
    function warpTime(uint256 secs) external {
        vm.warp(block.timestamp + bound(secs, 1 hours, 30 days));
    }

    function getBeneficiaries() external view returns (address[] memory) {
        return registeredBeneficiaries;
    }
}
