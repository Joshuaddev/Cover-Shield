# SafeGuard Vault (safeguard-vault.clar)

A Clarity smart contract for decentralized parametric insurance with automated claims processing, risk pooling, and transparent policy management.

## Overview

SafeGuard Vault implements a peer-to-peer parametric insurance platform where payouts are triggered automatically by predefined conditions rather than subjective damage assessments. Premiums contribute to a shared risk pool, enabling community-backed coverage for weather events, flight delays, smart contract failures, and more.

## Features

- **Parametric Insurance**: Automatic payouts based on measurable trigger conditions
- **Risk Pooling**: Premiums fund a shared pool for claim payouts
- **Multiple Policy Types**: Crop weather, flight delay, smart contract coverage
- **Dynamic Premiums**: Calculated based on coverage amount and risk profile
- **Claims Workflow**: Submit, process, and track claims on-chain
- **Policy Management**: Purchase, cancel, and monitor policy status
- **Transparent Pool**: Real-time visibility of total pool balance
- **Beneficiary Support**: Designate payout recipients

## What is Parametric Insurance?

Unlike traditional insurance requiring damage assessment, parametric insurance uses objective triggers:

**Traditional Insurance:**
```
1. Event occurs (flood)
2. File claim with documentation
3. Adjuster inspects damage
4. Negotiate settlement
5. Wait weeks/months for payout
Result: Subjective, slow, contentious
```

**Parametric Insurance:**
```
1. Event occurs (rainfall exceeds 200mm)
2. Trigger condition met automatically
3. Claim processed instantly
4. Payout sent immediately
Result: Objective, fast, transparent
```

## Supported Policy Types

| Policy Type | Base Premium | Max Coverage | Duration | Pool Contribution |
|-------------|--------------|--------------|----------|-------------------|
| **crop-weather** | 50 tokens | 1,000 tokens | ~1 year | 20% |
| **flight-delay** | 10 tokens | 200 tokens | ~1 week | 15% |
| **smart-contract** | 100 tokens | 5,000 tokens | ~2 years | 25% |

### Crop Weather Insurance
- **Trigger**: Rainfall below/above threshold (mm)
- **Use Case**: Farmers protecting against drought or flooding
- **Duration**: Full growing season coverage

### Flight Delay Insurance
- **Trigger**: Delay exceeds threshold (minutes)
- **Use Case**: Travelers protecting against missed connections
- **Duration**: Single trip coverage

### Smart Contract Insurance
- **Trigger**: Contract failure or exploit detected
- **Use Case**: DeFi users protecting deposited funds
- **Duration**: Long-term protocol coverage

## Contract Functions

### Public Functions

#### `purchase-policy`
Purchase a new insurance policy with coverage parameters.

**Parameters:**
- `policy-type` (string-ascii 32): Type of coverage
- `coverage-amount` (uint): Maximum payout amount
- `trigger-condition` (uint): Condition threshold for payout
- `beneficiary` (principal): Address to receive payout

**Returns:** Policy ID and premium amount

**Example:**
```clarity
;; Purchase crop weather insurance with 500 token coverage
;; Trigger: Rainfall below 100mm
(contract-call? .safeguard-vault purchase-policy
    "crop-weather"
    u500000000      ;; 500 tokens coverage
    u100            ;; Trigger: rainfall < 100mm
    tx-sender       ;; Self as beneficiary
)
;; Returns: (ok { policy-id: u0, premium: u25000000 })
;; Premium: 25 tokens (500 × 50/1000)
;; Pool receives: 5 tokens (25 × 20%)
```

#### `file-claim`
Submit a claim when trigger condition is met.

**Parameters:**
- `policy-id` (uint): Policy to claim against
- `trigger-value` (uint): Actual measured value (must meet trigger)

**Returns:** Claim ID

**Restrictions:** Only policyholder, policy must be active, trigger met

**Example:**
```clarity
;; File claim for drought (rainfall was 80mm, below 100mm trigger)
(contract-call? .safeguard-vault file-claim
    u0      ;; Policy ID
    u80     ;; Actual rainfall was 80mm
)
;; Returns: (ok u0)  <- Claim ID
;; Claim status: PENDING
```

#### `process-claim`
Process a pending claim (approve or reject).

**Parameters:**
- `claim-id` (uint): Claim to process
- `approved` (bool): Approve (true) or reject (false)

**Returns:** Payout amount (0 if rejected)

**Restrictions:** Only contract owner (oracle role)

**Example:**
```clarity
;; Approve claim - farmer gets payout
(contract-call? .safeguard-vault process-claim u0 true)
;; Returns: (ok u500000000)  <- 500 tokens paid out
;; Pool balance reduced by 500 tokens
;; Policy status: CLAIMED
```

#### `cancel-policy`
Cancel an active policy (no refund).

**Parameters:**
- `policy-id` (uint): Policy to cancel

**Returns:** Success boolean

**Restrictions:** Only policyholder, policy must be active

**Example:**
```clarity
;; Cancel policy before coverage needed
(contract-call? .safeguard-vault cancel-policy u0)
;; Returns: (ok true)
;; Policy status: CANCELLED
```

### Read-Only Functions

#### `get-policy-info`
Retrieves complete policy details.

**Parameters:**
- `policy-id` (uint)

**Returns:** Policy object
```clarity
{
    holder: principal,
    policy-type: (string-ascii 32),
    coverage-amount: uint,
    premium-paid: uint,
    start-block: uint,
    end-block: uint,
    status: uint,
    trigger-condition: uint,
    beneficiary: principal
}
```

#### `get-claim-info`
Retrieves claim details and status.

**Parameters:**
- `claim-id` (uint)

**Returns:** Claim object
```clarity
{
    policy-id: uint,
    claimant: principal,
    claim-amount: uint,
    submitted-at: uint,
    status: uint,
    trigger-value: uint,
    processed-at: (optional uint),
    payout-amount: (optional uint)
}
```

#### `get-policy-type-info`
Retrieves configuration for a policy type.

**Parameters:**
- `policy-type` (string-ascii 32)

**Returns:** Policy type configuration
```clarity
{
    base-premium: uint,
    max-coverage: uint,
    coverage-duration: uint,
    pool-contribution: uint
}
```

#### `get-holder-policies`
Lists all policies owned by a holder.

**Parameters:**
- `holder` (principal)

**Returns:** List of policy IDs (up to 20)

#### `get-policy-claims`
Lists all claims filed against a policy.

**Parameters:**
- `policy-id` (uint)

**Returns:** List of claim IDs (up to 10)

#### `get-premium-quote`
Calculate premium for a policy before purchase.

**Parameters:**
- `policy-type` (string-ascii 32)
- `coverage` (uint): Desired coverage amount

**Returns:** Premium amount

**Example:**
```clarity
;; Get quote for 1000 token smart contract coverage
(contract-call? .safeguard-vault get-premium-quote 
    "smart-contract"
    u1000000000
)
;; Returns: (ok u20000000)  <- 20 tokens premium
```

#### `get-pool-balance`
Shows current total risk pool balance.

**Returns:** Pool balance (uint)

**Example:**
```clarity
(contract-call? .safeguard-vault get-pool-balance)
;; Returns: (ok u50000000000)  <- 50,000 tokens in pool
```

#### `is-policy-valid`
Checks if a policy is currently active and within coverage period.

**Parameters:**
- `policy-id` (uint)

**Returns:** Boolean

## Policy Status Codes

| Code | Status | Description |
|------|--------|-------------|
| u1 | ACTIVE | Policy in force, can file claims |
| u2 | EXPIRED | Coverage period ended |
| u3 | CLAIMED | Successful claim paid out |
| u4 | CANCELLED | Cancelled by policyholder |

## Claim Status Codes

| Code | Status | Description |
|------|--------|-------------|
| u1 | PENDING | Awaiting processing |
| u2 | APPROVED | Approved but not yet paid |
| u3 | REJECTED | Claim denied |
| u4 | PAID | Payout completed |

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u900 | err-owner-only | Only admin can perform action |
| u901 | err-not-found | Policy, claim, or type not found |
| u902 | err-already-exists | Duplicate entry |
| u903 | err-policy-expired | Policy no longer active |
| u904 | err-claim-pending | Claim already in progress |
| u905 | err-insufficient-pool | Pool can't cover payout |
| u906 | err-invalid-parameters | Invalid input values |
| u907 | err-not-policyholder | Not the policy owner |
| u908 | err-already-claimed | Claim already processed |

## Complete Workflow Examples

### Crop Weather Insurance Journey

```clarity
;; === FARMER'S JOURNEY ===

;; 1. Farmer checks premium for drought protection
(contract-call? .safeguard-vault get-premium-quote 
    "crop-weather"
    u800000000    ;; 800 tokens coverage
)
;; Returns: (ok u40000000)  <- 40 tokens premium

;; 2. Farmer purchases policy (trigger: rainfall < 150mm)
(contract-call? .safeguard-vault purchase-policy
    "crop-weather"
    u800000000    ;; 800 tokens coverage
    u150          ;; Trigger: rainfall below 150mm
    tx-sender     ;; Farmer receives payout
)
;; Returns: (ok { policy-id: u0, premium: u40000000 })
;; 8 tokens (20%) added to risk pool

;; 3. Check policy details
(contract-call? .safeguard-vault get-policy-info u0)
;; Shows: coverage-amount: u800000000, trigger-condition: u150, status: u1

;; 4. Drought occurs - only 95mm rainfall this season
;; Weather oracle confirms rainfall measurement

;; 5. Farmer files claim with measured value
(contract-call? .safeguard-vault file-claim u0 u95)
;; Returns: (ok u0)  <- Claim ID
;; 95 < 150 → Trigger condition met!

;; 6. Check claim status
(contract-call? .safeguard-vault get-claim-info u0)
;; Shows: status: u1 (PENDING), claim-amount: u800000000

;; 7. Oracle processes claim (verifies rainfall data)
(contract-call? .safeguard-vault process-claim u0 true)
;; Returns: (ok u800000000)
;; Farmer receives 800 tokens!

;; 8. Verify final states
(contract-call? .safeguard-vault get-policy-info u0)
;; Shows: status: u3 (CLAIMED)

(contract-call? .safeguard-vault get-claim-info u0)
;; Shows: status: u4 (PAID), payout-amount: (some u800000000)
```

### Flight Delay Insurance Journey

```clarity
;; === TRAVELER'S JOURNEY ===

;; 1. Traveler buys coverage for business flight
(contract-call? .safeguard-vault purchase-policy
    "flight-delay"
    u150000000    ;; 150 tokens coverage
    u120          ;; Trigger: delay > 120 minutes
    tx-sender
)
;; Returns: (ok { policy-id: u1, premium: u7500000 })
;; Premium: 7.5 tokens

;; 2. Flight delayed 180 minutes - missed connection!

;; 3. File claim with actual delay
(contract-call? .safeguard-vault file-claim u1 u180)
;; Returns: (ok u1)
;; 180 > 120 → Trigger met!

;; 4. Airline data confirms delay, oracle processes
(contract-call? .safeguard-vault process-claim u1 true)
;; Returns: (ok u150000000)
;; Traveler compensated immediately!
```

### Smart Contract Coverage Journey

```clarity
;; === DEFI USER'S JOURNEY ===

;; 1. User wants to protect 2000 tokens in DeFi protocol
(contract-call? .safeguard-vault get-premium-quote 
    "smart-contract"
    u2000000000
)
;; Returns: (ok u40000000)  <- 40 tokens premium/year

;; 2. Purchase protection
(contract-call? .safeguard-vault purchase-policy
    "smart-contract"
    u2000000000   ;; 2000 tokens coverage
    u1            ;; Trigger: any exploit (value > 0)
    tx-sender
)
;; Returns: (ok { policy-id: u2, premium: u40000000 })
;; 10 tokens (25%) to risk pool

;; 3. Protocol gets exploited! User loses funds.

;; 4. File claim for exploit
(contract-call? .safeguard-vault file-claim u2 u1)
;; Returns: (ok u2)

;; 5. Security team verifies exploit, oracle approves
(contract-call? .safeguard-vault process-claim u2 true)
;; Returns: (ok u2000000000)
;; User recovers 2000 tokens from insurance pool!
```

### Risk Pool Dynamics

```clarity
;; === POOL MONITORING ===

;; 1. Check initial pool balance
(contract-call? .safeguard-vault get-pool-balance)
;; Returns: (ok u0)

;; 2. 100 farmers buy crop insurance
;; Each pays 40 tokens premium (20% = 8 tokens to pool)
;; Pool balance: 800 tokens (100 × 8)

;; 3. Check pool after premiums
(contract-call? .safeguard-vault get-pool-balance)
;; Returns: (ok u800000000)  <- 800 tokens

;; 4. Drought year - 5 farmers file successful claims
;; Each claim: 800 tokens
;; Total payouts: 4,000 tokens

;; 5. Pool becomes insufficient
(contract-call? .safeguard-vault process-claim u50 true)
;; Returns: (err u905)  <- err-insufficient-pool
;; Pool can't cover all claims!

;; 6. Need more premiums or reinsurance
```

## Premium Calculation

```
Premium = (Coverage Amount × Base Premium) ÷ Max Coverage

Examples:

Crop Weather (500 tokens coverage):
Premium = (500 × 50) ÷ 1000 = 25 tokens

Flight Delay (100 tokens coverage):
Premium = (100 × 10) ÷ 200 = 5 tokens

Smart Contract (3000 tokens coverage):
Premium = (3000 × 100) ÷ 5000 = 60 tokens
```

## Pool Contribution Formula

```
Pool Contribution = Premium × Pool Percentage

Examples:

Crop Weather (25 token premium, 20% pool):
Pool gets: 25 × 0.20 = 5 tokens

Flight Delay (5 token premium, 15% pool):
Pool gets: 5 × 0.15 = 0.75 tokens

Smart Contract (60 token premium, 25% pool):
Pool gets: 60 × 0.25 = 15 tokens
```

## Real-World Applications

### Agricultural Insurance
```
Region: Midwest Farmland
Policies: 500 farmers
Coverage: $50,000 average
Trigger: Soil moisture < 30%
Result: Automated payouts during drought
```

### Travel Insurance
```
Application: Airline Partnerships
Policies: 10,000 flights/month
Coverage: $200-500 per ticket
Trigger: Delay > 2 hours (from flight data API)
Result: Instant compensation, no claims process
```

### DeFi Protocol Coverage
```
Platform: Lending Protocol
Policies: 1,000 depositors
Coverage: Up to $100,000
Trigger: TVL drops > 50% in 24hrs
Result: Automatic protection against exploits
```

### Event Cancellation
```
Use Case: Concert Insurance
Policies: Event organizers
Coverage: Ticket revenue
Trigger: Official cancellation notice
Result: Revenue protection for promoters
```

## Advantages Over Traditional Insurance

✅ **Objective Triggers**: No subjective damage assessment  
✅ **Instant Payouts**: No weeks of claim processing  
✅ **Transparent Pool**: See funds available for claims  
✅ **No Paperwork**: On-chain claims, no documentation  
✅ **Immutable Records**: Policies and claims can't be altered  
✅ **Global Access**: Anyone can purchase coverage  
✅ **Lower Costs**: No adjusters, less overhead  

## Security Considerations

- **Oracle Trust**: Claims require trusted oracle verification
- **Pool Solvency**: Payouts limited by pool balance
- **Trigger Validation**: Only valid trigger values accepted
- **Policyholder Protection**: Only owner can file claims
- **Single Claim**: One successful claim per policy
- **Expiration Enforcement**: No claims after coverage ends
- **Limit Enforcement**: Coverage cannot exceed max

## Limitations

- **Oracle Dependency**: Requires trusted data feed for triggers
- **Pool Risk**: Large claims can deplete pool
- **No Partial Payouts**: Full coverage or nothing
- **Fixed Triggers**: Cannot modify trigger after purchase
- **No Refunds**: Cancelled policies don't return premium
- **Single Payout**: One claim per policy lifetime
- **Manual Processing**: Claims require oracle action

## Future Enhancements

- **Chainlink Integration**: Automated trigger verification
- **Staking Rewards**: Earn yield by providing pool liquidity
- **Reinsurance**: Protocol-level backup coverage
- **Dynamic Pricing**: Real-time premium adjustments
- **Partial Claims**: Proportional payouts
- **Claim Appeals**: Dispute resolution mechanism
- **Multi-Trigger Policies**: Complex condition combinations
- **Premium Refunds**: Partial refund on cancellation
- **Policy NFTs**: Tradeable insurance policies
- **DAO Governance**: Community-driven policy types

## Integration Example

```clarity
;; Building an insurance aggregator

;; Get comprehensive policy summary
(define-read-only (get-policy-summary (policy-id uint))
    (let
        (
            (policy (unwrap! (contract-call? .safeguard-vault get-policy-info policy-id) err-not-found))
            (claims (default-to (list) (contract-call? .safeguard-vault get-policy-claims policy-id)))
            (is-valid (unwrap! (contract-call? .safeguard-vault is-policy-valid policy-id) err-not-found))
        )
        (ok {
            policy: policy,
            claim-count: (len claims),
            is-active: is-valid,
            days-remaining: (if is-valid 
                               (/ (- (get end-block policy) stacks-block-height) u144)
                               u0)
        })
    )
)
```

**Built to make insurance transparent, fast, and fair. 🛡️**