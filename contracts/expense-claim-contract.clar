;; title: expense-claim-contract
;; version: 1.0.0
;; summary: Smart contract to log, verify, and approve expense claims
;; description: This contract manages the complete lifecycle of employee expense claims
;;              including submission, approval, rejection, and status tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-already-processed (err u105))
(define-constant err-invalid-category (err u106))
(define-constant err-empty-description (err u107))
(define-constant err-claim-limit-exceeded (err u108))

;; Status constants
(define-constant status-pending u1)
(define-constant status-approved u2)
(define-constant status-rejected u3)
(define-constant status-paid u4)

;; Claim limits
(define-constant max-claim-amount u100000000000) ;; 100,000 STX in microSTX
(define-constant min-claim-amount u1000) ;; 0.001 STX minimum

;; Data Variables
(define-data-var claim-nonce uint u0)
(define-data-var total-claims-submitted uint u0)
(define-data-var total-claims-approved uint u0)
(define-data-var total-claims-rejected uint u0)
(define-data-var total-amount-claimed uint u0)
(define-data-var total-amount-approved uint u0)

;; Data Maps
(define-map claims
  { claim-id: uint }
  {
    employee: principal,
    amount: uint,
    category: (string-ascii 50),
    description: (string-utf8 500),
    receipt-hash: (buff 32),
    status: uint,
    submitted-at: uint,
    processed-at: uint,
    approver: (optional principal),
    rejection-reason: (optional (string-utf8 200))
  }
)

(define-map employee-claims
  { employee: principal }
  { claim-count: uint, total-claimed: uint, total-approved: uint }
)

(define-map approvers
  { approver: principal }
  { active: bool }
)

(define-map category-limits
  { category: (string-ascii 50) }
  { max-amount: uint, active: bool }
)

;; Initialize default categories
(map-set category-limits { category: "Travel" } { max-amount: u50000000000, active: true })
(map-set category-limits { category: "Meals" } { max-amount: u10000000000, active: true })
(map-set category-limits { category: "Accommodation" } { max-amount: u30000000000, active: true })
(map-set category-limits { category: "Equipment" } { max-amount: u25000000000, active: true })
(map-set category-limits { category: "Transportation" } { max-amount: u15000000000, active: true })
(map-set category-limits { category: "Other" } { max-amount: u20000000000, active: true })

;; Initialize contract owner as default approver
(map-set approvers { approver: contract-owner } { active: true })

;; Private Functions
(define-private (is-valid-amount (amount uint))
  (and (>= amount min-claim-amount) (<= amount max-claim-amount))
)

(define-private (is-valid-category (category (string-ascii 50)))
  (match (map-get? category-limits { category: category })
    cat-info (get active cat-info)
    false
  )
)

(define-private (is-approver (user principal))
  (match (map-get? approvers { approver: user })
    approver-info (get active approver-info)
    false
  )
)

(define-private (increment-claim-nonce)
  (let ((current-nonce (var-get claim-nonce)))
    (var-set claim-nonce (+ current-nonce u1))
    current-nonce
  )
)

;; Public Functions
(define-public (submit-claim (amount uint) (category (string-ascii 50)) 
                            (description (string-utf8 500)) (receipt-hash (buff 32)))
  (let
    (
      (claim-id (+ (var-get claim-nonce) u1))
      (employee tx-sender)
      (current-height stacks-block-height)
    )
    ;; Validate inputs
    (asserts! (is-valid-amount amount) err-invalid-amount)
    (asserts! (is-valid-category category) err-invalid-category)
    (asserts! (> (len description) u0) err-empty-description)
    
    ;; Check category limit
    (asserts! 
      (match (map-get? category-limits { category: category })
        cat-info (<= amount (get max-amount cat-info))
        false
      )
      err-claim-limit-exceeded
    )
    
    ;; Create claim record
    (map-set claims
      { claim-id: claim-id }
      {
        employee: employee,
        amount: amount,
        category: category,
        description: description,
        receipt-hash: receipt-hash,
        status: status-pending,
        submitted-at: current-height,
        processed-at: u0,
        approver: none,
        rejection-reason: none
      }
    )
    
    ;; Update employee statistics
    (match (map-get? employee-claims { employee: employee })
      emp-info (map-set employee-claims
                 { employee: employee }
                 {
                   claim-count: (+ (get claim-count emp-info) u1),
                   total-claimed: (+ (get total-claimed emp-info) amount),
                   total-approved: (get total-approved emp-info)
                 })
      (map-set employee-claims
        { employee: employee }
        { claim-count: u1, total-claimed: amount, total-approved: u0 }
      )
    )
    
    ;; Update global statistics
    (var-set claim-nonce claim-id)
    (var-set total-claims-submitted (+ (var-get total-claims-submitted) u1))
    (var-set total-amount-claimed (+ (var-get total-amount-claimed) amount))
    
    (ok claim-id)
  )
)

(define-public (approve-claim (claim-id uint))
  (let
    (
      (approver tx-sender)
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found))
    )
    ;; Verify approver authorization
    (asserts! (is-approver approver) err-unauthorized)
    
    ;; Verify claim is pending
    (asserts! (is-eq (get status claim) status-pending) err-already-processed)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: status-approved,
        processed-at: stacks-block-height,
        approver: (some approver)
      })
    )
    
    ;; Update employee statistics
    (match (map-get? employee-claims { employee: (get employee claim) })
      emp-info (map-set employee-claims
                 { employee: (get employee claim) }
                 (merge emp-info {
                   total-approved: (+ (get total-approved emp-info) (get amount claim))
                 }))
      false
    )
    
    ;; Update global statistics
    (var-set total-claims-approved (+ (var-get total-claims-approved) u1))
    (var-set total-amount-approved (+ (var-get total-amount-approved) (get amount claim)))
    
    (ok true)
  )
)

(define-public (reject-claim (claim-id uint) (reason (string-utf8 200)))
  (let
    (
      (approver tx-sender)
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found))
    )
    ;; Verify approver authorization
    (asserts! (is-approver approver) err-unauthorized)
    
    ;; Verify claim is pending
    (asserts! (is-eq (get status claim) status-pending) err-already-processed)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: status-rejected,
        processed-at: stacks-block-height,
        approver: (some approver),
        rejection-reason: (some reason)
      })
    )
    
    ;; Update global statistics
    (var-set total-claims-rejected (+ (var-get total-claims-rejected) u1))
    
    (ok true)
  )
)

(define-public (mark-claim-paid (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-not-found))
    )
    ;; Only contract owner can mark as paid
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Verify claim is approved
    (asserts! (is-eq (get status claim) status-approved) err-invalid-status)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: status-paid })
    )
    
    (ok true)
  )
)

(define-public (add-approver (new-approver principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set approvers { approver: new-approver } { active: true }))
  )
)

(define-public (remove-approver (approver principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set approvers { approver: approver } { active: false }))
  )
)

(define-public (update-category-limit (category (string-ascii 50)) (max-amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set category-limits { category: category } { max-amount: max-amount, active: true }))
  )
)

;; Read-Only Functions
(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-claim-status (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim (ok (get status claim))
    err-not-found
  )
)

(define-read-only (get-employee-stats (employee principal))
  (map-get? employee-claims { employee: employee })
)

(define-read-only (get-total-claims)
  (ok (var-get total-claims-submitted))
)

(define-read-only (get-total-approved)
  (ok (var-get total-claims-approved))
)

(define-read-only (get-total-rejected)
  (ok (var-get total-claims-rejected))
)

(define-read-only (get-total-amount-claimed)
  (ok (var-get total-amount-claimed))
)

(define-read-only (get-total-amount-approved)
  (ok (var-get total-amount-approved))
)

(define-read-only (is-valid-approver (user principal))
  (ok (is-approver user))
)

(define-read-only (get-category-limit (category (string-ascii 50)))
  (map-get? category-limits { category: category })
)

(define-read-only (get-current-claim-id)
  (ok (var-get claim-nonce))
)

