// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {MyNFT} from "../src/MyNFT.sol";
import {NFTMarketplace} from "../src/NFTMarketplace.sol";

contract Deploy is Script {
    function run() external {
        vm.startBroadcast();
        MyNFT nft = new MyNFT();
        NFTMarketplace marketplace = new NFTMarketplace(250); // 2.5% fee
        console.log("MyNFT deployed at:", address(nft));
        console.log("NFTMarketplace deployed at:", address(marketplace));
        vm.stopBroadcast();
    }
}
