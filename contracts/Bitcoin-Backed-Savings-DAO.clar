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

(define-constant err-goal-not-found (err u200))
(define-constant err-goal-already-exists (err u201))
(define-constant err-invalid-goal-params (err u202))


(define-constant err-referral-code-taken (err u300))
(define-constant err-referral-code-invalid (err u301))
(define-constant err-self-referral (err u302))
(define-constant err-no-referral-rewards (err u303))

(define-constant err-auto-compound-disabled (err u400))
(define-constant err-too-soon-to-compound (err u401))
(define-constant err-insufficient-interest (err u402))

(define-data-var goal-counter uint u0)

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


(define-map user-goals
  { user: principal, goal-id: uint }
  {
    target-amount: uint,
    current-progress: uint,
    deadline-block: uint,
    goal-name: (string-ascii 50),
    completed: bool,
    created-block: uint
  }
)

(define-map goal-milestones
  { user: principal, goal-id: uint, milestone: uint }
  { achieved: bool }
)

(define-public (create-savings-goal (target-amount uint) (deadline-blocks uint) (goal-name (string-ascii 50)))
  (let
    (
      (goal-id (+ (var-get goal-counter) u1))
      (current-block stacks-block-height)
      (deadline-block (+ current-block deadline-blocks))
    )
    (asserts! (> target-amount u0) err-invalid-goal-params)
    (asserts! (> deadline-blocks u0) err-invalid-goal-params)
    (asserts! (< deadline-blocks u52560) err-invalid-goal-params)
    (map-set user-goals
      { user: tx-sender, goal-id: goal-id }
      {
        target-amount: target-amount,
        current-progress: u0,
        deadline-block: deadline-block,
        goal-name: goal-name,
        completed: false,
        created-block: current-block
      }
    )
    (var-set goal-counter goal-id)
    (unwrap-panic (update-goal-progress tx-sender goal-id))
    (ok goal-id)
  )
)

(define-public (update-goal-progress (user principal) (goal-id uint))
  (let
    (
      (goal-data (unwrap! (map-get? user-goals { user: user, goal-id: goal-id }) err-goal-not-found))
      (user-deposit (default-to { amount: u0, deposit-block: u0, last-claim-block: u0, lock-period: u0 }
                                (map-get? user-deposits { user: user })))
      (current-progress (get amount user-deposit))
      (target-amount (get target-amount goal-data))
      (progress-percentage (if (> target-amount u0) (/ (* current-progress u100) target-amount) u0))
    )
    (map-set user-goals
      { user: user, goal-id: goal-id }
      (merge goal-data { current-progress: current-progress })
    )
    (unwrap-panic (check-milestone-achievements user goal-id progress-percentage))
    (if (>= current-progress target-amount)
      (map-set user-goals
        { user: user, goal-id: goal-id }
        (merge goal-data { current-progress: current-progress, completed: true })
      )
      true
    )
    (ok current-progress)
  )
)

(define-private (check-milestone-achievements (user principal) (goal-id uint) (progress-percentage uint))
  (begin
    (if (>= progress-percentage u25) (unwrap-panic (set-milestone user goal-id u25)) true)
    (if (>= progress-percentage u50) (unwrap-panic (set-milestone user goal-id u50)) true)
    (if (>= progress-percentage u75) (unwrap-panic (set-milestone user goal-id u75)) true)
    (if (>= progress-percentage u100) (unwrap-panic (set-milestone user goal-id u100)) true)
    (ok true)
  )
)

(define-private (set-milestone (user principal) (goal-id uint) (milestone uint))
  (if (is-none (map-get? goal-milestones { user: user, goal-id: goal-id, milestone: milestone }))
    (begin
      (map-set goal-milestones
        { user: user, goal-id: goal-id, milestone: milestone }
        { achieved: true }
      )
      (ok true)
    )
    (ok false)
  )
)

(define-read-only (get-user-goal (user principal) (goal-id uint))
  (map-get? user-goals { user: user, goal-id: goal-id })
)

(define-read-only (get-goal-milestone (user principal) (goal-id uint) (milestone uint))
  (map-get? goal-milestones { user: user, goal-id: goal-id, milestone: milestone })
)

(define-read-only (calculate-goal-progress-percentage (user principal) (goal-id uint))
  (match (map-get? user-goals { user: user, goal-id: goal-id })
    goal-data
    (let
      (
        (current-progress (get current-progress goal-data))
        (target-amount (get target-amount goal-data))
      )
      (if (> target-amount u0)
        (/ (* current-progress u100) target-amount)
        u0
      )
    )
    u0
  )
)

(define-read-only (get-goal-stats (user principal) (goal-id uint))
  (match (map-get? user-goals { user: user, goal-id: goal-id })
    goal-data
    {
      progress-percentage: (calculate-goal-progress-percentage user goal-id),
      days-remaining: (if (> (get deadline-block goal-data) stacks-block-height)
                        (/ (- (get deadline-block goal-data) stacks-block-height) u144)
                        u0),
      is-on-track: (let
        (
          (progress-pct (calculate-goal-progress-percentage user goal-id))
          (time-elapsed (- stacks-block-height (get created-block goal-data)))
          (total-time (- (get deadline-block goal-data) (get created-block goal-data)))
          (expected-progress (if (> total-time u0) (/ (* time-elapsed u100) total-time) u0))
        )
        (>= progress-pct expected-progress)
      )
    }
    { progress-percentage: u0, days-remaining: u0, is-on-track: false }
  )
)


(define-map referral-codes
  { code: (string-ascii 20) }
  { owner: principal }
)

(define-map user-referral-data
  { user: principal }
  {
    referral-code: (string-ascii 20),
    referrals-made: uint,
    total-referral-rewards: uint,
    unclaimed-rewards: uint
  }
)

(define-public (set-referral-code (code (string-ascii 20)))
  (let
    (
      (existing-code (map-get? referral-codes { code: code }))
      (user-data (default-to 
        { referral-code: "", referrals-made: u0, total-referral-rewards: u0, unclaimed-rewards: u0 }
        (map-get? user-referral-data { user: tx-sender })
      ))
    )
    (asserts! (is-none existing-code) err-referral-code-taken)
    (asserts! (> (len code) u2) err-referral-code-invalid)
    (map-set referral-codes { code: code } { owner: tx-sender })
    (map-set user-referral-data 
      { user: tx-sender }
      (merge user-data { referral-code: code })
    )
    (ok code)
  )
)

(define-public (deposit-with-referral (amount uint) (lock-blocks uint) (referral-code (string-ascii 20)))
  (let
    (
      (referrer-data (map-get? referral-codes { code: referral-code }))
      (referrer (get owner (unwrap! referrer-data err-referral-code-invalid)))
      (reward-amount (/ amount u20))
      (referrer-stats (default-to
        { referral-code: "", referrals-made: u0, total-referral-rewards: u0, unclaimed-rewards: u0 }
        (map-get? user-referral-data { user: referrer })
      ))
    )
    (asserts! (not (is-eq tx-sender referrer)) err-self-referral)
    (try! (deposit-btc amount lock-blocks))
    (map-set user-referral-data
      { user: referrer }
      (merge referrer-stats {
        referrals-made: (+ (get referrals-made referrer-stats) u1),
        total-referral-rewards: (+ (get total-referral-rewards referrer-stats) reward-amount),
        unclaimed-rewards: (+ (get unclaimed-rewards referrer-stats) reward-amount)
      })
    )
    (unwrap-panic (update-loyalty-points tx-sender "deposit"))
    (unwrap-panic (update-loyalty-points referrer "deposit"))
    (ok amount)
  )
)

(define-public (claim-referral-rewards)
  (let
    (
      (user-stats (unwrap! (map-get? user-referral-data { user: tx-sender }) err-not-found))
      (unclaimed (get unclaimed-rewards user-stats))
    )
    (asserts! (> unclaimed u0) err-no-referral-rewards)
    (try! (as-contract (stx-transfer? unclaimed tx-sender tx-sender)))
    (map-set user-referral-data
      { user: tx-sender }
      (merge user-stats { unclaimed-rewards: u0 })
    )
    (ok unclaimed)
  )
)

(define-read-only (get-referral-stats (user principal))
  (map-get? user-referral-data { user: user })
)

(define-read-only (get-referral-code-owner (code (string-ascii 20)))
  (map-get? referral-codes { code: code })
)

(define-read-only (calculate-referral-tier (referrals-made uint))
  (if (>= referrals-made u50) "diamond-referrer"
  (if (>= referrals-made u20) "gold-referrer"
  (if (>= referrals-made u10) "silver-referrer"
  (if (>= referrals-made u5) "bronze-referrer" "novice-referrer"))))
)

(define-map auto-compound-config
  { user: principal }
  {
    enabled: bool,
    compound-interval-blocks: uint,
    last-compound-block: uint,
    total-compounds: uint,
    bounty-percentage: uint
  }
)

(define-map compound-history
  { user: principal, compound-id: uint }
  { amount-compounded: uint, block-height: uint, executor: principal }
)

(define-public (toggle-auto-compound (enabled bool) (interval-blocks uint) (bounty-pct uint))
  (let
    (
      (current-config (default-to
        { enabled: false, compound-interval-blocks: u1440, last-compound-block: u0, total-compounds: u0, bounty-percentage: u5 }
        (map-get? auto-compound-config { user: tx-sender })
      ))
    )
    (asserts! (<= bounty-pct u10) err-invalid-amount)
    (asserts! (>= interval-blocks u144) err-invalid-amount)
    (map-set auto-compound-config
      { user: tx-sender }
      {
        enabled: enabled,
        compound-interval-blocks: interval-blocks,
        last-compound-block: (if (is-eq (get last-compound-block current-config) u0) stacks-block-height (get last-compound-block current-config)),
        total-compounds: (get total-compounds current-config),
        bounty-percentage: bounty-pct
      }
    )
    (ok enabled)
  )
)

(define-public (trigger-auto-compound (target-user principal))
  (let
    (
      (config (unwrap! (map-get? auto-compound-config { user: target-user }) err-not-found))
      (interest-amount (calculate-pending-interest target-user))
      (blocks-since-last (- stacks-block-height (get last-compound-block config)))
      (bounty-amount (/ (* interest-amount (get bounty-percentage config)) u100))
      (compound-amount (- interest-amount bounty-amount))
      (compound-id (+ (get total-compounds config) u1))
    )
    (asserts! (get enabled config) err-auto-compound-disabled)
    (asserts! (>= blocks-since-last (get compound-interval-blocks config)) err-too-soon-to-compound)
    (asserts! (> interest-amount u100) err-insufficient-interest)
    (unwrap! (as-contract (stx-transfer? interest-amount (as-contract tx-sender) target-user)) err-insufficient-balance)
    (map-set compound-history
      { user: target-user, compound-id: compound-id }
      { amount-compounded: compound-amount, block-height: stacks-block-height, executor: tx-sender }
    )
    (map-set auto-compound-config
      { user: target-user }
      (merge config { last-compound-block: stacks-block-height, total-compounds: compound-id })
    )
    (if (> bounty-amount u0)
      (unwrap-panic (as-contract (stx-transfer? bounty-amount (as-contract tx-sender) tx-sender)))
      true
    )
    (ok compound-amount)
  )
)

(define-read-only (get-auto-compound-config (user principal))
  (map-get? auto-compound-config { user: user })
)

(define-read-only (get-compound-history (user principal) (compound-id uint))
  (map-get? compound-history { user: user, compound-id: compound-id })
)


(define-constant err-streak-expired (err u500))

(define-map user-streaks
  { user: principal }
  {
    current-streak: uint,
    longest-streak: uint,
    last-deposit-block: uint,
    streak-start-block: uint,
    streak-multiplier: uint
  }
)

(define-public (update-deposit-streak (user principal))
  (let
    (
      (current-streak-data (default-to
        { current-streak: u0, longest-streak: u0, last-deposit-block: u0, streak-start-block: u0, streak-multiplier: u100 }
        (map-get? user-streaks { user: user })
      ))
      (current-block stacks-block-height)
      (blocks-since-last (- current-block (get last-deposit-block current-streak-data)))
      (streak-window u720)
      (is-streak-active (and (> (get last-deposit-block current-streak-data) u0) (<= blocks-since-last streak-window)))
      (new-streak (if is-streak-active (+ (get current-streak current-streak-data) u1) u1))
      (new-longest (if (> new-streak (get longest-streak current-streak-data)) new-streak (get longest-streak current-streak-data)))
      (new-multiplier (calculate-streak-multiplier new-streak))
      (new-start-block (if is-streak-active (get streak-start-block current-streak-data) current-block))
    )
    (map-set user-streaks
      { user: user }
      {
        current-streak: new-streak,
        longest-streak: new-longest,
        last-deposit-block: current-block,
        streak-start-block: new-start-block,
        streak-multiplier: new-multiplier
      }
    )
    (ok new-streak)
  )
)

(define-private (calculate-streak-multiplier (streak uint))
  (if (>= streak u50) u200
  (if (>= streak u30) u175
  (if (>= streak u20) u150
  (if (>= streak u10) u125
  (if (>= streak u5) u110 u100)))))
)

(define-read-only (get-user-streak (user principal))
  (map-get? user-streaks { user: user })
)

(define-read-only (get-streak-multiplier (user principal))
  (match (map-get? user-streaks { user: user })
    streak-data (get streak-multiplier streak-data)
    u100
  )
)

(define-read-only (calculate-interest-with-streak (user principal))
  (match (map-get? user-deposits { user: user })
    user-deposit
    (let
      (
        (current-block stacks-block-height)
        (blocks-since-claim (- current-block (get last-claim-block user-deposit)))
        (base-interest (/ (* (get amount user-deposit) (var-get current-interest-rate) blocks-since-claim) u1000000))
        (streak-mult (get-streak-multiplier user))
      )
      (/ (* base-interest streak-mult) u100)
    )
    u0
  )
)