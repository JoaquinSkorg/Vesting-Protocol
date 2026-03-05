// SPDX-License-Identifier: MIT

pragma solidity ^0.8.18;

import {Script} from "forge-std/Script.sol";
import {BorisToken} from "src/BorisToken.sol";
import {BorisVester} from "src/BorisVester.sol";

/**
 * @notice Deploys BorisToken + BorisVester together in a single broadcast so
 *         Etherscan can link them as one protocol.
 *
 *         Token supply (1 000 BRS) stays with the deployer after deployment.
 *         Use BorisVester.addBeneficiary() to assign vesting schedules —
 *         that function pulls the exact amount per schedule via safeTransferFrom,
 *         keeping the vester's balance always equal to its committed liabilities.
 *
 *         Do NOT send tokens directly to the vester; any accidental transfer can
 *         be recovered by the owner via BorisVester.sweep().
 */
contract DeployProtocol is Script {
    function run() external returns (BorisToken token, BorisVester vester) {
        vm.startBroadcast();

        // 1. Deploy the token – constructor mints total supply to broadcaster.
        token = new BorisToken();

        // 2. Deploy the vester, wired to the token.
        //    Vesting schedules are added post-deploy via addBeneficiary().
        vester = new BorisVester(address(token));

        vm.stopBroadcast();
    }
}
