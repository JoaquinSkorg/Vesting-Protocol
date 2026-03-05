// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test, StdInvariant} from "forge-std/Test.sol";
import {Handler} from "test/invariant/Handler.sol";
import {BorisVester} from "src/BorisVester.sol";
import {BorisToken} from "src/BorisToken.sol";

/**
 * @title BorisVesterInvariantTest
 * @notice Stateful fuzz (invariant) tests for BorisVester.
 *
 * Setup
 * -----
 *  1. David deploys BorisToken  → David receives 1 000 BRS.
 *  2. Handler is deployed       → Handler deploys BorisVester and becomes its
 *                                 Ownable owner; vester gets infinite approval.
 *  3. David transfers all BRS to the Handler so it can fund schedules.
 *  4. Only the Handler is fuzzed (targetContract).
 *
 * Invariants
 * ----------
 *  1. Token conservation       – every token deposited is either still held by
 *                                the vester or was paid out.
 *  2. Released ≤ totalAmount   – no beneficiary can extract more than allocated.
 *  3. Vested ≤ totalAmount     – linear computation stays within bounds.
 *  4. Claimable consistency    – claimable(b) + released == vestedAmount(b).
 *  5. Revoked schedules frozen – vestedAmount stays equal to released after revocation.
 *  6. Vester covers liabilities– vester balance ≥ sum of unreleased non-revoked amounts.
 */
contract BorisVesterInvariantTest is StdInvariant, Test {
    Handler public handler;
    BorisVester public vester;
    BorisToken public token;

    address public David = makeAddr("David");

    function setUp() public {
        vm.prank(David);
        token = new BorisToken();

        handler = new Handler(token);

        uint256 totalSupply = token.balanceOf(David);
        vm.prank(David);
        token.transfer(address(handler), totalSupply);

        vester = handler.vester();

        targetContract(address(handler));
    }

    /// @notice Every BRS token deposited into the vester is either still held
    ///         by the vester contract or has already been paid out.
    function invariant_tokenConservation() public view {
        assertEq(
            token.balanceOf(address(vester)) + handler.ghost_totalOut(),
            handler.ghost_totalDeposited(),
            "Invariant broken: tokens created or destroyed"
        );
    }

    /// @notice Consolidated per-beneficiary checks in a single loop to minimise
    ///         SLOADs and getBeneficiaries() array allocations.
    ///         Verifies in one pass:
    ///          - released ≤ totalAmount
    ///          - vestedAmount ≤ totalAmount
    ///          - claimable + released == vestedAmount
    ///          - revoked schedules no longer accrue
    ///          - vester balance ≥ sum of outstanding liabilities
    function invariant_perBeneficiaryChecks() public view {
        address[] memory bens = handler.getBeneficiaries();
        uint256 totalLiability;
        for (uint256 i = 0; i < bens.length; i++) {
            address ben = bens[i];
            (uint256 totalAmount,,,, uint256 released,, bool revoked) = vester.schedules(ben);
            uint256 vested = vester.vestedAmount(ben);

            assertLe(released, totalAmount, "Invariant broken: released > totalAmount");
            assertLe(vested, totalAmount, "Invariant broken: vestedAmount > totalAmount");
            assertEq(vester.claimable(ben) + released, vested, "Invariant broken: claimable + released != vestedAmount");

            if (revoked) {
                assertEq(vested, released, "Invariant broken: revoked schedule still accruing tokens");
            } else {
                totalLiability += totalAmount - released;
            }
        }
        assertGe(
            token.balanceOf(address(vester)),
            totalLiability,
            "Invariant broken: vester balance < outstanding liabilities"
        );
    }
}
