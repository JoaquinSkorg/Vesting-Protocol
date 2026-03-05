// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Script} from "forge-std/Script.sol";
import {BorisToken} from "src/BorisToken.sol";

contract DeployBorisToken is Script {
    uint256 public constant TOTAL_SUPPLY = 1000 ether;

    function run() external returns (BorisToken) {
        vm.startBroadcast();
        BorisToken brs = new BorisToken();
        vm.stopBroadcast();
        return brs;
    }
}
