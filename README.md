# Workdeal - Job Contract NFT System

A decentralized freelance contract platform built on the Stacks blockchain using Clarity smart contracts. Workdeal enables immutable freelance contracts with milestone-based payment systems.

## 🚀 Overview

Workdeal provides a trustless system for freelance work agreements where:
- **Clients** can create job contracts with defined milestones and payments
- **Freelancers** can accept contracts and submit work for milestone completion  
- **Payments** are held in escrow and released automatically upon milestone approval
- **Contracts** are represented as NFTs for transparency and ownership tracking

## 🔧 Core Features

- **Job Contract Creation**: Define project scope, milestones, and payment terms
- **NFT Representation**: Each contract is minted as a unique NFT
- **Milestone Management**: Track progress through defined project phases
- **Escrow System**: Secure payment holding and automatic release
- **Immutable Records**: All contract terms and milestone completions are permanently recorded
- **Dispute Resolution**: Built-in mechanisms for handling conflicts

## 📋 Smart Contracts

### `job-contracts.clar`
Main contract managing job creation, NFT minting, and core contract logic.

### `milestone-manager.clar`  
Handles milestone tracking, completion verification, and payment releases.

## 🛠 Technology Stack

- **Blockchain**: Stacks (Bitcoin Layer 2)
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest + TypeScript

## 📦 Project Structure

```
workdeal/
├── contracts/           # Clarity smart contracts
├── tests/              # Contract tests
├── settings/           # Network configuration
├── Clarinet.toml       # Project configuration
└── package.json        # Dependencies and scripts
```

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js for running tests

### Installation
```bash
git clone <repository-url>
cd workdeal
npm install
```

### Testing
```bash
clarinet check          # Validate contract syntax
npm test                # Run full test suite
```

### Local Development
```bash
clarinet console        # Interactive Clarity console
clarinet integrate      # Integration testing
```

## 📈 Contract Usage Examples

### Creating a Job Contract
```clarity
;; Create a new job contract with 3 milestones
(contract-call? .job-contracts create-job-contract 
  "Website Development Project"
  "Build responsive web application" 
  u3 
  u1000000)  ;; 1000 STX total payment
```

### Adding Milestones
```clarity
;; Add milestone to contract
(contract-call? .milestone-manager add-milestone
  u1  ;; contract-id
  "Complete UI Design"
  u300000)  ;; 300 STX payment
```

## 🤝 Contributing

This is a demonstration project showcasing Clarity smart contract development patterns for freelance marketplace systems.

## 📄 License

MIT License - see LICENSE file for details.

## 🔗 Resources

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Reference](https://docs.stacks.co/clarity/)
- [Clarinet Documentation](https://docs.hiro.so/clarinet/)
