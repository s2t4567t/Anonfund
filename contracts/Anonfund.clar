(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_BOUNTY_NOT_FOUND (err u101))
(define-constant ERR_BOUNTY_EXPIRED (err u102))
(define-constant ERR_BOUNTY_ALREADY_CLAIMED (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_BOUNTY_NOT_EXPIRED (err u106))
(define-constant ERR_INVALID_DURATION (err u107))

(define-data-var next-bounty-id uint u1)

(define-map bounties
  { bounty-id: uint }
  {
    creator: principal,
    amount: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    expiry-block: uint,
    claimed: bool,
    claimer: (optional principal)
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

(define-public (create-bounty (title (string-ascii 100)) (description (string-ascii 500)) (duration-blocks uint))
  (let
    (
      (bounty-id (var-get next-bounty-id))
      (amount (stx-get-balance tx-sender))
    )
    (asserts! (> amount u0) ERR_INSUFFICIENT_FUNDS)
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (<= duration-blocks u52560) ERR_INVALID_DURATION)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set bounties
      { bounty-id: bounty-id }
      {
        creator: tx-sender,
        amount: amount,
        title: title,
        description: description,
        expiry-block: (+ stacks-block-height duration-blocks),
        claimed: false,
        claimer: none
      }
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
          total-funded: (+ (get total-funded (default-to { bounties-created: u0, bounties-claimed: u0, total-earned: u0, total-funded: u0 } (map-get? user-stats { user: tx-sender }))) amount)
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
    )
    (asserts! (< stacks-block-height (get expiry-block bounty)) ERR_BOUNTY_EXPIRED)
    (asserts! (not (get claimed bounty)) ERR_BOUNTY_ALREADY_CLAIMED)
    
    (map-set bounty-submissions
      { bounty-id: bounty-id, submitter: tx-sender }
      {
        submission-hash: submission-hash,
        submission-block: stacks-block-height,
        approved: false
      }
    )
    (ok true)
  )
)

(define-public (approve-submission (bounty-id uint) (submitter principal))
  (let
    (
      (bounty (unwrap! (map-get? bounties { bounty-id: bounty-id }) ERR_BOUNTY_NOT_FOUND))
      (submission (unwrap! (map-get? bounty-submissions { bounty-id: bounty-id, submitter: submitter }) ERR_BOUNTY_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get creator bounty)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed bounty)) ERR_BOUNTY_ALREADY_CLAIMED)
    (asserts! (< stacks-block-height (get expiry-block bounty)) ERR_BOUNTY_EXPIRED)
    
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