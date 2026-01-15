# ParamVote

Specialized governance contract for DeFi protocol configuration, fee adjustment voting, and oracle parameter updates through on-chain proposal mechanisms.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

ParamVote is a Clarity smart contract designed for decentralized governance of DeFi protocol parameters on the Stacks blockchain. It enables token holders to propose and vote on changes to protocol fees, oracle configurations, and general protocol settings through a secure, time-locked voting mechanism.

## Features

### Proposal Types

- **Fee Adjustment Proposals**: Modify swap fees, withdrawal fees, and flash loan fees
- **Oracle Parameter Proposals**: Update oracle update frequency, price deviation thresholds, and staleness thresholds
- **Protocol Configuration Proposals**: Adjust minimum liquidity requirements and other protocol settings

### Governance Mechanisms

- **Weighted Voting**: Voting power based on registered token holdings or staked amounts
- **Vote Delegation**: Delegate voting power to trusted addresses
- **Quorum Requirements**: Minimum participation threshold for proposal validity
- **Approval Threshold**: 51% majority required for proposal passage
- **Timelock Protection**: 12-hour delay between proposal passage and execution

### Administrative Controls

- **Emergency Pause**: Protocol can be paused by owner or emergency admin
- **Ownership Transfer**: Contract ownership can be transferred
- **Emergency Admin**: Separate emergency admin role for pause functionality
- **Parameter History**: Full audit trail of all parameter changes

## Technical Specifications

### Blockchain

- **Platform**: Stacks
- **Language**: Clarity
- **Version**: 1.0.0

### Governance Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Voting Period | 144 blocks | ~24 hours (assuming 10 min blocks) |
| Execution Delay | 72 blocks | ~12 hours timelock |
| Quorum Threshold | 1,000,000 | Minimum votes required (micro-units) |
| Approval Threshold | 51% | Majority required to pass |
| Min Proposal Stake | 100,000,000 | 100 STX minimum to create proposal |

### Fee Parameter Bounds

| Parameter | Minimum | Maximum |
|-----------|---------|---------|
| Fee (BPS) | 1 (0.01%) | 1000 (10%) |
| Oracle Deviation | 10 (0.1%) | 1000 (10%) |

### Default Protocol Values

| Fee Type | Default Value |
|----------|---------------|
| Swap Fee | 30 BPS (0.3%) |
| Withdrawal Fee | 10 BPS (0.1%) |
| Flash Loan Fee | 9 BPS (0.09%) |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized |
| u101 | ERR-PROPOSAL-NOT-FOUND | Proposal does not exist |
| u102 | ERR-PROPOSAL-EXPIRED | Voting period has ended |
| u103 | ERR-PROPOSAL-NOT-ACTIVE | Proposal voting not started |
| u104 | ERR-ALREADY-VOTED | User already voted on proposal |
| u105 | ERR-INVALID-PARAMETER | Invalid parameter name |
| u106 | ERR-VOTING-NOT-ENDED | Voting period not complete |
| u107 | ERR-PROPOSAL-NOT-PASSED | Proposal did not meet requirements |
| u108 | ERR-ALREADY-EXECUTED | Proposal already executed |
| u109 | ERR-INVALID-PROPOSAL-TYPE | Unknown proposal type |
| u110 | ERR-VALUE-OUT-OF-RANGE | Proposed value outside bounds |
| u111 | ERR-TIMELOCK-NOT-EXPIRED | Execution delay not passed |
| u112 | ERR-INSUFFICIENT-VOTING-POWER | Not enough voting power |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher

### Setup

1. Clone the repository:

```bash
git clone https://github.com/your-username/ParamVote.git
cd ParamVote
```

2. Install dependencies:

```bash
cd ParamVote_contract
npm install
```

3. Verify the Clarinet configuration:

```bash
clarinet check
```

### Running Tests

```bash
npm test
```

Or using Clarinet directly:

```bash
clarinet test
```

## Usage

### Creating a Fee Change Proposal

```clarity
;; Propose changing the swap fee to 0.5% (50 BPS)
(contract-call? .ParamVote propose-fee-change
    "swap-fee"
    u50
    u"Increase swap fee to 0.5% to improve protocol revenue")
```

### Creating an Oracle Parameter Proposal

```clarity
;; Propose changing the price deviation threshold to 2% (200 BPS)
(contract-call? .ParamVote propose-oracle-change
    "deviation-threshold"
    u200
    u"Increase deviation threshold for volatile market conditions")
```

### Creating a Configuration Proposal

```clarity
;; Propose changing minimum liquidity requirement
(contract-call? .ParamVote propose-config-change
    "min-liquidity"
    u5000000
    u"Increase minimum liquidity to improve protocol stability")
```

### Voting on a Proposal

```clarity
;; Vote in favor of proposal #1
(contract-call? .ParamVote vote u1 true)

;; Vote against proposal #1
(contract-call? .ParamVote vote u1 false)
```

### Delegating Votes

```clarity
;; Delegate your voting power to another address
(contract-call? .ParamVote delegate-votes 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Revoke delegation
(contract-call? .ParamVote revoke-delegation)
```

### Executing a Passed Proposal

```clarity
;; Execute proposal after voting ends and timelock expires
(contract-call? .ParamVote execute-proposal u1)
```

### Reading Protocol State

```clarity
;; Get current protocol fees
(contract-call? .ParamVote get-protocol-fees)
;; Returns: { swap-fee: u30, withdrawal-fee: u10, flash-loan-fee: u9 }

;; Get oracle parameters
(contract-call? .ParamVote get-oracle-params)
;; Returns: { update-frequency: u6, deviation-threshold: u100, staleness-threshold: u100 }

;; Get proposal details
(contract-call? .ParamVote get-proposal u1)

;; Check if proposal has passed
(contract-call? .ParamVote has-proposal-passed u1)

;; Check if proposal is executable
(contract-call? .ParamVote is-proposal-executable u1)
```

## Contract Functions

### Public Functions

#### Voting Power Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `set-voting-power` | `(user principal) (power uint)` | Admin function to set voting power for a user |
| `delegate-votes` | `(delegate principal)` | Delegate voting power to another address |
| `revoke-delegation` | - | Remove vote delegation |

#### Proposal Creation

| Function | Parameters | Description |
|----------|------------|-------------|
| `propose-fee-change` | `(fee-type string-ascii) (new-value uint) (description string-utf8)` | Create a fee adjustment proposal |
| `propose-oracle-change` | `(param-type string-ascii) (new-value uint) (description string-utf8)` | Create an oracle parameter proposal |
| `propose-config-change` | `(param-type string-ascii) (new-value uint) (description string-utf8)` | Create a protocol config proposal |

#### Voting

| Function | Parameters | Description |
|----------|------------|-------------|
| `vote` | `(proposal-id uint) (support bool)` | Cast vote on a proposal |

#### Execution

| Function | Parameters | Description |
|----------|------------|-------------|
| `execute-proposal` | `(proposal-id uint)` | Execute a passed proposal after timelock |

#### Admin Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `set-contract-owner` | `(new-owner principal)` | Transfer contract ownership |
| `set-emergency-admin` | `(admin optional principal)` | Set emergency admin address |
| `emergency-pause` | - | Pause the protocol |
| `emergency-unpause` | - | Unpause the protocol |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-proposal` | `(proposal-id uint)` | Proposal details or none |
| `get-vote` | `(proposal-id uint) (voter principal)` | Vote details or none |
| `get-voting-power-of` | `(user principal)` | User's voting power |
| `get-delegate` | `(user principal)` | Delegate address or none |
| `get-protocol-fees` | - | Current fee parameters |
| `get-oracle-params` | - | Current oracle parameters |
| `get-protocol-config` | - | Current protocol configuration |
| `get-proposal-count` | - | Total number of proposals |
| `has-proposal-passed` | `(proposal-id uint)` | Boolean indicating passage |
| `is-proposal-executable` | `(proposal-id uint)` | Boolean indicating executability |
| `get-parameter-change-count` | `(param-name string-ascii)` | Number of changes for parameter |
| `get-parameter-change` | `(param-name string-ascii) (index uint)` | Historical change details |
| `get-governance-params` | - | Governance configuration |
| `get-contract-owner` | - | Contract owner address |
| `is-protocol-paused` | - | Boolean pause status |

### Valid Parameter Names

#### Fee Types
- `swap-fee` - Trading swap fee
- `withdrawal-fee` - Withdrawal fee
- `flash-loan-fee` - Flash loan fee

#### Oracle Parameters
- `update-frequency` - Blocks between oracle updates
- `deviation-threshold` - Maximum price deviation allowed
- `staleness-threshold` - Blocks before oracle data is stale

#### Config Parameters
- `min-liquidity` - Minimum liquidity requirement

## Deployment

### Local Development

1. Start the Clarinet console:

```bash
cd ParamVote_contract
clarinet console
```

2. Deploy and interact with the contract locally.

### Testnet Deployment

1. Configure your deployment settings in `settings/Devnet.toml` or create a testnet configuration.

2. Deploy using Clarinet:

```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet before mainnet deployment.

2. Configure mainnet settings in `settings/Mainnet.toml`.

3. Deploy to mainnet:

```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. **Set Initial Voting Power**: Use `set-voting-power` to assign voting power to initial token holders or integrate with your token contract.

2. **Configure Emergency Admin** (Optional): Set an emergency admin address for protocol pause capability.

```clarity
(contract-call? .ParamVote set-emergency-admin (some 'SP...))
```

3. **Transfer Ownership** (If needed): Transfer contract ownership to a multisig or DAO.

```clarity
(contract-call? .ParamVote set-contract-owner 'SP...)
```

## Security Notes

### Access Control

- Only the contract owner can set voting power and transfer ownership
- Only the owner or emergency admin can pause the protocol
- Only the owner can unpause the protocol
- Proposals require minimum voting power stake to create

### Voting Security

- Each address can only vote once per proposal
- Delegated voting power cannot be used by the original holder
- Voting is only valid during the active voting period
- Vote changes are not permitted after casting

### Timelock Protection

- 12-hour execution delay after voting ends prevents flash loan governance attacks
- Provides time for users to react to passed proposals
- Critical changes cannot be immediately executed

### Parameter Bounds

- Fee parameters are bounded between 0.01% and 10%
- Oracle deviation threshold bounded between 0.1% and 10%
- Prevents malicious proposals from setting extreme values

### Audit Trail

- All parameter changes are recorded in `parameter-history`
- Each change includes old value, new value, block height, and proposal ID
- Full transparency for governance decisions

### Best Practices

1. **Review Proposals Carefully**: Always verify proposal parameters before voting
2. **Monitor Timelock Period**: Watch for passed proposals during execution delay
3. **Secure Admin Keys**: Protect owner and emergency admin private keys
4. **Test on Testnet**: Thoroughly test all governance actions before mainnet
5. **Community Communication**: Announce proposals through off-chain channels before on-chain submission

### Known Limitations

- Voting power must be set manually by admin (consider integrating with token contract)
- No proposal cancellation mechanism after creation
- Single-choice voting only (no ranked choice or quadratic voting)
- Fixed governance parameters (voting period, quorum, etc.)

## License

This project is licensed under the MIT License - see the LICENSE file for details.
