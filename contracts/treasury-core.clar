;; treasury-core
;; Smart Treasury Management Core Contract
;; Handles fund deposits, withdrawals, and portfolio management with access control

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_INVALID_AMOUNT (err u403))
(define-constant ERR_EMERGENCY_PAUSED (err u404))
(define-constant ERR_ALREADY_INITIALIZED (err u405))
(define-constant ERR_NOT_INITIALIZED (err u406))
(define-constant ERR_INVALID_FEE (err u407))
(define-constant ERR_MIN_DEPOSIT (err u408))
(define-constant ERR_WITHDRAWAL_LIMIT (err u409))
(define-constant ERR_OPERATOR_EXISTS (err u410))
(define-constant ERR_OPERATOR_NOT_FOUND (err u411))
(define-constant ERR_INVALID_ALLOCATION (err u412))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant MIN_DEPOSIT u100000) ;; 0.1 STX minimum
(define-constant MAX_WITHDRAWAL_FEE u1000) ;; 10% max fee (basis points)
(define-constant PRECISION u10000) ;; 100% in basis points

;; data maps and vars
(define-data-var initialized bool false)
(define-data-var emergency-paused bool false)
(define-data-var total-stx-balance uint u0)
(define-data-var withdrawal-fee-rate uint u50) ;; 0.5% default fee
(define-data-var treasury-admin principal CONTRACT_OWNER)
(define-data-var next-deposit-id uint u1)
(define-data-var next-withdrawal-id uint u1)

;; authorized operators map
(define-map authorized-operators principal bool)

;; treasury balance tracking
(define-map user-balances principal uint)

;; deposit and withdrawal history
(define-map deposit-history 
    uint 
    {
        user: principal,
        amount: uint,
        timestamp: uint,
        block-height: uint
    }
)

(define-map withdrawal-history 
    uint 
    {
        user: principal,
        amount: uint,
        fee: uint,
        timestamp: uint,
        block-height: uint
    }
)

;; portfolio allocation tracking
(define-data-var current-stx-allocation uint u10000) ;; 100% initially
(define-data-var last-allocation-update uint u0)

;; treasury statistics
(define-data-var total-deposits-count uint u0)
(define-data-var total-withdrawals-count uint u0)
(define-data-var total-fees-collected uint u0)
(define-data-var total-volume uint u0)

;; private functions
(define-private (is-initialized)
    (var-get initialized)
)

(define-private (is-authorized (user principal))
    (or 
        (is-eq user (var-get treasury-admin))
        (default-to false (map-get? authorized-operators user))
    )
)

(define-private (is-emergency-paused)
    (var-get emergency-paused)
)

(define-private (calculate-withdrawal-fee (amount uint))
    (/ (* amount (var-get withdrawal-fee-rate)) PRECISION)
)

(define-private (update-user-balance (user principal) (amount uint) (is-deposit bool))
    (let ((current-balance (default-to u0 (map-get? user-balances user))))
        (if is-deposit
            (map-set user-balances user (+ current-balance amount))
            (map-set user-balances user (- current-balance amount))
        )
    )
)

(define-private (record-deposit (user principal) (amount uint))
    (let ((deposit-id (var-get next-deposit-id)))
        (map-set deposit-history deposit-id {
            user: user,
            amount: amount,
            timestamp: stacks-block-height,
            block-height: stacks-block-height
        })
        (var-set next-deposit-id (+ deposit-id u1))
        (var-set total-deposits-count (+ (var-get total-deposits-count) u1))
        (var-set total-volume (+ (var-get total-volume) amount))
        deposit-id
    )
)

(define-private (record-withdrawal (user principal) (amount uint) (fee uint))
    (let ((withdrawal-id (var-get next-withdrawal-id)))
        (map-set withdrawal-history withdrawal-id {
            user: user,
            amount: amount,
            fee: fee,
            timestamp: stacks-block-height,
            block-height: stacks-block-height
        })
        (var-set next-withdrawal-id (+ withdrawal-id u1))
        (var-set total-withdrawals-count (+ (var-get total-withdrawals-count) u1))
        (var-set total-fees-collected (+ (var-get total-fees-collected) fee))
        withdrawal-id
    )
)

;; public functions

;; Initialize the treasury contract
(define-public (initialize)
    (begin
        (asserts! (not (is-initialized)) ERR_ALREADY_INITIALIZED)
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (var-set initialized true)
        (map-set authorized-operators CONTRACT_OWNER true)
        (ok true)
    )
)

;; Add authorized operator
(define-public (add-authorized-operator (operator principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get treasury-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (not (default-to false (map-get? authorized-operators operator))) ERR_OPERATOR_EXISTS)
        (map-set authorized-operators operator true)
        (ok true)
    )
)

;; Remove authorized operator
(define-public (remove-authorized-operator (operator principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get treasury-admin)) ERR_NOT_AUTHORIZED)
        (asserts! (default-to false (map-get? authorized-operators operator)) ERR_OPERATOR_NOT_FOUND)
        (map-delete authorized-operators operator)
        (ok true)
    )
)

;; Deposit STX to treasury
(define-public (deposit (amount uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (not (is-emergency-paused)) ERR_EMERGENCY_PAUSED)
        (asserts! (>= amount MIN_DEPOSIT) ERR_MIN_DEPOSIT)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (match (stx-transfer? amount tx-sender (as-contract tx-sender))
            success (begin
                (var-set total-stx-balance (+ (var-get total-stx-balance) amount))
                (update-user-balance tx-sender amount true)
                (let ((deposit-id (record-deposit tx-sender amount)))
                    (ok deposit-id)
                )
            )
            error (err error)
        )
    )
)

;; Withdraw STX from treasury
(define-public (withdraw (amount uint))
    (let (
        (user-balance (default-to u0 (map-get? user-balances tx-sender)))
        (fee (calculate-withdrawal-fee amount))
        (net-amount (- amount fee))
    )
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (not (is-emergency-paused)) ERR_EMERGENCY_PAUSED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
        (asserts! (>= (var-get total-stx-balance) amount) ERR_INSUFFICIENT_BALANCE)
        
        (match (as-contract (stx-transfer? net-amount tx-sender tx-sender))
            success (begin
                (var-set total-stx-balance (- (var-get total-stx-balance) amount))
                (update-user-balance tx-sender amount false)
                (let ((withdrawal-id (record-withdrawal tx-sender net-amount fee)))
                    (ok withdrawal-id)
                )
            )
            error (err error)
        )
    )
)

;; Emergency pause toggle (admin only)
(define-public (toggle-emergency-pause)
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get treasury-admin)) ERR_NOT_AUTHORIZED)
        (var-set emergency-paused (not (var-get emergency-paused)))
        (ok (var-get emergency-paused))
    )
)

;; Update withdrawal fee rate (admin only)
(define-public (set-withdrawal-fee-rate (new-rate uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (<= new-rate MAX_WITHDRAWAL_FEE) ERR_INVALID_FEE)
        (var-set withdrawal-fee-rate new-rate)
        (ok new-rate)
    )
)

;; Update portfolio allocation (for rebalancer)
(define-public (update-portfolio-allocation (stx-percentage uint))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-authorized tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (<= stx-percentage PRECISION) ERR_INVALID_ALLOCATION)
        (var-set current-stx-allocation stx-percentage)
        (var-set last-allocation-update stacks-block-height)
        (ok stx-percentage)
    )
)

;; Transfer treasury admin rights
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-initialized) ERR_NOT_INITIALIZED)
        (asserts! (is-eq tx-sender (var-get treasury-admin)) ERR_NOT_AUTHORIZED)
        (var-set treasury-admin new-admin)
        (ok new-admin)
    )
)

;; Read-only functions

(define-read-only (get-treasury-balance)
    (var-get total-stx-balance)
)

(define-read-only (get-user-balance (user principal))
    (default-to u0 (map-get? user-balances user))
)

(define-read-only (is-operator-authorized (operator principal))
    (is-authorized operator)
)

(define-read-only (get-treasury-info)
    {
        initialized: (var-get initialized),
        emergency-paused: (var-get emergency-paused),
        total-balance: (var-get total-stx-balance),
        withdrawal-fee-rate: (var-get withdrawal-fee-rate),
        treasury-admin: (var-get treasury-admin),
        current-stx-allocation: (var-get current-stx-allocation)
    }
)

(define-read-only (get-treasury-statistics)
    {
        total-deposits: (var-get total-deposits-count),
        total-withdrawals: (var-get total-withdrawals-count),
        total-fees-collected: (var-get total-fees-collected),
        total-volume: (var-get total-volume),
        last-allocation-update: (var-get last-allocation-update)
    }
)

(define-read-only (get-deposit-info (deposit-id uint))
    (map-get? deposit-history deposit-id)
)

(define-read-only (get-withdrawal-info (withdrawal-id uint))
    (map-get? withdrawal-history withdrawal-id)
)

(define-read-only (calculate-withdrawal-amount (amount uint))
    (let ((fee (calculate-withdrawal-fee amount)))
        {
            gross-amount: amount,
            fee: fee,
            net-amount: (- amount fee)
        }
    )
)

