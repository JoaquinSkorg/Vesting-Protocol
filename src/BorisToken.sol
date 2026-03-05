// SPDX-License-Identifier: MIT

// Layout of Contract:
// version
// imports
// errors
// interfaces, libraries, contracts
// type declarations
// state variables
// events
// modifiers
// functions

// Layout of Functions:
// constructor
// external
// public
// internal
// private
// view & pure functions

pragma solidity ^0.8.18;

contract BorisToken {
    // -------------------------------------------------------------------------
    // Errors
    // -------------------------------------------------------------------------
    error BorisToken__InsufficientBalance();
    error BorisToken__InsufficientAllowance();

    mapping(address => uint256) private s_balances;
    mapping(address => mapping(address => uint256)) private s_allowances;

    uint256 public constant TOTAL_SUPPLY = 1000 ether;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor() {
        s_balances[msg.sender] = TOTAL_SUPPLY;
        emit Transfer(address(0), msg.sender, TOTAL_SUPPLY);
    }

    function name() public pure returns (string memory) {
        return "Boris";
    }

    function symbol() public pure returns (string memory) {
        return "BRS";
    }

    function decimals() public pure returns (uint8) {
        return 18;
    }

    function totalSupply() public view returns (uint256) {
        return TOTAL_SUPPLY;
    }

    function balanceOf(address _owner) public view returns (uint256) {
        return s_balances[_owner];
    }

    function allowance(address _owner, address _spender) public view returns (uint256) {
        return s_allowances[_owner][_spender];
    }

    function approve(address _spender, uint256 _amount) public returns (bool) {
        s_allowances[msg.sender][_spender] = _amount;
        emit Approval(msg.sender, _spender, _amount);
        return true;
    }

    function transfer(address _to, uint256 _amount) public returns (bool) {
        if (s_balances[msg.sender] < _amount) revert BorisToken__InsufficientBalance();
        s_balances[msg.sender] -= _amount;
        s_balances[_to] += _amount;
        emit Transfer(msg.sender, _to, _amount);
        return true;
    }

    function transferFrom(address _from, address _to, uint256 _amount) public returns (bool) {
        if (s_balances[_from] < _amount) revert BorisToken__InsufficientBalance();
        if (s_allowances[_from][msg.sender] < _amount) revert BorisToken__InsufficientAllowance();
        s_allowances[_from][msg.sender] -= _amount;
        s_balances[_from] -= _amount;
        s_balances[_to] += _amount;
        emit Transfer(_from, _to, _amount);
        return true;
    }
}
