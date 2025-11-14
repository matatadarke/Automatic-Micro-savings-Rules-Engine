(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-balance (err u101))
(define-constant err-invalid-percentage (err u102))
(define-constant err-bucket-not-found (err u103))
(define-constant err-already-locked (err u104))
(define-constant err-still-locked (err u105))
(define-constant err-no-yield-available (err u106))

(define-constant err-milestone-not-reached (err u107))
(define-constant err-milestone-already-claimed (err u108))
(define-constant err-insufficient-reward-pool (err u109))
(define-constant err-invalid-milestone (err u110))

(define-constant err-transfers-disabled (err u111))
(define-constant err-transfer-cooldown (err u112))
(define-constant err-same-bucket-transfer (err u113))
(define-constant err-invalid-transfer-amount (err u114))

(define-data-var reward-pool-balance uint u0)
(define-data-var base-reward-percentage uint u200)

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


(define-map bucket-milestones
  { bucket-id: uint, milestone-level: uint }
  { 
    threshold-amount: uint,
    reward-multiplier: uint,
    is-claimed: bool,
    claimed-at-block: uint
  }
)

(define-map milestone-progress
  { bucket-id: uint }
  { highest-reached: uint, total-rewards-earned: uint }
)

(define-public (fund-reward-pool (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set reward-pool-balance (+ (var-get reward-pool-balance) amount))
    (ok (var-get reward-pool-balance))
  )
)

(define-public (set-bucket-milestone (bucket-id uint) (level uint) (threshold uint) (multiplier uint))
  (let ((bucket (unwrap! (map-get? savings-buckets { bucket-id: bucket-id }) err-bucket-not-found)))
    (asserts! (is-eq (get owner bucket) tx-sender) err-owner-only)
    (asserts! (> threshold u0) err-invalid-milestone)
    (asserts! (> multiplier u0) err-invalid-milestone)
    (ok (map-set bucket-milestones
      { bucket-id: bucket-id, milestone-level: level }
      { 
        threshold-amount: threshold,
        reward-multiplier: multiplier,
        is-claimed: false,
        claimed-at-block: u0
      }
    ))
  )
)

(define-public (check-and-claim-milestone (bucket-id uint) (level uint))
  (let (
    (bucket (unwrap! (map-get? savings-buckets { bucket-id: bucket-id }) err-bucket-not-found))
    (milestone (unwrap! (map-get? bucket-milestones { bucket-id: bucket-id, milestone-level: level }) err-milestone-not-reached))
    (current-balance (get balance bucket))
  )
    (asserts! (is-eq (get owner bucket) tx-sender) err-owner-only)
    (asserts! (>= current-balance (get threshold-amount milestone)) err-milestone-not-reached)
    (asserts! (not (get is-claimed milestone)) err-milestone-already-claimed)
    
    (let ((reward-amount (/ (* current-balance (var-get base-reward-percentage) (get reward-multiplier milestone)) u100000)))
      (asserts! (<= reward-amount (var-get reward-pool-balance)) err-insufficient-reward-pool)
      
      (try! (as-contract (stx-transfer? reward-amount tx-sender (get owner bucket))))
      (var-set reward-pool-balance (- (var-get reward-pool-balance) reward-amount))
      
      (map-set bucket-milestones
        { bucket-id: bucket-id, milestone-level: level }
        (merge milestone { is-claimed: true, claimed-at-block: stacks-block-height })
      )
      
      (let ((progress (default-to { highest-reached: u0, total-rewards-earned: u0 } 
                                   (map-get? milestone-progress { bucket-id: bucket-id }))))
        (map-set milestone-progress
          { bucket-id: bucket-id }
          { 
            highest-reached: (if (> level (get highest-reached progress)) level (get highest-reached progress)),
            total-rewards-earned: (+ (get total-rewards-earned progress) reward-amount)
          }
        )
      )
      (ok reward-amount)
    )
  )
)

(define-read-only (get-milestone-details (bucket-id uint) (level uint))
  (map-get? bucket-milestones { bucket-id: bucket-id, milestone-level: level })
)

(define-read-only (get-milestone-progress (bucket-id uint))
  (map-get? milestone-progress { bucket-id: bucket-id })
)

(define-read-only (get-reward-pool-balance)
  (ok (var-get reward-pool-balance))
)


(define-map transfer-settings
  { user: principal }
  {
    enabled: bool,
    max-transfer-amount: uint,
    cooldown-blocks: uint,
    last-transfer-block: uint
  }
)

(define-map transfer-history
  { user: principal, transfer-id: uint }
  {
    from-bucket: uint,
    to-bucket: uint,
    to-user: principal,
    amount: uint,
    block-height: uint,
    transfer-type: (string-ascii 10)
  }
)

(define-map user-transfer-count
  { user: principal }
  { count: uint }
)

(define-public (enable-transfers (max-amount uint) (cooldown uint))
  (ok (map-set transfer-settings
    { user: tx-sender }
    {
      enabled: true,
      max-transfer-amount: max-amount,
      cooldown-blocks: cooldown,
      last-transfer-block: u0
    }
  ))
)

(define-public (transfer-between-buckets (from-bucket-id uint) (to-bucket-id uint) (amount uint))
  (let (
    (from-bucket (unwrap! (map-get? savings-buckets { bucket-id: from-bucket-id }) err-bucket-not-found))
    (to-bucket (unwrap! (map-get? savings-buckets { bucket-id: to-bucket-id }) err-bucket-not-found))
    (settings (unwrap! (map-get? transfer-settings { user: tx-sender }) err-transfers-disabled))
  )
    (asserts! (is-eq (get owner from-bucket) tx-sender) err-owner-only)
    (asserts! (is-eq (get owner to-bucket) tx-sender) err-owner-only)
    (asserts! (not (is-eq from-bucket-id to-bucket-id)) err-same-bucket-transfer)
    (asserts! (get enabled settings) err-transfers-disabled)
    (asserts! (<= amount (get max-transfer-amount settings)) err-invalid-transfer-amount)
    (asserts! (<= amount (get balance from-bucket)) err-insufficient-balance)
    (asserts! (>= stacks-block-height (+ (get last-transfer-block settings) (get cooldown-blocks settings))) err-transfer-cooldown)
    (asserts! (is-eq (get locked-until from-bucket) u0) err-still-locked)
    
    (map-set savings-buckets { bucket-id: from-bucket-id }
      (merge from-bucket { balance: (- (get balance from-bucket) amount) }))
    (map-set savings-buckets { bucket-id: to-bucket-id }
      (merge to-bucket { balance: (+ (get balance to-bucket) amount) }))
    (map-set transfer-settings { user: tx-sender }
      (merge settings { last-transfer-block: stacks-block-height }))
    
    (let ((transfer-count (default-to u0 (get count (map-get? user-transfer-count { user: tx-sender })))))
      (map-set transfer-history
        { user: tx-sender, transfer-id: transfer-count }
        { from-bucket: from-bucket-id, to-bucket: to-bucket-id, to-user: tx-sender, 
          amount: amount, block-height: stacks-block-height, transfer-type: "internal" })
      (map-set user-transfer-count { user: tx-sender } { count: (+ transfer-count u1) })
    )
    (ok amount)
  )
)

(define-public (gift-to-bucket (recipient principal) (to-bucket-id uint) (amount uint))
  (let (
    (to-bucket (unwrap! (map-get? savings-buckets { bucket-id: to-bucket-id }) err-bucket-not-found))
  )
    (asserts! (is-eq (get owner to-bucket) recipient) err-owner-only)
    (asserts! (> amount u0) err-invalid-transfer-amount)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set savings-buckets { bucket-id: to-bucket-id }
      (merge to-bucket { balance: (+ (get balance to-bucket) amount) }))
    (ok amount)
  )
)

(define-read-only (get-transfer-settings (user principal))
  (map-get? transfer-settings { user: user })
)

(define-read-only (get-transfer-history (user principal) (transfer-id uint))
  (map-get? transfer-history { user: user, transfer-id: transfer-id })
)