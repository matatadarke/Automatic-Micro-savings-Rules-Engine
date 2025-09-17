(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-balance (err u101))
(define-constant err-invalid-percentage (err u102))
(define-constant err-bucket-not-found (err u103))
(define-constant err-already-locked (err u104))
(define-constant err-still-locked (err u105))
(define-constant err-no-yield-available (err u106))

(define-data-var next-bucket-id uint u1)
(define-data-var total-yield-pool uint u0)
(define-data-var yield-rate uint u500)

(define-map savings-buckets 
  { bucket-id: uint }
  {
    owner: principal,
    name: (string-ascii 50),
    percentage: uint,
    balance: uint,
    locked-until: uint,
    yield-earned: uint,
    is-active: bool
  }
)

(define-map user-buckets
  { user: principal }
  { bucket-ids: (list 10 uint) }
)

(define-map savings-rules
  { user: principal }
  {
    emergency-percentage: uint,
    investment-percentage: uint,
    goals-percentage: uint,
    auto-stake: bool,
    min-lock-period: uint
  }
)

(define-public (set-savings-rule (emergency-pct uint) (investment-pct uint) (goals-pct uint) (auto-stake bool) (min-lock uint))
  (let ((total-pct (+ (+ emergency-pct investment-pct) goals-pct)))
    (asserts! (<= total-pct u100) err-invalid-percentage)
    (ok (map-set savings-rules
      { user: tx-sender }
      {
        emergency-percentage: emergency-pct,
        investment-percentage: investment-pct,
        goals-percentage: goals-pct,
        auto-stake: auto-stake,
        min-lock-period: min-lock
      }
    ))
  )
)

(define-public (create-bucket (name (string-ascii 50)) (percentage uint))
  (let ((bucket-id (var-get next-bucket-id)))
    (asserts! (<= percentage u100) err-invalid-percentage)
    (map-set savings-buckets
      { bucket-id: bucket-id }
      {
        owner: tx-sender,
        name: name,
        percentage: percentage,
        balance: u0,
        locked-until: u0,
        yield-earned: u0,
        is-active: true
      }
    )
    (let ((current-buckets (default-to (list) (get bucket-ids (map-get? user-buckets { user: tx-sender })))))
      (map-set user-buckets
        { user: tx-sender }
        { bucket-ids: (unwrap! (as-max-len? (append current-buckets bucket-id) u10) err-invalid-percentage) }
      )
    )
    (var-set next-bucket-id (+ bucket-id u1))
    (ok bucket-id)
  )
)

(define-public (deposit-income (amount uint))
  (let ((user-rule (unwrap! (map-get? savings-rules { user: tx-sender }) err-bucket-not-found)))
    (begin
      (let (
        (emergency-amount (/ (* amount (get emergency-percentage user-rule)) u100))
        (investment-amount (/ (* amount (get investment-percentage user-rule)) u100))
        (goals-amount (/ (* amount (get goals-percentage user-rule)) u100))
      )
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (unwrap-panic (allocate-to-emergency emergency-amount))
        (unwrap-panic (allocate-to-investment investment-amount))
        (unwrap-panic (allocate-to-goals goals-amount))
        (if (get auto-stake user-rule)
          (unwrap-panic (auto-stake-savings))
          true
        )
        (ok amount)
      )
    )
  )
)

(define-private (allocate-to-emergency (amount uint))
  (let ((bucket-id u1))
    (match (map-get? savings-buckets { bucket-id: bucket-id })
      bucket (begin
        (map-set savings-buckets
          { bucket-id: bucket-id }
          (merge bucket { balance: (+ (get balance bucket) amount) })
        )
        (ok true)
      )
      (ok true)
    )
  )
)

(define-private (allocate-to-investment (amount uint))
  (let ((bucket-id u2))
    (match (map-get? savings-buckets { bucket-id: bucket-id })
      bucket (begin
        (map-set savings-buckets
          { bucket-id: bucket-id }
          (merge bucket { balance: (+ (get balance bucket) amount) })
        )
        (ok true)
      )
      (ok true)
    )
  )
)

(define-private (allocate-to-goals (amount uint))
  (let ((bucket-id u3))
    (match (map-get? savings-buckets { bucket-id: bucket-id })
      bucket (begin
        (map-set savings-buckets
          { bucket-id: bucket-id }
          (merge bucket { balance: (+ (get balance bucket) amount) })
        )
        (ok true)
      )
      (ok true)
    )
  )
)

(define-public (lock-bucket (bucket-id uint) (lock-blocks uint))
  (let ((bucket (unwrap! (map-get? savings-buckets { bucket-id: bucket-id }) err-bucket-not-found)))
    (asserts! (is-eq (get owner bucket) tx-sender) err-owner-only)
    (asserts! (is-eq (get locked-until bucket) u0) err-already-locked)
    (let ((unlock-height (+ stacks-block-height lock-blocks)))
      (map-set savings-buckets
        { bucket-id: bucket-id }
        (merge bucket { locked-until: unlock-height })
      )
      (ok unlock-height)
    )
  )
)

(define-public (unlock-and-withdraw (bucket-id uint) (amount uint))
  (let (
    (bucket (unwrap! (map-get? savings-buckets { bucket-id: bucket-id }) err-bucket-not-found))
    (caller tx-sender)
  )
    (asserts! (is-eq (get owner bucket) caller) err-owner-only)
    (asserts! (>= stacks-block-height (get locked-until bucket)) err-still-locked)
    (asserts! (<= amount (get balance bucket)) err-insufficient-balance)
    (try! (as-contract (stx-transfer? amount tx-sender caller)))
    (map-set savings-buckets
      { bucket-id: bucket-id }
      (merge bucket { 
        balance: (- (get balance bucket) amount),
        locked-until: u0
      })
    )
    (ok amount)
  )
)

(define-private (auto-stake-savings)
  (ok true)
)

(define-public (claim-yield (bucket-id uint))
  (let (
    (bucket (unwrap! (map-get? savings-buckets { bucket-id: bucket-id }) err-bucket-not-found))
    (caller tx-sender)
  )
    (asserts! (is-eq (get owner bucket) caller) err-owner-only)
    (let ((yield-amount (calculate-yield bucket-id)))
      (asserts! (> yield-amount u0) err-no-yield-available)
      (try! (as-contract (stx-transfer? yield-amount tx-sender caller)))
      (map-set savings-buckets
        { bucket-id: bucket-id }
        (merge bucket { yield-earned: u0 })
      )
      (ok yield-amount)
    )
  )
)

(define-private (calculate-yield (bucket-id uint))
  (match (map-get? savings-buckets { bucket-id: bucket-id })
    bucket (if (> (get locked-until bucket) stacks-block-height)
      (let ((locked-blocks (- (get locked-until bucket) stacks-block-height)))
        (/ (* (get balance bucket) (var-get yield-rate) locked-blocks) u1000000)
      )
      u0
    )
    u0
  )
)

(define-read-only (get-bucket (bucket-id uint))
  (map-get? savings-buckets { bucket-id: bucket-id })
)

(define-read-only (get-user-buckets (user principal))
  (map-get? user-buckets { user: user })
)

(define-read-only (get-savings-rule (user principal))
  (map-get? savings-rules { user: user })
)

(define-read-only (get-bucket-yield (bucket-id uint))
  (calculate-yield bucket-id)
)
