;; COP Oracle Contract
;; Handles onboard sensor fusion for COP/SCOP metering with weather normalization

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-COP (err u101))
(define-constant ERR-INVALID-TEMP (err u102))
(define-constant ERR-INVALID-ENERGY (err u103))
(define-constant ERR-READING-NOT-FOUND (err u104))
(define-constant ERR-SYSTEM-NOT-FOUND (err u105))
(define-constant ERR-ALREADY-EXISTS (err u106))

;; Minimum valid COP value (1.0 * 100 = 100)
(define-constant MIN-COP u100)
;; Maximum valid COP value (6.0 * 100 = 600)
(define-constant MAX-COP u600)
;; Temperature range: -40C to 50C (in tenths)
(define-constant MIN-TEMP -400)
(define-constant MAX-TEMP 500)

;; Data Variables
(define-data-var reading-counter uint u0)
(define-data-var total-systems uint u0)

;; Data Maps

;; Store individual COP readings with metadata
(define-map cop-readings
  { reading-id: uint }
  {
    system-id: principal,
    cop-value: uint,
    scop-value: uint,
    outdoor-temp: int,
    energy-consumed: uint,
    timestamp: uint,
    block-height: uint,
    is-validated: bool
  }
)

;; Store system registration and metadata
(define-map heat-pump-systems
  { system-id: principal }
  {
    installer: principal,
    installation-date: uint,
    system-capacity: uint,
    total-readings: uint,
    average-cop: uint,
    average-scop: uint,
    is-active: bool
  }
)

;; Store weather-normalized performance data
(define-map normalized-performance
  { system-id: principal, period: uint }
  {
    normalized-cop: uint,
    normalized-scop: uint,
    total-heating-hours: uint,
    avg-outdoor-temp: int,
    reading-count: uint
  }
)

;; Store authorized data providers (oracles)
(define-map authorized-oracles
  { oracle: principal }
  { is-authorized: bool }
)

;; Authorization Functions

(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-oracles { oracle: oracle } { is-authorized: true }))
  )
)

(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-oracles { oracle: oracle } { is-authorized: false }))
  )
)

(define-read-only (is-authorized-oracle (oracle principal))
  (default-to false (get is-authorized (map-get? authorized-oracles { oracle: oracle })))
)

;; System Registration Functions

(define-public (register-system (system-id principal) (installer principal) (capacity uint))
  (let
    (
      (existing-system (map-get? heat-pump-systems { system-id: system-id }))
    )
    (asserts! (is-none existing-system) ERR-ALREADY-EXISTS)
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender installer)) ERR-NOT-AUTHORIZED)
    (ok (map-set heat-pump-systems
      { system-id: system-id }
      {
        installer: installer,
        installation-date: burn-block-height,
        system-capacity: capacity,
        total-readings: u0,
        average-cop: u0,
        average-scop: u0,
        is-active: true
      }
    ))
  )
)

(define-public (deactivate-system (system-id principal))
  (let
    (
      (system-data (unwrap! (map-get? heat-pump-systems { system-id: system-id }) ERR-SYSTEM-NOT-FOUND))
    )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get installer system-data))) ERR-NOT-AUTHORIZED)
    (ok (map-set heat-pump-systems
      { system-id: system-id }
      (merge system-data { is-active: false })
    ))
  )
)

;; COP Reading Submission Functions

(define-public (submit-cop-reading 
  (system-id principal)
  (cop-value uint)
  (scop-value uint)
  (outdoor-temp int)
  (energy-consumed uint))
  (let
    (
      (reading-id (+ (var-get reading-counter) u1))
      (system-data (unwrap! (map-get? heat-pump-systems { system-id: system-id }) ERR-SYSTEM-NOT-FOUND))
      (new-total-readings (+ (get total-readings system-data) u1))
      (new-avg-cop (/ (+ (* (get average-cop system-data) (get total-readings system-data)) cop-value) new-total-readings))
      (new-avg-scop (/ (+ (* (get average-scop system-data) (get total-readings system-data)) scop-value) new-total-readings))
    )
    ;; Validate inputs
    (asserts! (get is-active system-data) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= cop-value MIN-COP) (<= cop-value MAX-COP)) ERR-INVALID-COP)
    (asserts! (and (>= scop-value MIN-COP) (<= scop-value MAX-COP)) ERR-INVALID-COP)
    (asserts! (and (>= outdoor-temp MIN-TEMP) (<= outdoor-temp MAX-TEMP)) ERR-INVALID-TEMP)
    (asserts! (> energy-consumed u0) ERR-INVALID-ENERGY)
    
    ;; Store the reading
    (map-set cop-readings
      { reading-id: reading-id }
      {
        system-id: system-id,
        cop-value: cop-value,
        scop-value: scop-value,
        outdoor-temp: outdoor-temp,
        energy-consumed: energy-consumed,
        timestamp: burn-block-height,
        block-height: burn-block-height,
        is-validated: (is-authorized-oracle tx-sender)
      }
    )
    
    ;; Update system statistics
    (map-set heat-pump-systems
      { system-id: system-id }
      (merge system-data {
        total-readings: new-total-readings,
        average-cop: new-avg-cop,
        average-scop: new-avg-scop
      })
    )
    
    ;; Increment counter
    (var-set reading-counter reading-id)
    (ok reading-id)
  )
)

;; Normalize performance data for a period
(define-public (store-normalized-performance
  (system-id principal)
  (period uint)
  (normalized-cop uint)
  (normalized-scop uint)
  (total-hours uint)
  (avg-temp int)
  (reading-count uint))
  (begin
    (asserts! (is-authorized-oracle tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set normalized-performance
      { system-id: system-id, period: period }
      {
        normalized-cop: normalized-cop,
        normalized-scop: normalized-scop,
        total-heating-hours: total-hours,
        avg-outdoor-temp: avg-temp,
        reading-count: reading-count
      }
    ))
  )
)

;; Read-only Functions

(define-read-only (get-reading (reading-id uint))
  (map-get? cop-readings { reading-id: reading-id })
)

(define-read-only (get-system-info (system-id principal))
  (map-get? heat-pump-systems { system-id: system-id })
)

(define-read-only (get-normalized-performance (system-id principal) (period uint))
  (map-get? normalized-performance { system-id: system-id, period: period })
)

(define-read-only (get-reading-count)
  (var-get reading-counter)
)

(define-read-only (get-system-average-cop (system-id principal))
  (match (map-get? heat-pump-systems { system-id: system-id })
    system-data (ok (get average-cop system-data))
    ERR-SYSTEM-NOT-FOUND
  )
)

(define-read-only (get-system-average-scop (system-id principal))
  (match (map-get? heat-pump-systems { system-id: system-id })
    system-data (ok (get average-scop system-data))
    ERR-SYSTEM-NOT-FOUND
  )
)

;; Initialize contract owner as authorized oracle
(map-set authorized-oracles { oracle: CONTRACT-OWNER } { is-authorized: true })

;; title: cop-oracle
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

