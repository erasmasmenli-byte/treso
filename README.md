# Treso - Smart Treasury Management System 🗂️

A decentralized Smart Treasury Management system built on Stacks with automated portfolio rebalancing capabilities.

## Overview

Treso is a comprehensive treasury management solution that allows organizations and individuals to:
- Manage digital asset portfolios efficiently
- Implement automated rebalancing strategies
- Track portfolio performance and allocation
- Execute treasury operations with transparent governance

## Features

### Treasury Core Management
- **Fund Deposits & Withdrawals**: Secure handling of STX and other assets
- **Portfolio Tracking**: Real-time monitoring of asset allocations
- **Access Control**: Role-based permissions for treasury operations
- **Emergency Controls**: Pause functionality for security

### Automated Portfolio Rebalancing
- **Target Allocation Management**: Define and update target asset percentages
- **Automatic Rebalancing**: Triggered rebalancing when allocations drift beyond thresholds
- **Rebalancing History**: Complete audit trail of all rebalancing operations
- **Flexible Strategies**: Support for different rebalancing approaches

## Smart Contracts

### 1. Treasury Core (`treasury-core.clar`)
The main treasury management contract that handles:
- Asset deposits and withdrawals
- Portfolio state management
- Access control and permissions
- Emergency pause functionality
- Fee collection and distribution

### 2. Portfolio Rebalancer (`portfolio-rebalancer.clar`)
Specialized contract for portfolio rebalancing:
- Target allocation management
- Rebalancing threshold monitoring
- Automatic rebalancing execution
- Historical tracking of rebalancing events
- Performance metrics calculation

## Architecture

```
┌─────────────────┐    ┌──────────────────────┐
│  Treasury Core  │    │ Portfolio Rebalancer │
│                 │    │                      │
│ • Fund Mgmt     │    │ • Target Allocation  │
│ • Access Ctrl   │    │ • Auto Rebalancing  │
│ • Emergency     │    │ • Threshold Monitor  │
│ • Fees          │    │ • History Tracking   │
└─────────────────┘    └──────────────────────┘
```

## Key Data Structures

### Treasury State
- Total assets under management
- Current asset allocations
- Authorized operators
- Emergency pause status

### Rebalancing Configuration
- Target asset percentages
- Rebalancing thresholds
- Last rebalancing timestamp
- Performance metrics

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (for testing framework)

### Installation

```bash
# Clone the repository
git clone <your-repo-url>
cd treso

# Install dependencies
npm install

# Check contract syntax
clarinet check
```

### Testing

```bash
# Run all tests
clarinet test

# Run specific test suite
clarinet test tests/treasury-core_test.ts
clarinet test tests/portfolio-rebalancer_test.ts
```

### Deployment

```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet (configure in settings/Testnet.toml)
clarinet deploy --testnet

# Deploy to mainnet (configure in settings/Mainnet.toml)
clarinet deploy --mainnet
```

## Usage Examples

### Setting Up Treasury
```clarity
;; Initialize treasury with authorized operator
(contract-call? .treasury-core initialize)
(contract-call? .treasury-core add-authorized-operator 'SP1ABC...)
```

### Depositing Funds
```clarity
;; Deposit STX to treasury
(contract-call? .treasury-core deposit u1000000) ;; 1 STX
```

### Configuring Rebalancing
```clarity
;; Set target allocation (60% STX, 40% other assets)
(contract-call? .portfolio-rebalancer set-target-allocation 
    {stx: u60, other: u40})

;; Set rebalancing threshold to 5%
(contract-call? .portfolio-rebalancer set-rebalancing-threshold u5)
```

### Triggering Rebalancing
```clarity
;; Check if rebalancing is needed and execute
(contract-call? .portfolio-rebalancer rebalance-portfolio)
```

## Configuration

### Treasury Parameters
- **Minimum Deposit**: Minimum amount for deposits
- **Withdrawal Fee**: Fee percentage for withdrawals
- **Emergency Timeout**: Duration for emergency pause

### Rebalancing Parameters
- **Target Allocations**: Desired percentage for each asset
- **Rebalancing Threshold**: Deviation percentage that triggers rebalancing
- **Minimum Rebalancing Interval**: Minimum time between rebalancing operations

## Security Features

- **Multi-signature Support**: Multiple operators required for major operations
- **Emergency Pause**: Immediate halt of all operations in case of emergency
- **Access Control**: Role-based permissions for different functions
- **Audit Trail**: Complete history of all treasury operations

## Error Handling

The contracts include comprehensive error handling:
- Input validation
- Authorization checks
- State consistency verification
- Emergency condition handling

## Contributing

1. Fork the repository
2. Create your feature branch
3. Add tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions and support, please open an issue in the GitHub repository.

---

**Treso** - Smart Treasury Management for the Decentralized Future 🚀