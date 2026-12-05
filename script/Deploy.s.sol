// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {PayProofVault} from "../src/PayProofVault.sol";
import {MockUSD8} from "../src/MockUSD8.sol";

/// @notice Deploy PayProofVault.
/// @dev Aevum testnet:  TUSD8 defaults to the real tUSD8 address.
///      Local anvil:    set MOCK=1 to deploy MockUSD8 first and fund the vault.
///      Env: PRIVATE_KEY (deployer/owner), AGENT (agent address; defaults to deployer),
///           PER_PAYMENT_CAP / DAILY_CAP in tUSD8 base units (defaults 10 / 25 tUSD8).
contract Deploy is Script {
    address internal constant AEVUM_TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external returns (PayProofVault vault, address tokenAddr) {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(pk);
        address agentAddr = vm.envOr("AGENT", deployer);
        uint256 perPaymentCap = vm.envOr("PER_PAYMENT_CAP", uint256(10_000_000));
        uint256 dailyCap = vm.envOr("DAILY_CAP", uint256(25_000_000));
        bool mock = vm.envOr("MOCK", false);

        vm.startBroadcast(pk);
        if (mock) {
            MockUSD8 m = new MockUSD8();
            tokenAddr = address(m);
            vault = new PayProofVault(tokenAddr, agentAddr, perPaymentCap, dailyCap);
            m.mint(address(vault), 100_000_000); // 100 mock tUSD8 for local demo
        } else {
            tokenAddr = vm.envOr("TUSD8", AEVUM_TUSD8);
            vault = new PayProofVault(tokenAddr, agentAddr, perPaymentCap, dailyCap);
        }
        vm.stopBroadcast();
    }
}
