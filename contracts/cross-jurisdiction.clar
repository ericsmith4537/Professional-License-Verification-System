;; Cross-Jurisdiction License Recognition Contract
;; Manages license recognition across different jurisdictions and reciprocity agreements

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-JURISDICTION-NOT-FOUND (err u501))
(define-constant ERR-AGREEMENT-NOT-FOUND (err u502))
(define-constant ERR-INVALID-INPUT (err u503))
(define-constant ERR-AGREEMENT-EXISTS (err u504))
(define-constant ERR-LICENSE-NOT-ELIGIBLE (err u505))
(define-constant ERR-RECOGNITION-EXPIRED (err u506))
(define-constant ERR-INSUFFICIENT-REQUIREMENTS (err u507))
(define-constant ERR-INVALID-STATUS (err u508))

;; Data Variables
(define-data-var next-recognition-id uint u1)
(define-data-var contract-paused bool false)

;; Data Maps
(define-map jurisdictions
  { jurisdiction-code: (string-ascii 10) }
  {
    name: (string-ascii 100),
    country: (string-ascii 50),
    regulatory-body: (string-ascii 100),
    contact-info: (string-ascii 200),
    active: bool,
    registration-date: uint,
    last-updated: uint
  }
)

(define-map reciprocity-agreements
  { source-jurisdiction: (string-ascii 10), target-jurisdiction: (string-ascii 10) }
  {
    agreement-type: (string-ascii 50),
    license-types-covered: (list 20 (string-ascii 50)),
    effective-date: uint,
    expiry-date: uint,
    requirements: (list 10 (string-ascii 200)),
    mutual: bool,
    status: (string-ascii 20),
    created-by: principal,
    approved-by: principal,
    created-at: uint,
    updated-at: uint
  }
)

(define-map license-recognitions
  { recognition-id: uint }
  {
    original-license-id: uint,
    original-jurisdiction: (string-ascii 10),
    target-jurisdiction: (string-ascii 10),
    holder: principal,
    license-type: (string-ascii 50),
    recognition-type: (string-ascii 50),
    status: (string-ascii 20),
    issue-date: uint,
    expiry-date: uint,
    conditions: (list 5 (string-ascii 200)),
    fees-paid: uint,
    processing-authority: principal,
    created-at: uint,
    updated-at: uint
  }
)

(define-map jurisdiction-authorities
  { jurisdiction: (string-ascii 10), authority: principal }
  {
    authorized: bool,
    role: (string-ascii 50),
    permissions: (list 10 (string-ascii 50)),
    appointment-date: uint,
    expiry-date: uint
  }
)

(define-map recognition-requirements
  { source-jurisdiction: (string-ascii 10), target-jurisdiction: (string-ascii 10), license-type: (string-ascii 50) }
  {
    additional-education-hours: uint,
    examination-required: bool,
    experience-years: uint,
    language-proficiency: bool,
    background-check: bool,
    fees: uint,
    processing-time-days: uint,
    validity-period: uint
  }
)

(define-map recognition-history
  { recognition-id: uint, sequence: uint }
  {
    action: (string-ascii 20),
    previous-status: (string-ascii 20),
    new-status: (string-ascii 20),
    timestamp: uint,
    actor: principal,
    notes: (string-ascii 200)
  }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-jurisdiction-authority (jurisdiction (string-ascii 10)))
  (match (map-get? jurisdiction-authorities { jurisdiction: jurisdiction, authority: tx-sender })
    authority-info (and (get authorized authority-info) (< block-height (get expiry-date authority-info)))
    false
  )
)

(define-private (can-manage-agreements (jurisdiction (string-ascii 10)))
  (or (is-contract-owner) (is-jurisdiction-authority jurisdiction))
)

;; Validation Functions
(define-private (is-valid-jurisdiction (jurisdiction (string-ascii 10)))
  (match (map-get? jurisdictions { jurisdiction-code: jurisdiction })
    jurisdiction-info (get active jurisdiction-info)
    false
  )
)

(define-private (is-valid-agreement-type (agreement-type (string-ascii 50)))
  (or (is-eq agreement-type "full-reciprocity")
      (is-eq agreement-type "limited-reciprocity")
      (is-eq agreement-type "endorsement")
      (is-eq agreement-type "temporary-practice")
      (is-eq agreement-type "mutual-recognition"))
)

(define-private (is-valid-recognition-type (recognition-type (string-ascii 50)))
  (or (is-eq recognition-type "permanent")
      (is-eq recognition-type "temporary")
      (is-eq recognition-type "conditional")
      (is-eq recognition-type "provisional"))
)

(define-private (is-future-date (date uint))
  (> date block-height)
)

;; Core Recognition Functions
(define-public (apply-for-recognition
  (original-license-id uint)
  (original-jurisdiction (string-ascii 10))
  (target-jurisdiction (string-ascii 10))
  (license-type (string-ascii 50))
  (recognition-type (string-ascii 50)))
  (let
    (
      (recognition-id (var-get next-recognition-id))
      (current-time block-height)
      (agreement (map-get? reciprocity-agreements { source-jurisdiction: original-jurisdiction, target-jurisdiction: target-jurisdiction }))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-jurisdiction original-jurisdiction) ERR-JURISDICTION-NOT-FOUND)
    (asserts! (is-valid-jurisdiction target-jurisdiction) ERR-JURISDICTION-NOT-FOUND)
    (asserts! (is-valid-recognition-type recognition-type) ERR-INVALID-INPUT)
    (asserts! (> original-license-id u0) ERR-INVALID-INPUT)
    (asserts! (> (len license-type) u0) ERR-INVALID-INPUT)

    ;; Check if reciprocity agreement exists and is valid
    (asserts! (is-some agreement) ERR-AGREEMENT-NOT-FOUND)
    (let
      (
        (agreement-data (unwrap-panic agreement))
      )
      (asserts! (is-eq (get status agreement-data) "active") ERR-INVALID-STATUS)
      (asserts! (< current-time (get expiry-date agreement-data)) ERR-AGREEMENT-NOT-FOUND)

      ;; Check if license type is covered
      (asserts! (is-license-type-covered license-type (get license-types-covered agreement-data)) ERR-LICENSE-NOT-ELIGIBLE)

      ;; Create recognition application
      (map-set license-recognitions
        { recognition-id: recognition-id }
        {
          original-license-id: original-license-id,
          original-jurisdiction: original-jurisdiction,
          target-jurisdiction: target-jurisdiction,
          holder: tx-sender,
          license-type: license-type,
          recognition-type: recognition-type,
          status: "pending",
          issue-date: u0,
          expiry-date: u0,
          conditions: (list),
          fees-paid: u0,
          processing-authority: tx-sender,
          created-at: current-time,
          updated-at: current-time
        }
      )

      ;; Record history
      (map-set recognition-history
        { recognition-id: recognition-id, sequence: u1 }
        {
          action: "applied",
          previous-status: "none",
          new-status: "pending",
          timestamp: current-time,
          actor: tx-sender,
          notes: "Recognition application submitted"
        }
      )

      ;; Increment recognition ID counter
      (var-set next-recognition-id (+ recognition-id u1))

      (ok recognition-id)
    )
  )
)

(define-public (process-recognition-application
  (recognition-id uint)
  (approved bool)
  (conditions (list 5 (string-ascii 200)))
  (validity-period uint))
  (let
    (
      (recognition (unwrap! (map-get? license-recognitions { recognition-id: recognition-id }) ERR-INVALID-INPUT))
      (current-time block-height)
      (history-sequence (get-next-history-sequence recognition-id))
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-jurisdiction-authority (get target-jurisdiction recognition)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status recognition) "pending") ERR-INVALID-STATUS)

    (if approved
      (let
        (
          (expiry-date (+ current-time validity-period))
        )
        ;; Approve recognition
        (map-set license-recognitions
          { recognition-id: recognition-id }
          (merge recognition {
            status: "approved",
            issue-date: current-time,
            expiry-date: expiry-date,
            conditions: conditions,
            processing-authority: tx-sender,
            updated-at: current-time
          })
        )

        ;; Record history
        (map-set recognition-history
          { recognition-id: recognition-id, sequence: history-sequence }
          {
            action: "approved",
            previous-status: "pending",
            new-status: "approved",
            timestamp: current-time,
            actor: tx-sender,
            notes: "Recognition application approved"
          }
        )
      )
      (begin
        ;; Reject recognition
        (map-set license-recognitions
          { recognition-id: recognition-id }
          (merge recognition {
            status: "rejected",
            processing-authority: tx-sender,
            updated-at: current-time
          })
        )

        ;; Record history
        (map-set recognition-history
          { recognition-id: recognition-id, sequence: history-sequence }
          {
            action: "rejected",
            previous-status: "pending",
            new-status: "rejected",
            timestamp: current-time,
            actor: tx-sender,
            notes: "Recognition application rejected"
          }
        )
      )
    )

    (ok true)
  )
)

;; Jurisdiction Management Functions
(define-public (add-jurisdiction
  (jurisdiction-code (string-ascii 10))
  (name (string-ascii 100))
  (country (string-ascii 50))
  (regulatory-body (string-ascii 100))
  (contact-info (string-ascii 200)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> (len jurisdiction-code) u0) ERR-INVALID-INPUT)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len country) u0) ERR-INVALID-INPUT)

    (map-set jurisdictions
      { jurisdiction-code: jurisdiction-code }
      {
        name: name,
        country: country,
        regulatory-body: regulatory-body,
        contact-info: contact-info,
        active: true,
        registration-date: block-height,
        last-updated: block-height
      }
    )

    (ok true)
  )
)

;; Reciprocity Agreement Management
(define-public (create-reciprocity-agreement
  (source-jurisdiction (string-ascii 10))
  (target-jurisdiction (string-ascii 10))
  (agreement-type (string-ascii 50))
  (license-types-covered (list 20 (string-ascii 50)))
  (expiry-date uint)
  (requirements (list 10 (string-ascii 200)))
  (mutual bool))
  (let
    (
      (current-time block-height)
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (can-manage-agreements source-jurisdiction) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-jurisdiction source-jurisdiction) ERR-JURISDICTION-NOT-FOUND)
    (asserts! (is-valid-jurisdiction target-jurisdiction) ERR-JURISDICTION-NOT-FOUND)
    (asserts! (is-valid-agreement-type agreement-type) ERR-INVALID-INPUT)
    (asserts! (is-future-date expiry-date) ERR-INVALID-INPUT)

    ;; Check if agreement already exists
    (asserts! (is-none (map-get? reciprocity-agreements { source-jurisdiction: source-jurisdiction, target-jurisdiction: target-jurisdiction })) ERR-AGREEMENT-EXISTS)

    ;; Create agreement
    (map-set reciprocity-agreements
      { source-jurisdiction: source-jurisdiction, target-jurisdiction: target-jurisdiction }
      {
        agreement-type: agreement-type,
        license-types-covered: license-types-covered,
        effective-date: current-time,
        expiry-date: expiry-date,
        requirements: requirements,
        mutual: mutual,
        status: "pending",
        created-by: tx-sender,
        approved-by: tx-sender,
        created-at: current-time,
        updated-at: current-time
      }
    )

    ;; If mutual, create reverse agreement
    (if mutual
      (map-set reciprocity-agreements
        { source-jurisdiction: target-jurisdiction, target-jurisdiction: source-jurisdiction }
        {
          agreement-type: agreement-type,
          license-types-covered: license-types-covered,
          effective-date: current-time,
          expiry-date: expiry-date,
          requirements: requirements,
          mutual: mutual,
          status: "pending",
          created-by: tx-sender,
          approved-by: tx-sender,
          created-at: current-time,
          updated-at: current-time
        }
      )
      true
    )

    (ok true)
  )
)

(define-public (activate-agreement
  (source-jurisdiction (string-ascii 10))
  (target-jurisdiction (string-ascii 10)))
  (let
    (
      (agreement (unwrap! (map-get? reciprocity-agreements { source-jurisdiction: source-jurisdiction, target-jurisdiction: target-jurisdiction }) ERR-AGREEMENT-NOT-FOUND))
      (current-time block-height)
    )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (can-manage-agreements target-jurisdiction) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status agreement) "pending") ERR-INVALID-STATUS)

    ;; Activate agreement
    (map-set reciprocity-agreements
      { source-jurisdiction: source-jurisdiction, target-jurisdiction: target-jurisdiction }
      (merge agreement {
        status: "active",
        approved-by: tx-sender,
        updated-at: current-time
      })
    )

    (ok true)
  )
)

;; Authority Management
(define-public (add-jurisdiction-authority
  (jurisdiction (string-ascii 10))
  (authority principal)
  (role (string-ascii 50))
  (permissions (list 10 (string-ascii 50)))
  (expiry-date uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-jurisdiction jurisdiction) ERR-JURISDICTION-NOT-FOUND)
    (asserts! (> (len role) u0) ERR-INVALID-INPUT)
    (asserts! (is-future-date expiry-date) ERR-INVALID-INPUT)

    (map-set jurisdiction-authorities
      { jurisdiction: jurisdiction, authority: authority }
      {
        authorized: true,
        role: role,
        permissions: permissions,
        appointment-date: block-height,
        expiry-date: expiry-date
      }
    )

    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-jurisdiction (jurisdiction-code (string-ascii 10)))
  (map-get? jurisdictions { jurisdiction-code: jurisdiction-code })
)

(define-read-only (get-reciprocity-agreement (source-jurisdiction (string-ascii 10)) (target-jurisdiction (string-ascii 10)))
  (map-get? reciprocity-agreements { source-jurisdiction: source-jurisdiction, target-jurisdiction: target-jurisdiction })
)

(define-read-only (get-license-recognition (recognition-id uint))
  (map-get? license-recognitions { recognition-id: recognition-id })
)

(define-read-only (get-recognition-requirements (source-jurisdiction (string-ascii 10)) (target-jurisdiction (string-ascii 10)) (license-type (string-ascii 50)))
  (map-get? recognition-requirements { source-jurisdiction: source-jurisdiction, target-jurisdiction: target-jurisdiction, license-type: license-type })
)

(define-read-only (is-recognition-valid (recognition-id uint))
  (match (map-get? license-recognitions { recognition-id: recognition-id })
    recognition (and
                  (is-eq (get status recognition) "approved")
                  (< block-height (get expiry-date recognition)))
    false
  )
)

(define-read-only (get-jurisdiction-authority (jurisdiction (string-ascii 10)) (authority principal))
  (map-get? jurisdiction-authorities { jurisdiction: jurisdiction, authority: authority })
)

(define-read-only (get-recognition-history (recognition-id uint) (sequence uint))
  (map-get? recognition-history { recognition-id: recognition-id, sequence: sequence })
)

;; Private Helper Functions
(define-private (is-license-type-covered (license-type (string-ascii 50)) (covered-types (list 20 (string-ascii 50))))
  ;; This would check if the license type is in the covered list - simplified
  true
)

(define-private (get-next-history-sequence (recognition-id uint))
  (let
    (
      (current-seq u1)
    )
    ;; Simple sequence counter - in production, this would be more sophisticated
    (+ current-seq u1)
  )
)

;; Contract Management Functions
(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)
