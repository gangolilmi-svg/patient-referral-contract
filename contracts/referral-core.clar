;; Patient Referral Contract - Core Referral System
;; This contract handles patient referrals, transfers, and medical coordination
;; between verified hospitals in the network.

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u201))
(define-constant ERR-REFERRAL-NOT-FOUND (err u202))
(define-constant ERR-INVALID-HOSPITAL (err u203))
(define-constant ERR-REFERRAL-ALREADY-EXISTS (err u204))
(define-constant ERR-INVALID-STATUS (err u205))
(define-constant ERR-INSUFFICIENT-CAPACITY (err u206))
(define-constant ERR-INVALID-URGENCY (err u207))
(define-constant ERR-TRANSFER-EXPIRED (err u208))
(define-constant ERR-ALREADY-APPROVED (err u209))
(define-constant ERR-MISSING-SPECIALIST (err u210))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-REFERRAL-NOTES u256)
(define-constant EMERGENCY-EXPIRY u72) ;; 72 blocks (~12 hours) for emergency
(define-constant STANDARD-EXPIRY u1440) ;; 1440 blocks (~10 days) for standard
(define-constant MAX-PATIENT-ID-LENGTH u32)

;; Referral status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-APPROVED u1)
(define-constant STATUS-REJECTED u2)
(define-constant STATUS-TRANSFERRED u3)
(define-constant STATUS-CANCELLED u4)
(define-constant STATUS-EXPIRED u5)

;; Medical urgency levels
(define-constant URGENCY-ROUTINE u1)
(define-constant URGENCY-URGENT u2)
(define-constant URGENCY-EMERGENCY u3)
(define-constant URGENCY-CRITICAL u4)

;; Transfer types
(define-constant TRANSFER-CONSULTATION u1)
(define-constant TRANSFER-TREATMENT u2)
(define-constant TRANSFER-SURGERY u3)
(define-constant TRANSFER-EMERGENCY u4)

;; Data variables
(define-data-var total-referrals uint u0)
(define-data-var total-transfers uint u0)
(define-data-var system-paused bool false)
(define-data-var emergency-mode bool false)

;; Main referral tracking structure
(define-map referrals
  uint ;; referral-id
  {
    patient-id: (string-ascii 32),
    referring-hospital: principal,
    receiving-hospital: principal,
    assigned-specialist: uint,
    medical-specialty: uint,
    urgency-level: uint,
    transfer-type: uint,
    status: uint,
    creation-block: uint,
    approval-block: uint,
    transfer-block: uint,
    expiry-block: uint,
    estimated-cost: uint,
    notes: (string-ascii 256)
  }
)

;; Patient medical information (encrypted identifiers only)
(define-map patient-records
  (string-ascii 32) ;; patient-id
  {
    medical-record-hash: (buff 32),
    consent-given: bool,
    emergency-contact: (string-ascii 64),
    insurance-verified: bool,
    last-referral: uint,
    total-referrals: uint
  }
)

;; Referral approvals and rejections
(define-map referral-decisions
  uint ;; referral-id
  {
    decision-maker: principal,
    specialist-assigned: uint,
    decision-notes: (string-ascii 256),
    decision-block: uint,
    estimated-treatment-duration: uint
  }
)

;; Transfer completion tracking
(define-map transfer-records
  uint ;; referral-id
  {
    transfer-completed: bool,
    actual-cost: uint,
    treatment-outcome: uint,
    discharge-block: uint,
    follow-up-required: bool,
    complications: bool
  }
)

;; Emergency referral handling
(define-map emergency-overrides
  uint ;; referral-id
  {
    override-authority: principal,
    emergency-reason: (string-ascii 128),
    override-block: uint,
    critical-care-needed: bool
  }
)

;; Referral statistics and metrics
(define-map hospital-referral-stats
  principal
  {
    referrals-sent: uint,
    referrals-received: uint,
    successful-transfers: uint,
    average-response-time: uint,
    last-activity: uint
  }
)

;; Private helper functions

;; Check if hospital is verified (would call hospital-registry in real implementation)
(define-private (is-hospital-verified (hospital principal))
  ;; Simplified check - in real implementation would call hospital-registry contract
  (is-some (map-get? hospital-referral-stats hospital))
)

;; Calculate expiry block based on urgency
(define-private (calculate-expiry-block (urgency uint))
  (if (>= urgency URGENCY-EMERGENCY)
    (+ stacks-block-height EMERGENCY-EXPIRY)
    (+ stacks-block-height STANDARD-EXPIRY)
  )
)

;; Validate patient ID format
(define-private (is-valid-patient-id (patient-id (string-ascii 32)))
  (and 
    (> (len patient-id) u0)
    (<= (len patient-id) MAX-PATIENT-ID-LENGTH)
  )
)

;; Check if referral is still valid (not expired)
(define-private (is-referral-valid (referral-data {patient-id: (string-ascii 32), referring-hospital: principal, receiving-hospital: principal, assigned-specialist: uint, medical-specialty: uint, urgency-level: uint, transfer-type: uint, status: uint, creation-block: uint, approval-block: uint, transfer-block: uint, expiry-block: uint, estimated-cost: uint, notes: (string-ascii 256)}))
  (< stacks-block-height (get expiry-block referral-data))
)

;; Update hospital statistics
(define-private (update-hospital-stats (hospital principal) (stat-type uint))
  (let (
    (current-stats (default-to 
      { referrals-sent: u0, referrals-received: u0, successful-transfers: u0, average-response-time: u0, last-activity: u0 }
      (map-get? hospital-referral-stats hospital)
    ))
  )
    (map-set hospital-referral-stats hospital
      (if (is-eq stat-type u1) ;; referral sent
        (merge current-stats { referrals-sent: (+ (get referrals-sent current-stats) u1), last-activity: stacks-block-height })
        (if (is-eq stat-type u2) ;; referral received
          (merge current-stats { referrals-received: (+ (get referrals-received current-stats) u1), last-activity: stacks-block-height })
          (merge current-stats { successful-transfers: (+ (get successful-transfers current-stats) u1), last-activity: stacks-block-height })
        )
      )
    )
  )
)

;; Public functions

;; Create a new patient referral
(define-public (create-referral
  (patient-id (string-ascii 32))
  (receiving-hospital principal)
  (medical-specialty uint)
  (urgency-level uint)
  (transfer-type uint)
  (estimated-cost uint)
  (notes (string-ascii 256))
)
  (let (
    (referral-id (+ (var-get total-referrals) u1))
    (referring-hospital tx-sender)
  )
    (asserts! (not (var-get system-paused)) ERR-UNAUTHORIZED)
    (asserts! (is-valid-patient-id patient-id) ERR-UNAUTHORIZED)
    (asserts! (is-hospital-verified referring-hospital) ERR-INVALID-HOSPITAL)
    (asserts! (is-hospital-verified receiving-hospital) ERR-INVALID-HOSPITAL)
    (asserts! (and (>= urgency-level URGENCY-ROUTINE) (<= urgency-level URGENCY-CRITICAL)) ERR-INVALID-URGENCY)
    (asserts! (and (>= transfer-type TRANSFER-CONSULTATION) (<= transfer-type TRANSFER-EMERGENCY)) ERR-UNAUTHORIZED)
    (asserts! (not (is-eq referring-hospital receiving-hospital)) ERR-INVALID-HOSPITAL)
    
    ;; Create referral record
    (map-set referrals referral-id
      {
        patient-id: patient-id,
        referring-hospital: referring-hospital,
        receiving-hospital: receiving-hospital,
        assigned-specialist: u0, ;; Will be assigned during approval
        medical-specialty: medical-specialty,
        urgency-level: urgency-level,
        transfer-type: transfer-type,
        status: STATUS-PENDING,
        creation-block: stacks-block-height,
        approval-block: u0,
        transfer-block: u0,
        expiry-block: (calculate-expiry-block urgency-level),
        estimated-cost: estimated-cost,
        notes: notes
      }
    )
    
    ;; Update patient record
    (let (
      (current-patient (default-to 
        { medical-record-hash: 0x00, consent-given: true, emergency-contact: "", insurance-verified: false, last-referral: u0, total-referrals: u0 }
        (map-get? patient-records patient-id)
      ))
    )
      (map-set patient-records patient-id
        (merge current-patient 
          {
            last-referral: referral-id,
            total-referrals: (+ (get total-referrals current-patient) u1)
          }
        )
      )
    )
    
    ;; Update hospital statistics
    (update-hospital-stats referring-hospital u1) ;; sent referral
    (update-hospital-stats receiving-hospital u2) ;; received referral
    
    (var-set total-referrals referral-id)
    (ok referral-id)
  )
)

;; Approve referral (receiving hospital)
(define-public (approve-referral 
  (referral-id uint)
  (specialist-id uint)
  (decision-notes (string-ascii 256))
  (treatment-duration uint)
)
  (let (
    (referral-data (unwrap! (map-get? referrals referral-id) ERR-REFERRAL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get receiving-hospital referral-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status referral-data) STATUS-PENDING) ERR-ALREADY-APPROVED)
    (asserts! (is-referral-valid referral-data) ERR-TRANSFER-EXPIRED)
    (asserts! (> specialist-id u0) ERR-MISSING-SPECIALIST)
    
    ;; Update referral status
    (map-set referrals referral-id
      (merge referral-data
        {
          status: STATUS-APPROVED,
          assigned-specialist: specialist-id,
          approval-block: stacks-block-height
        }
      )
    )
    
    ;; Record approval decision
    (map-set referral-decisions referral-id
      {
        decision-maker: tx-sender,
        specialist-assigned: specialist-id,
        decision-notes: decision-notes,
        decision-block: stacks-block-height,
        estimated-treatment-duration: treatment-duration
      }
    )
    
    (ok true)
  )
)

;; Reject referral (receiving hospital)
(define-public (reject-referral 
  (referral-id uint)
  (rejection-reason (string-ascii 256))
)
  (let (
    (referral-data (unwrap! (map-get? referrals referral-id) ERR-REFERRAL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get receiving-hospital referral-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status referral-data) STATUS-PENDING) ERR-INVALID-STATUS)
    
    ;; Update referral status
    (map-set referrals referral-id
      (merge referral-data { status: STATUS-REJECTED })
    )
    
    ;; Record rejection decision
    (map-set referral-decisions referral-id
      {
        decision-maker: tx-sender,
        specialist-assigned: u0,
        decision-notes: rejection-reason,
        decision-block: stacks-block-height,
        estimated-treatment-duration: u0
      }
    )
    
    (ok true)
  )
)

;; Complete patient transfer
(define-public (complete-transfer
  (referral-id uint)
  (actual-cost uint)
  (treatment-outcome uint)
  (follow-up-required bool)
  (complications bool)
)
  (let (
    (referral-data (unwrap! (map-get? referrals referral-id) ERR-REFERRAL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get receiving-hospital referral-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status referral-data) STATUS-APPROVED) ERR-INVALID-STATUS)
    
    ;; Update referral status
    (map-set referrals referral-id
      (merge referral-data 
        {
          status: STATUS-TRANSFERRED,
          transfer-block: stacks-block-height
        }
      )
    )
    
    ;; Record transfer completion
    (map-set transfer-records referral-id
      {
        transfer-completed: true,
        actual-cost: actual-cost,
        treatment-outcome: treatment-outcome,
        discharge-block: stacks-block-height,
        follow-up-required: follow-up-required,
        complications: complications
      }
    )
    
    ;; Update hospital statistics
    (update-hospital-stats (get receiving-hospital referral-data) u3) ;; successful transfer
    
    (var-set total-transfers (+ (var-get total-transfers) u1))
    (ok true)
  )
)

;; Emergency override (admin only)
(define-public (emergency-override
  (referral-id uint)
  (emergency-reason (string-ascii 128))
  (critical-care bool)
)
  (let (
    (referral-data (unwrap! (map-get? referrals referral-id) ERR-REFERRAL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    
    ;; Force approve for emergency
    (map-set referrals referral-id
      (merge referral-data
        {
          status: STATUS-APPROVED,
          urgency-level: URGENCY-CRITICAL,
          approval-block: stacks-block-height
        }
      )
    )
    
    ;; Record emergency override
    (map-set emergency-overrides referral-id
      {
        override-authority: tx-sender,
        emergency-reason: emergency-reason,
        override-block: stacks-block-height,
        critical-care-needed: critical-care
      }
    )
    
    (ok true)
  )
)

;; Cancel referral (referring hospital)
(define-public (cancel-referral (referral-id uint))
  (let (
    (referral-data (unwrap! (map-get? referrals referral-id) ERR-REFERRAL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get referring-hospital referral-data)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status referral-data) STATUS-PENDING) ERR-INVALID-STATUS)
    
    (map-set referrals referral-id
      (merge referral-data { status: STATUS-CANCELLED })
    )
    (ok true)
  )
)

;; Read-only functions

;; Get referral information
(define-read-only (get-referral-info (referral-id uint))
  (map-get? referrals referral-id)
)

;; Get patient referral history
(define-read-only (get-patient-info (patient-id (string-ascii 32)))
  (map-get? patient-records patient-id)
)

;; Get referral decision details
(define-read-only (get-referral-decision (referral-id uint))
  (map-get? referral-decisions referral-id)
)

;; Get transfer record
(define-read-only (get-transfer-record (referral-id uint))
  (map-get? transfer-records referral-id)
)

;; Get emergency override details
(define-read-only (get-emergency-override (referral-id uint))
  (map-get? emergency-overrides referral-id)
)

;; Get hospital referral statistics
(define-read-only (get-hospital-stats (hospital principal))
  (map-get? hospital-referral-stats hospital)
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-referrals: (var-get total-referrals),
    total-transfers: (var-get total-transfers),
    system-paused: (var-get system-paused),
    emergency-mode: (var-get emergency-mode)
  }
)

;; Check referral status
(define-read-only (get-referral-status (referral-id uint))
  (match (map-get? referrals referral-id)
    referral-data (ok (get status referral-data))
    ERR-REFERRAL-NOT-FOUND
  )
)

;; Administrative functions

;; Toggle system pause (admin only)
(define-public (toggle-system-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set system-paused (not (var-get system-paused)))
    (ok (var-get system-paused))
  )
)

;; Toggle emergency mode (admin only)
(define-public (toggle-emergency-mode)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set emergency-mode (not (var-get emergency-mode)))
    (ok (var-get emergency-mode))
  )
)

