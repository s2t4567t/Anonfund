(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_BOUNTY_NOT_FOUND (err u101))
(define-constant ERR_BOUNTY_EXPIRED (err u102))
(define-constant ERR_BOUNTY_ALREADY_CLAIMED (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_BOUNTY_NOT_EXPIRED (err u106))
(define-constant ERR_INVALID_DURATION (err u107))
(define-constant ERR_ALREADY_VOTED (err u108))
(define-constant ERR_VOTING_CLOSED (err u109))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u110))
(define-constant ERR_CANNOT_VOTE_ON_OWN_SUBMISSION (err u111))
(define-constant ERR_INVALID_VOTE_TYPE (err u112))
(define-constant ERR_SUBMISSION_NOT_FOUND (err u113))
(define-constant ERR_FUNDING_PERIOD_EXPIRED (err u114))
(define-constant ERR_MINIMUM_FUNDING_NOT_MET (err u115))
(define-constant ERR_ALREADY_CONTRIBUTED (err u116))
(define-constant ERR_CONTRIBUTION_TOO_SMALL (err u117))
(define-constant ERR_BOUNTY_ALREADY_FUNDED (err u118))
(define-constant ERR_NO_CONTRIBUTIONS (err u119))

(define-data-var next-bounty-id uint u1)
(define-data-var voting-duration uint u144)
(define-data-var min-reputation-to-vote uint u10)
(define-data-var min-reputation-to-create uint u5)
(define-data-var min-contribution-amount uint u1000000) ;; 1 STX minimum
(define-data-var funding-period-blocks uint u1008) ;; 1 week for funding

(define-map bounties
  { bounty-id: uint }
  {
    creator: principal,
    amount: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    expiry-block: uint,
    claimed: bool,
    claimer: (optional principal),
    minimum-funding: uint,
    funding-end-block: uint,
    funding-complete: bool,
    total-funded: uint
  }
)

(define-map bounty-submissions
  { bounty-id: uint, submitter: principal }
  {
    submission-hash: (buff 32),
    submission-block: uint,
    approved: bool
  }
)

(define-map user-stats
  { user: principal }
  {
    bounties-created: uint,
    bounties-claimed: uint,
    total-earned: uint,
    total-funded: uint
  }
)

(define-map user-reputation
  { user: principal }
  {
    reputation-score: uint,
    successful-votes: uint,
    total-votes: uint,
    submissions-approved: uint,
    submissions-rejected: uint
  }
)

(define-map submission-votes
  { bounty-id: uint, submitter: principal }
  {
    upvotes: uint,
    downvotes: uint,
    vote-end-block: uint,
    voting-active: bool,
    community-approved: bool
  }
)

(define-map individual-votes
  { bounty-id: uint, submitter: principal, voter: principal }
  {
    vote-type: bool,
    vote-block: uint,
    vote-weight: uint
  }
)

;; Track individual contributions to bounty pools
(define-map bounty-contributions
  { bounty-id: uint, contributor: principal }
  {
    amount: uint,
    contribution-block: uint,
    refunded: bool
  }
)

;; Track total contributors per bounty for iteration
(define-map bounty-contributor-count
  { bounty-id: uint }
  { count: uint }
)

(define-public (create-bounty (title (string-ascii 100)) (description (string-ascii 500)) (duration-blocks uint) (minimum-funding uint))
  (let
    (
      (bounty-id (var-get next-bounty-id))
      (creator-reputation (get reputation-score (get-user-reputation tx-sender)))
      (funding-end-block (+ stacks-block-height (var-get funding-period-blocks)))
    )
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (<= duration-blocks u52560) ERR_INVALID_DURATION)
    (asserts! (>= creator-reputation (var-get min-reputation-to-create)) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (>= minimum-funding (var-get min-contribution-amount)) ERR_INVALID_AMOUNT)
    
    (map-set bounties
      { bounty-id: bounty-id }
      {
        creator: tx-sender,
        amount: u0,
        title: title,
        description: description,
        expiry-block: (+ funding-end-block duration-blocks),
        claimed: false,
        claimer: none,
        minimum-funding: minimum-funding,
        funding-end-block: funding-end-block,
        funding-complete: false,
        total-funded: u0
      }
    )
    
    (map-set bounty-contributor-count
      { bounty-id: bounty-id }
      { count: u0 }
    )
    
    (map-set user-stats
      { user: tx-sender }
      (merge
        (default-to
          { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 }
          (map-get? user-stats { user: tx-sender })
        )
        { 
          bounties-created: (+ (get bounties-created (default-to { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 } (map-get? user-stats { user: tx-sender }))) u1),
          total-funded: (get total-funded (default-to { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 } (map-get? user-stats { user: tx-sender })))
        }
      )
    )
    
    (var-set next-bounty-id (+ bounty-id u1))
    (ok bounty-id)
  )
)

(define-public (submit-leak (bounty-id uint) (submission-hash (buff 32)))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
      (vote-end-block (+ stacks-block-height (var-get voting-duration)))
    )
    (asserts! (< stacks-block-height (get expiry-block bounty)) ERR_BOUNTY_EXPIRED)
    (asserts! (not (get claimed bounty)) ERR_BOUNTY_ALREADY_CLAIMED)
    (asserts! (get funding-complete bounty) ERR_MINIMUM_FUNDING_NOT_MET)
    
    (map-set bounty-submissions
      { bounty-id: bounty-id, submitter: tx-sender }
      {
        submission-hash: submission-hash,
        submission-block: stacks-block-height,
        approved: false
      }
    )
    
    (map-set submission-votes
      { bounty-id: bounty-id, submitter: tx-sender }
      {
        upvotes: u0,
        downvotes: u0,
        vote-end-block: vote-end-block,
        voting-active: true,
        community-approved: false
      }
    )
    
    (ok true)
  )
)

;; Contribute funds to a bounty pool
(define-public (contribute-to-bounty (bounty-id uint) (amount uint))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
      (existing-contribution (map-get? bounty-contributions { bounty-id: bounty-id, contributor: tx-sender }))
      (contributor-count (get count (default-to { count: u0 } (map-get? bounty-contributor-count { bounty-id: bounty-id }))))
    )
    (asserts! (>= amount (var-get min-contribution-amount)) ERR_CONTRIBUTION_TOO_SMALL)
    (asserts! (< stacks-block-height (get funding-end-block bounty)) ERR_FUNDING_PERIOD_EXPIRED)
    (asserts! (not (get funding-complete bounty)) ERR_BOUNTY_ALREADY_FUNDED)
    (asserts! (is-none existing-contribution) ERR_ALREADY_CONTRIBUTED)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Record the contribution
    (map-set bounty-contributions
      { bounty-id: bounty-id, contributor: tx-sender }
      {
        amount: amount,
        contribution-block: stacks-block-height,
        refunded: false
      }
    )
    
    ;; Update contributor count
    (map-set bounty-contributor-count
      { bounty-id: bounty-id }
      { count: (+ contributor-count u1) }
    )
    
    ;; Update bounty total funding
    (let
      (
        (new-total (+ (get total-funded bounty) amount))
        (funding-complete (>= new-total (get minimum-funding bounty)))
      )
      (map-set bounties
        { bounty-id: bounty-id }
        (merge bounty 
          { 
            total-funded: new-total,
            funding-complete: funding-complete,
            amount: (if funding-complete new-total (get amount bounty))
          }
        )
      )
      
      ;; Update user stats for contributor
      (map-set user-stats
        { user: tx-sender }
        (merge
          (default-to
            { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 }
            (map-get? user-stats { user: tx-sender })
          )
          { 
            total-funded: (+ (get total-funded (default-to { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 } (map-get? user-stats { user: tx-sender }))) amount)
          }
        )
      )
      
      (ok funding-complete)
    )
  )
)

;; Refund contributions if minimum funding not met after deadline
(define-public (refund-contribution (bounty-id uint))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
      (contribution (unwrap! (map-get? bounty-contributions { bounty-id: bounty-id, contributor: tx-sender }) ERR_NO_CONTRIBUTIONS))
    )
    (asserts! (>= stacks-block-height (get funding-end-block bounty)) ERR_BOUNTY_NOT_EXPIRED)
    (asserts! (< (get total-funded bounty) (get minimum-funding bounty)) ERR_MINIMUM_FUNDING_NOT_MET)
    (asserts! (not (get refunded contribution)) ERR_BOUNTY_ALREADY_CLAIMED)
    
    (try! (as-contract (stx-transfer? (get amount contribution) tx-sender tx-sender)))
    
    (map-set bounty-contributions
      { bounty-id: bounty-id, contributor: tx-sender }
      (merge contribution { refunded: true })
    )
    
    (ok (get amount contribution))
  )
)

(define-public (vote-on-submission (bounty-id uint) (submitter principal) (vote-for bool))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
      (submission (unwrap! (map-get? bounty-submissions { bounty-id: bounty-id, submitter: submitter }) ERR_SUBMISSION_NOT_FOUND))
      (vote-info (unwrap! (map-get? submission-votes { bounty-id: bounty-id, submitter: submitter }) ERR_SUBMISSION_NOT_FOUND))
      (voter-reputation (get reputation-score (get-user-reputation tx-sender)))
      (vote-weight (if (> voter-reputation u50) u3 (if (> voter-reputation u20) u2 u1)))
    )
    (asserts! (not (is-eq tx-sender submitter)) ERR_CANNOT_VOTE_ON_OWN_SUBMISSION)
    (asserts! (>= voter-reputation (var-get min-reputation-to-vote)) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (get voting-active vote-info) ERR_VOTING_CLOSED)
    (asserts! (< stacks-block-height (get vote-end-block vote-info)) ERR_VOTING_CLOSED)
    (asserts! (is-none (map-get? individual-votes { bounty-id: bounty-id, submitter: submitter, voter: tx-sender })) ERR_ALREADY_VOTED)
    
    (map-set individual-votes
      { bounty-id: bounty-id, submitter: submitter, voter: tx-sender }
      {
        vote-type: vote-for,
        vote-block: stacks-block-height,
        vote-weight: vote-weight
      }
    )
    
    (map-set submission-votes
      { bounty-id: bounty-id, submitter: submitter }
      (if vote-for
        (merge vote-info { upvotes: (+ (get upvotes vote-info) vote-weight) })
        (merge vote-info { downvotes: (+ (get downvotes vote-info) vote-weight) })
      )
    )
    
    (let
      (
        (updated-vote-info (unwrap! (map-get? submission-votes { bounty-id: bounty-id, submitter: submitter }) ERR_SUBMISSION_NOT_FOUND))
        (total-votes (+ (get upvotes updated-vote-info) (get downvotes updated-vote-info)))
      )
      (if (and (>= total-votes u10) (> (get upvotes updated-vote-info) (* (get downvotes updated-vote-info) u2)))
        (begin
          (map-set submission-votes
            { bounty-id: bounty-id, submitter: submitter }
            (merge updated-vote-info { community-approved: true, voting-active: false })
          )
          (unwrap-panic (update-reputation-on-approval submitter true))
          (ok true)
        )
        (if (and (>= total-votes u10) (> (get downvotes updated-vote-info) (* (get upvotes updated-vote-info) u2)))
          (begin
            (map-set submission-votes
              { bounty-id: bounty-id, submitter: submitter }
              (merge updated-vote-info { community-approved: false, voting-active: false })
            )
            (unwrap-panic (update-reputation-on-approval submitter false))
            (ok false)
          )
          (ok true)
        )
      )
    )
  )
)

(define-private (update-reputation-on-approval (user principal) (approved bool))
  (let
    (
      (current-reputation (get-user-reputation user))
      (reputation-change (if approved u5 u0))
      (penalty (if approved u0 u2))
    )
    (map-set user-reputation
      { user: user }
      (merge current-reputation
        {
          reputation-score: (if approved 
            (+ (get reputation-score current-reputation) reputation-change)
            (if (> (get reputation-score current-reputation) penalty)
              (- (get reputation-score current-reputation) penalty)
              u0
            )
          ),
          submissions-approved: (if approved 
            (+ (get submissions-approved current-reputation) u1)
            (get submissions-approved current-reputation)
          ),
          submissions-rejected: (if approved 
            (get submissions-rejected current-reputation)
            (+ (get submissions-rejected current-reputation) u1)
          )
        }
      )
    )
    (ok true)
  )
)

(define-private (update-voter-reputation (voter principal) (vote-was-correct bool))
  (let
    (
      (current-reputation (get-user-reputation voter))
      (reputation-change (if vote-was-correct u2 u0))
      (penalty (if vote-was-correct u0 u1))
    )
    (map-set user-reputation
      { user: voter }
      (merge current-reputation
        {
          reputation-score: (if vote-was-correct 
            (+ (get reputation-score current-reputation) reputation-change)
            (if (> (get reputation-score current-reputation) penalty)
              (- (get reputation-score current-reputation) penalty)
              u0
            )
          ),
          successful-votes: (if vote-was-correct 
            (+ (get successful-votes current-reputation) u1)
            (get successful-votes current-reputation)
          ),
          total-votes: (+ (get total-votes current-reputation) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (approve-submission (bounty-id uint) (submitter principal))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
      (submission (unwrap! (map-get? bounty-submissions { bounty-id: bounty-id, submitter: submitter }) ERR_BOUNTY_NOT_FOUND))
      (vote-info (map-get? submission-votes { bounty-id: bounty-id, submitter: submitter }))
    )
    (asserts! (is-eq tx-sender (get creator bounty)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed bounty)) ERR_BOUNTY_ALREADY_CLAIMED)
    (asserts! (< stacks-block-height (get expiry-block bounty)) ERR_BOUNTY_EXPIRED)
    
    (match vote-info
      some-vote-info (asserts! (get community-approved some-vote-info) ERR_UNAUTHORIZED)
      true
    )
    
    (try! (as-contract (stx-transfer? (get amount bounty) tx-sender submitter)))
    
    (map-set bounties
      { bounty-id: bounty-id }
      (merge bounty { claimed: true, claimer: (some submitter) })
    )
    
    (map-set bounty-submissions
      { bounty-id: bounty-id, submitter: submitter }
      (merge submission { approved: true })
    )
    
    (map-set user-stats
      { user: submitter }
      (merge
        (default-to
          { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 }
          (map-get? user-stats { user: submitter })
        )
        { 
          bounties-claimed: (+ (get bounties-claimed (default-to { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 } (map-get? user-stats { user: submitter }))) u1),
          total-earned: (+ (get total-earned (default-to { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 } (map-get? user-stats { user: submitter }))) (get amount bounty))
        }
      )
    )
    
    (ok true)
  )
)

(define-public (reclaim-expired-bounty (bounty-id uint))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get creator bounty)) ERR_UNAUTHORIZED)
    (asserts! (>= stacks-block-height (get expiry-block bounty)) ERR_BOUNTY_NOT_EXPIRED)
    (asserts! (not (get claimed bounty)) ERR_BOUNTY_ALREADY_CLAIMED)
    
    (try! (as-contract (stx-transfer? (get amount bounty) tx-sender (get creator bounty))))
    
    (map-set bounties
      { bounty-id: bounty-id }
      (merge bounty { claimed: true })
    )
    
    (ok true)
  )
)

(define-read-only (get-bounty (bounty-id uint))
  (map-get? bounties { bounty-id: bounty-id })
)

(define-read-only (get-submission (bounty-id uint) (submitter principal))
  (map-get? bounty-submissions { bounty-id: bounty-id, submitter: submitter })
)

(define-read-only (get-user-stats (user principal))
  (default-to
    { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 }
    (map-get? user-stats { user: user })
  )
)

(define-read-only (get-next-bounty-id)
  (var-get next-bounty-id)
)

(define-read-only (is-bounty-active (bounty-id uint))
  (match (map-get? bounties { bounty-id: bounty-id })
    bounty (and (< stacks-block-height (get expiry-block bounty)) (not (get claimed bounty)))
    false
  )
)

(define-read-only (get-bounty-count)
  (- (var-get next-bounty-id) u1)
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-user-reputation (user principal))
  (default-to
    { reputation-score: u10, successful-votes: u0, total-votes: u0, submissions-approved: u0, submissions-rejected: u0 }
    (map-get? user-reputation { user: user })
  )
)

(define-read-only (get-submission-votes (bounty-id uint) (submitter principal))
  (map-get? submission-votes { bounty-id: bounty-id, submitter: submitter })
)

(define-read-only (get-individual-vote (bounty-id uint) (submitter principal) (voter principal))
  (map-get? individual-votes { bounty-id: bounty-id, submitter: submitter, voter: voter })
)

(define-read-only (get-voting-settings)
  {
    voting-duration: (var-get voting-duration),
    min-reputation-to-vote: (var-get min-reputation-to-vote),
    min-reputation-to-create: (var-get min-reputation-to-create)
  }
)

(define-read-only (can-user-vote (user principal))
  (>= (get reputation-score (get-user-reputation user)) (var-get min-reputation-to-vote))
)

(define-read-only (can-user-create-bounty (user principal))
  (>= (get reputation-score (get-user-reputation user)) (var-get min-reputation-to-create))
)

(define-read-only (is-voting-active (bounty-id uint) (submitter principal))
  (match (map-get? submission-votes { bounty-id: bounty-id, submitter: submitter })
    vote-info (and (get voting-active vote-info) (< stacks-block-height (get vote-end-block vote-info)))
    false
  )
)

(define-read-only (get-community-consensus (bounty-id uint) (submitter principal))
  (match (map-get? submission-votes { bounty-id: bounty-id, submitter: submitter })
    vote-info 
    {
      upvotes: (get upvotes vote-info),
      downvotes: (get downvotes vote-info),
      total-votes: (+ (get upvotes vote-info) (get downvotes vote-info)),
      community-approved: (get community-approved vote-info),
      voting-active: (get voting-active vote-info)
    }
    {
      upvotes: u0,
      downvotes: u0,
      total-votes: u0,
      community-approved: false,
      voting-active: false
    }
  )
)

(define-public (update-voting-settings (new-voting-duration uint) (new-min-reputation-to-vote uint) (new-min-reputation-to-create uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set voting-duration new-voting-duration)
    (var-set min-reputation-to-vote new-min-reputation-to-vote)
    (var-set min-reputation-to-create new-min-reputation-to-create)
    (ok true)
  )
)

;; Get contribution details for a specific contributor and bounty
(define-read-only (get-contribution (bounty-id uint) (contributor principal))
  (map-get? bounty-contributions { bounty-id: bounty-id, contributor: contributor })
)

;; Get bounty funding status and details
(define-read-only (get-bounty-funding-status (bounty-id uint))
  (match (map-get? bounties { bounty-id: bounty-id })
    bounty
    (some {
      minimum-funding: (get minimum-funding bounty),
      total-funded: (get total-funded bounty),
      funding-complete: (get funding-complete bounty),
      funding-end-block: (get funding-end-block bounty),
      contributor-count: (get count (default-to { count: u0 } (map-get? bounty-contributor-count { bounty-id: bounty-id }))),
      funding-progress: (if (> (get minimum-funding bounty) u0)
        (/ (* (get total-funded bounty) u100) (get minimum-funding bounty))
        u0
      )
    })
    none
  )
)

;; Check if bounty is accepting contributions
(define-read-only (is-accepting-contributions (bounty-id uint))
  (match (map-get? bounties { bounty-id: bounty-id })
    bounty (and 
      (< stacks-block-height (get funding-end-block bounty))
      (not (get funding-complete bounty))
    )
    false
  )
)

;; Get contributor count for a bounty
(define-read-only (get-contributor-count (bounty-id uint))
  (get count (default-to { count: u0 } (map-get? bounty-contributor-count { bounty-id: bounty-id })))
)

;; Get funding settings
(define-read-only (get-funding-settings)
  {
    min-contribution-amount: (var-get min-contribution-amount),
    funding-period-blocks: (var-get funding-period-blocks)
  }
)

;; Check if user can get refund for a bounty
(define-read-only (can-get-refund (bounty-id uint) (contributor principal))
  (match (map-get? bounties { bounty-id: bounty-id })
    bounty
    (match (map-get? bounty-contributions { bounty-id: bounty-id, contributor: contributor })
      contribution
      (and
        (>= stacks-block-height (get funding-end-block bounty))
        (< (get total-funded bounty) (get minimum-funding bounty))
        (not (get refunded contribution))
      )
      false
    )
    false
  )
)

;; Update pooling settings (admin only)
(define-public (update-pooling-settings (new-min-contribution uint) (new-funding-period uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set min-contribution-amount new-min-contribution)
    (var-set funding-period-blocks new-funding-period)
    (ok true)
  )
)


