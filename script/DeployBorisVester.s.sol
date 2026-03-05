// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Script} from "forge-std/Script.sol";
import {BorisVester} from "src/BorisVester.sol";

contract DeployBorisVester is Script {
    // Address of the already-deployed BorisToken on Sepolia.
    // Override via BORIS_TOKEN_ADDRESS env var when deploying to other networks.
    address public constant TOKEN_ADDRESS = 0x8389cdb3Fd98a81D43509c52F8a6D10d889f93d4;

    function run() external returns (BorisVester) {
        address tokenAddress = vm.envOr("BORIS_TOKEN_ADDRESS", TOKEN_ADDRESS);

        vm.startBroadcast();
        BorisVester vester = new BorisVester(tokenAddress);
        vm.stopBroadcast();

        return vester;
    }
}
