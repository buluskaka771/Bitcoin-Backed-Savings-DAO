(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-already-voted (err u103))
(define-constant err-proposal-not-active (err u104))
(define-constant err-invalid-amount (err u105))
(define-constant err-withdrawal-locked (err u106))
(define-constant err-invalid-proposal (err u107))
(define-constant err-achievement-error (err u108))

(define-constant loyalty-tier-bronze u1000)
(define-constant loyalty-tier-silver u5000)
(define-constant loyalty-tier-gold u15000)
(define-constant loyalty-tier-diamond u50000)

(define-constant achievement-early-adopter u1)
(define-constant achievement-whale u2)
(define-constant achievement-diamond-hands u3)
(define-constant achievement-governance-champion u4)


(define-data-var total-locked-btc uint u0)
(define-data-var current-interest-rate uint u500)
(define-data-var proposal-counter uint u0)
(define-data-var dao-treasury uint u0)
(define-data-var total-achievements-minted uint u0)

(define-map user-deposits
  { user: principal }
  {
    amount: uint,
    deposit-block: uint,
    last-claim-block: uint,
    lock-period: uint
  }
)

(define-map dao-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    proposal-type: (string-ascii 20),
    new-value: uint,
    votes-for: uint,
    votes-against: uint,
    end-block: uint,
    executed: bool,
    description: (string-ascii 100)
  }
)

(define-map user-votes
  { user: principal, proposal-id: uint }
  { voted: bool, vote-weight: uint }
)

(define-map user-voting-power
  { user: principal }
  { power: uint }
)

(define-public (deposit-btc (amount uint) (lock-blocks uint))
  (let
    (
      (current-deposit (default-to
        { amount: u0, deposit-block: u0, last-claim-block: u0, lock-period: u0 }
        (map-get? user-deposits { user: tx-sender })
      ))
      (current-block stacks-block-height)
    )
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set user-deposits
      { user: tx-sender }
      {
        amount: (+ (get amount current-deposit) amount),
        deposit-block: current-block,
        last-claim-block: current-block,
        lock-period: lock-blocks
      }
    )
    (map-set user-voting-power
      { user: tx-sender }
      { power: (+ (get amount current-deposit) amount) }
    )
    (var-set total-locked-btc (+ (var-get total-locked-btc) amount))
    (ok amount)
  )
)

(define-public (withdraw-btc (amount uint))
  (let
    (
      (user-deposit (unwrap! (map-get? user-deposits { user: tx-sender }) err-not-found))
      (current-block stacks-block-height)
      (unlock-block (+ (get deposit-block user-deposit) (get lock-period user-deposit)))
    )
    (asserts! (>= current-block unlock-block) err-withdrawal-locked)
    (asserts! (>= (get amount user-deposit) amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set user-deposits
      { user: tx-sender }
      (merge user-deposit { amount: (- (get amount user-deposit) amount) })
    )
    (map-set user-voting-power
      { user: tx-sender }
      { power: (- (get amount user-deposit) amount) }
    )
    (var-set total-locked-btc (- (var-get total-locked-btc) amount))
    (ok amount)
  )
)

(define-public (claim-interest)
  (let
    (
      (user-deposit (unwrap! (map-get? user-deposits { user: tx-sender }) err-not-found))
      (current-block stacks-block-height)
      (blocks-since-claim (- current-block (get last-claim-block user-deposit)))
      (interest-amount (/ (* (get amount user-deposit) (var-get current-interest-rate) blocks-since-claim) u1000000))
    )
    (asserts! (> interest-amount u0) err-invalid-amount)
    (try! (as-contract (stx-transfer? interest-amount tx-sender tx-sender)))
    (map-set user-deposits
      { user: tx-sender }
      (merge user-deposit { last-claim-block: current-block })
    )
    (ok interest-amount)
  )
)

(define-public (create-proposal (proposal-type (string-ascii 20)) (new-value uint) (description (string-ascii 100)))
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
      (current-block stacks-block-height)
      (user-power (default-to { power: u0 } (map-get? user-voting-power { user: tx-sender })))
    )
    (asserts! (> (get power user-power) u0) err-insufficient-balance)
    (map-set dao-proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        proposal-type: proposal-type,
        new-value: new-value,
        votes-for: u0,
        votes-against: u0,
        end-block: (+ current-block u1440),
        executed: false,
        description: description
      }
    )
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? dao-proposals { proposal-id: proposal-id }) err-not-found))
      (current-block stacks-block-height)
      (user-power (default-to { power: u0 } (map-get? user-voting-power { user: tx-sender })))
      (existing-vote (map-get? user-votes { user: tx-sender, proposal-id: proposal-id }))
    )
    (asserts! (< current-block (get end-block proposal)) err-proposal-not-active)
    (asserts! (is-none existing-vote) err-already-voted)
    (asserts! (> (get power user-power) u0) err-insufficient-balance)
    (map-set user-votes
      { user: tx-sender, proposal-id: proposal-id }
      { voted: true, vote-weight: (get power user-power) }
    )
    (if vote-for
      (map-set dao-proposals
        { proposal-id: proposal-id }
        (merge proposal { votes-for: (+ (get votes-for proposal) (get power user-power)) })
      )
      (map-set dao-proposals
        { proposal-id: proposal-id }
        (merge proposal { votes-against: (+ (get votes-against proposal) (get power user-power)) })
      )
    )
    (ok true)
  )
)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? dao-proposals { proposal-id: proposal-id }) err-not-found))
      (current-block stacks-block-height)
      (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
    )
    (asserts! (>= current-block (get end-block proposal)) err-proposal-not-active)
    (asserts! (not (get executed proposal)) err-invalid-proposal)
    (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-invalid-proposal)
    (asserts! (> total-votes (/ (var-get total-locked-btc) u2)) err-insufficient-balance)
    
    (begin
      (if (is-eq (get proposal-type proposal) "interest-rate")
        (var-set current-interest-rate (get new-value proposal))
        true
      )
      (map-set dao-proposals
        { proposal-id: proposal-id }
        (merge proposal { executed: true })
      )
      (ok true)
    )
  )
)

(define-public (emergency-withdraw)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (try! (as-contract (stx-transfer? (stx-get-balance tx-sender) tx-sender contract-owner)))
    (ok true)
  )
)

(define-read-only (get-user-deposit (user principal))
  (map-get? user-deposits { user: user })
)

(define-read-only (get-user-voting-power (user principal))
  (map-get? user-voting-power { user: user })
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? dao-proposals { proposal-id: proposal-id })
)

(define-read-only (get-user-vote (user principal) (proposal-id uint))
  (map-get? user-votes { user: user, proposal-id: proposal-id })
)

(define-read-only (get-contract-stats)
  {
    total-locked: (var-get total-locked-btc),
    interest-rate: (var-get current-interest-rate),
    proposal-count: (var-get proposal-counter),
    treasury: (var-get dao-treasury)
  }
)

(define-read-only (calculate-pending-interest (user principal))
  (match (map-get? user-deposits { user: user })
    user-deposit
    (let
      (
        (current-block stacks-block-height)
        (blocks-since-claim (- current-block (get last-claim-block user-deposit)))
      )
      (/ (* (get amount user-deposit) (var-get current-interest-rate) blocks-since-claim) u1000000)
    )
    u0
  )
)

(define-read-only (get-current-interest-rate)
  (var-get current-interest-rate)
)

(define-read-only (get-total-locked-btc)
  (var-get total-locked-btc)
)

(define-read-only (get-proposal-counter)
  (var-get proposal-counter)
)


(define-map user-loyalty
  { user: principal }
  {
    points: uint,
    tier: uint,
    streak-days: uint,
    last-activity-block: uint,
    total-earned-interest: uint
  }
)

(define-map user-achievements
  { user: principal, achievement-id: uint }
  { earned: bool, earned-block: uint }
)

(define-public (update-loyalty-points (user principal) (activity-type (string-ascii 20)))
  (let
    (
      (current-loyalty (default-to
        { points: u0, tier: u0, streak-days: u0, last-activity-block: u0, total-earned-interest: u0 }
        (map-get? user-loyalty { user: user })
      ))
      (current-block stacks-block-height)
      (points-to-add (if (is-eq activity-type "deposit") u100
                     (if (is-eq activity-type "vote") u50
                     (if (is-eq activity-type "propose") u200 u10))))
      (new-points (+ (get points current-loyalty) points-to-add))
      (new-tier (calculate-loyalty-tier new-points))
    )
    (map-set user-loyalty
      { user: user }
      (merge current-loyalty {
        points: new-points,
        tier: new-tier,
        last-activity-block: current-block
      })
    )
    (unwrap-panic (check-and-award-achievements user))
    (ok new-points)
  )
)

(define-private (calculate-loyalty-tier (points uint))
  (if (>= points loyalty-tier-diamond) u4
  (if (>= points loyalty-tier-gold) u3
  (if (>= points loyalty-tier-silver) u2
  (if (>= points loyalty-tier-bronze) u1 u0))))
)

(define-private (check-and-award-achievements (user principal))
  (let
    (
      (user-deposit (map-get? user-deposits { user: user }))
      (user-power (map-get? user-voting-power { user: user }))
      (loyalty-data (map-get? user-loyalty { user: user }))
    )
    (begin
      (if (and (is-some user-deposit) (>= (get amount (unwrap-panic user-deposit)) u10000))
        (unwrap-panic (award-achievement user achievement-whale))
        false
      )
      (if (and (is-some loyalty-data) (>= (get tier (unwrap-panic loyalty-data)) u4))
        (unwrap-panic (award-achievement user achievement-diamond-hands))
        false
      )
      (ok true)
    )
  )
)

(define-private (award-achievement (user principal) (achievement-id uint))
  (if (is-none (map-get? user-achievements { user: user, achievement-id: achievement-id }))
    (begin
      (map-set user-achievements
        { user: user, achievement-id: achievement-id }
        { earned: true, earned-block: stacks-block-height }
      )
      (var-set total-achievements-minted (+ (var-get total-achievements-minted) u1))
      (ok true)
    )
    (ok false)
  )
)

(define-read-only (get-loyalty-bonus-multiplier (user principal))
  (let
    (
      (loyalty-data (map-get? user-loyalty { user: user }))
    )
    (match loyalty-data
      data (+ u100 (* (get tier data) u25))
      u100
    )
  )
)

(define-read-only (get-user-loyalty (user principal))
  (map-get? user-loyalty { user: user })
)

(define-read-only (get-user-achievement (user principal) (achievement-id uint))
  (map-get? user-achievements { user: user, achievement-id: achievement-id })
)

(define-read-only (get-loyalty-stats)
  {
    total-achievements: (var-get total-achievements-minted),
    bronze-threshold: loyalty-tier-bronze,
    silver-threshold: loyalty-tier-silver,
    gold-threshold: loyalty-tier-gold,
    diamond-threshold: loyalty-tier-diamond
  }
)
