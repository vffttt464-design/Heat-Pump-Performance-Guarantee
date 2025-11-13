;; Baseline Model Contract
;; Manages counterfactual load inference using pre/post retrofit data

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-VALUE (err u201))
(define-constant ERR-BASELINE-NOT-FOUND (err u202))
(define-constant ERR-ALREADY-EXISTS (err u203))
(define-constant ERR-INVALID-PERIOD (err u204))
(define-constant ERR-INSUFFICIENT-DATA (err u205))

;; Minimum data points required for baseline calculation
(define-constant MIN-DATA-POINTS u12)
;; Baseline period in blocks (approximately 1 year)
(define-constant BASELINE-PERIOD u52560)
;; Maximum acceptable variance percentage (20%)
(define-constant MAX-VARIANCE u2000)

;; Data Variables
(define-data-var baseline-counter uint u0)

;; Data Maps

;; Store baseline energy consumption data
(define-map baseline-records
  { property-id: principal }
  {
    owner: principal,
    pre-retrofit-consumption: uint,
    pre-retrofit-period-start: uint,
    pre-retrofit-period-end: uint,
    pre-retrofit-data-points: uint,
    installation-block: uint,
    system-type: (string-ascii 50),
    heating-area-sqft: uint,
    is-verified: bool
  }
)

;; Store post-retrofit actual consumption
(define-map post-retrofit-data
  { property-id: principal, period: uint }
  {
    actual-consumption: uint,
    period-start: uint,
    period-end: uint,
    data-points: uint,
    calculated-savings: int,
    savings-percentage: int,
    avg-outdoor-temp: int
  }
)

;; Store monthly consumption snapshots
(define-map consumption-snapshots
  { property-id: principal, snapshot-id: uint }
  {
    consumption: uint,
    timestamp: uint,
    is-pre-retrofit: bool,
    outdoor-temp: int,
    heating-degree-days: uint
  }
)

;; Store expected vs actual performance
(define-map performance-comparison
  { property-id: principal, period: uint }
  {
    expected-consumption: uint,
    actual-consumption: uint,
    variance: int,
    variance-percentage: int,
    meets-guarantee: bool
  }
)

;; Store authorized data providers
(define-map authorized-providers
  { provider: principal }
  { is-authorized: bool }
)

;; Authorization Functions

(define-public (authorize-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-providers { provider: provider } { is-authorized: true }))
  )
)

(define-public (revoke-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-providers { provider: provider } { is-authorized: false }))
  )
)

(define-read-only (is-authorized-provider (provider principal))
  (default-to false (get is-authorized (map-get? authorized-providers { provider: provider })))
)

;; Baseline Registration Functions

(define-public (register-baseline
  (property-id principal)
  (owner principal)
  (pre-consumption uint)
  (period-start uint)
  (period-end uint)
  (data-points uint)
  (system-type (string-ascii 50))
  (heating-area uint))
  (let
    (
      (existing-baseline (map-get? baseline-records { property-id: property-id }))
    )
    (asserts! (is-none existing-baseline) ERR-ALREADY-EXISTS)
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender owner) (is-authorized-provider tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> pre-consumption u0) ERR-INVALID-VALUE)
    (asserts! (>= data-points MIN-DATA-POINTS) ERR-INSUFFICIENT-DATA)
    (asserts! (< period-start period-end) ERR-INVALID-PERIOD)
    (asserts! (> heating-area u0) ERR-INVALID-VALUE)
    
    (ok (map-set baseline-records
      { property-id: property-id }
      {
        owner: owner,
        pre-retrofit-consumption: pre-consumption,
        pre-retrofit-period-start: period-start,
        pre-retrofit-period-end: period-end,
        pre-retrofit-data-points: data-points,
        installation-block: burn-block-height,
        system-type: system-type,
        heating-area-sqft: heating-area,
        is-verified: (is-authorized-provider tx-sender)
      }
    ))
  )
)

;; Post-Retrofit Data Functions

(define-public (submit-post-retrofit-data
  (property-id principal)
  (period uint)
  (actual-consumption uint)
  (period-start uint)
  (period-end uint)
  (data-points uint)
  (avg-temp int))
  (let
    (
      (baseline (unwrap! (map-get? baseline-records { property-id: property-id }) ERR-BASELINE-NOT-FOUND))
      (expected-consumption (get pre-retrofit-consumption baseline))
      (savings (- (to-int expected-consumption) (to-int actual-consumption)))
      (savings-pct (if (> expected-consumption u0)
        (/ (* savings 10000) (to-int expected-consumption))
        0))
    )
    (asserts! (or (is-eq tx-sender (get owner baseline)) (is-authorized-provider tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> actual-consumption u0) ERR-INVALID-VALUE)
    (asserts! (>= data-points MIN-DATA-POINTS) ERR-INSUFFICIENT-DATA)
    (asserts! (< period-start period-end) ERR-INVALID-PERIOD)
    
    (ok (map-set post-retrofit-data
      { property-id: property-id, period: period }
      {
        actual-consumption: actual-consumption,
        period-start: period-start,
        period-end: period-end,
        data-points: data-points,
        calculated-savings: savings,
        savings-percentage: savings-pct,
        avg-outdoor-temp: avg-temp
      }
    ))
  )
)

;; Consumption Snapshot Functions

(define-public (add-consumption-snapshot
  (property-id principal)
  (snapshot-id uint)
  (consumption uint)
  (is-pre-retrofit bool)
  (outdoor-temp int)
  (heating-degree-days uint))
  (begin
    (asserts! (is-authorized-provider tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> consumption u0) ERR-INVALID-VALUE)
    
    (ok (map-set consumption-snapshots
      { property-id: property-id, snapshot-id: snapshot-id }
      {
        consumption: consumption,
        timestamp: burn-block-height,
        is-pre-retrofit: is-pre-retrofit,
        outdoor-temp: outdoor-temp,
        heating-degree-days: heating-degree-days
      }
    ))
  )
)

;; Performance Comparison Functions

(define-public (calculate-performance-variance
  (property-id principal)
  (period uint)
  (expected-consumption uint)
  (actual-consumption uint))
  (let
    (
      (variance (- (to-int expected-consumption) (to-int actual-consumption)))
      (variance-pct (if (> expected-consumption u0)
        (/ (* variance 10000) (to-int expected-consumption))
        0))
      (meets-guarantee (<= (if (< variance-pct 0) (* variance-pct -1) variance-pct) (to-int MAX-VARIANCE)))
    )
    (asserts! (is-authorized-provider tx-sender) ERR-NOT-AUTHORIZED)
    
    (ok (map-set performance-comparison
      { property-id: property-id, period: period }
      {
        expected-consumption: expected-consumption,
        actual-consumption: actual-consumption,
        variance: variance,
        variance-percentage: variance-pct,
        meets-guarantee: meets-guarantee
      }
    ))
  )
)

;; Read-only Functions

(define-read-only (get-baseline (property-id principal))
  (map-get? baseline-records { property-id: property-id })
)

(define-read-only (get-post-retrofit-data (property-id principal) (period uint))
  (map-get? post-retrofit-data { property-id: property-id, period: period })
)

(define-read-only (get-consumption-snapshot (property-id principal) (snapshot-id uint))
  (map-get? consumption-snapshots { property-id: property-id, snapshot-id: snapshot-id })
)

(define-read-only (get-performance-comparison (property-id principal) (period uint))
  (map-get? performance-comparison { property-id: property-id, period: period })
)

(define-read-only (calculate-expected-savings (property-id principal))
  (match (map-get? baseline-records { property-id: property-id })
    baseline-data
      (let
        (
          (pre-consumption (get pre-retrofit-consumption baseline-data))
          ;; Assume 30% improvement with heat pump (conservative estimate)
          (expected-savings (/ (* pre-consumption u30) u100))
        )
        (ok expected-savings)
      )
    ERR-BASELINE-NOT-FOUND
  )
)

(define-read-only (get-savings-percentage (property-id principal) (period uint))
  (match (map-get? post-retrofit-data { property-id: property-id, period: period })
    retrofit-data (ok (get savings-percentage retrofit-data))
    ERR-BASELINE-NOT-FOUND
  )
)

(define-read-only (verify-guarantee-met (property-id principal) (period uint))
  (match (map-get? performance-comparison { property-id: property-id, period: period })
    comparison (ok (get meets-guarantee comparison))
    ERR-BASELINE-NOT-FOUND
  )
)

;; Initialize contract owner as authorized provider
(map-set authorized-providers { provider: CONTRACT-OWNER } { is-authorized: true })

;; title: baseline-model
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

