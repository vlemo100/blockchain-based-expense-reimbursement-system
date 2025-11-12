# Blockchain-Based Expense Reimbursement System

## Overview

A blockchain solution that automates and verifies employee expense claims, ensuring transparency and preventing fraudulent reimbursements. This system leverages Clarity smart contracts to create an immutable, transparent record of all expense claims and reimbursements.

## Problem Statement

Traditional expense reimbursement systems face several challenges:
- Lack of transparency in the approval process
- Potential for fraudulent claims
- Manual verification bottlenecks
- Delayed reimbursements
- Difficulty in auditing expense history

## Solution

This blockchain-based system provides:
- **Transparent Tracking**: All expense claims are recorded on the blockchain
- **Automated Verification**: Smart contracts validate claims against predefined rules
- **Fraud Prevention**: Immutable records prevent duplicate or modified claims
- **Quick Reimbursements**: Automatic payment release upon approval
- **Complete Audit Trail**: Full history of all claims and approvals

## System Architecture

The system consists of two primary smart contracts:

### 1. Expense Claim Contract
Handles the lifecycle of expense claims:
- Submission of new expense claims
- Storage of claim details (amount, category, description, receipts)
- Claim verification and validation
- Approval/rejection workflow
- Status tracking

### 2. Payment Release Contract
Manages the reimbursement process:
- Automatic payment processing upon approval
- Fund allocation and distribution
- Payment history tracking
- Balance management

## Features

- **Claim Submission**: Employees can submit expense claims with all necessary details
- **Multi-Level Approval**: Support for hierarchical approval workflows
- **Category Management**: Different expense categories with specific rules
- **Receipt Verification**: Hash-based receipt verification
- **Real-Time Status**: Track claim status in real-time
- **Automated Payments**: Instant reimbursement upon approval
- **Audit Compliance**: Complete, tamper-proof audit trail

## Technical Stack

- **Language**: Clarity
- **Platform**: Stacks Blockchain
- **Development Tool**: Clarinet
- **Testing**: Clarinet Test Framework

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
git clone https://github.com/vlemo100/blockchain-based-expense-reimbursement-system.git

# Navigate to project directory
cd blockchain-based-expense-reimbursement-system

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

## Usage

### Submitting an Expense Claim

```clarity
(contract-call? .expense-claim-contract submit-claim
  u1000000  ;; amount in microSTX
  "Travel"  ;; category
  "Business trip to conference"  ;; description
  0x1234...  ;; receipt hash
)
```

### Approving a Claim

```clarity
(contract-call? .expense-claim-contract approve-claim
  u1  ;; claim-id
)
```

### Processing Payment

```clarity
(contract-call? .payment-release-contract release-payment
  u1  ;; claim-id
)
```

## Contract Functions

### Expense Claim Contract

- `submit-claim`: Submit a new expense claim
- `approve-claim`: Approve a pending claim
- `reject-claim`: Reject a claim with reason
- `get-claim-details`: Retrieve claim information
- `get-claim-status`: Check claim status

### Payment Release Contract

- `release-payment`: Process approved claim payment
- `get-payment-status`: Check payment status
- `get-payment-history`: View payment history

## Security Features

- **Access Control**: Role-based permissions for claim approval
- **Validation**: Input validation and business rule enforcement
- **Immutability**: Claims cannot be modified after submission
- **Transparency**: All transactions are publicly verifiable
- **Double-Spend Prevention**: Claims can only be paid once

## Roadmap

- [ ] Integration with external receipt verification services
- [ ] Multi-currency support
- [ ] Advanced analytics and reporting
- [ ] Mobile application interface
- [ ] Integration with payroll systems

## Contributing

Contributions are welcome! Please follow these steps:

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## License

MIT License - see LICENSE file for details

## Support

For questions or issues, please open an issue on GitHub.

## Authors

- Built with Clarinet
- Powered by Stacks Blockchain
