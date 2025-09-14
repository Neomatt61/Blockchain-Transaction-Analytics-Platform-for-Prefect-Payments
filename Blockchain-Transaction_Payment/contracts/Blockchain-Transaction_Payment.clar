;; Prefect Payments - Blockchain Transaction Analytics Platform
;; Smart Contract for comprehensive transaction tracking and analytics

;; Error Constants
(define-constant ERR-UNAUTHORIZED (err u1000))
(define-constant ERR-INVALID-AMOUNT (err u1001))
(define-constant ERR-TRANSACTION-NOT-FOUND (err u1002))
(define-constant ERR-INVALID-MERCHANT (err u1003))
(define-constant ERR-INSUFFICIENT-BALANCE (err u1004))
(define-constant ERR-INVALID-STATUS (err u1005))
(define-constant ERR-DUPLICATE-TRANSACTION (err u1006))
(define-constant ERR-INVALID-TIMEFRAME (err u1007))

;; Contract Owner
(define-constant CONTRACT-OWNER tx-sender)

;; Transaction Status Constants
(define-constant STATUS-PENDING u1)
(define-constant STATUS-COMPLETED u2)
(define-constant STATUS-FAILED u3)
(define-constant STATUS-REFUNDED u4)

;; Data Variables
(define-data-var transaction-counter uint u0)
(define-data-var total-volume uint u0)
(define-data-var platform-fee-rate uint u25) ;; 0.25% = 25 basis points
(define-data-var analytics-enabled bool true)

;; Data Maps

;; Main transaction records
(define-map transactions
  { tx-id: uint }
  {
    sender: principal,
    recipient: principal,
    amount: uint,
    fee: uint,
    status: uint,
    timestamp: uint,
    merchant-id: (string-ascii 64),
    category: (string-ascii 32),
    description: (string-ascii 128),
    sequence-number: uint
  }
)

;; Merchant information
(define-map merchants
  { merchant-id: (string-ascii 64) }
  {
    owner: principal,
    name: (string-ascii 64),
    category: (string-ascii 32),
    total-transactions: uint,
    total-volume: uint,
    active: bool,
    registration-sequence: uint
  }
)

;; User analytics
(define-map user-analytics
  { user: principal }
  {
    total-sent: uint,
    total-received: uint,
    transaction-count: uint,
    last-activity-sequence: uint,
    risk-score: uint,
    account-status: uint
  }
)

;; Daily analytics (using sequence numbers instead of block height)
(define-map daily-metrics
  { sequence-range: uint }
  {
    transaction-count: uint,
    total-volume: uint,
    unique-users: uint,
    average-transaction-size: uint,
    fee-revenue: uint
  }
)

;; Merchant category analytics
(define-map category-analytics
  { category: (string-ascii 32) }
  {
    transaction-count: uint,
    total-volume: uint,
    merchant-count: uint,
    average-transaction-size: uint
  }
)

;; Transaction hash tracking (prevent duplicates)
(define-map transaction-hashes
  { hash: (buff 32) }
  { tx-id: uint, processed: bool }
)

;; Risk assessment data
(define-map risk-patterns
  { pattern-id: (string-ascii 32) }
  {
    description: (string-ascii 128),
    risk-weight: uint,
    threshold: uint,
    active: bool
  }
)

;; Read-only functions

;; Get transaction details
(define-read-only (get-transaction (tx-id uint))
  (map-get? transactions { tx-id: tx-id })
)

;; Get merchant information
(define-read-only (get-merchant (merchant-id (string-ascii 64)))
  (map-get? merchants { merchant-id: merchant-id })
)

;; Get user analytics
(define-read-only (get-user-analytics (user principal))
  (map-get? user-analytics { user: user })
)

;; Get daily metrics for a sequence range
(define-read-only (get-daily-metrics (sequence-range uint))
  (map-get? daily-metrics { sequence-range: sequence-range })
)

;; Get category analytics
(define-read-only (get-category-analytics (category (string-ascii 32)))
  (map-get? category-analytics { category: category })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-transactions: (var-get transaction-counter),
    total-volume: (var-get total-volume),
    platform-fee-rate: (var-get platform-fee-rate),
    analytics-enabled: (var-get analytics-enabled)
  }
)

;; Calculate transaction fee
(define-read-only (calculate-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

;; Get current sequence number (alternative to block height)
(define-read-only (get-current-sequence)
  (var-get transaction-counter)
)

;; Check if user is high risk
(define-read-only (is-high-risk-user (user principal))
  (match (map-get? user-analytics { user: user })
    user-data (> (get risk-score user-data) u70)
    false
  )
)

;; Get transaction count for timeframe (using sequence numbers)
(define-read-only (get-transactions-in-range (start-seq uint) (end-seq uint))
  (if (> start-seq end-seq)
    (err ERR-INVALID-TIMEFRAME)
    (ok (- end-seq start-seq))
  )
)

;; Private functions

;; Update user analytics
(define-private (update-user-analytics (user principal) (amount uint) (is-sender bool))
  (let (
    (current-data (default-to 
      { total-sent: u0, total-received: u0, transaction-count: u0, 
        last-activity-sequence: u0, risk-score: u0, account-status: u1 }
      (map-get? user-analytics { user: user })
    ))
    (new-sent (if is-sender (+ (get total-sent current-data) amount) (get total-sent current-data)))
    (new-received (if is-sender (get total-received current-data) (+ (get total-received current-data) amount)))
  )
    (map-set user-analytics { user: user }
      {
        total-sent: new-sent,
        total-received: new-received,
        transaction-count: (+ (get transaction-count current-data) u1),
        last-activity-sequence: (var-get transaction-counter),
        risk-score: (calculate-risk-score user new-sent new-received),
        account-status: (get account-status current-data)
      }
    )
  )
)

;; Calculate risk score based on transaction patterns
(define-private (calculate-risk-score (user principal) (total-sent uint) (total-received uint))
  (let (
    (volume-risk (if (> total-sent u1000000) u30 u0))
    (frequency-risk (if (> (+ total-sent total-received) u500000) u25 u0))
    (balance-risk (if (> total-sent (* total-received u10)) u20 u0))
  )
    (+ volume-risk (+ frequency-risk balance-risk))
  )
)

;; Update merchant analytics
(define-private (update-merchant-analytics (merchant-id (string-ascii 64)) (amount uint))
  (match (map-get? merchants { merchant-id: merchant-id })
    merchant-data
    (map-set merchants { merchant-id: merchant-id }
      (merge merchant-data {
        total-transactions: (+ (get total-transactions merchant-data) u1),
        total-volume: (+ (get total-volume merchant-data) amount)
      })
    )
    false
  )
)

;; Update category analytics
(define-private (update-category-analytics (category (string-ascii 32)) (amount uint))
  (let (
    (current-data (default-to 
      { transaction-count: u0, total-volume: u0, merchant-count: u0, average-transaction-size: u0 }
      (map-get? category-analytics { category: category })
    ))
  )
    (map-set category-analytics { category: category }
      {
        transaction-count: (+ (get transaction-count current-data) u1),
        total-volume: (+ (get total-volume current-data) amount),
        merchant-count: (get merchant-count current-data),
        average-transaction-size: (/ (+ (get total-volume current-data) amount) 
                                   (+ (get transaction-count current-data) u1))
      }
    )
  )
)

;; Update daily metrics using sequence ranges
(define-private (update-daily-metrics (amount uint) (fee uint))
  (let (
    (sequence-range (/ (var-get transaction-counter) u100)) ;; Group by hundreds of transactions
    (current-metrics (default-to 
      { transaction-count: u0, total-volume: u0, unique-users: u0, 
        average-transaction-size: u0, fee-revenue: u0 }
      (map-get? daily-metrics { sequence-range: sequence-range })
    ))
  )
    (map-set daily-metrics { sequence-range: sequence-range }
      {
        transaction-count: (+ (get transaction-count current-metrics) u1),
        total-volume: (+ (get total-volume current-metrics) amount),
        unique-users: (get unique-users current-metrics), ;; Would need separate tracking
        average-transaction-size: (/ (+ (get total-volume current-metrics) amount) 
                                   (+ (get transaction-count current-metrics) u1)),
        fee-revenue: (+ (get fee-revenue current-metrics) fee)
      }
    )
  )
)

;; Public functions

;; Register a new merchant
(define-public (register-merchant (merchant-id (string-ascii 64)) 
                                  (name (string-ascii 64)) 
                                  (category (string-ascii 32)))
  (begin
    (asserts! (is-none (map-get? merchants { merchant-id: merchant-id })) ERR-INVALID-MERCHANT)
    (map-set merchants { merchant-id: merchant-id }
      {
        owner: tx-sender,
        name: name,
        category: category,
        total-transactions: u0,
        total-volume: u0,
        active: true,
        registration-sequence: (var-get transaction-counter)
      }
    )
    ;; Update category merchant count
    (let (
      (current-cat-data (default-to 
        { transaction-count: u0, total-volume: u0, merchant-count: u0, average-transaction-size: u0 }
        (map-get? category-analytics { category: category })
      ))
    )
      (map-set category-analytics { category: category }
        (merge current-cat-data { merchant-count: (+ (get merchant-count current-cat-data) u1) })
      )
    )
    (ok merchant-id)
  )
)

;; Process a payment transaction
(define-public (process-payment (recipient principal) 
                               (amount uint) 
                               (merchant-id (string-ascii 64))
                               (category (string-ascii 32))
                               (description (string-ascii 128)))
  (let (
    (tx-id (+ (var-get transaction-counter) u1))
    (fee (calculate-fee amount))
    (current-sequence (var-get transaction-counter))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (is-some (map-get? merchants { merchant-id: merchant-id })) ERR-INVALID-MERCHANT)
    
    ;; Create transaction record
    (map-set transactions { tx-id: tx-id }
      {
        sender: tx-sender,
        recipient: recipient,
        amount: amount,
        fee: fee,
        status: STATUS-PENDING,
        timestamp: u1, ;; Would use block-timestamp in real implementation
        merchant-id: merchant-id,
        category: category,
        description: description,
        sequence-number: current-sequence
      }
    )
    
    ;; Update counters
    (var-set transaction-counter tx-id)
    (var-set total-volume (+ (var-get total-volume) amount))
    
    ;; Update analytics if enabled
    (if (var-get analytics-enabled)
      (begin
        (update-user-analytics tx-sender amount true)
        (update-user-analytics recipient amount false)
        (update-merchant-analytics merchant-id amount)
        (update-category-analytics category amount)
        (update-daily-metrics amount fee)
        true
      )
      true
    )
    
    (ok tx-id)
  )
)

;; Complete a transaction
(define-public (complete-transaction (tx-id uint))
  (match (map-get? transactions { tx-id: tx-id })
    tx-data
    (begin
      (asserts! (is-eq (get status tx-data) STATUS-PENDING) ERR-INVALID-STATUS)
      (asserts! (or (is-eq tx-sender (get sender tx-data)) 
                    (is-eq tx-sender CONTRACT-OWNER)) ERR-UNAUTHORIZED)
      (map-set transactions { tx-id: tx-id }
        (merge tx-data { status: STATUS-COMPLETED })
      )
      (ok true)
    )
    ERR-TRANSACTION-NOT-FOUND
  )
)

;; Refund a transaction
(define-public (refund-transaction (tx-id uint))
  (match (map-get? transactions { tx-id: tx-id })
    tx-data
    (begin
      (asserts! (is-eq (get status tx-data) STATUS-COMPLETED) ERR-INVALID-STATUS)
      (asserts! (or (is-eq tx-sender (get recipient tx-data)) 
                    (is-eq tx-sender CONTRACT-OWNER)) ERR-UNAUTHORIZED)
      (map-set transactions { tx-id: tx-id }
        (merge tx-data { status: STATUS-REFUNDED })
      )
      ;; Update analytics for refund
      (if (var-get analytics-enabled)
        (begin
          (update-user-analytics (get sender tx-data) (get amount tx-data) false)
          (update-user-analytics (get recipient tx-data) (get amount tx-data) true)
          true
        )
        true
      )
      (ok true)
    )
    ERR-TRANSACTION-NOT-FOUND
  )
)

;; Admin function to update platform fee rate
(define-public (update-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= new-rate u1000) ERR-INVALID-AMOUNT) ;; Max 10%
    (var-set platform-fee-rate new-rate)
    (ok new-rate)
  )
)

;; Admin function to toggle analytics
(define-public (toggle-analytics)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set analytics-enabled (not (var-get analytics-enabled)))
    (ok (var-get analytics-enabled))
  )
)

;; Add risk pattern for monitoring
(define-public (add-risk-pattern (pattern-id (string-ascii 32))
                                (description (string-ascii 128))
                                (risk-weight uint)
                                (threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set risk-patterns { pattern-id: pattern-id }
      {
        description: description,
        risk-weight: risk-weight,
        threshold: threshold,
        active: true
      }
    )
    (ok pattern-id)
  )
)

;; Generate analytics report for a sequence range
(define-public (generate-analytics-report (start-seq uint) (end-seq uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= start-seq end-seq) ERR-INVALID-TIMEFRAME)
    
    ;; Return summary data (in real implementation, this would aggregate data)
    (ok {
      sequence-range: { start: start-seq, end: end-seq },
      total-transactions: (- end-seq start-seq),
      estimated-volume: (* (- end-seq start-seq) u1000), ;; Placeholder calculation
      analytics-enabled: (var-get analytics-enabled)
    })
  )
)

;; Update merchant status
(define-public (update-merchant-status (merchant-id (string-ascii 64)) (active bool))
  (match (map-get? merchants { merchant-id: merchant-id })
    merchant-data
    (begin
      (asserts! (or (is-eq tx-sender (get owner merchant-data)) 
                    (is-eq tx-sender CONTRACT-OWNER)) ERR-UNAUTHORIZED)
      (map-set merchants { merchant-id: merchant-id }
        (merge merchant-data { active: active })
      )
      (ok active)
    )
    ERR-INVALID-MERCHANT
  )
)