# NFT Marketplace – Solidity Assignment

**Technologies Used:** Solidity, Foundry (Forge), forge-std

## Project Description

This assignment is a **non-custodial NFT marketplace** for ERC721 tokens.
Sellers list their NFTs for a price in ETH; the NFT stays in the seller's
wallet until it is sold (the marketplace only needs transfer approval).
When a buyer pays, the marketplace transfers the NFT to the buyer, takes a
2.5% marketplace fee, and credits the seller's proceeds, which the seller
withdraws later using the pull-payment pattern.

The project includes its own ERC721 NFT contract (`MyNFT`) with minting and
token URIs, and the marketplace works with any ERC721 contract through a
minimal `IERC721` interface.

## Key Features

- `MyNFT.sol` – ERC721 NFT contract: `mint` with token URI, `ownerOf`,
  `balanceOf`, `approve`, `setApprovalForAll`, `transferFrom`,
  `safeTransferFrom`, `supportsInterface`
- `NFTMarketplace.sol` – marketplace contract for listing and buying NFTs
- `listItem(nft, tokenId, price)` – list an NFT for sale (approval required)
- `buyItem(nft, tokenId)` – buy a listed NFT; extra ETH is refunded
- `cancelListing` and `updatePrice` – seller controls their listing
- 2.5% marketplace fee (basis points), owner withdraws fees with `withdrawFees`
- Pull-payment pattern: sellers withdraw earnings with `withdrawProceeds`
- Reentrancy protection, custom errors and events throughout

## Project Structure

```
src/
  MyNFT.sol           ERC721 NFT contract
  NFTMarketplace.sol  Marketplace contract
  IERC721.sol         Minimal ERC721 interface
test/
  NFTMarketplace.t.sol Foundry tests
script/
  Deploy.s.sol        Deployment script
```

## Testing

Tested with Foundry. **All 16 tests passed**, covering minting, listing
validation (owner, approval, zero price, double listing), buying with fee
calculation and refunds, cancel/update price, and proceeds/fee withdrawals
with access control.

## How to Run

```bash
forge install foundry-rs/forge-std
forge test -vv
```

Deploy locally with Anvil:

```bash
anvil
forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```
