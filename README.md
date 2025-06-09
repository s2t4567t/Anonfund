# 🕵️ Anonfund - Whistleblower Protection Escrow

> 💰 Anonymous leak bounties powered by blockchain technology

## 🌟 Overview

Anonfund is a decentralized escrow system built on Stacks blockchain that enables anonymous whistleblower protection through bounty rewards. Organizations and individuals can create bounties for sensitive information leaks, while whistleblowers can submit evidence anonymously and receive compensation safely.

## ✨ Features

- 🎯 **Create Bounties**: Fund bounties for specific information or leaks
- 🔒 **Anonymous Submissions**: Submit evidence using cryptographic hashes
- ⏰ **Time-Limited**: Bounties expire after specified duration
- 💸 **Secure Escrow**: Funds held in smart contract until approved
- 📊 **User Statistics**: Track bounties created, claimed, and earnings
- 🔄 **Refund System**: Reclaim funds from expired unclaimed bounties

## 🚀 Quick Start

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testing

### Installation

```bash
git clone <your-repo>
cd anonfund
clarinet check
```

## 📖 Usage Guide

### 🎯 Creating a Bounty

```clarity
(contract-call? .Anonfund create-bounty 
  "Corporate Fraud Evidence" 
  "Looking for evidence of financial misconduct at XYZ Corp" 
  u1440) ;; 1440 blocks ≈ 1 week
```

### 📤 Submitting Evidence

```clarity
(contract-call? .Anonfund submit-leak 
  u1 
  0x1234567890abcdef...) ;; Hash of your evidence
```

### ✅ Approving Submissions (Bounty Creator Only)

```clarity
(contract-call? .Anonfund approve-submission 
  u1 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### 💰 Reclaiming Expired Bounties

```clarity
(contract-call? .Anonfund reclaim-expired-bounty u1)
```

## 🔍 Read-Only Functions

### Get Bounty Details
```clarity
(contract-call? .Anonfund get-bounty u1)
```

### Check User Statistics
```clarity
(contract-call? .Anonfund get-user-stats 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Verify Bounty Status
```clarity
(contract-call? .Anonfund is-bounty-active u1)
```

## 🛡️ Security Features

- ⚡ **Atomic Transactions**: All operations are atomic and secure
- 🔐 **Access Control**: Only bounty creators can approve submissions
- ⏳ **Time Locks**: Built-in expiration prevents indefinite fund locking
- 💎 **Immutable Records**: All submissions permanently recorded on blockchain

## 🎮 Testing

```bash
clarinet test
```

## 📊 Data Structure

### Bounty Object
- `creator`: Principal who created the bounty
- `amount`: STX amount locked in escrow
- `title`: Brief bounty description
- `description`: Detailed requirements
- `expiry-block`: Block height when bounty expires
- `claimed`: Whether bounty has been claimed
- `claimer`: Principal who claimed the bounty

### Submission Object
- `submission-hash`: Cryptographic hash of evidence
- `submission-block`: Block when submitted
- `approved`: Whether submission was approved

## ⚠️ Important Notes

- 🔒 **Privacy**: Use secure hashing for sensitive evidence
- ⏰ **Timing**: Monitor expiry blocks to avoid losing funds
- 💰 **Funding**: Entire wallet balance is used when creating bounties
- 🎯 **Approval**: Only bounty creators can approve submissions

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📄 License

MIT License - see LICENSE file for details


