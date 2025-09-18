;; Patient Referral Contract - Hospital Registry
;; This contract manages hospital registration, verification, and medical staff tracking
;; for the patient referral system.

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u101))
(define-constant ERR-HOSPITAL-NOT-FOUND (err u102))
(define-constant ERR-HOSPITAL-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-LICENSE (err u104))
(define-constant ERR-SPECIALIST-NOT-FOUND (err u105))
(define-constant ERR-INVALID-CAPACITY (err u106))
(define-constant ERR-HOSPITAL-SUSPENDED (err u107))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u108))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-LICENSE-LENGTH u10)
(define-constant MAX-CAPACITY u9999)
(define-constant SUSPENSION-PERIOD u144) ;; blocks

;; Hospital status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-SUSPENDED u2)
(define-constant STATUS-REVOKED u3)

;; Medical specialty constants
(define-constant SPECIALTY-GENERAL u1)
(define-constant SPECIALTY-CARDIOLOGY u2)
(define-constant SPECIALTY-NEUROLOGY u3)
(define-constant SPECIALTY-ORTHOPEDICS u4)
(define-constant SPECIALTY-EMERGENCY u5)
(define-constant SPECIALTY-PEDIATRICS u6)

;; Data variables
(define-data-var total-hospitals uint u0)
(define-data-var total-specialists uint u0)
(define-data-var registry-paused bool false)
(define-data-var last-audit-block uint u0)

;; Hospital information structure
(define-map hospitals
  principal
  {
    hospital-id: (string-ascii 32),
    hospital-name: (string-ascii 64),
    license-number: (string-ascii 32),
    status: uint,
    total-capacity: uint,
    available-capacity: uint,
    registration-block: uint,
    last-update-block: uint,
    suspension-end-block: uint,
    verified-by: principal
  }
)

;; Medical specialists information
(define-map specialists
  { hospital: principal, specialist-id: uint }
  {
    specialist-name: (string-ascii 64),
    medical-license: (string-ascii 32),
    specialty: uint,
    years-experience: uint,
    active: bool,
    registration-block: uint
  }
)

;; Hospital license verification
(define-map license-registry
  (string-ascii 32)
  {
    hospital: principal,
    issue-date: uint,
    expiry-block: uint,
    verified: bool
  }
)

;; Emergency contacts for hospitals
(define-map emergency-contacts
  principal
  {
    primary-contact: (string-ascii 64),
    emergency-phone: (string-ascii 20),
    admin-contact: (string-ascii 64),
    last-updated: uint
  }
)

;; Hospital activity tracking
(define-map hospital-activity
  principal
  {
    referrals-sent: uint,
    referrals-received: uint,
    total-transfers: uint,
    last-activity: uint,
    rating-score: uint
  }
)

;; Administrative authorizations
(define-map admin-permissions
  principal
  bool
)

;; Initialize contract owner as admin
(map-set admin-permissions CONTRACT-OWNER true)

;; Private helper functions

;; Check if user has admin permissions
(define-private (is-admin (user principal))
  (default-to false (map-get? admin-permissions user))
)

;; Check if hospital is active and verified
(define-private (is-hospital-active (hospital principal))
  (match (map-get? hospitals hospital)
    hospital-data (and 
      (is-eq (get status hospital-data) STATUS-ACTIVE)
      (> (get available-capacity hospital-data) u0)
    )
    false
  )
)

;; Validate license format
(define-private (is-valid-license (license (string-ascii 32)))
  (>= (len license) MIN-LICENSE-LENGTH)
)

;; Calculate hospital rating based on activity
(define-private (calculate-rating (referrals-sent uint) (referrals-received uint) (transfers uint))
  (let (
    (base-score u50)
    (activity-bonus (+ referrals-sent referrals-received))
    (transfer-bonus (* transfers u2))
  )
    (+ base-score (if (<= (+ activity-bonus transfer-bonus) u50)
        (+ activity-bonus transfer-bonus)
        u50
      )
    )
  )
)

;; Public functions

;; Register a new hospital
(define-public (register-hospital 
  (hospital-id (string-ascii 32))
  (hospital-name (string-ascii 64))
  (license-number (string-ascii 32))
  (total-capacity uint)
)
  (let (
    (hospital-principal tx-sender)
  )
    (asserts! (not (var-get registry-paused)) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? hospitals hospital-principal)) ERR-HOSPITAL-ALREADY-EXISTS)
    (asserts! (is-valid-license license-number) ERR-INVALID-LICENSE)
    (asserts! (and (> total-capacity u0) (<= total-capacity MAX-CAPACITY)) ERR-INVALID-CAPACITY)
    
    ;; Register hospital with pending status
    (map-set hospitals hospital-principal
      {
        hospital-id: hospital-id,
        hospital-name: hospital-name,
        license-number: license-number,
        status: STATUS-PENDING,
        total-capacity: total-capacity,
        available-capacity: total-capacity,
        registration-block: stacks-block-height,
        last-update-block: stacks-block-height,
        suspension-end-block: u0,
        verified-by: hospital-principal
      }
    )
    
    ;; Register license
    (map-set license-registry license-number
      {
        hospital: hospital-principal,
        issue-date: stacks-block-height,
        expiry-block: (+ stacks-block-height u52560), ;; ~1 year
        verified: false
      }
    )
    
    ;; Initialize activity tracking
    (map-set hospital-activity hospital-principal
      {
        referrals-sent: u0,
        referrals-received: u0,
        total-transfers: u0,
        last-activity: stacks-block-height,
        rating-score: u50
      }
    )
    
    (var-set total-hospitals (+ (var-get total-hospitals) u1))
    (ok true)
  )
)

;; Verify and activate hospital (admin only)
(define-public (verify-hospital (hospital principal))
  (let (
    (hospital-data (unwrap! (map-get? hospitals hospital) ERR-HOSPITAL-NOT-FOUND))
  )
    (asserts! (is-admin tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status hospital-data) STATUS-PENDING) ERR-UNAUTHORIZED)
    
    ;; Update hospital status to active
    (map-set hospitals hospital
      (merge hospital-data 
        {
          status: STATUS-ACTIVE,
          verified-by: tx-sender,
          last-update-block: stacks-block-height
        }
      )
    )
    
    ;; Update license verification
    (match (map-get? license-registry (get license-number hospital-data))
      license-data (map-set license-registry (get license-number hospital-data)
        (merge license-data { verified: true })
      )
      false
    )
    
    (ok true)
  )
)

;; Register medical specialist
(define-public (register-specialist
  (specialist-name (string-ascii 64))
  (medical-license (string-ascii 32))
  (specialty uint)
  (years-experience uint)
)
  (let (
    (hospital-principal tx-sender)
    (specialist-id (+ (var-get total-specialists) u1))
  )
    (asserts! (is-hospital-active hospital-principal) ERR-HOSPITAL-NOT-FOUND)
    (asserts! (is-valid-license medical-license) ERR-INVALID-LICENSE)
    (asserts! (and (>= specialty SPECIALTY-GENERAL) (<= specialty SPECIALTY-PEDIATRICS)) ERR-UNAUTHORIZED)
    
    (map-set specialists { hospital: hospital-principal, specialist-id: specialist-id }
      {
        specialist-name: specialist-name,
        medical-license: medical-license,
        specialty: specialty,
        years-experience: years-experience,
        active: true,
        registration-block: stacks-block-height
      }
    )
    
    (var-set total-specialists specialist-id)
    (ok specialist-id)
  )
)

;; Update hospital capacity
(define-public (update-capacity (new-total uint) (new-available uint))
  (let (
    (hospital-data (unwrap! (map-get? hospitals tx-sender) ERR-HOSPITAL-NOT-FOUND))
  )
    (asserts! (is-hospital-active tx-sender) ERR-HOSPITAL-SUSPENDED)
    (asserts! (<= new-available new-total) ERR-INVALID-CAPACITY)
    (asserts! (<= new-total MAX-CAPACITY) ERR-INVALID-CAPACITY)
    
    (map-set hospitals tx-sender
      (merge hospital-data
        {
          total-capacity: new-total,
          available-capacity: new-available,
          last-update-block: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; Set emergency contact information
(define-public (set-emergency-contact
  (primary-contact (string-ascii 64))
  (emergency-phone (string-ascii 20))
  (admin-contact (string-ascii 64))
)
  (begin
    (asserts! (is-hospital-active tx-sender) ERR-HOSPITAL-NOT-FOUND)
    
    (map-set emergency-contacts tx-sender
      {
        primary-contact: primary-contact,
        emergency-phone: emergency-phone,
        admin-contact: admin-contact,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Update hospital activity metrics (called by referral system)
(define-public (update-activity (hospital principal) (activity-type uint))
  (let (
    (current-activity (default-to 
      { referrals-sent: u0, referrals-received: u0, total-transfers: u0, last-activity: u0, rating-score: u50 }
      (map-get? hospital-activity hospital)
    ))
  )
    (asserts! (is-hospital-active hospital) ERR-HOSPITAL-NOT-FOUND)
    
    ;; Activity type: 1=sent, 2=received, 3=transfer
    (let (
      (updated-activity 
        (if (is-eq activity-type u1)
          (merge current-activity { referrals-sent: (+ (get referrals-sent current-activity) u1) })
          (if (is-eq activity-type u2)
            (merge current-activity { referrals-received: (+ (get referrals-received current-activity) u1) })
            (merge current-activity { total-transfers: (+ (get total-transfers current-activity) u1) })
          )
        )
      )
    )
      (map-set hospital-activity hospital
        (merge updated-activity
          {
            last-activity: stacks-block-height,
            rating-score: (calculate-rating 
              (get referrals-sent updated-activity)
              (get referrals-received updated-activity)
              (get total-transfers updated-activity)
            )
          }
        )
      )
      (ok true)
    )
  )
)

;; Suspend hospital (admin only)
(define-public (suspend-hospital (hospital principal) (duration uint))
  (let (
    (hospital-data (unwrap! (map-get? hospitals hospital) ERR-HOSPITAL-NOT-FOUND))
  )
    (asserts! (is-admin tx-sender) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status hospital-data) STATUS-ACTIVE) ERR-UNAUTHORIZED)
    
    (map-set hospitals hospital
      (merge hospital-data
        {
          status: STATUS-SUSPENDED,
          suspension-end-block: (+ stacks-block-height duration),
          last-update-block: stacks-block-height
        }
      )
    )
    (ok true)
  )
)

;; Read-only functions

;; Get hospital information
(define-read-only (get-hospital-info (hospital principal))
  (map-get? hospitals hospital)
)

;; Get specialist information
(define-read-only (get-specialist-info (hospital principal) (specialist-id uint))
  (map-get? specialists { hospital: hospital, specialist-id: specialist-id })
)

;; Get hospital activity metrics
(define-read-only (get-hospital-activity (hospital principal))
  (map-get? hospital-activity hospital)
)

;; Get emergency contact information
(define-read-only (get-emergency-contacts (hospital principal))
  (map-get? emergency-contacts hospital)
)

;; Check if hospital is verified and active
(define-read-only (is-hospital-verified (hospital principal))
  (match (map-get? hospitals hospital)
    hospital-data (is-eq (get status hospital-data) STATUS-ACTIVE)
    false
  )
)

;; Get license information
(define-read-only (get-license-info (license (string-ascii 32)))
  (map-get? license-registry license)
)

;; Get registry statistics
(define-read-only (get-registry-stats)
  {
    total-hospitals: (var-get total-hospitals),
    total-specialists: (var-get total-specialists),
    registry-paused: (var-get registry-paused),
    last-audit-block: (var-get last-audit-block)
  }
)

;; Administrative functions

;; Grant admin permissions
(define-public (grant-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-UNAUTHORIZED)
    (map-set admin-permissions new-admin true)
    (ok true)
  )
)

;; Toggle registry pause state
(define-public (toggle-registry-pause)
  (begin
    (asserts! (is-admin tx-sender) ERR-UNAUTHORIZED)
    (var-set registry-paused (not (var-get registry-paused)))
    (ok (var-get registry-paused))
  )
)

