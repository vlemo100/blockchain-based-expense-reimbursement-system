;; title: payment-release-contract
;; version: 1.0.0
;; summary: Smart contract to handle automatic reimbursements upon approval
;; description: This contract manages the payment processing and fund distribution
;;              for approved expense claims with complete payment history tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-insufficient-funds (err u203))
(define-constant err-already-paid (err u204))
(define-constant err-invalid-amount (err u205))
(define-constant err-payment-failed (err u206))
(define-constant err-invalid-recipient (err u207))
(define-constant err-payment-not-approved (err u208))
(define-constant err-payment-limit-exceeded (err u209))

;; Payment status constants
(define-constant payment-status-pending u1)
(define-constant payment-status-processing u2)
(define-constant payment-status-completed u3)
(define-constant payment-status-failed u4)
(define-constant payment-status-cancelled u5)

;; Payment limits
(define-constant max-payment-amount u100000000000) ;; 100,000 STX
(define-constant min-payment-amount u1000) ;; 0.001 STX

;; Data Variables
(define-data-var payment-nonce uint u0)
(define-data-var total-payments-processed uint u0)
(define-data-var total-payments-completed uint u0)
(define-data-var total-payments-failed uint u0)
(define-data-var total-amount-disbursed uint u0)
(define-data-var contract-balance uint u0)
(define-data-var emergency-stop bool false)

;; Data Maps
(define-map payments
  { payment-id: uint }
  {
    claim-id: uint,
    recipient: principal,
    amount: uint,
    status: uint,
    initiated-by: principal,
    initiated-at: uint,
    completed-at: uint,
    transaction-hash: (optional (buff 32)),
    failure-reason: (optional (string-utf8 200))
  }
)

(define-map claim-payments
  { claim-id: uint }
  { payment-id: uint, paid: bool, payment-date: uint }
)

(define-map recipient-payments
  { recipient: principal }
  { payment-count: uint, total-received: uint, last-payment: uint }
)

(define-map authorized-processors
  { processor: principal }
  { active: bool, payments-processed: uint }
)

(define-map daily-payment-limits
  { date: uint }
  { total-paid: uint, payment-count: uint }
)

;; Initialize contract owner as authorized processor
(map-set authorized-processors 
  { processor: contract-owner } 
  { active: true, payments-processed: u0 }
)

;; Private Functions
(define-private (is-valid-payment-amount (amount uint))
  (and (>= amount min-payment-amount) (<= amount max-payment-amount))
)

(define-private (is-authorized-processor (user principal))
  (match (map-get? authorized-processors { processor: user })
    processor-info (get active processor-info)
    false
  )
)

(define-private (has-sufficient-balance (amount uint))
  (>= (var-get contract-balance) amount)
)

(define-private (increment-payment-nonce)
  (let ((current-nonce (var-get payment-nonce)))
    (var-set payment-nonce (+ current-nonce u1))
    (+ current-nonce u1)
  )
)

(define-private (update-daily-limit (amount uint))
  (let
    (
      (today stacks-block-height)
      (current-limit (default-to 
                       { total-paid: u0, payment-count: u0 }
                       (map-get? daily-payment-limits { date: today })))
    )
    (map-set daily-payment-limits
      { date: today }
      {
        total-paid: (+ (get total-paid current-limit) amount),
        payment-count: (+ (get payment-count current-limit) u1)
      }
    )
  )
)

(define-private (record-recipient-payment (recipient principal) (amount uint))
  (match (map-get? recipient-payments { recipient: recipient })
    rec-info (map-set recipient-payments
               { recipient: recipient }
               {
                 payment-count: (+ (get payment-count rec-info) u1),
                 total-received: (+ (get total-received rec-info) amount),
                 last-payment: stacks-block-height
               })
    (map-set recipient-payments
      { recipient: recipient }
      { payment-count: u1, total-received: amount, last-payment: stacks-block-height }
    )
  )
)

;; Public Functions
(define-public (fund-contract (amount uint))
  (begin
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

(define-public (release-payment (claim-id uint) (recipient principal) (amount uint))
  (let
    (
      (payment-id (increment-payment-nonce))
      (processor tx-sender)
    )
    ;; Security checks
    (asserts! (not (var-get emergency-stop)) err-unauthorized)
    (asserts! (is-authorized-processor processor) err-unauthorized)
    (asserts! (is-valid-payment-amount amount) err-invalid-amount)
    (asserts! (has-sufficient-balance amount) err-insufficient-funds)
    
    ;; Check if claim already paid
    (match (map-get? claim-payments { claim-id: claim-id })
      existing-payment (asserts! (not (get paid existing-payment)) err-already-paid)
      true
    )
    
    ;; Create payment record
    (map-set payments
      { payment-id: payment-id }
      {
        claim-id: claim-id,
        recipient: recipient,
        amount: amount,
        status: payment-status-processing,
        initiated-by: processor,
        initiated-at: stacks-block-height,
        completed-at: u0,
        transaction-hash: none,
        failure-reason: none
      }
    )
    
    ;; Process payment
    (match (as-contract (stx-transfer? amount tx-sender recipient))
      success
        (begin
          ;; Update payment status to completed
          (map-set payments
            { payment-id: payment-id }
            {
              claim-id: claim-id,
              recipient: recipient,
              amount: amount,
              status: payment-status-completed,
              initiated-by: processor,
              initiated-at: stacks-block-height,
              completed-at: stacks-block-height,
              transaction-hash: none,
              failure-reason: none
            }
          )
          
          ;; Record claim payment
          (map-set claim-payments
            { claim-id: claim-id }
            { payment-id: payment-id, paid: true, payment-date: stacks-block-height }
          )
          
          ;; Update statistics
          (var-set contract-balance (- (var-get contract-balance) amount))
          (var-set total-payments-completed (+ (var-get total-payments-completed) u1))
          (var-set total-amount-disbursed (+ (var-get total-amount-disbursed) amount))
          (update-daily-limit amount)
          (record-recipient-payment recipient amount)
          
          ;; Update processor stats
          (match (map-get? authorized-processors { processor: processor })
            proc-info (map-set authorized-processors
                        { processor: processor }
                        (merge proc-info { payments-processed: (+ (get payments-processed proc-info) u1) }))
            false
          )
          
          (ok payment-id)
        )
      error
        (begin
          ;; Mark payment as failed
          (map-set payments
            { payment-id: payment-id }
            {
              claim-id: claim-id,
              recipient: recipient,
              amount: amount,
              status: payment-status-failed,
              initiated-by: processor,
              initiated-at: stacks-block-height,
              completed-at: stacks-block-height,
              transaction-hash: none,
              failure-reason: (some u"Transfer failed")
            }
          )
          
          (var-set total-payments-failed (+ (var-get total-payments-failed) u1))
          err-payment-failed
        )
    )
  )
)

(define-public (cancel-payment (payment-id uint) (reason (string-utf8 200)))
  (let
    (
      (payment (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
    )
    ;; Only owner can cancel
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Can only cancel pending or processing payments
    (asserts! 
      (or 
        (is-eq (get status payment) payment-status-pending)
        (is-eq (get status payment) payment-status-processing)
      ) 
      err-already-paid
    )
    
    ;; Update payment status
    (map-set payments
      { payment-id: payment-id }
      (merge payment {
        status: payment-status-cancelled,
        completed-at: stacks-block-height,
        failure-reason: (some reason)
      })
    )
    
    (ok true)
  )
)

(define-public (add-processor (new-processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors 
          { processor: new-processor } 
          { active: true, payments-processed: u0 }))
  )
)

(define-public (remove-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (match (map-get? authorized-processors { processor: processor })
      proc-info (ok (map-set authorized-processors 
                      { processor: processor } 
                      (merge proc-info { active: false })))
      err-not-found
    )
  )
)

(define-public (toggle-emergency-stop)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set emergency-stop (not (var-get emergency-stop))))
  )
)

(define-public (withdraw-funds (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (has-sufficient-balance amount) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-payment (payment-id uint))
  (map-get? payments { payment-id: payment-id })
)

(define-read-only (get-payment-status (payment-id uint))
  (match (map-get? payments { payment-id: payment-id })
    payment (ok (get status payment))
    err-not-found
  )
)

(define-read-only (get-claim-payment (claim-id uint))
  (map-get? claim-payments { claim-id: claim-id })
)

(define-read-only (is-claim-paid (claim-id uint))
  (match (map-get? claim-payments { claim-id: claim-id })
    payment-info (ok (get paid payment-info))
    (ok false)
  )
)

(define-read-only (get-recipient-stats (recipient principal))
  (map-get? recipient-payments { recipient: recipient })
)

(define-read-only (get-contract-balance)
  (ok (var-get contract-balance))
)

(define-read-only (get-total-payments)
  (ok (var-get total-payments-completed))
)

(define-read-only (get-total-disbursed)
  (ok (var-get total-amount-disbursed))
)

(define-read-only (get-total-failed)
  (ok (var-get total-payments-failed))
)

(define-read-only (is-processor-authorized (processor principal))
  (ok (is-authorized-processor processor))
)

(define-read-only (get-processor-stats (processor principal))
  (map-get? authorized-processors { processor: processor })
)

(define-read-only (get-daily-stats (date uint))
  (map-get? daily-payment-limits { date: date })
)

(define-read-only (is-emergency-stopped)
  (ok (var-get emergency-stop))
)

(define-read-only (get-current-payment-id)
  (ok (var-get payment-nonce))
)

