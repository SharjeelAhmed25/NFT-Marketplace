// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {MyNFT} from "../src/MyNFT.sol";
import {NFTMarketplace} from "../src/NFTMarketplace.sol";

contract NFTMarketplaceTest is Test {
    MyNFT internal nft;
    NFTMarketplace internal marketplace;
    address internal seller = makeAddr("seller");
    address internal buyer = makeAddr("buyer");
    uint256 internal tokenId;
    uint256 internal constant PRICE = 1 ether;

    function setUp() public {
        nft = new MyNFT();
        marketplace = new NFTMarketplace(250); // 2.5% fee, owner = this contract
        vm.deal(buyer, 10 ether);
        vm.deal(seller, 1 ether);

        vm.prank(seller);
        tokenId = nft.mint(seller, "ipfs://token-1");
    }

    function _list() internal {
        vm.startPrank(seller);
        nft.approve(address(marketplace), tokenId);
        marketplace.listItem(address(nft), tokenId, PRICE);
        vm.stopPrank();
    }

    // ---------- MyNFT ----------

    function test_Mint_AssignsOwnerAndURI() public view {
        assertEq(nft.ownerOf(tokenId), seller);
        assertEq(nft.balanceOf(seller), 1);
        assertEq(nft.tokenURI(tokenId), "ipfs://token-1");
        assertEq(nft.totalMinted(), 1);
    }

    function test_TransferFrom_MovesOwnership() public {
        vm.prank(seller);
        nft.transferFrom(seller, buyer, tokenId);
        assertEq(nft.ownerOf(tokenId), buyer);
        assertEq(nft.balanceOf(seller), 0);
        assertEq(nft.balanceOf(buyer), 1);
    }

    // ---------- Listing ----------

    function test_ListItem_StoresListing() public {
        _list();
        NFTMarketplace.Listing memory listing =
            marketplace.getListing(address(nft), tokenId);
        assertEq(listing.seller, seller);
        assertEq(listing.price, PRICE);
        // Non-custodial: NFT is still with the seller.
        assertEq(nft.ownerOf(tokenId), seller);
    }

    function test_ListItem_RevertsWithoutApproval() public {
        vm.prank(seller);
        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.MarketplaceNotApproved.selector,
                address(nft),
                tokenId
            )
        );
        marketplace.listItem(address(nft), tokenId, PRICE);
    }

    function test_ListItem_RevertsIfNotOwner() public {
        vm.prank(buyer);
        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.NotTokenOwner.selector, buyer, tokenId
            )
        );
        marketplace.listItem(address(nft), tokenId, PRICE);
    }

    function test_ListItem_RevertsOnZeroPriceAndDoubleListing() public {
        vm.startPrank(seller);
        nft.approve(address(marketplace), tokenId);
        vm.expectRevert(NFTMarketplace.PriceMustBeAboveZero.selector);
        marketplace.listItem(address(nft), tokenId, 0);

        marketplace.listItem(address(nft), tokenId, PRICE);
        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.AlreadyListed.selector, address(nft), tokenId
            )
        );
        marketplace.listItem(address(nft), tokenId, PRICE);
        vm.stopPrank();
    }

    // ---------- Buying ----------

    function test_BuyItem_TransfersNFTAndCreditsProceeds() public {
        _list();
        vm.prank(buyer);
        marketplace.buyItem{value: PRICE}(address(nft), tokenId);

        assertEq(nft.ownerOf(tokenId), buyer);
        // 2.5% fee on 1 ether = 0.025 ether; seller gets 0.975 ether.
        assertEq(marketplace.getProceeds(seller), 0.975 ether);
        assertEq(marketplace.getAccumulatedFees(), 0.025 ether);
        // Listing is removed after sale.
        assertEq(marketplace.getListing(address(nft), tokenId).price, 0);
    }

    function test_BuyItem_RefundsExtraETH() public {
        _list();
        uint256 buyerBefore = buyer.balance;
        vm.prank(buyer);
        marketplace.buyItem{value: 1.5 ether}(address(nft), tokenId);
        assertEq(buyer.balance, buyerBefore - PRICE);
    }

    function test_BuyItem_RevertsIfPriceNotMet() public {
        _list();
        vm.prank(buyer);
        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.PriceNotMet.selector, PRICE, 0.5 ether
            )
        );
        marketplace.buyItem{value: 0.5 ether}(address(nft), tokenId);
    }

    function test_BuyItem_RevertsIfNotListed() public {
        vm.prank(buyer);
        vm.expectRevert(
            abi.encodeWithSelector(
                NFTMarketplace.NotListed.selector, address(nft), tokenId
            )
        );
        marketplace.buyItem{value: PRICE}(address(nft), tokenId);
    }

    // ---------- Cancel / update ----------

    function test_CancelListing_RemovesListing() public {
        _list();
        vm.prank(seller);
        marketplace.cancelListing(address(nft), tokenId);
        assertEq(marketplace.getListing(address(nft), tokenId).price, 0);
        assertEq(nft.ownerOf(tokenId), seller);
    }

    function test_CancelListing_OnlySeller() public {
        _list();
        vm.prank(buyer);
        vm.expectRevert(
            abi.encodeWithSelector(NFTMarketplace.NotSeller.selector, buyer)
        );
        marketplace.cancelListing(address(nft), tokenId);
    }

    function test_UpdatePrice_ChangesListingPrice() public {
        _list();
        vm.prank(seller);
        marketplace.updatePrice(address(nft), tokenId, 2 ether);
        assertEq(marketplace.getListing(address(nft), tokenId).price, 2 ether);
    }

    // ---------- Withdrawals ----------

    function test_WithdrawProceeds_PaysSeller() public {
        _list();
        vm.prank(buyer);
        marketplace.buyItem{value: PRICE}(address(nft), tokenId);

        uint256 sellerBefore = seller.balance;
        vm.prank(seller);
        marketplace.withdrawProceeds();

        assertEq(seller.balance, sellerBefore + 0.975 ether);
        assertEq(marketplace.getProceeds(seller), 0);
    }

    function test_WithdrawProceeds_RevertsWhenEmpty() public {
        vm.prank(seller);
        vm.expectRevert(NFTMarketplace.NoProceeds.selector);
        marketplace.withdrawProceeds();
    }

    function test_WithdrawFees_OnlyOwner() public {
        _list();
        vm.prank(buyer);
        marketplace.buyItem{value: PRICE}(address(nft), tokenId);

        vm.prank(buyer);
        vm.expectRevert(
            abi.encodeWithSelector(NFTMarketplace.NotOwner.selector, buyer)
        );
        marketplace.withdrawFees();

        uint256 ownerBefore = address(this).balance;
        marketplace.withdrawFees(); // owner is this test contract
        assertEq(address(this).balance, ownerBefore + 0.025 ether);
        assertEq(marketplace.getAccumulatedFees(), 0);
    }

    receive() external payable {}
}
