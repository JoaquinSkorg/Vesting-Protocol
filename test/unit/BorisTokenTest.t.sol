// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {BorisToken} from "src/BorisToken.sol";
import {Test, console} from "forge-std/Test.sol";

contract BorisTokenTest is Test {
    BorisToken public boris;

    address public david = makeAddr("David");
    address public josh = makeAddr("Josh");
    address public sue = makeAddr("Sue");

    uint256 public constant TOTAL_SUPPLY = 1000 ether;
    uint256 public constant TRANSFER_AMOUNT = 100 ether;

    function setUp() public {
        vm.prank(david);
        boris = new BorisToken();
    }

    function testInitialSupply() public {
        uint256 totalSupply = boris.totalSupply();
        assertEq(totalSupply, 1000 ether);
    }

    function testInitialBalance() public {
        uint256 balance = boris.balanceOf(david);
        assertEq(balance, 1000 ether);
    }

    ///////////////////////
    // Constructor Tests //
    ///////////////////////

    function testTotalSupplyIsMintedToDeployer() public view {
        assertEq(boris.balanceOf(david), TOTAL_SUPPLY);
    }

    function testTotalSupplyIsCorrect() public view {
        assertEq(boris.totalSupply(), TOTAL_SUPPLY);
    }

    function testConstructorEmitsTransferFromZeroAddress() public {
        vm.expectEmit(true, true, false, true);
        emit BorisToken.Transfer(address(0), david, TOTAL_SUPPLY);
        vm.prank(david);
        new BorisToken();
    }

    /////////////////////
    // balanceOf Tests //
    /////////////////////

    function testBalanceOfReturnsCorrectBalance() public view {
        assertEq(boris.balanceOf(david), TOTAL_SUPPLY);
    }

    function testBalanceOfReturnsZeroForNewAddress() public view {
        assertEq(boris.balanceOf(josh), 0);
    }

    /////////////////////
    // transfer Tests  //
    /////////////////////

    function testTransferSuccess() public {
        vm.prank(david);
        bool success = boris.transfer(josh, TRANSFER_AMOUNT);
        assertTrue(success);
    }

    function testTransferUpdatesBalances() public {
        uint256 joshInitialBalance = boris.balanceOf(josh);
        vm.prank(david);
        boris.transfer(josh, TRANSFER_AMOUNT);

        assertEq(boris.balanceOf(david), TOTAL_SUPPLY - TRANSFER_AMOUNT);
        assertEq(boris.balanceOf(josh), TRANSFER_AMOUNT + joshInitialBalance);
    }

    function testTransferEmitsEvent() public {
        vm.expectEmit(true, true, false, true);
        emit BorisToken.Transfer(david, josh, TRANSFER_AMOUNT);

        vm.prank(david);
        boris.transfer(josh, TRANSFER_AMOUNT);
    }

    function testTransferRevertsIfInsufficientBalance() public {
        vm.prank(josh); // josh has 0 balance
        vm.expectRevert(BorisToken.BorisToken__InsufficientBalance.selector);
        boris.transfer(sue, TRANSFER_AMOUNT);
    }

    function testTransferFullBalanceSuccess() public {
        vm.prank(david);
        boris.transfer(josh, TOTAL_SUPPLY);

        assertEq(boris.balanceOf(david), 0);
        assertEq(boris.balanceOf(josh), TOTAL_SUPPLY);
    }

    /////////////////////
    // approve Tests   //
    /////////////////////

    function testApproveSuccess() public {
        vm.prank(david);
        bool success = boris.approve(josh, TRANSFER_AMOUNT);
        assertTrue(success);
    }

    function testApproveSetsAllowanceCorrectly() public {
        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);

        assertEq(boris.allowance(david, josh), TRANSFER_AMOUNT);
    }

    function testApproveEmitsEvent() public {
        vm.expectEmit(true, true, false, true);
        emit BorisToken.Approval(david, josh, TRANSFER_AMOUNT);

        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);
    }

    function testApproveOverwritesPreviousAllowance() public {
        vm.startPrank(david);
        boris.approve(josh, TRANSFER_AMOUNT);
        boris.approve(josh, 50 ether);
        vm.stopPrank();

        assertEq(boris.allowance(david, josh), 50 ether);
    }

    function testApproveZeroAmountAllowed() public {
        vm.prank(david);
        boris.approve(josh, 0);

        assertEq(boris.allowance(david, josh), 0);
    }

    //////////////////////////
    // transferFrom Tests   //
    //////////////////////////

    function testTransferFromSuccess() public {
        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);

        vm.prank(josh);
        bool success = boris.transferFrom(david, sue, TRANSFER_AMOUNT);
        assertTrue(success);
    }

    function testTransferFromUpdatesBalances() public {
        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);

        vm.prank(josh);
        boris.transferFrom(david, sue, TRANSFER_AMOUNT);

        assertEq(boris.balanceOf(david), TOTAL_SUPPLY - TRANSFER_AMOUNT);
        assertEq(boris.balanceOf(sue), TRANSFER_AMOUNT);
    }

    function testTransferFromDecreasesAllowance() public {
        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);

        vm.prank(josh);
        boris.transferFrom(david, sue, TRANSFER_AMOUNT);

        assertEq(boris.allowance(david, josh), 0);
    }

    function testTransferFromEmitsEvent() public {
        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);

        vm.expectEmit(true, true, false, true);
        emit BorisToken.Transfer(david, sue, TRANSFER_AMOUNT);

        vm.prank(josh);
        boris.transferFrom(david, sue, TRANSFER_AMOUNT);
    }

    function testTransferFromRevertsIfInsufficientAllowance() public {
        // No approval given
        vm.prank(josh);
        vm.expectRevert(BorisToken.BorisToken__InsufficientAllowance.selector);
        boris.transferFrom(david, sue, TRANSFER_AMOUNT);
    }

    function testTransferFromRevertsIfInsufficientBalance() public {
        vm.prank(josh);
        boris.approve(sue, TRANSFER_AMOUNT); // josh approves sue, but josh has 0 balance

        vm.prank(sue);
        vm.expectRevert(BorisToken.BorisToken__InsufficientBalance.selector);
        boris.transferFrom(josh, sue, TRANSFER_AMOUNT);
    }

    function testTransferFromPartialAllowanceUsed() public {
        vm.prank(david);
        boris.approve(josh, TOTAL_SUPPLY);

        vm.prank(josh);
        boris.transferFrom(david, sue, TRANSFER_AMOUNT);

        assertEq(boris.allowance(david, josh), TOTAL_SUPPLY - TRANSFER_AMOUNT);
    }

    /////////////////////
    // allowance Tests //
    /////////////////////

    function testAllowanceDefaultIsZero() public view {
        assertEq(boris.allowance(david, josh), 0);
    }

    function testAllowanceReturnsCorrectAfterApproval() public {
        vm.prank(david);
        boris.approve(josh, TRANSFER_AMOUNT);

        assertEq(boris.allowance(david, josh), TRANSFER_AMOUNT);
    }
}

