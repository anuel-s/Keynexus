# Keynexus

## Overview

**Keynexus** is a Clarity smart contract for creating **conditional time-locked payments**. It allows users to lock STX funds that can only be released when both a **specified block height** is reached and **external oracle-based conditions** are satisfied. The system integrates secure fund holding, oracle validation, and strict access control.

## Features

* **Conditional Payments**: Funds are released only after reaching a target block height and meeting oracle-defined thresholds.
* **Oracle Integration**: Supports authorized oracle providers to set and update condition values.
* **Time Locking**: Lock funds for specific block durations (up to approximately one year).
* **Cancellation Option**: Senders can cancel pending payments before fulfillment.
* **Transparent Tracking**: Every payment and oracle update is recorded on-chain for full auditability.

## Core Data Structures

* **payments**
  Stores payment details such as sender, recipient, amount, unlock height, oracle condition, and status flags (`fulfilled`, `canceled`).

* **oracle-values**
  Contains external oracle data, including a value and its last update block.

* **authorized-oracles**
  Tracks oracle provider addresses that have permission to submit oracle data.

## Key Variables

* `payment-id-nonce`: Global counter for assigning unique payment IDs.
* `contract-deployer`: The principal with administrative privileges (contract owner).

## Validation Constants

* `max-lock-blocks`: Maximum lock duration (52,560 blocks, roughly 1 year).
* `min-amount`: Minimum payment amount (1 µSTX).
* `max-amount`: Maximum payment limit (1,000,000 STX).

## Error Codes

| Code  | Description                      |
| ----- | -------------------------------- |
| `u1`  | Invalid payment amount           |
| `u2`  | Invalid lock period              |
| `u3`  | Invalid oracle key               |
| `u4`  | Cannot send to self              |
| `u5`  | Invalid recipient principal      |
| `u6`  | Invalid oracle key               |
| `u7`  | Unauthorized oracle              |
| `u8`  | Invalid provider principal       |
| `u9`  | Cannot authorize contract itself |
| `u10` | Not authorized (non-owner)       |
| `u11` | Payment not found                |
| `u12` | Oracle data not found            |
| `u13` | Only recipient can claim         |
| `u14` | Payment already fulfilled        |
| `u15` | Payment was canceled             |
| `u16` | Payment still locked             |
| `u17` | Oracle threshold not met         |
| `u18` | Payment not found                |
| `u19` | Only sender can cancel           |
| `u20` | Payment already fulfilled        |
| `u21` | Payment already canceled         |
| `u22` | Payment not found                |
| `u23` | Payment not found                |

## Core Functions

### 1. **create-payment**

Locks STX in the contract under conditional rules.
**Parameters**: recipient, amount, blocks-locked, oracle-check, threshold-value.
**Logic**:

* Validates amount, recipient, and lock duration.
* Transfers STX from sender to contract.
* Registers a new payment record with conditions.

### 2. **set-oracle-value**

Allows an authorized oracle to set or update a value for a given key.
**Parameters**: key, value.
**Logic**:

* Verifies caller authorization.
* Updates oracle data with current block height.

### 3. **add-authorized-oracle**

Adds a new authorized oracle provider.
**Restricted to contract owner.**
**Parameters**: provider principal.

### 4. **claim-payment**

Transfers locked funds to the recipient once all conditions are met.
**Conditions**:

* Caller must be the recipient.
* Payment not canceled or fulfilled.
* Block height ≥ unlock height.
* Oracle value ≥ threshold value.

### 5. **cancel-payment**

Allows the sender to cancel an unfulfilled payment and reclaim funds.
**Conditions**:

* Caller must be sender.
* Payment not fulfilled or already canceled.

## Read-Only Functions

* **get-payment-status**: Returns full details of a specific payment.
* **is-payment-claimable**: Checks if a payment can currently be claimed.
* **get-oracle-value**: Retrieves oracle value by key.
* **check-oracle-authorization**: Verifies if a principal is an authorized oracle.
* **get-payment-nonce**: Returns the current payment ID counter.

## Validation Rules

* All amounts and durations must fall within defined min-max bounds.
* Recipients must be standard principals.
* Only authorized oracles can update external data.
* Contract owner exclusively manages oracle authorization.
* Payments cannot be fulfilled or canceled multiple times.

## Usage Flow

1. **Sender** creates a payment specifying recipient, amount, block delay, oracle key, and threshold.
2. **Oracle** updates the condition key’s value as real-world data changes.
3. **Recipient** claims payment once block height and oracle conditions are met.
4. **Sender** may cancel before claim if conditions remain unfulfilled.

## Security and Integrity

* All funds remain safely locked within the contract until release.
* Oracle data updates are restricted to verified providers.
* Each transaction and state change is fully traceable on-chain.
* Prevents double fulfillment and reentrancy issues.
