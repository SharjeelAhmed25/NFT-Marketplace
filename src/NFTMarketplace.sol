// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC721} from "./IERC721.sol";

/// @title NFTMarketplace
/// @notice A non-custodial NFT marketplace. Sellers list their ERC721 NFTs
///         for a price in ETH; the NFT stays in the seller's wallet until
///         it is sold. On purchase, the marketplace transfers the NFT to
///         the buyer and credits the seller's proceeds (minus the
///         marketplace fee), which the seller can withdraw later
///         (pull-payment pattern).
contract NFTMarketplace {
    struct Listing {
        address seller;
        uint256 price;
    }

    address public immutable owner;
    /// @notice Marketplace fee in basis points (250 = 2.5%).
    uint256 public immutable feeBps;
    uint256 public constant MAX_FEE_BPS = 1000; // 10%

    mapping(address nft => mapping(uint256 tokenId => Listing)) private _listings;
    mapping(address seller => uint256) private _proceeds;
    uint256 private _accumulatedFees;

    bool private _locked;

    event ItemListed(
        address indexed seller,
        address indexed nft,
        uint256 indexed tokenId,
        uint256 price
    );
    event ItemBought(
        address indexed buyer,
        address indexed nft,
        uint256 indexed tokenId,
        uint256 price
    );
    event ListingCancelled(
        address indexed seller, address indexed nft, uint256 indexed tokenId
    );
    event PriceUpdated(
        address indexed seller,
        address indexed nft,
        uint256 indexed tokenId,
        uint256 newPrice
    );
    event ProceedsWithdrawn(address indexed seller, uint256 amount);
    event FeesWithdrawn(address indexed owner, uint256 amount);

    error NotOwner(address caller);
    error FeeTooHigh(uint256 feeBps);
    error PriceMustBeAboveZero();
    error NotTokenOwner(address caller, uint256 tokenId);
    error MarketplaceNotApproved(address nft, uint256 tokenId);
    error AlreadyListed(address nft, uint256 tokenId);
    error NotListed(address nft, uint256 tokenId);
    error NotSeller(address caller);
    error PriceNotMet(uint256 price, uint256 sent);
    error NoProceeds();
    error NoFees();
    error TransferFailed();
    error ReentrantCall();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    modifier nonReentrant() {
        if (_locked) revert ReentrantCall();
        _locked = true;
        _;
        _locked = false;
    }

    constructor(uint256 _feeBps) {
        if (_feeBps > MAX_FEE_BPS) revert FeeTooHigh(_feeBps);
        owner = msg.sender;
        feeBps = _feeBps;
    }

    /// @notice List an NFT for sale. The marketplace must be approved
    ///         to transfer the NFT (approve or setApprovalForAll).
    function listItem(address nft, uint256 tokenId, uint256 price) external {
        if (price == 0) revert PriceMustBeAboveZero();
        if (_listings[nft][tokenId].price != 0) {
            revert AlreadyListed(nft, tokenId);
        }
        IERC721 token = IERC721(nft);
        if (token.ownerOf(tokenId) != msg.sender) {
            revert NotTokenOwner(msg.sender, tokenId);
        }
        if (
            token.getApproved(tokenId) != address(this)
                && !token.isApprovedForAll(msg.sender, address(this))
        ) {
            revert MarketplaceNotApproved(nft, tokenId);
        }
        _listings[nft][tokenId] = Listing({seller: msg.sender, price: price});
        emit ItemListed(msg.sender, nft, tokenId, price);
    }

    /// @notice Buy a listed NFT by paying at least the listing price.
    ///         Any extra ETH sent is refunded to the buyer.
    function buyItem(address nft, uint256 tokenId)
        external
        payable
        nonReentrant
    {
        Listing memory listing = _listings[nft][tokenId];
        if (listing.price == 0) revert NotListed(nft, tokenId);
        if (msg.value < listing.price) {
            revert PriceNotMet(listing.price, msg.value);
        }

        delete _listings[nft][tokenId];

        uint256 fee = (listing.price * feeBps) / 10_000;
        _accumulatedFees += fee;
        _proceeds[listing.seller] += listing.price - fee;

        IERC721(nft).transferFrom(listing.seller, msg.sender, tokenId);
        emit ItemBought(msg.sender, nft, tokenId, listing.price);

        uint256 refund = msg.value - listing.price;
        if (refund > 0) {
            (bool ok,) = payable(msg.sender).call{value: refund}("");
            if (!ok) revert TransferFailed();
        }
    }

    /// @notice Cancel your listing. The NFT never left your wallet.
    function cancelListing(address nft, uint256 tokenId) external {
        Listing memory listing = _listings[nft][tokenId];
        if (listing.price == 0) revert NotListed(nft, tokenId);
        if (listing.seller != msg.sender) revert NotSeller(msg.sender);
        delete _listings[nft][tokenId];
        emit ListingCancelled(msg.sender, nft, tokenId);
    }

    /// @notice Change the price of your listing.
    function updatePrice(address nft, uint256 tokenId, uint256 newPrice)
        external
    {
        if (newPrice == 0) revert PriceMustBeAboveZero();
        Listing storage listing = _listings[nft][tokenId];
        if (listing.price == 0) revert NotListed(nft, tokenId);
        if (listing.seller != msg.sender) revert NotSeller(msg.sender);
        listing.price = newPrice;
        emit PriceUpdated(msg.sender, nft, tokenId, newPrice);
    }

    /// @notice Withdraw ETH earned from your sales (pull payment).
    function withdrawProceeds() external nonReentrant {
        uint256 amount = _proceeds[msg.sender];
        if (amount == 0) revert NoProceeds();
        _proceeds[msg.sender] = 0;
        (bool ok,) = payable(msg.sender).call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit ProceedsWithdrawn(msg.sender, amount);
    }

    /// @notice Marketplace owner withdraws accumulated fees.
    function withdrawFees() external onlyOwner nonReentrant {
        uint256 amount = _accumulatedFees;
        if (amount == 0) revert NoFees();
        _accumulatedFees = 0;
        (bool ok,) = payable(owner).call{value: amount}("");
        if (!ok) revert TransferFailed();
        emit FeesWithdrawn(owner, amount);
    }

    function getListing(address nft, uint256 tokenId)
        external
        view
        returns (Listing memory)
    {
        return _listings[nft][tokenId];
    }

    function getProceeds(address seller) external view returns (uint256) {
        return _proceeds[seller];
    }

    function getAccumulatedFees() external view returns (uint256) {
        return _accumulatedFees;
    }
}
