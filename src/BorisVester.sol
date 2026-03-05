// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract BorisVester is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // -------------------------------------------------------------------------
    // Errors
    // -------------------------------------------------------------------------
    error BorisVester__BeneficiaryAlreadyExists();
    error BorisVester__NothingToClaim();
    error BorisVester__ScheduleNotRevocable();
    error BorisVester__AlreadyRevoked();
    error BorisVester__InvalidDuration();
    error BorisVester__AmountMustBeMoreThanZero();
    error BorisVester__NotABeneficiary();
    error BorisVester__NothingToSweep();
    error BorisVester__AmountTooLarge();
    error BorisVester__StartTimeTooLarge();
    error BorisVester__CliffTooLarge();
    error BorisVester__DurationTooLarge();

    // -------------------------------------------------------------------------
    // Type declarations
    // -------------------------------------------------------------------------
    /// @dev Packed into exactly 2 storage slots (field order preserved for ABI compatibility):
    ///   Slot 0: totalAmount (16 B) | startTime (8 B) | cliff (8 B)
    ///   Slot 1: duration (8 B) | released (16 B) | revocable (1 B) | revoked (1 B)
    struct VestingSchedule {
        uint128 totalAmount; // total tokens allocated
        uint64 startTime; // unix timestamp vesting begins
        uint64 cliff; // seconds before first release
        uint64 duration; // total vesting period in seconds
        uint128 released; // tokens already claimed
        bool revocable; // can owner cancel it
        bool revoked; // has it been cancelled
    }

    // -------------------------------------------------------------------------
    // State variables
    // -------------------------------------------------------------------------
    IERC20 public immutable i_token;
    mapping(address => VestingSchedule) public schedules;
    /// @dev Running total of tokens committed to active (non-revoked) schedules
    ///      that have not yet been released. Used by sweep() to protect beneficiary funds.
    uint256 public s_totalLiability;

    // -------------------------------------------------------------------------
    // Events
    // -------------------------------------------------------------------------
    event BeneficiaryAdded(
        address indexed beneficiary, uint256 amount, uint256 startTime, uint256 cliff, uint256 duration
    );
    event TokensClaimed(address indexed beneficiary, uint256 amount);
    event ScheduleRevoked(address indexed beneficiary, uint256 unreleasedAmount);
    event TokensSwept(address indexed to, uint256 amount);

    // -------------------------------------------------------------------------
    // Constructor
    // -------------------------------------------------------------------------
    constructor(address _token) Ownable(msg.sender) {
        i_token = IERC20(_token);
    }

    // -------------------------------------------------------------------------
    // External / Public functions
    // -------------------------------------------------------------------------

    /**
     * @notice Lock an allocation for a beneficiary (team member or investor).
     * @param _beneficiary  Recipient address
     * @param _amount       Total tokens to vest
     * @param _startTime    Unix timestamp when vesting starts
     * @param _cliff        Seconds after startTime before any tokens unlock
     * @param _duration     Total vesting duration in seconds (must be > cliff)
     * @param _revocable    Whether the owner can cancel the schedule
     */
    function addBeneficiary(
        address _beneficiary,
        uint256 _amount,
        uint256 _startTime,
        uint256 _cliff,
        uint256 _duration,
        bool _revocable
    ) external onlyOwner {
        if (_amount == 0) revert BorisVester__AmountMustBeMoreThanZero();
        if (_duration == 0 || _duration <= _cliff) revert BorisVester__InvalidDuration();
        if (schedules[_beneficiary].totalAmount != 0) revert BorisVester__BeneficiaryAlreadyExists();
        if (_amount > type(uint128).max) revert BorisVester__AmountTooLarge();
        if (_startTime > type(uint64).max) revert BorisVester__StartTimeTooLarge();
        if (_cliff > type(uint64).max) revert BorisVester__CliffTooLarge();
        if (_duration > type(uint64).max) revert BorisVester__DurationTooLarge();

        schedules[_beneficiary] = VestingSchedule({
            totalAmount: uint128(_amount),
            startTime: uint64(_startTime),
            cliff: uint64(_cliff),
            duration: uint64(_duration),
            released: 0,
            revocable: _revocable,
            revoked: false
        });

        s_totalLiability += _amount;
        i_token.safeTransferFrom(msg.sender, address(this), _amount);

        emit BeneficiaryAdded(_beneficiary, _amount, _startTime, _cliff, _duration);
    }

    /**
     * @notice Claim all currently vested tokens. Callable by the beneficiary.
     */
    function claim() external nonReentrant {
        VestingSchedule storage schedule = schedules[msg.sender];
        if (schedule.totalAmount == 0) revert BorisVester__NotABeneficiary();

        uint256 claimableAmount = claimable(msg.sender);
        if (claimableAmount == 0) revert BorisVester__NothingToClaim();

        schedule.released += uint128(claimableAmount);
        s_totalLiability -= claimableAmount;
        i_token.safeTransfer(msg.sender, claimableAmount);

        emit TokensClaimed(msg.sender, claimableAmount);
    }

    /**
     * @notice Cancel a revocable vesting schedule. Unvested tokens return to owner.
     * @param _beneficiary  Address whose schedule is being revoked
     */
    function revoke(address _beneficiary) external onlyOwner nonReentrant {
        VestingSchedule storage schedule = schedules[_beneficiary];
        if (schedule.totalAmount == 0) revert BorisVester__NotABeneficiary();
        if (!schedule.revocable) revert BorisVester__ScheduleNotRevocable();
        if (schedule.revoked) revert BorisVester__AlreadyRevoked();

        uint256 vested = _computeVested(schedule);
        uint256 unreleased = vested - schedule.released;
        uint256 refund = schedule.totalAmount - vested;

        // The entire outstanding liability for this schedule is now settled
        s_totalLiability -= uint256(schedule.totalAmount) - uint256(schedule.released);

        schedule.revoked = true;

        // Pay out anything vested but unclaimed to the beneficiary
        if (unreleased > 0) {
            schedule.released += uint128(unreleased);
            i_token.safeTransfer(_beneficiary, unreleased);
            emit TokensClaimed(_beneficiary, unreleased);
        }

        // Return unvested tokens to owner
        if (refund > 0) {
            i_token.safeTransfer(owner(), refund);
        }

        emit ScheduleRevoked(_beneficiary, refund);
    }

    /**
     * @notice Recover any tokens held by this contract that are not committed
     *         to an active vesting schedule (e.g. tokens sent here by mistake
     *         or via a direct transfer instead of addBeneficiary).
     * @param _to  Address to send the surplus tokens to.
     */
    function sweep(address _to) external onlyOwner nonReentrant {
        uint256 surplus = i_token.balanceOf(address(this)) - s_totalLiability;
        if (surplus == 0) revert BorisVester__NothingToSweep();
        i_token.safeTransfer(_to, surplus);
        emit TokensSwept(_to, surplus);
    }

    // -------------------------------------------------------------------------
    // View functions
    // -------------------------------------------------------------------------

    /**
     * @notice Total tokens vested so far (claimed + unclaimed).
     */
    function vestedAmount(address _beneficiary) public view returns (uint256) {
        return _computeVested(schedules[_beneficiary]);
    }

    /**
     * @notice Tokens available to claim right now.
     */
    function claimable(address _beneficiary) public view returns (uint256) {
        VestingSchedule storage schedule = schedules[_beneficiary];
        return _computeVested(schedule) - schedule.released;
    }

    // -------------------------------------------------------------------------
    // Internal functions
    // -------------------------------------------------------------------------

    /**
     * @dev Linear vesting math:
     *   - Returns 0 before cliff
     *   - Returns totalAmount after duration
     *   - Returns linear proportion in between
     */
    function _computeVested(VestingSchedule storage schedule) internal view returns (uint256) {
        if (schedule.revoked) {
            return schedule.released; // nothing more vests after revocation
        }

        uint256 cliffTime = uint256(schedule.startTime) + uint256(schedule.cliff);

        if (block.timestamp < cliffTime) {
            return 0;
        }

        if (block.timestamp >= uint256(schedule.startTime) + uint256(schedule.duration)) {
            return schedule.totalAmount;
        }

        return
            (uint256(schedule.totalAmount) * (block.timestamp - uint256(schedule.startTime)))
                / uint256(schedule.duration);
    }
}
