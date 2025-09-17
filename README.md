# 📜 Digital Content Licensing Contract

> 🚀 A Clarity smart contract for decentralized digital content licensing and rights management on Stacks blockchain

## 🎯 Overview

This contract enables content creators to register their digital assets and sell licenses to users while maintaining ownership rights. License holders receive NFTs representing their usage rights, creating a transparent and decentralized licensing ecosystem.

## ✨ Features

- 📝 **Content Registration**: Creators can register digital content with metadata
- 💰 **License Purchasing**: Users can buy different types of licenses (exclusive/non-exclusive)
- 🎫 **NFT-Based Rights**: Licenses are represented as transferable NFTs
- ⏰ **Time-Based Licensing**: Support for temporary and permanent licenses
- 💸 **Automatic Royalties**: Built-in royalty distribution to creators
- 🔄 **License Transfers**: Transferable licenses can be resold
- 📊 **Earnings Tracking**: Separate earnings tracking for creators and platform
- 🎯 **Auction System**: Competitive bidding for exclusive licenses with automatic winner determination

## 🛠️ Installation

```bash
git clone <repository-url>
cd Digital-Content-Licensing-Contract
clarinet integrate
```

## 🎮 Usage

### Register Content

```clarity
(contract-call? .digital-content-licensing-contract register-content
  "My Amazing Song"
  "sha256:abcd1234..."
  u1000000
  u500)
```

### Purchase License

```clarity
(contract-call? .digital-content-licensing-contract purchase-license
  u1          ;; content-id
  u1          ;; license-type (1=exclusive, 0=non-exclusive)
  (some u144) ;; duration in blocks (optional)
)
```

### Transfer License

```clarity
(contract-call? .digital-content-licensing-contract transfer-license
  u1 ;; license-id
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7) ;; new-owner
```

### Check License Validity

```clarity
(contract-call? .digital-content-licensing-contract is-license-valid u1)
```

### Create Auction

```clarity
(contract-call? .digital-content-licensing-contract create-auction
  u1          ;; content-id
  u5000000    ;; starting-price
  u144        ;; duration-blocks (1 day)
  (some u144) ;; license-duration
)
```

### Place Bid

```clarity
(contract-call? .digital-content-licensing-contract place-bid
  u1          ;; auction-id
  u6000000    ;; bid-amount
)
```

### End Auction

```clarity
(contract-call? .digital-content-licensing-contract end-auction u1)
```

## 📋 License Types

| Type | Code | Features | Price Multiplier |
|------|------|----------|------------------|
| Non-Exclusive | `u0` | ❌ Not transferable | 1x base price |
| Exclusive | `u1` | ✅ Transferable | 2x base price |

## ⏱️ Duration Pricing

- **Permanent**: 0.5x base price
- **Short-term** (≤144 blocks): 1x base price  
- **Long-term** (>144 blocks): 1.5x base price

## 💰 Fee Structure

- **Platform Fee**: 2.5% of license price
- **Creator Royalty**: Configurable per content (max 100%)
- **Remaining**: Goes to content creator

## 🔧 Admin Functions

### Set Platform Fee
```clarity
(contract-call? .digital-content-licensing-contract set-platform-fee u300) ;; 3%
```

### Withdraw Earnings
```clarity
;; Creators
(contract-call? .digital-content-licensing-contract withdraw-creator-earnings)

;; Platform (owner only)
(contract-call? .digital-content-licensing-contract withdraw-platform-earnings)
```

## 🧪 Testing

```bash
clarinet test
```

## 📁 Project Structure

```
├── contracts/
│   └── digital-content-licensing-contract.clar
├── tests/
├── settings/
└── Clarinet.toml
```

## 🎯 Key Functions

### Public Functions
- `register-content` - Register new digital content
- `purchase-license` - Buy a license for content
- `transfer-license` - Transfer license NFT to another user
- `revoke-license` - Creator can revoke active licenses
- `extend-license` - Extend license duration
- `bulk-purchase-two-licenses` - Purchase two licenses at once
- `withdraw-creator-earnings` - Withdraw accumulated earnings
- `update-content-price` - Update base price for content
- `create-auction` - Create auction for exclusive license
- `place-bid` - Bid on active auction
- `end-auction` - End auction and mint license to winner
- `refund-bid` - Claim refund for losing bids

### Read-Only Functions
- `get-content-info` - Get content details
- `get-license-info` - Get license details
- `is-license-valid` - Check if license is active and not expired
- `get-license-owner` - Get current NFT owner
- `has-valid-license` - Check if user has valid license for content
- `get-creator-earnings` - Check creator earnings balance
- `get-auction-info` - Get auction details and current bid
- `get-auction-bid` - Get user's bid amount for auction
- `is-auction-active` - Check if auction is still accepting bids

## 🔐 Security Features

- ✅ Owner-only functions protected
- ✅ License ownership verification
- ✅ Expiration checking
- ✅ Transfer restrictions based on license type
- ✅ Input validation for all parameters

## 🌟 Example Workflows

### Standard Purchase
1. **Creator** registers content with `register-content`
2. **User** discovers content and calls `purchase-license`
3. **System** mints NFT license and distributes payments
4. **User** can transfer license (if transferable) with `transfer-license`
5. **Creator** withdraws earnings with `withdraw-creator-earnings`

### Auction-based Licensing
1. **Creator** creates auction with `create-auction`
2. **Bidders** compete with `place-bid` during auction period
3. **Anyone** calls `end-auction` when time expires
4. **Winner** automatically receives exclusive license NFT
5. **Losing bidders** call `refund-bid` to recover their STX

## 📊 License States

```mermaid
stateDiagram-v2
    [*] --> Active: Purchase License
    Active --> Expired: Time Expires
    Active --> Revoked: Creator Revokes
    Active --> Transferred: Transfer to New Owner
    Transferred --> Active: New Owner
    Expired --> [*]
    Revoked --> [*]
```

---

🔗 **Built with Clarity on Stacks** | 🛡️ **Secure by Design** | 🎨 **Creator-Friendly**
