;; portfolio-rebalancer
;; Automated Portfolio Rebalancing Contract
;; Handles target allocation management and automated rebalancing operations

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u501))
(define-constant ERR_INVALID_ALLOCATION (err u502))
(define-constant ERR_INSUFFICIENT_DEVIATION (err u503))
(define-constant ERR_REBALANCING_TOO_SOON (err u504))
(define-constant ERR_NOT_INITIALIZED (err u505))
(define-constant ERR_ALREADY_INITIALIZED (err u506))
(define-constant ERR_INVALID_THRESHOLD (err u507))
(define-constant ERR_REBALANCING_DISABLED (err u508))
(define-constant ERR_NO_ASSETS (err u509))
(define-constant ERR_TREASURY_ERROR (err u510))
(define-constant ERR_INVALID_STRATEGY (err u511))
(define-constant ERR_CALCULATION_ERROR (err u512))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant PRECISION u10000) ;; 100% in basis points
(define-constant MIN_REBALANCING_INTERVAL u144) ;; ~24 hours in blocks
(define-constant MAX_THRESHOLD u2000) ;; 20% max threshold
(define-constant DEFAULT_THRESHOLD u500) ;; 5% default threshold
(define-constant MIN_PORTFOLIO_VALUE u1000000) ;; 1 STX minimum

;; Treasury contract reference
(define-constant TREASURY_CONTRACT .treasury-core)

;; data vars
(define-data-var initialized bool false)
(define-data-var rebalancing-enabled bool true)
(define-data-var rebalancing-threshold uint DEFAULT_THRESHOLD) ;; basis points
(define-data-var last-rebalancing-block uint u0)
(define-data-var rebalancing-admin principal CONTRACT_OWNER)
(define-data-var next-rebalancing-id uint u1)
(define-data-var auto-rebalancing-enabled bool false)
(define-data-var min-rebalancing-interval uint MIN_REBALANCING_INTERVAL)

;; Target allocations (basis points - must sum to PRECISION)
(define-data-var target-stx-allocation uint u10000) ;; 100% STX initially
(define-data-var target-btc-allocation uint u0) ;; 0% BTC initially
(define-data-var target-stable-allocation uint u0) ;; 0% Stablecoins initially

;; Current allocations tracking
(define-data-var current-stx-allocation uint u10000)
(define-data-var current-btc-allocation uint u0)
(define-data-var current-stable-allocation uint u0)

;; Portfolio statistics
(define-data-var total-rebalancing-count uint u0)
(define-data-var last-portfolio-value uint u0)
(define-data-var rebalancing-fees-paid uint u0)

;; maps

;; Rebalancing history
(define-map rebalancing-history 
    uint 
    {
        timestamp: uint,
        block-height: uint,
        portfolio-value-before: uint,
        portfolio-value-after: uint,
        stx-allocation-before: uint,
        stx-allocation-after: uint,
        btc-allocation-before: uint,
        btc-allocation-after: uint,
        stable-allocation-before: uint,
        stable-allocation-after: uint,
        rebalancing-trigger: (string-ascii 50),
        gas-fees: uint
    }
)

;; Strategy configurations
(define-map rebalancing-strategies 
    (string-ascii 20)
    {
        description: (string-ascii 100),
        stx-target: uint,
        btc-target: uint,
        stable-target: uint,
        threshold: uint,
        enabled: bool
    }
)

;; Performance tracking
(define-map monthly-performance 
    uint ;; YYYYMM format
    {
        start-value: uint,
        end-value: uint,
        rebalancing-count: uint,
        fees-paid: uint,
        best-allocation: (string-ascii 20)
    }
)

;; private functions

(define-private (is-initialized)
    (var-get initialized)
)

(define-private (is-authorized (user principal))
    (or 
        (is-eq user (var-get rebalancing-admin))
        (is-eq user CONTRACT_OWNER)
    )
)

(define-private (calculate-allocation-deviation (current-allocation uint) (target-allocation uint))
    (if (>= current-allocation target-allocation)
        (- current-allocation target-allocation)
        (- target-allocation current-allocation)
    )
)

(define-private (needs-rebalancing)
    (let (
        (stx-deviation (calculate-allocation-deviation (var-get current-stx-allocation) (var-get target-stx-allocation)))
        (btc-deviation (calculate-allocation-deviation (var-get current-btc-allocation) (var-get target-btc-allocation)))
        (stable-deviation (calculate-allocation-deviation (var-get current-stable-allocation) (var-get target-stable-allocation)))
        (threshold (var-get rebalancing-threshold))
    )
        (or 
            (>= stx-deviation threshold)
            (>= btc-deviation threshold)
            (>= stable-deviation threshold)
        )
    )
)

(define-private (can-rebalance)
    (let ((blocks-since-last (- stacks-block-height (var-get last-rebalancing-block))))
        (and 
            (var-get rebalancing-enabled)
            (>= blocks-since-last (var-get min-rebalancing-interval))
        )
    )
)

(define-private (calculate-portfolio-value)
    ;; For simplicity, we'll use the treasury STX balance as portfolio value
    ;; In a real implementation, this would aggregate all asset values
    ;; This is a simplified version that returns a default value
    (var-get last-portfolio-value)
)

(define-private (update-current-allocations (stx-alloc uint) (btc-alloc uint) (stable-alloc uint))
    (begin
        (var-set current-stx-allocation stx-alloc)
        (var-set current-btc-allocation btc-alloc)
        (var-set current-stable-allocation stable-alloc)
        true
    )
)

(define-private (record-rebalancing (trigger (string-ascii 50)) (portfolio-value-before uint) (portfolio-value-after uint) (gas-fees uint))
    (let (
        (rebalancing-id (var-get next-rebalancing-id))
        (stx-before (var-get current-stx-allocation))
        (btc-before (var-get current-btc-allocation))
        (stable-before (var-get current-stable-allocation))
        (stx-after (var-get target-stx-allocation))
        (btc-after (var-get target-btc-allocation))
        (stable-after (var-get target-stable-allocation))
    )
        (map-set rebalancing-history rebalancing-id {
            timestamp: stacks-block-height,
            block-height: stacks-block-height,
            portfolio-value-before: portfolio-value-before,
            portfolio-value-after: portfolio-value-after,
            stx-allocation-before: stx-before,
            stx-allocation-after: stx-after,
            btc-allocation-before: btc-before,
            btc-allocation-after: btc-after,
            stable-allocation-before: stable-before,
            stable-allocation-after: stable-after,
            rebalancing-trigger: trigger,
            gas-fees: gas-fees
        })
        (var-set next-rebalancing-id (+ rebalancing-id u1))
        (var-set total-rebalancing-count (+ (var-get total-rebalancing-count) u1))
        (var-set rebalancing-fees-paid (+ (var-get rebalancing-fees-paid) gas-fees))
        (var-set last-rebalancing-block stacks-block-height)
        rebalancing-id
    )
)

(define-private (validate-allocations (stx uint) (btc uint) (stable uint))
    (is-eq (+ stx btc stable) PRECISION)
)

;; public functions

;; Initialize the rebalancer
(define-public (initialize)
    (begin
        (asserts! (not (is-initialized)) ERR_ALREADY_INITIALIZED)
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (var-set initialized true)
        ;; Set up default strategy
        (map-set rebalancing-strategies "conservative" {
            description: "Conservative balanced portfolio",
            stx-target: u7000,  ;; 70% STX
            btc-target: u2000,  ;; 20% BTC
            stable-target: u1000, ;; 10% Stables
            threshold: u500,    ;; 5% threshold
            enabled: true
        })
        (ok true)
    )
)

;; Set target allocation percentages
(define-public (set-target-allocation (stx-percent uint) (btc-percent uint) (stable-percent uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (validate-allocations stx-percent btc-percent stable-percent) ERR_INVALID_ALLOCATION)
        
        (var-set target-stx-allocation stx-percent)
        (var-set target-btc-allocation btc-percent)
        (var-set target-stable-allocation stable-percent)
        
        (ok {stx: stx-percent, btc: btc-percent, stable: stable-percent})
    )
)

;; Set rebalancing threshold
(define-public (set-rebalancing-threshold (threshold uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (<= threshold MAX_THRESHOLD) ERR_INVALID_THRESHOLD)
        (var-set rebalancing-threshold threshold)
        (ok threshold)
    )
)

;; Toggle rebalancing enabled/disabled
(define-public (toggle-rebalancing)
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (var-set rebalancing-enabled (not (var-get rebalancing-enabled)))
        (ok (var-get rebalancing-enabled))
    )
)

;; Manual rebalancing trigger
(define-public (rebalance-portfolio)
    (let (
        (portfolio-value-before (var-get last-portfolio-value))
        (estimated-gas u1000) ;; Simplified gas estimation
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (can-rebalance) ERR_REBALANCING_TOO_SOON)
        (asserts! (>= portfolio-value-before MIN_PORTFOLIO_VALUE) ERR_NO_ASSETS)
        
        ;; Check if rebalancing is actually needed
        (if (needs-rebalancing)
            (begin
                ;; Update allocations to target
                (update-current-allocations 
                    (var-get target-stx-allocation)
                    (var-get target-btc-allocation)
                    (var-get target-stable-allocation)
                )
                
                ;; Update treasury allocation
                (match (contract-call? TREASURY_CONTRACT update-portfolio-allocation (var-get target-stx-allocation))
                    success (begin
                        ;; Get updated portfolio value from treasury
                        (let (
                            (portfolio-value-after (contract-call? TREASURY_CONTRACT get-treasury-balance))
                            (rebalancing-id (record-rebalancing "manual" portfolio-value-before portfolio-value-after estimated-gas))
                        )
                            (var-set last-portfolio-value portfolio-value-after)
                            (ok rebalancing-id)
                        )
                    )
                    error ERR_TREASURY_ERROR
                )
            )
            ERR_INSUFFICIENT_DEVIATION
        )
    )
)

;; Auto-rebalancing trigger (can be called by anyone if enabled)
(define-public (auto-rebalance)
    (let (
        (portfolio-value-before (var-get last-portfolio-value))
        (estimated-gas u500)
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (var-get auto-rebalancing-enabled) ERR_REBALANCING_DISABLED)
        (asserts! (can-rebalance) ERR_REBALANCING_TOO_SOON)
        (asserts! (needs-rebalancing) ERR_INSUFFICIENT_DEVIATION)
        (asserts! (>= portfolio-value-before MIN_PORTFOLIO_VALUE) ERR_NO_ASSETS)
        
        ;; Update allocations to target
        (update-current-allocations 
            (var-get target-stx-allocation)
            (var-get target-btc-allocation)
            (var-get target-stable-allocation)
        )
        
        ;; Update treasury allocation
        (match (contract-call? TREASURY_CONTRACT update-portfolio-allocation (var-get target-stx-allocation))
            success (begin
                ;; Get updated portfolio value from treasury
                (let (
                    (portfolio-value-after (contract-call? TREASURY_CONTRACT get-treasury-balance))
                    (rebalancing-id (record-rebalancing "automatic" portfolio-value-before portfolio-value-after estimated-gas))
                )
                    (var-set last-portfolio-value portfolio-value-after)
                    (ok rebalancing-id)
                )
            )
            error ERR_TREASURY_ERROR
        )
    )
)

;; Enable/disable auto-rebalancing
(define-public (set-auto-rebalancing (enabled bool))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (var-set auto-rebalancing-enabled enabled)
        (ok enabled)
    )
)

;; Update minimum rebalancing interval
(define-public (set-min-rebalancing-interval (interval uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (var-set min-rebalancing-interval interval)
        (ok interval)
    )
)

;; Create or update rebalancing strategy
(define-public (create-strategy (name (string-ascii 20)) (description (string-ascii 100)) (stx-target uint) (btc-target uint) (stable-target uint) (threshold uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (validate-allocations stx-target btc-target stable-target) ERR_INVALID_ALLOCATION)
        (asserts! (<= threshold MAX_THRESHOLD) ERR_INVALID_THRESHOLD)
        
        (map-set rebalancing-strategies name {
            description: description,
            stx-target: stx-target,
            btc-target: btc-target,
            stable-target: stable-target,
            threshold: threshold,
            enabled: true
        })
        (ok name)
    )
)

;; Apply a predefined strategy
(define-public (apply-strategy (strategy-name (string-ascii 20)))
    (let ((strategy (map-get? rebalancing-strategies strategy-name)))
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        
        (match strategy
            strategy-data (begin
                (asserts! (get enabled strategy-data) ERR_INVALID_STRATEGY)
                (var-set target-stx-allocation (get stx-target strategy-data))
                (var-set target-btc-allocation (get btc-target strategy-data))
                (var-set target-stable-allocation (get stable-target strategy-data))
                (var-set rebalancing-threshold (get threshold strategy-data))
                (ok strategy-name)
            )
            ERR_INVALID_STRATEGY
        )
    )
)

;; Transfer admin rights
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get rebalancing-admin)) ERR_NOT_AUTHORIZED)
        (var-set rebalancing-admin new-admin)
        (ok new-admin)
    )
)

;; read-only functions

(define-read-only (get-target-allocation)
    {
        stx: (var-get target-stx-allocation),
        btc: (var-get target-btc-allocation),
        stable: (var-get target-stable-allocation)
    }
)

(define-read-only (get-current-allocation)
    {
        stx: (var-get current-stx-allocation),
        btc: (var-get current-btc-allocation),
        stable: (var-get current-stable-allocation)
    }
)

(define-read-only (get-rebalancing-info)
    {
        initialized: (var-get initialized),
        enabled: (var-get rebalancing-enabled),
        auto-enabled: (var-get auto-rebalancing-enabled),
        threshold: (var-get rebalancing-threshold),
        last-rebalancing-block: (var-get last-rebalancing-block),
        min-interval: (var-get min-rebalancing-interval),
        admin: (var-get rebalancing-admin)
    }
)

(define-read-only (get-rebalancing-statistics)
    {
        total-rebalances: (var-get total-rebalancing-count),
        last-portfolio-value: (var-get last-portfolio-value),
        total-fees-paid: (var-get rebalancing-fees-paid),
        next-rebalancing-id: (var-get next-rebalancing-id)
    }
)

(define-read-only (check-rebalancing-needed)
    {
        needs-rebalancing: (needs-rebalancing),
        can-rebalance: (can-rebalance),
        current-allocations: (get-current-allocation),
        target-allocations: (get-target-allocation),
        threshold: (var-get rebalancing-threshold)
    }
)

(define-read-only (get-rebalancing-history (rebalancing-id uint))
    (map-get? rebalancing-history rebalancing-id)
)

(define-read-only (get-strategy (strategy-name (string-ascii 20)))
    (map-get? rebalancing-strategies strategy-name)
)

(define-read-only (calculate-allocation-deviations)
    (let (
        (stx-dev (calculate-allocation-deviation (var-get current-stx-allocation) (var-get target-stx-allocation)))
        (btc-dev (calculate-allocation-deviation (var-get current-btc-allocation) (var-get target-btc-allocation)))
        (stable-dev (calculate-allocation-deviation (var-get current-stable-allocation) (var-get target-stable-allocation)))
    )
        {
            stx-deviation: stx-dev,
            btc-deviation: btc-dev,
            stable-deviation: stable-dev,
            max-deviation: (if (>= stx-dev btc-dev) 
                             (if (>= stx-dev stable-dev) stx-dev stable-dev)
                             (if (>= btc-dev stable-dev) btc-dev stable-dev))
        }
    )
)

(define-read-only (get-portfolio-health)
    (let (
        (portfolio-value (var-get last-portfolio-value))
        (deviations (calculate-allocation-deviations))
        (needs-rebal (needs-rebalancing))
    )
        {
            portfolio-value: portfolio-value,
            health-score: (if needs-rebal u50 u100), ;; Simple health scoring
            needs-rebalancing: needs-rebal,
            max-deviation: (get max-deviation deviations),
            blocks-until-next-rebalance: (if (>= stacks-block-height (+ (var-get last-rebalancing-block) (var-get min-rebalancing-interval))) 
                                           u0 
                                           (- (+ (var-get last-rebalancing-block) (var-get min-rebalancing-interval)) stacks-block-height))
        }
    )
)

