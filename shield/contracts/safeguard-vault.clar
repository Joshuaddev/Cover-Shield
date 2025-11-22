;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u900))
(define-constant err-not-found (err u901))
(define-constant err-already-exists (err u902))
(define-constant err-policy-expired (err u903))
(define-constant err-claim-pending (err u904))
(define-constant err-insufficient-pool (err u905))
(define-constant err-invalid-parameters (err u906))
(define-constant err-not-policyholder (err u907))
(define-constant err-already-claimed (err u908))

;; Data Variables
(define-data-var policy-nonce uint u0)
(define-data-var claim-nonce uint u0)
(define-data-var total-pool-balance uint u0)

;; Policy Status
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-claimed u3)
(define-constant status-cancelled u4)

;; Claim Status
(define-constant claim-pending u1)
(define-constant claim-approved u2)
(define-constant claim-rejected u3)
(define-constant claim-paid u4)

;; Data Maps
(define-map policies
    uint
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
)

(define-map claims
    uint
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
)

(define-map policy-types
    (string-ascii 32)
    {
        base-premium: uint,
        max-coverage: uint,
        coverage-duration: uint,
        pool-contribution: uint
    }
)

(define-map holder-policies
    principal
    (list 20 uint)
)

(define-map policy-claims
    uint
    (list 10 uint)
)

;; Initialize policy types
(map-set policy-types "crop-weather"
    { base-premium: u50000000, max-coverage: u1000000000, coverage-duration: u52560, pool-contribution: u20 }
)

(map-set policy-types "flight-delay"
    { base-premium: u10000000, max-coverage: u200000000, coverage-duration: u1008, pool-contribution: u15 }
)

(map-set policy-types "smart-contract"
    { base-premium: u100000000, max-coverage: u5000000000, coverage-duration: u105120, pool-contribution: u25 }
)

;; Private Functions
(define-private (calculate-premium (policy-type (string-ascii 32)) (coverage uint))
    (match (map-get? policy-types policy-type)
        type-info (/ (* coverage (get base-premium type-info)) (get max-coverage type-info))
        u0
    )
)

(define-private (is-policy-active (policy-id uint))
    (match (map-get? policies policy-id)
        policy (and (is-eq (get status policy) status-active) 
                   (< stacks-block-height (get end-block policy)))
        false
    )
)

;; Public Functions
(define-public (purchase-policy
    (policy-type (string-ascii 32))
    (coverage-amount uint)
    (trigger-condition uint)
    (beneficiary principal)
)
    (let
        (
            (policy-id (var-get policy-nonce))
            (type-info (unwrap! (map-get? policy-types policy-type) err-not-found))
            (premium (calculate-premium policy-type coverage-amount))
            (pool-amount (/ (* premium (get pool-contribution type-info)) u100))
            (holder-list (default-to (list) (map-get? holder-policies tx-sender)))
        )
        (asserts! (<= coverage-amount (get max-coverage type-info)) err-invalid-parameters)
        (asserts! (> coverage-amount u0) err-invalid-parameters)
        
        (map-set policies policy-id
            {
                holder: tx-sender,
                policy-type: policy-type,
                coverage-amount: coverage-amount,
                premium-paid: premium,
                start-block: stacks-block-height,
                end-block: (+ stacks-block-height (get coverage-duration type-info)),
                status: status-active,
                trigger-condition: trigger-condition,
                beneficiary: beneficiary
            }
        )
        
        (var-set total-pool-balance (+ (var-get total-pool-balance) pool-amount))
        (map-set holder-policies tx-sender (unwrap-panic (as-max-len? (append holder-list policy-id) u20)))
        (var-set policy-nonce (+ policy-id u1))
        (ok { policy-id: policy-id, premium: premium })
    )
)

(define-public (file-claim (policy-id uint) (trigger-value uint))
    (let
        (
            (claim-id (var-get claim-nonce))
            (policy (unwrap! (map-get? policies policy-id) err-not-found))
            (claim-list (default-to (list) (map-get? policy-claims policy-id)))
        )
        (asserts! (is-eq tx-sender (get holder policy)) err-not-policyholder)
        (asserts! (is-policy-active policy-id) err-policy-expired)
        (asserts! (>= trigger-value (get trigger-condition policy)) err-invalid-parameters)
        
        (map-set claims claim-id
            {
                policy-id: policy-id,
                claimant: tx-sender,
                claim-amount: (get coverage-amount policy),
                submitted-at: stacks-block-height,
                status: claim-pending,
                trigger-value: trigger-value,
                processed-at: none,
                payout-amount: none
            }
        )
        
        (map-set policy-claims policy-id (unwrap-panic (as-max-len? (append claim-list claim-id) u10)))
        (var-set claim-nonce (+ claim-id u1))
        (ok claim-id)
    )
)

(define-public (process-claim (claim-id uint) (approved bool))
    (let
        (
            (claim (unwrap! (map-get? claims claim-id) err-not-found))
            (policy (unwrap! (map-get? policies (get policy-id claim)) err-not-found))
            (payout (if approved (get claim-amount claim) u0))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-eq (get status claim) claim-pending) err-already-claimed)
        
        (if approved
            (begin
                (asserts! (>= (var-get total-pool-balance) payout) err-insufficient-pool)
                (var-set total-pool-balance (- (var-get total-pool-balance) payout))
                (map-set policies (get policy-id claim) (merge policy { status: status-claimed }))
                (map-set claims claim-id 
                    (merge claim { status: claim-paid, processed-at: (some stacks-block-height), payout-amount: (some payout) })
                )
                (ok payout)
            )
            (begin
                (map-set claims claim-id 
                    (merge claim { status: claim-rejected, processed-at: (some stacks-block-height), payout-amount: none })
                )
                (ok u0)
            )
        )
    )
)

(define-public (cancel-policy (policy-id uint))
    (let
        (
            (policy (unwrap! (map-get? policies policy-id) err-not-found))
        )
        (asserts! (is-eq tx-sender (get holder policy)) err-not-policyholder)
        (asserts! (is-eq (get status policy) status-active) err-policy-expired)
        
        (map-set policies policy-id (merge policy { status: status-cancelled }))
        (ok true)
    )
)

;; Read-only Functions
(define-read-only (get-policy-info (policy-id uint))
    (map-get? policies policy-id)
)

(define-read-only (get-claim-info (claim-id uint))
    (map-get? claims claim-id)
)

(define-read-only (get-policy-type-info (policy-type (string-ascii 32)))
    (map-get? policy-types policy-type)
)

(define-read-only (get-holder-policies (holder principal))
    (map-get? holder-policies holder)
)

(define-read-only (get-policy-claims (policy-id uint))
    (map-get? policy-claims policy-id)
)

(define-read-only (get-premium-quote (policy-type (string-ascii 32)) (coverage uint))
    (ok (calculate-premium policy-type coverage))
)

(define-read-only (get-pool-balance)
    (ok (var-get total-pool-balance))
)

(define-read-only (is-policy-valid (policy-id uint))
    (ok (is-policy-active policy-id))
)
