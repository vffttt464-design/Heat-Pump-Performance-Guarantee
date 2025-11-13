;; Guarantee Payout Contract
;; Implements tiered payout structure for underperformance with installer backstop

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-AMOUNT (err u301))
(define-constant ERR-INSUFFICIENT-BALANCE (err u302))
(define-constant ERR-WARRANTY-NOT-FOUND (err u303))
(define-constant ERR-WARRANTY-EXPIRED (err u304))
(define-constant ERR-CLAIM-NOT-FOUND (err u305))
(define-constant ERR-ALREADY-CLAIMED (err u306))
(define-constant ERR-PERFORMANCE-THRESHOLD-MET (err u307))
(define-constant ERR-INVALID-TIER (err u308))
(define-constant ERR-TRANSFER-FAILED (err u309))

;; Performance tiers (percentage * 100)
;; Tier 1: 90-95% performance = 25% payout
(define-constant TIER1-MIN u9000)
(define-constant TIER1-MAX u9500)
(define-constant TIER1-PAYOUT u2500)

;; Tier 2: 80-90% performance = 50% payout
(define-constant TIER2-MIN u8000)
(define-constant TIER2-MAX u9000)
(define-constant TIER2-PAYOUT u5000)

;; Tier 3: 70-80% performance = 75% payout
(define-constant TIER3-MIN u7000)
(define-constant TIER3-MAX u8000)
(define-constant TIER3-PAYOUT u7500)

;; Tier 4: Below 70% performance = 100% payout
(define-constant TIER4-MIN u0)
(define-constant TIER4-MAX u7000)
(define-constant TIER4-PAYOUT u10000)

;; Minimum performance threshold to avoid payout
(define-constant MIN-PERFORMANCE-THRESHOLD u9500)

;; Warranty period in blocks (approximately 5 years)
(define-constant WARRANTY-PERIOD u262800)

;; Installer backstop percentage (20% liability cap)
(define-constant INSTALLER-BACKSTOP-PERCENT u2000)

;; Data Variables
(define-data-var warranty-counter uint u0)
(define-data-var claim-counter uint u0)
(define-data-var total-escrowed uint u0)
(define-data-var total-paid-out uint u0)

;; Data Maps

;; Store warranty agreements
(define-map warranties
  { warranty-id: uint }
  {
    property-owner: principal,
    installer: principal,
    system-id: principal,
    warranty-amount: uint,
    escrow-balance: uint,
    start-block: uint,
    end-block: uint,
    guaranteed-cop: uint,
    is-active: bool,
    claim-count: uint
  }
)

;; Store warranty by system ID for easy lookup
(define-map system-warranty
  { system-id: principal }
  { warranty-id: uint }
)

;; Store claims
(define-map claims
  { claim-id: uint }
  {
    warranty-id: uint,
    claimant: principal,
    claim-block: uint,
    performance-percentage: uint,
    payout-tier: uint,
    payout-amount: uint,
    installer-liability: uint,
    is-approved: bool,
    is-paid: bool,
    paid-block: (optional uint)
  }
)

;; Store escrow contributions
(define-map escrow-contributions
  { warranty-id: uint, contributor: principal }
  { amount: uint }
)

;; Store payout history
(define-map payout-history
  { system-id: principal, period: uint }
  {
    payout-amount: uint,
    performance: uint,
    timestamp: uint
  }
)

;; Warranty Creation Functions

(define-public (create-warranty
  (property-owner principal)
  (installer principal)
  (system-id principal)
  (warranty-amount uint)
  (guaranteed-cop uint))
  (let
    (
      (warranty-id (+ (var-get warranty-counter) u1))
      (end-block (+ burn-block-height WARRANTY-PERIOD))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender installer)) ERR-NOT-AUTHORIZED)
    (asserts! (> warranty-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> guaranteed-cop u0) ERR-INVALID-AMOUNT)
    
    (map-set warranties
      { warranty-id: warranty-id }
      {
        property-owner: property-owner,
        installer: installer,
        system-id: system-id,
        warranty-amount: warranty-amount,
        escrow-balance: u0,
        start-block: burn-block-height,
        end-block: end-block,
        guaranteed-cop: guaranteed-cop,
        is-active: true,
        claim-count: u0
      }
    )
    
    (map-set system-warranty
      { system-id: system-id }
      { warranty-id: warranty-id }
    )
    
    (var-set warranty-counter warranty-id)
    (ok warranty-id)
  )
)

;; Escrow Management Functions

(define-public (deposit-escrow (warranty-id uint) (amount uint))
  (let
    (
      (warranty (unwrap! (map-get? warranties { warranty-id: warranty-id }) ERR-WARRANTY-NOT-FOUND))
      (new-balance (+ (get escrow-balance warranty) amount))
    )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (get is-active warranty) ERR-WARRANTY-EXPIRED)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update warranty escrow balance
    (map-set warranties
      { warranty-id: warranty-id }
      (merge warranty { escrow-balance: new-balance })
    )
    
    ;; Record contribution
    (map-set escrow-contributions
      { warranty-id: warranty-id, contributor: tx-sender }
      { amount: (+ amount (default-to u0 (get amount (map-get? escrow-contributions { warranty-id: warranty-id, contributor: tx-sender })))) }
    )
    
    ;; Update total escrowed
    (var-set total-escrowed (+ (var-get total-escrowed) amount))
    (ok new-balance)
  )
)

;; Performance Tier Calculation

(define-read-only (calculate-payout-tier (performance-pct uint))
  (if (and (>= performance-pct TIER1-MIN) (< performance-pct TIER1-MAX))
    (ok { tier: u1, payout-percentage: TIER1-PAYOUT })
    (if (and (>= performance-pct TIER2-MIN) (< performance-pct TIER2-MAX))
      (ok { tier: u2, payout-percentage: TIER2-PAYOUT })
      (if (and (>= performance-pct TIER3-MIN) (< performance-pct TIER3-MAX))
        (ok { tier: u3, payout-percentage: TIER3-PAYOUT })
        (if (< performance-pct TIER4-MAX)
          (ok { tier: u4, payout-percentage: TIER4-PAYOUT })
          ERR-PERFORMANCE-THRESHOLD-MET
        )
      )
    )
  )
)

;; Claim Processing Functions

(define-public (submit-claim
  (warranty-id uint)
  (performance-percentage uint))
  (let
    (
      (warranty (unwrap! (map-get? warranties { warranty-id: warranty-id }) ERR-WARRANTY-NOT-FOUND))
      (claim-id (+ (var-get claim-counter) u1))
      (tier-info (unwrap! (calculate-payout-tier performance-percentage) ERR-PERFORMANCE-THRESHOLD-MET))
      (payout-pct (get payout-percentage tier-info))
      (payout-amount (/ (* (get warranty-amount warranty) payout-pct) u10000))
      (installer-liability (/ (* payout-amount INSTALLER-BACKSTOP-PERCENT) u10000))
    )
    (asserts! (is-eq tx-sender (get property-owner warranty)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active warranty) ERR-WARRANTY-EXPIRED)
    (asserts! (<= burn-block-height (get end-block warranty)) ERR-WARRANTY-EXPIRED)
    (asserts! (< performance-percentage MIN-PERFORMANCE-THRESHOLD) ERR-PERFORMANCE-THRESHOLD-MET)
    (asserts! (>= (get escrow-balance warranty) payout-amount) ERR-INSUFFICIENT-BALANCE)
    
    ;; Create claim record
    (map-set claims
      { claim-id: claim-id }
      {
        warranty-id: warranty-id,
        claimant: tx-sender,
        claim-block: burn-block-height,
        performance-percentage: performance-percentage,
        payout-tier: (get tier tier-info),
        payout-amount: payout-amount,
        installer-liability: installer-liability,
        is-approved: false,
        is-paid: false,
        paid-block: none
      }
    )
    
    ;; Update warranty claim count
    (map-set warranties
      { warranty-id: warranty-id }
      (merge warranty { claim-count: (+ (get claim-count warranty) u1) })
    )
    
    (var-set claim-counter claim-id)
    (ok claim-id)
  )
)

(define-public (approve-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-approved claim)) ERR-ALREADY-CLAIMED)
    
    (ok (map-set claims
      { claim-id: claim-id }
      (merge claim { is-approved: true })
    ))
  )
)

(define-public (process-payout (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND))
      (warranty (unwrap! (map-get? warranties { warranty-id: (get warranty-id claim) }) ERR-WARRANTY-NOT-FOUND))
      (payout-amount (get payout-amount claim))
      (new-escrow-balance (- (get escrow-balance warranty) payout-amount))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get claimant claim))) ERR-NOT-AUTHORIZED)
    (asserts! (get is-approved claim) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-paid claim)) ERR-ALREADY-CLAIMED)
    (asserts! (>= (get escrow-balance warranty) payout-amount) ERR-INSUFFICIENT-BALANCE)
    
    ;; Transfer payout to claimant
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get claimant claim))))
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        is-paid: true,
        paid-block: (some burn-block-height)
      })
    )
    
    ;; Update warranty escrow balance
    (map-set warranties
      { warranty-id: (get warranty-id claim) }
      (merge warranty { escrow-balance: new-escrow-balance })
    )
    
    ;; Update total paid out
    (var-set total-paid-out (+ (var-get total-paid-out) payout-amount))
    (ok payout-amount)
  )
)

;; Read-only Functions

(define-read-only (get-warranty (warranty-id uint))
  (map-get? warranties { warranty-id: warranty-id })
)

(define-read-only (get-warranty-by-system (system-id principal))
  (match (map-get? system-warranty { system-id: system-id })
    warranty-ref (map-get? warranties { warranty-id: (get warranty-id warranty-ref) })
    none
  )
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-escrow-contribution (warranty-id uint) (contributor principal))
  (map-get? escrow-contributions { warranty-id: warranty-id, contributor: contributor })
)

(define-read-only (get-total-escrowed)
  (var-get total-escrowed)
)

(define-read-only (get-total-paid-out)
  (var-get total-paid-out)
)

(define-read-only (is-warranty-active (warranty-id uint))
  (match (map-get? warranties { warranty-id: warranty-id })
    warranty
      (ok (and
        (get is-active warranty)
        (<= burn-block-height (get end-block warranty))
      ))
    ERR-WARRANTY-NOT-FOUND
  )
)

(define-read-only (get-warranty-stats)
  {
    total-warranties: (var-get warranty-counter),
    total-claims: (var-get claim-counter),
    total-escrowed: (var-get total-escrowed),
    total-paid-out: (var-get total-paid-out)
  }
)

;; title: guarantee-payout
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

