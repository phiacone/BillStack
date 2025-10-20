# BillStack

BillStack is an automated billing protocol for recurring invoices with subscription management and payment scheduling on the Stacks blockchain. Built with Clarity smart contracts, BillStack enables merchants to create and manage subscriptions while automating recurring payments from customers.

## Overview

BillStack provides a decentralized solution for subscription-based payments, allowing merchants to set up recurring billing without relying on traditional payment processors. The protocol handles subscription creation, payment processing, invoice generation, and revenue tracking entirely on-chain.

## Features

- **Subscription Management**: Create and manage recurring payment subscriptions with customizable amounts and intervals
- **Automated Billing**: Process recurring payments automatically based on blockchain height (time-based)
- **Invoice Generation**: Automatically generate invoice records for each processed payment
- **Revenue Tracking**: Track total earnings for merchants across all subscriptions
- **Customer Control**: Customers can cancel subscriptions at any time
- **Merchant Control**: Merchants can update subscription amounts and payment intervals
- **Platform Fees**: Configurable platform fee system (default 1%) with maximum cap of 10%
- **Payment Scheduling**: Flexible payment intervals with minimum 1-day enforcement
- **Multi-party Support**: Track subscriptions for both customers and merchants
- **Transparent Accounting**: All transactions and subscription states recorded on-chain

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks Blockchain
- **Language**: Clarity (Version 2)
- **Epoch**: 2.5

### Key Parameters
- **Minimum Payment Interval**: 144 blocks (~1 day)
- **Default Platform Fee**: 100 basis points (1%)
- **Maximum Platform Fee**: 1000 basis points (10%)
- **Block Time**: Approximately 10 minutes per block

### Data Structures

#### Subscription
```clarity
{
    merchant: principal,
    customer: principal,
    amount: uint,
    interval: uint,              // in blocks
    next-payment-block: uint,
    is-active: bool,
    created-at: uint,
    cancelled-at: (optional uint)
}
```

#### Invoice
```clarity
{
    subscription-id: uint,
    merchant: principal,
    customer: principal,
    amount: uint,
    due-block: uint,
    paid-at: (optional uint),
    is-paid: bool,
    created-at: uint
}
```

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized for this action |
| u101 | ERR-SUBSCRIPTION-NOT-FOUND | Subscription ID does not exist |
| u102 | ERR-SUBSCRIPTION-INACTIVE | Subscription is not active |
| u103 | ERR-PAYMENT-NOT-DUE | Payment not yet due based on schedule |
| u104 | ERR-INVALID-AMOUNT | Amount is zero or exceeds limits |
| u105 | ERR-INVALID-INTERVAL | Interval below minimum requirement |
| u106 | ERR-SUBSCRIPTION-ALREADY-EXISTS | Subscription already exists |
| u107 | ERR-INSUFFICIENT-BALANCE | Insufficient STX balance |
| u108 | ERR-INVOICE-NOT-FOUND | Invoice ID does not exist |
| u109 | ERR-INVOICE-ALREADY-PAID | Invoice already marked as paid |
| u110 | ERR-SUBSCRIPTION-ALREADY-CANCELLED | Subscription already cancelled |

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher (for testing)
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for deployment)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd BillStack
```

2. Navigate to the contract directory:
```bash
cd BillStack_contract
```

3. Install dependencies:
```bash
clarinet integrate
```

4. Run tests:
```bash
clarinet test
```

5. Check the contract:
```bash
clarinet check
```

## Usage Examples

### Creating a Subscription

Merchants can create subscriptions for customers by specifying the customer address, payment amount, and billing interval:

```clarity
;; Create a subscription for 1000 STX every 30 days
(contract-call? .BillStack create-subscription
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ;; customer address
    u1000000000                                    ;; amount in micro-STX (1000 STX)
    u4320)                                         ;; interval in blocks (~30 days)
```

**Returns**: `(ok subscription-id)` on success

### Processing a Payment

Customers process their own payments when they become due:

```clarity
;; Process payment for subscription ID 1
(contract-call? .BillStack process-payment u1)
```

**Returns**: `(ok invoice-id)` on success

The payment is automatically split between the merchant (99%) and platform fee (1%).

### Checking Payment Status

Check if a payment is due for a subscription:

```clarity
;; Check if payment is due for subscription ID 1
(contract-call? .BillStack is-payment-due u1)
```

**Returns**: `(ok true)` if payment is due and subscription is active

### Cancelling a Subscription

Customers can cancel their subscriptions at any time:

```clarity
;; Cancel subscription ID 1
(contract-call? .BillStack cancel-subscription u1)
```

**Returns**: `(ok true)` on success

### Updating Subscription Amount

Merchants can update the subscription amount for future payments:

```clarity
;; Update subscription ID 1 to 2000 STX
(contract-call? .BillStack update-subscription-amount
    u1                                             ;; subscription-id
    u2000000000)                                   ;; new amount in micro-STX
```

**Returns**: `(ok true)` on success

### Updating Subscription Interval

Merchants can modify the billing interval:

```clarity
;; Update subscription ID 1 to bill every 60 days
(contract-call? .BillStack update-subscription-interval
    u1                                             ;; subscription-id
    u8640)                                         ;; new interval (~60 days)
```

**Returns**: `(ok true)` on success

### Querying Subscription Details

Retrieve complete subscription information:

```clarity
;; Get subscription details for ID 1
(contract-call? .BillStack get-subscription u1)
```

### Checking Merchant Revenue

View total earnings for a merchant:

```clarity
;; Get total revenue for merchant
(contract-call? .BillStack get-merchant-revenue
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

**Returns**: Total amount earned in micro-STX

## Contract Functions Documentation

### Public Functions

#### `create-subscription`
Creates a new recurring subscription.

**Parameters:**
- `customer` (principal): Customer's Stacks address
- `amount` (uint): Payment amount in micro-STX
- `interval` (uint): Payment interval in blocks (minimum 144 blocks)

**Validations:**
- Amount must be greater than zero
- Interval must be at least MIN-INTERVAL (144 blocks)
- Merchant cannot create subscription for themselves

**Returns:** `(ok subscription-id)` or error code

---

#### `process-payment`
Processes a due payment for an active subscription.

**Parameters:**
- `subscription-id` (uint): ID of the subscription to process

**Validations:**
- Subscription must exist and be active
- Payment must be due (current block >= next-payment-block)
- Only customer can process their own payment
- Customer must have sufficient STX balance

**Behavior:**
- Transfers merchant amount (after fee) to merchant
- Transfers platform fee to contract owner
- Creates invoice record
- Updates next payment block
- Updates merchant revenue tracking

**Returns:** `(ok invoice-id)` or error code

---

#### `cancel-subscription`
Cancels an active subscription.

**Parameters:**
- `subscription-id` (uint): ID of the subscription to cancel

**Validations:**
- Subscription must exist
- Only customer can cancel
- Subscription must be active

**Returns:** `(ok true)` or error code

---

#### `update-subscription-amount`
Updates the payment amount for a subscription.

**Parameters:**
- `subscription-id` (uint): ID of the subscription
- `new-amount` (uint): New payment amount in micro-STX

**Validations:**
- Subscription must exist and be active
- Only merchant can update
- New amount must be greater than zero

**Returns:** `(ok true)` or error code

---

#### `update-subscription-interval`
Updates the billing interval for a subscription.

**Parameters:**
- `subscription-id` (uint): ID of the subscription
- `new-interval` (uint): New interval in blocks

**Validations:**
- Subscription must exist and be active
- Only merchant can update
- New interval must meet minimum requirement

**Returns:** `(ok true)` or error code

---

#### `update-platform-fee`
Updates the platform fee percentage (owner only).

**Parameters:**
- `new-fee` (uint): New fee in basis points (100 = 1%)

**Validations:**
- Only contract owner can update
- Fee cannot exceed 1000 basis points (10%)

**Returns:** `(ok true)` or error code

---

### Read-Only Functions

#### `get-subscription`
Returns complete subscription data for a given ID.

**Parameters:**
- `subscription-id` (uint): Subscription ID to query

**Returns:** `(some subscription-data)` or `none`

---

#### `get-invoice`
Returns complete invoice data for a given ID.

**Parameters:**
- `invoice-id` (uint): Invoice ID to query

**Returns:** `(some invoice-data)` or `none`

---

#### `is-payment-due`
Checks if a payment is due for a subscription.

**Parameters:**
- `subscription-id` (uint): Subscription ID to check

**Returns:** `(ok true)`, `(ok false)`, or error code

---

#### `get-merchant-revenue`
Returns total revenue earned by a merchant.

**Parameters:**
- `merchant` (principal): Merchant's address

**Returns:** Total amount in micro-STX (uint)

---

#### `get-subscription-count`
Returns the total number of subscriptions created.

**Returns:** `(ok count)` (uint)

---

#### `get-invoice-count`
Returns the total number of invoices generated.

**Returns:** `(ok count)` (uint)

---

#### `get-platform-fee`
Returns the current platform fee in basis points.

**Returns:** `(ok fee)` (uint)

---

#### `has-customer-subscription`
Checks if a customer has a specific subscription.

**Parameters:**
- `customer` (principal): Customer's address
- `subscription-id` (uint): Subscription ID

**Returns:** `true` or `false`

---

#### `has-merchant-subscription`
Checks if a merchant manages a specific subscription.

**Parameters:**
- `merchant` (principal): Merchant's address
- `subscription-id` (uint): Subscription ID

**Returns:** `true` or `false`

## Deployment Guide

### Deploying to Testnet

1. Configure your testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet integrate --testnet
```

3. Or deploy using Stacks CLI:
```bash
stx deploy_contract BillStack BillStack_contract/contracts/BillStack.clar \
    --network testnet \
    --fee 100000
```

### Deploying to Mainnet

1. Review and update mainnet settings in `settings/Mainnet.toml`

2. Audit the contract thoroughly before deployment

3. Deploy using Clarinet:
```bash
clarinet integrate --mainnet
```

4. Or deploy using Stacks CLI:
```bash
stx deploy_contract BillStack BillStack_contract/contracts/BillStack.clar \
    --network mainnet \
    --fee 100000
```

### Post-Deployment

After deployment, verify:
- Contract address is correct
- Platform fee is set appropriately
- Contract owner is correct
- All functions are accessible

## Security Considerations

### Access Control
- **Merchant Privileges**: Only merchants can update subscription parameters (amount, interval)
- **Customer Privileges**: Only customers can cancel subscriptions and process their own payments
- **Owner Privileges**: Only contract owner can modify platform fee
- **Authorization Checks**: All state-changing functions validate caller identity

### Payment Security
- **Balance Checks**: STX transfers include built-in balance verification
- **Atomic Operations**: Payments are processed atomically (either fully succeed or fully revert)
- **Double Payment Prevention**: Subscriptions track next payment block to prevent duplicate charges
- **Amount Validation**: All payment amounts must be greater than zero

### Subscription Safety
- **Minimum Interval**: Enforced minimum of 144 blocks (~1 day) prevents abuse
- **Active Status**: Payments only process for active subscriptions
- **Cancellation State**: Cancelled subscriptions cannot be reactivated
- **Due Date Validation**: Payments only process when actually due

### Best Practices
- **Test Thoroughly**: Always test on testnet before mainnet deployment
- **Monitor Gas Costs**: Payment processing requires sufficient transaction fees
- **Customer Balance**: Customers must maintain sufficient STX balance for payments
- **Interval Planning**: Consider block time variability when setting intervals
- **Fee Transparency**: Clearly communicate platform fees to users
- **Regular Audits**: Review subscription states and revenue periodically

### Known Limitations
- **No Refunds**: Processed payments cannot be automatically reversed
- **Manual Payment Processing**: Customers must manually trigger payment processing
- **No Grace Period**: Missed payments do not automatically retry
- **No Partial Payments**: Subscriptions require full payment amount
- **Block Height Dependency**: Payment timing depends on block production rate

### Audit Recommendations
Before production use, consider:
- Professional smart contract audit
- Comprehensive test coverage including edge cases
- Stress testing with high transaction volumes
- Security review of access control patterns
- Economic analysis of fee structure

## Development

### Project Structure
```
BillStack/
├── BillStack_contract/
│   ├── contracts/
│   │   └── BillStack.clar          # Main contract
│   ├── settings/
│   │   ├── Devnet.toml             # Devnet configuration
│   │   ├── Testnet.toml            # Testnet configuration
│   │   └── Mainnet.toml            # Mainnet configuration
│   ├── Clarinet.toml               # Project configuration
│   └── package.json                # Node dependencies
└── README.md                        # This file
```

### Running Tests

Create test files in `tests/` directory and run:
```bash
clarinet test
```

### Local Development

Start a local Clarinet console:
```bash
clarinet console
```

This opens an interactive REPL where you can test contract functions.

## Contributing

Contributions are welcome! Please ensure:
- All tests pass before submitting
- Code follows Clarity best practices
- Security implications are considered
- Documentation is updated accordingly

## License

This project is provided as-is for educational and commercial use. Review and audit the code before deploying to production.

## Support

For issues, questions, or contributions, please open an issue in the repository or contact the development team.

## Version History

- **v1.0.0**: Initial release with core subscription and billing functionality
