;; Insurance Management Contract
;; Handles insurance policies, claims, and coverage verification

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-POLICY-NOT-FOUND (err u401))
(define-constant ERR-CLAIM-NOT-FOUND (err u402))
(define-constant ERR-INVALID-INPUT (err u403))
(define-constant ERR-POLICY-EXPIRED (err u404))
(define-constant ERR-INSUFFICIENT-COVERAGE (err u405))

;; Data Variables
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)

;; Data Maps
(define-map insurance-policies
  { policy-id: uint }
  {
    patient-id: uint,
    insurance-company: (string-ascii 100),
    policy-number: (string-ascii 50),
    group-number: (string-ascii 50),
    policy-type: (string-ascii 50),
    effective-date: uint,
    expiration-date: uint,
    deductible: uint,
    copay: uint,
    coverage-percentage: uint,
    annual-maximum: uint,
    created-at: uint,
    active: bool
  }
)

(define-map coverage-details
  { policy-id: uint, service-type: (string-ascii 50) }
  {
    covered: bool,
    coverage-percentage: uint,
    copay-amount: uint,
    annual-limit: uint,
    waiting-period: uint
  }
)

(define-map insurance-claims
  { claim-id: uint }
  {
    policy-id: uint,
    patient-id: uint,
    provider-id: uint,
    appointment-id: uint,
    service-type: (string-ascii 50),
    service-date: uint,
    billed-amount: uint,
    covered-amount: uint,
    patient-responsibility: uint,
    claim-status: (string-ascii 20),
    submitted-date: uint,
    processed-date: (optional uint),
    notes: (string-ascii 500)
  }
)

(define-map pre-authorizations
  { policy-id: uint, service-type: (string-ascii 50) }
  {
    authorized: bool,
    authorization-number: (string-ascii 50),
    authorized-amount: uint,
    expiration-date: uint,
    notes: (string-ascii 300)
  }
)

;; Private Functions
(define-private (is-policy-active (policy-id uint))
  (match (map-get? insurance-policies { policy-id: policy-id })
    policy (and
             (get active policy)
             (>= (unwrap-panic (get-block-info? time (- block-height u1))) (get effective-date policy))
             (<= (unwrap-panic (get-block-info? time (- block-height u1))) (get expiration-date policy)))
    false
  )
)

(define-private (calculate-coverage (policy-id uint) (service-type (string-ascii 50)) (billed-amount uint))
  (let ((policy (unwrap-panic (map-get? insurance-policies { policy-id: policy-id })))
        (coverage (map-get? coverage-details { policy-id: policy-id, service-type: service-type })))
    (match coverage
      coverage-info
        (if (get covered coverage-info)
          (let ((coverage-percent (get coverage-percentage coverage-info))
                (copay (get copay-amount coverage-info)))
            {
              covered-amount: (+ copay (/ (* (- billed-amount copay) coverage-percent) u100)),
              patient-responsibility: (- billed-amount (+ copay (/ (* (- billed-amount copay) coverage-percent) u100)))
            }
          )
          { covered-amount: u0, patient-responsibility: billed-amount }
        )
      { covered-amount: u0, patient-responsibility: billed-amount }
    )
  )
)

;; Public Functions
(define-public (create-insurance-policy
  (patient-id uint)
  (insurance-company (string-ascii 100))
  (policy-number (string-ascii 50))
  (group-number (string-ascii 50))
  (policy-type (string-ascii 50))
  (effective-date uint)
  (expiration-date uint)
  (deductible uint)
  (copay uint)
  (coverage-percentage uint)
  (annual-maximum uint)
)
  (let ((policy-id (var-get next-policy-id)))
    (asserts! (> (len insurance-company) u0) ERR-INVALID-INPUT)
    (asserts! (> (len policy-number) u0) ERR-INVALID-INPUT)
    (asserts! (< effective-date expiration-date) ERR-INVALID-INPUT)
    (asserts! (<= coverage-percentage u100) ERR-INVALID-INPUT)

    (map-set insurance-policies
      { policy-id: policy-id }
      {
        patient-id: patient-id,
        insurance-company: insurance-company,
        policy-number: policy-number,
        group-number: group-number,
        policy-type: policy-type,
        effective-date: effective-date,
        expiration-date: expiration-date,
        deductible: deductible,
        copay: copay,
        coverage-percentage: coverage-percentage,
        annual-maximum: annual-maximum,
        created-at: block-height,
        active: true
      }
    )

    (var-set next-policy-id (+ policy-id u1))
    (ok policy-id)
  )
)

(define-public (add-coverage-detail
  (policy-id uint)
  (service-type (string-ascii 50))
  (covered bool)
  (coverage-percentage uint)
  (copay-amount uint)
  (annual-limit uint)
  (waiting-period uint)
)
  (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> (len service-type) u0) ERR-INVALID-INPUT)
    (asserts! (<= coverage-percentage u100) ERR-INVALID-INPUT)

    (map-set coverage-details
      { policy-id: policy-id, service-type: service-type }
      {
        covered: covered,
        coverage-percentage: coverage-percentage,
        copay-amount: copay-amount,
        annual-limit: annual-limit,
        waiting-period: waiting-period
      }
    )
    (ok true)
  )
)

(define-public (submit-insurance-claim
  (policy-id uint)
  (patient-id uint)
  (provider-id uint)
  (appointment-id uint)
  (service-type (string-ascii 50))
  (service-date uint)
  (billed-amount uint)
  (notes (string-ascii 500))
)
  (let ((claim-id (var-get next-claim-id))
        (policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND))
        (coverage-calc (calculate-coverage policy-id service-type billed-amount)))
    (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
    (asserts! (> billed-amount u0) ERR-INVALID-INPUT)

    (map-set insurance-claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        patient-id: patient-id,
        provider-id: provider-id,
        appointment-id: appointment-id,
        service-type: service-type,
        service-date: service-date,
        billed-amount: billed-amount,
        covered-amount: (get covered-amount coverage-calc),
        patient-responsibility: (get patient-responsibility coverage-calc),
        claim-status: "submitted",
        submitted-date: block-height,
        processed-date: none,
        notes: notes
      }
    )

    (var-set next-claim-id (+ claim-id u1))
    (ok claim-id)
  )
)

(define-public (process-claim (claim-id uint) (new-status (string-ascii 20)) (processed-notes (string-ascii 500)))
  (let ((claim (unwrap! (map-get? insurance-claims { claim-id: claim-id }) ERR-CLAIM-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (or (is-eq new-status "approved")
                  (is-eq new-status "denied")
                  (is-eq new-status "pending")) ERR-INVALID-INPUT)

    (map-set insurance-claims
      { claim-id: claim-id }
      (merge claim {
        claim-status: new-status,
        processed-date: (some block-height),
        notes: processed-notes
      })
    )
    (ok true)
  )
)

(define-public (request-pre-authorization
  (policy-id uint)
  (service-type (string-ascii 50))
  (estimated-amount uint)
)
  (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-policy-active policy-id) ERR-POLICY-EXPIRED)
    (asserts! (> estimated-amount u0) ERR-INVALID-INPUT)

    (map-set pre-authorizations
      { policy-id: policy-id, service-type: service-type }
      {
        authorized: true,
        authorization-number: "AUTH-PENDING",
        authorized-amount: estimated-amount,
        expiration-date: (+ block-height u4320), ;; 30 days
        notes: "Pre-authorization requested"
      }
    )
    (ok true)
  )
)

(define-public (deactivate-policy (policy-id uint))
  (let ((policy (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR-POLICY-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (map-set insurance-policies
      { policy-id: policy-id }
      (merge policy { active: false })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-insurance-policy (policy-id uint))
  (map-get? insurance-policies { policy-id: policy-id })
)

(define-read-only (get-coverage-details (policy-id uint) (service-type (string-ascii 50)))
  (map-get? coverage-details { policy-id: policy-id, service-type: service-type })
)

(define-read-only (get-insurance-claim (claim-id uint))
  (map-get? insurance-claims { claim-id: claim-id })
)

(define-read-only (get-pre-authorization (policy-id uint) (service-type (string-ascii 50)))
  (map-get? pre-authorizations { policy-id: policy-id, service-type: service-type })
)

(define-read-only (verify-coverage (policy-id uint) (service-type (string-ascii 50)))
  (and
    (is-policy-active policy-id)
    (match (map-get? coverage-details { policy-id: policy-id, service-type: service-type })
      coverage (get covered coverage)
      false
    )
  )
)

(define-read-only (get-next-policy-id)
  (var-get next-policy-id)
)

(define-read-only (get-next-claim-id)
  (var-get next-claim-id)
)
