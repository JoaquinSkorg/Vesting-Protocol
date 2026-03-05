// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {Test, console} from "forge-std/Test.sol";
import {BorisVester} from "src/BorisVester.sol";
import {BorisToken} from "src/BorisToken.sol";

contract BorisVesterTest is Test {
    BorisToken token;
    BorisVester vester;

    address public David = makeAddr("David"); // deployer
    address public Josh = makeAddr("Josh"); // beneficiary
    address public Sue = makeAddr("Sue"); // second beneficiary
    address public stranger = makeAddr("stranger"); // unauthorized caller

    uint256 public constant VESTING_AMOUNT = 100 ether;
    uint256 public constant CLIFF = 30 days;
    uint256 public constant DURATION = 365 days;

    function setUp() public {
        vm.startPrank(David);

        token = new BorisToken();
        vester = new BorisVester(address(token));

        // Approve the vester to pull tokens from David on addBeneficiary calls
        token.approve(address(vester), type(uint256).max);

        vm.stopPrank();
    }

    // =========================================================================
    // Helper functions
    // =========================================================================

    /// @dev Adds a vesting schedule for `Josh` starting at the current block.
    function _addJoshSchedule(bool revocable) internal {
        vm.prank(David);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, block.timestamp, CLIFF, DURATION, revocable);
    }

    // =========================================================================
    // addBeneficiary
    // =========================================================================

    function testAddBeneficiarySuccess() public {
        _addJoshSchedule(true);

        (
            uint256 totalAmount,
            uint256 startTime,
            uint256 cliff,
            uint256 duration,
            uint256 released,
            bool revocable,
            bool revoked
        ) = vester.schedules(Josh);

        assertEq(totalAmount, VESTING_AMOUNT);
        assertEq(startTime, block.timestamp);
        assertEq(cliff, CLIFF);
        assertEq(duration, DURATION);
        assertEq(released, 0);
        assertTrue(revocable);
        assertFalse(revoked);
    }

    function testAddBeneficiaryTransfersTokensToVester() public {
        uint256 DavidBalanceBefore = token.balanceOf(David);
        _addJoshSchedule(false);

        assertEq(token.balanceOf(address(vester)), VESTING_AMOUNT);
        assertEq(token.balanceOf(David), DavidBalanceBefore - VESTING_AMOUNT);
    }

    function testAddBeneficiaryEmitsBeneficiaryAdded() public {
        uint256 startTime = block.timestamp;

        vm.expectEmit(true, false, false, true);
        emit BorisVester.BeneficiaryAdded(Josh, VESTING_AMOUNT, startTime, CLIFF, DURATION);

        vm.prank(David);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, startTime, CLIFF, DURATION, false);
    }

    function testAddBeneficiaryRevertsIfNotOwner() public {
        vm.prank(stranger);
        vm.expectRevert();
        vester.addBeneficiary(Josh, VESTING_AMOUNT, block.timestamp, CLIFF, DURATION, false);
    }

    function testAddBeneficiaryRevertsIfAmountIsZero() public {
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__AmountMustBeMoreThanZero.selector);
        vester.addBeneficiary(Josh, 0, block.timestamp, CLIFF, DURATION, false);
    }

    function testAddBeneficiaryRevertsIfDurationIsZero() public {
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__InvalidDuration.selector);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, block.timestamp, 0, 0, false);
    }

    function testAddBeneficiaryRevertsIfDurationEqualsCliff() public {
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__InvalidDuration.selector);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, block.timestamp, CLIFF, CLIFF, false);
    }

    function testAddBeneficiaryRevertsIfDurationLessThanCliff() public {
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__InvalidDuration.selector);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, block.timestamp, CLIFF, CLIFF - 1, false);
    }

    function testAddBeneficiaryRevertsIfBeneficiaryAlreadyExists() public {
        _addJoshSchedule(false);

        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__BeneficiaryAlreadyExists.selector);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, block.timestamp, CLIFF, DURATION, false);
    }

    // =========================================================================
    // vestedAmount / claimable  (view functions without side effects)
    // =========================================================================

    function testVestedAmountIsZeroBeforeCliff() public {
        _addJoshSchedule(false);
        // warp to just before cliff ends
        vm.warp(block.timestamp + CLIFF - 1);
        assertEq(vester.vestedAmount(Josh), 0);
    }

    function testVestedAmountIsZeroAtCliffStart() public {
        _addJoshSchedule(false);
        // exactly at startTime, cliff not reached
        assertEq(vester.vestedAmount(Josh), 0);
    }

    function testVestedAmountAfterFullDuration() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);
        vm.warp(start + DURATION);
        assertEq(vester.vestedAmount(Josh), VESTING_AMOUNT);
    }

    function testVestedAmountAfterFullDurationPlusExtra() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);
        vm.warp(start + DURATION + 100 days);
        assertEq(vester.vestedAmount(Josh), VESTING_AMOUNT);
    }

    function testVestedAmountIsLinearDuringVesting() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);

        // Warp to exactly halfway through the vesting duration
        vm.warp(start + DURATION / 2);
        uint256 expectedVested = (VESTING_AMOUNT * (DURATION / 2)) / DURATION;
        assertEq(vester.vestedAmount(Josh), expectedVested);
    }

    function testClaimableIsZeroBeforeCliff() public {
        _addJoshSchedule(false);
        vm.warp(block.timestamp + CLIFF - 1);
        assertEq(vester.claimable(Josh), 0);
    }

    function testClaimableDecreasesAfterClaim() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);

        vm.warp(start + DURATION / 2);
        uint256 claimableBefore = vester.claimable(Josh);

        vm.prank(Josh);
        vester.claim();

        assertEq(vester.claimable(Josh), 0);
        // Total vested shouldn't reset after claim
        assertEq(vester.vestedAmount(Josh), claimableBefore);
    }

    // =========================================================================
    // claim
    // =========================================================================

    function testClaimRevertsIfNotBeneficiary() public {
        vm.prank(stranger);
        vm.expectRevert(BorisVester.BorisVester__NotABeneficiary.selector);
        vester.claim();
    }

    function testClaimRevertsBeforeCliff() public {
        _addJoshSchedule(false);
        vm.warp(block.timestamp + CLIFF - 1 seconds);

        vm.prank(Josh);
        vm.expectRevert(BorisVester.BorisVester__NothingToClaim.selector);
        vester.claim();
    }

    function testClaimRevertsWhenNothingLeft() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);
        vm.warp(start + DURATION);

        // Claim everything
        vm.prank(Josh);
        vester.claim();

        // Try to claim again
        vm.prank(Josh);
        vm.expectRevert(BorisVester.BorisVester__NothingToClaim.selector);
        vester.claim();
    }

    function testClaimAfterCliffTransfersCorrectAmount() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);

        vm.warp(start + CLIFF + 1);
        uint256 expectedClaimable = vester.claimable(Josh);
        assertTrue(expectedClaimable > 0);

        uint256 JoshBalanceBefore = token.balanceOf(Josh);

        vm.prank(Josh);
        vester.claim();

        assertEq(token.balanceOf(Josh), JoshBalanceBefore + expectedClaimable);
    }

    function testClaimFullAmountAfterVestingComplete() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);
        vm.warp(start + DURATION);

        vm.prank(Josh);
        vester.claim();

        assertEq(token.balanceOf(Josh), VESTING_AMOUNT);
    }

    function testClaimUpdatesReleasedInSchedule() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);
        vm.warp(start + DURATION);

        vm.prank(Josh);
        vester.claim();

        (,,,, uint256 released,,) = vester.schedules(Josh);
        assertEq(released, VESTING_AMOUNT);
    }

    function testClaimEmitsTokensClaimed() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);
        vm.warp(start + DURATION);

        vm.expectEmit(true, false, false, true);
        emit BorisVester.TokensClaimed(Josh, VESTING_AMOUNT);

        vm.prank(Josh);
        vester.claim();
    }

    function testClaimPartialThenClaimRemainder() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);

        // First claim at the halfway point
        vm.warp(start + DURATION / 2);
        vm.prank(Josh);
        vester.claim();

        uint256 JoshBalAfterFirstClaim = token.balanceOf(Josh);
        assertTrue(JoshBalAfterFirstClaim > 0);

        // Second claim after full duration
        vm.warp(start + DURATION);
        vm.prank(Josh);
        vester.claim();

        assertEq(token.balanceOf(Josh), VESTING_AMOUNT);
    }

    // =========================================================================
    // revoke
    // =========================================================================

    function testRevokeRevertsIfNotOwner() public {
        _addJoshSchedule(true);

        vm.prank(stranger);
        vm.expectRevert();
        vester.revoke(Josh);
    }

    function testRevokeRevertsIfNotBeneficiary() public {
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__NotABeneficiary.selector);
        vester.revoke(stranger);
    }

    function testRevokeRevertsIfNotRevocable() public {
        _addJoshSchedule(false); // revocable = false

        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__ScheduleNotRevocable.selector);
        vester.revoke(Josh);
    }

    function testRevokeRevertsIfAlreadyRevoked() public {
        _addJoshSchedule(true);

        vm.prank(David);
        vester.revoke(Josh);

        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__AlreadyRevoked.selector);
        vester.revoke(Josh);
    }

    function testRevokeBeforeCliffReturnsAllTokensToOwner() public {
        uint256 DavidBalanceBefore = token.balanceOf(David);
        _addJoshSchedule(true);

        // Revoke before cliff: nothing vested yet
        vm.prank(David);
        vester.revoke(Josh);

        // Josh gets nothing, David gets all back
        assertEq(token.balanceOf(Josh), 0);
        assertEq(token.balanceOf(David), DavidBalanceBefore);
    }

    function testRevokeAtHalfwayPaysVestedToJosh() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(true);

        vm.warp(start + DURATION / 2);
        uint256 vestedAtRevoke = vester.vestedAmount(Josh);
        uint256 expectedRefund = VESTING_AMOUNT - vestedAtRevoke;

        uint256 DavidBalanceBefore = token.balanceOf(David);

        vm.prank(David);
        vester.revoke(Josh);

        // Josh receives her vested-but-unclaimed amount
        assertEq(token.balanceOf(Josh), vestedAtRevoke);
        // David receives the unvested portion
        assertEq(token.balanceOf(David), DavidBalanceBefore + expectedRefund);
    }

    function testRevokeAfterPartialClaimPaysUnclaimedVestedToJosh() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(true);

        // Josh claims at the halfway point
        vm.warp(start + DURATION / 2);
        vm.prank(Josh);
        vester.claim();
        uint256 JoshBalAfterClaim = token.balanceOf(Josh);

        // David revokes at the same warp point; Josh has already claimed vested amount
        uint256 DavidBalanceBefore = token.balanceOf(David);
        vm.prank(David);
        vester.revoke(Josh);

        // Josh should receive 0 extra (all vested already claimed)
        assertEq(token.balanceOf(Josh), JoshBalAfterClaim);
        // David receives unvested portion
        assertEq(token.balanceOf(David), DavidBalanceBefore + (VESTING_AMOUNT - JoshBalAfterClaim));
    }

    function testRevokeMarksScheduleAsRevoked() public {
        _addJoshSchedule(true);

        vm.prank(David);
        vester.revoke(Josh);

        (,,,,,, bool revoked) = vester.schedules(Josh);
        assertTrue(revoked);
    }

    function testRevokeEmitsScheduleRevoked() public {
        _addJoshSchedule(true);

        // Revoke before cliff => full refund
        vm.expectEmit(true, false, false, true);
        emit BorisVester.ScheduleRevoked(Josh, VESTING_AMOUNT);

        vm.prank(David);
        vester.revoke(Josh);
    }

    function testVestedAmountDoesNotGrowAfterRevoke() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(true);

        vm.warp(start + DURATION / 2);
        vm.prank(David);
        vester.revoke(Josh);

        uint256 vestedAtRevoke = vester.vestedAmount(Josh);

        // Warp far into the future — vested amount must stay the same
        vm.warp(start + DURATION * 2);
        assertEq(vester.vestedAmount(Josh), vestedAtRevoke);
    }

    function testClaimAfterRevokeRevertsNothingToClaim() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(true);

        // Revoke at halfway — unvested tokens go to David, vested go to Josh
        vm.warp(start + DURATION / 2);
        vm.prank(David);
        vester.revoke(Josh);

        // Josh tries to claim again after revoke
        vm.prank(Josh);
        vm.expectRevert(BorisVester.BorisVester__NothingToClaim.selector);
        vester.claim();
    }

    // =========================================================================
    // Multiple beneficiaries
    // =========================================================================

    function testMultipleBeneficiariesIndependent() public {
        uint256 start = block.timestamp;
        vm.startPrank(David);
        vester.addBeneficiary(Josh, VESTING_AMOUNT, start, CLIFF, DURATION, false);
        vester.addBeneficiary(Sue, VESTING_AMOUNT * 2, start, CLIFF, DURATION * 2, true);
        vm.stopPrank();

        assertEq(token.balanceOf(address(vester)), VESTING_AMOUNT * 3);

        vm.warp(start + DURATION);

        // Josh should be fully vested
        assertEq(vester.vestedAmount(Josh), VESTING_AMOUNT);

        // Sue's vesting runs 2x longer; at DURATION only half is vested
        assertEq(vester.vestedAmount(Sue), VESTING_AMOUNT); // 2000 * 365/730 = 1000

        // Claiming Josh should not affect Sue
        vm.prank(Josh);
        vester.claim();
        assertEq(token.balanceOf(Josh), VESTING_AMOUNT);
    }

    // =========================================================================
    // sweep
    // =========================================================================

    /// @dev Helper: transfer tokens directly to vester, bypassing addBeneficiary.
    function _directSend(uint256 amount) internal {
        vm.prank(David);
        token.transfer(address(vester), amount);
    }

    function testSweepRevertsIfNotOwner() public {
        _directSend(50 ether);

        vm.prank(stranger);
        vm.expectRevert();
        vester.sweep(stranger);
    }

    function testSweepRevertsIfNothingToSweep() public {
        // Vester is empty and has no scheduled liability
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__NothingToSweep.selector);
        vester.sweep(David);
    }

    function testSweepRecoversDirect_Transfer() public {
        uint256 sendAmount = 50 ether;
        _directSend(sendAmount);

        uint256 davidBefore = token.balanceOf(David);

        vm.prank(David);
        vester.sweep(David);

        assertEq(token.balanceOf(David), davidBefore + sendAmount);
        assertEq(token.balanceOf(address(vester)), 0);
    }

    function testSweepDoesNotTouchScheduledTokens() public {
        _addJoshSchedule(false); // 100 BRS locked in a schedule
        _directSend(30 ether); // 30 BRS sent directly (surplus)

        uint256 davidBefore = token.balanceOf(David);

        vm.prank(David);
        vester.sweep(David);

        // Only the surplus 30 BRS should return to David
        assertEq(token.balanceOf(David), davidBefore + 30 ether);
        // The vester still holds exactly the scheduled 100 BRS
        assertEq(token.balanceOf(address(vester)), VESTING_AMOUNT);
    }

    function testSweepAfterAllClaimed() public {
        uint256 start = block.timestamp;
        _addJoshSchedule(false);

        // Josh claims everything
        vm.warp(start + DURATION);
        vm.prank(Josh);
        vester.claim();

        // Nothing left to sweep — schedule liability is zero, balance is zero
        vm.prank(David);
        vm.expectRevert(BorisVester.BorisVester__NothingToSweep.selector);
        vester.sweep(David);
    }

    function testSweepEmitsTokensSwept() public {
        uint256 sendAmount = 10 ether;
        _directSend(sendAmount);

        vm.expectEmit(true, false, false, true);
        emit BorisVester.TokensSwept(David, sendAmount);

        vm.prank(David);
        vester.sweep(David);
    }

    function testSweepAfterRevoke() public {
        _addJoshSchedule(true); // 100 BRS scheduled
        _directSend(20 ether); // 20 BRS surplus

        // Revoke before cliff – all 100 BRS refunded to David inside revoke()
        vm.prank(David);
        vester.revoke(Josh);

        // Vester now holds 20 BRS surplus (the revoke already returned 100 BRS)
        uint256 davidBefore = token.balanceOf(David);

        vm.prank(David);
        vester.sweep(David);

        assertEq(token.balanceOf(David), davidBefore + 20 ether);
        assertEq(token.balanceOf(address(vester)), 0);
    }
}
