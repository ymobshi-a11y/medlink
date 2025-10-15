;; title: consultation-manager
;; version: 1.0.0
;; summary: Consultation Manager Contract for MedLink - Handles telemedicine consultations
;; description: This contract manages consultation bookings, escrow payments, session tracking,
;;              and quality ratings for the MedLink telemedicine platform.

;; Constants
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_CONSULTATION_NOT_FOUND (err u201))
(define-constant ERR_INVALID_AMOUNT (err u202))
(define-constant ERR_DOCTOR_NOT_AVAILABLE (err u203))
(define-constant ERR_INVALID_TIME (err u204))
(define-constant ERR_ALREADY_STARTED (err u205))
(define-constant ERR_NOT_STARTED (err u206))
(define-constant ERR_ALREADY_COMPLETED (err u207))
(define-constant ERR_PAYMENT_FAILED (err u208))
(define-constant ERR_INVALID_RATING (err u209))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant PLATFORM_FEE_PERCENTAGE u5) ;; 5% platform fee
(define-constant MIN_CONSULTATION_FEE u1000000) ;; 10 STX minimum
(define-constant CONSULTATION_TIMEOUT u144) ;; 6 hours timeout

;; Consultation Status
(define-constant STATUS_BOOKED "booked")
(define-constant STATUS_CONFIRMED "confirmed")
(define-constant STATUS_STARTED "started")
(define-constant STATUS_COMPLETED "completed")
(define-constant STATUS_CANCELLED "cancelled")
(define-constant STATUS_TIMEOUT "timeout")

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var next-consultation-id uint u1)
(define-data-var total-consultations uint u0)
(define-data-var total-revenue uint u0)
(define-data-var platform-fee-balance uint u0)
(define-data-var system-active bool true)

;; Data Maps

;; Main consultations registry
(define-map consultations 
  { consultation-id: uint }
  {
    patient: principal,
    doctor: principal,
    appointment-time: uint,
    consultation-fee: uint,
    platform-fee: uint,
    status: (string-ascii 20),
    booking-date: uint,
    start-time: (optional uint),
    end-time: (optional uint),
    duration: uint,
    patient-rating: (optional uint),
    doctor-rating: (optional uint),
    consultation-notes: (optional (string-ascii 500)),
    prescription: (optional (string-ascii 300))
  }
)

;; Escrow payments for consultations
(define-map consultation-escrow 
  { consultation-id: uint }
  {
    patient: principal,
    doctor: principal,
    total-amount: uint,
    doctor-amount: uint,
    platform-fee: uint,
    held-at: uint,
    released: bool,
    release-date: (optional uint)
  }
)

;; Patient consultation history
(define-map patient-history 
  { patient: principal }
  {
    total-consultations: uint,
    total-spent: uint,
    average-rating-given: uint,
    last-consultation: (optional uint)
  }
)

;; Doctor consultation statistics
(define-map doctor-consultation-stats 
  { doctor: principal }
  {
    total-consultations: uint,
    total-earnings: uint,
    average-rating: uint,
    total-ratings: uint,
    completion-rate: uint
  }
)

;; Daily consultation slots for doctors
(define-map doctor-daily-slots 
  { doctor: principal, date: uint }
  {
    total-slots: uint,
    booked-slots: uint,
    completed-consultations: uint,
    earnings: uint
  }
)

;; Public Functions

;; Book a consultation with a doctor
(define-public (book-consultation (doctor principal) 
                                  (appointment-time uint) 
                                  (consultation-fee uint))
  (let (
    (patient tx-sender)
    (consultation-id (var-get next-consultation-id))
    (platform-fee (/ (* consultation-fee PLATFORM_FEE_PERCENTAGE) u100))
    (doctor-amount (- consultation-fee platform-fee))
    (total-amount consultation-fee)
  )
    ;; Check system is active
    (asserts! (var-get system-active) ERR_NOT_AUTHORIZED)
    
    ;; Validate consultation fee
    (asserts! (>= consultation-fee MIN_CONSULTATION_FEE) ERR_INVALID_AMOUNT)
    
    ;; Validate appointment time (must be in future)
    (asserts! (> appointment-time stacks-block-height) ERR_INVALID_TIME)
    
    ;; Create consultation record
    (map-set consultations
      { consultation-id: consultation-id }
      {
        patient: patient,
        doctor: doctor,
        appointment-time: appointment-time,
        consultation-fee: consultation-fee,
        platform-fee: platform-fee,
        status: STATUS_BOOKED,
        booking-date: stacks-block-height,
        start-time: none,
        end-time: none,
        duration: u0,
        patient-rating: none,
        doctor-rating: none,
        consultation-notes: none,
        prescription: none
      }
    )
    
    ;; Set up escrow
    (map-set consultation-escrow
      { consultation-id: consultation-id }
      {
        patient: patient,
        doctor: doctor,
        total-amount: total-amount,
        doctor-amount: doctor-amount,
        platform-fee: platform-fee,
        held-at: stacks-block-height,
        released: false,
        release-date: none
      }
    )
    
    ;; Update patient history
    (update-patient-history patient total-amount)
    
    ;; Update counters
    (var-set next-consultation-id (+ consultation-id u1))
    (var-set total-consultations (+ (var-get total-consultations) u1))
    
    (ok consultation-id)
  )
)

;; Confirm consultation (doctor accepts)
(define-public (confirm-consultation (consultation-id uint))
  (let (
    (consultation-data (unwrap! (map-get? consultations { consultation-id: consultation-id }) ERR_CONSULTATION_NOT_FOUND))
  )
    ;; Check caller is the assigned doctor
    (asserts! (is-eq tx-sender (get doctor consultation-data)) ERR_NOT_AUTHORIZED)
    
    ;; Check consultation is in booked status
    (asserts! (is-eq (get status consultation-data) STATUS_BOOKED) ERR_ALREADY_STARTED)
    
    ;; Update consultation status
    (map-set consultations
      { consultation-id: consultation-id }
      (merge consultation-data { status: STATUS_CONFIRMED })
    )
    
    (ok true)
  )
)

;; Start consultation (doctor initiates)
(define-public (start-consultation (consultation-id uint))
  (let (
    (consultation-data (unwrap! (map-get? consultations { consultation-id: consultation-id }) ERR_CONSULTATION_NOT_FOUND))
  )
    ;; Check caller is the assigned doctor
    (asserts! (is-eq tx-sender (get doctor consultation-data)) ERR_NOT_AUTHORIZED)
    
    ;; Check consultation is confirmed
    (asserts! (is-eq (get status consultation-data) STATUS_CONFIRMED) ERR_NOT_STARTED)
    
    ;; Check appointment time has arrived (within reasonable window)
    (asserts! (>= stacks-block-height (- (get appointment-time consultation-data) u12)) ERR_INVALID_TIME)
    
    ;; Update consultation status and start time
    (map-set consultations
      { consultation-id: consultation-id }
      (merge consultation-data
             {
               status: STATUS_STARTED,
               start-time: (some stacks-block-height)
             })
    )
    
    (ok stacks-block-height)
  )
)

;; Complete consultation
(define-public (complete-consultation (consultation-id uint) 
                                      (consultation-notes (string-ascii 500))
                                      (prescription (optional (string-ascii 300))))
  (let (
    (consultation-data (unwrap! (map-get? consultations { consultation-id: consultation-id }) ERR_CONSULTATION_NOT_FOUND))
    (start-time (unwrap! (get start-time consultation-data) ERR_NOT_STARTED))
    (duration (- stacks-block-height start-time))
  )
    ;; Check caller is the assigned doctor
    (asserts! (is-eq tx-sender (get doctor consultation-data)) ERR_NOT_AUTHORIZED)
    
    ;; Check consultation is started
    (asserts! (is-eq (get status consultation-data) STATUS_STARTED) ERR_NOT_STARTED)
    
    ;; Update consultation status and completion details
    (map-set consultations
      { consultation-id: consultation-id }
      (merge consultation-data
             {
               status: STATUS_COMPLETED,
               end-time: (some stacks-block-height),
               duration: duration,
               consultation-notes: (some consultation-notes),
               prescription: prescription
             })
    )
    
    ;; Process payment
    (try! (process-escrow-payment consultation-id))
    
    ;; Update doctor statistics
    (update-doctor-stats (get doctor consultation-data) (get consultation-fee consultation-data))
    
    (ok duration)
  )
)

;; Cancel consultation
(define-public (cancel-consultation (consultation-id uint))
  (let (
    (consultation-data (unwrap! (map-get? consultations { consultation-id: consultation-id }) ERR_CONSULTATION_NOT_FOUND))
  )
    ;; Check caller is either patient or doctor
    (asserts! (or (is-eq tx-sender (get patient consultation-data))
                  (is-eq tx-sender (get doctor consultation-data))) ERR_NOT_AUTHORIZED)
    
    ;; Check consultation hasn't started
    (asserts! (or (is-eq (get status consultation-data) STATUS_BOOKED)
                  (is-eq (get status consultation-data) STATUS_CONFIRMED)) ERR_ALREADY_STARTED)
    
    ;; Update consultation status
    (map-set consultations
      { consultation-id: consultation-id }
      (merge consultation-data { status: STATUS_CANCELLED })
    )
    
    ;; Release escrow back to patient (in real implementation)
    (map-set consultation-escrow
      { consultation-id: consultation-id }
      (merge (unwrap-panic (map-get? consultation-escrow { consultation-id: consultation-id }))
             {
               released: true,
               release-date: (some stacks-block-height)
             })
    )
    
    (ok true)
  )
)

;; Rate consultation (patient rates doctor)
(define-public (rate-consultation (consultation-id uint) (rating uint))
  (let (
    (consultation-data (unwrap! (map-get? consultations { consultation-id: consultation-id }) ERR_CONSULTATION_NOT_FOUND))
  )
    ;; Check caller is the patient
    (asserts! (is-eq tx-sender (get patient consultation-data)) ERR_NOT_AUTHORIZED)
    
    ;; Check consultation is completed
    (asserts! (is-eq (get status consultation-data) STATUS_COMPLETED) ERR_NOT_STARTED)
    
    ;; Validate rating (1-5 scale)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_RATING)
    
    ;; Update consultation with patient rating
    (map-set consultations
      { consultation-id: consultation-id }
      (merge consultation-data { patient-rating: (some rating) })
    )
    
    (ok rating)
  )
)

;; Read-only Functions

;; Get consultation information
(define-read-only (get-consultation-info (consultation-id uint))
  (map-get? consultations { consultation-id: consultation-id })
)

;; Get consultation escrow information
(define-read-only (get-escrow-info (consultation-id uint))
  (map-get? consultation-escrow { consultation-id: consultation-id })
)

;; Get patient consultation history
(define-read-only (get-patient-history (patient principal))
  (default-to
    { total-consultations: u0, total-spent: u0, average-rating-given: u0, last-consultation: none }
    (map-get? patient-history { patient: patient })
  )
)

;; Get doctor consultation statistics
(define-read-only (get-doctor-stats (doctor principal))
  (default-to
    { total-consultations: u0, total-earnings: u0, average-rating: u0, total-ratings: u0, completion-rate: u0 }
    (map-get? doctor-consultation-stats { doctor: doctor })
  )
)

;; Get system summary
(define-read-only (get-system-summary)
  {
    total-consultations: (var-get total-consultations),
    total-revenue: (var-get total-revenue),
    platform-fee-balance: (var-get platform-fee-balance),
    system-active: (var-get system-active),
    next-consultation-id: (var-get next-consultation-id)
  }
)

;; Get doctor's daily consultation slots
(define-read-only (get-doctor-daily-slots (doctor principal) (date uint))
  (default-to
    { total-slots: u0, booked-slots: u0, completed-consultations: u0, earnings: u0 }
    (map-get? doctor-daily-slots { doctor: doctor, date: date })
  )
)

;; Private Functions

;; Process escrow payment after consultation completion
(define-private (process-escrow-payment (consultation-id uint))
  (let (
    (escrow-data (unwrap! (map-get? consultation-escrow { consultation-id: consultation-id }) ERR_PAYMENT_FAILED))
    (doctor-amount (get doctor-amount escrow-data))
    (platform-fee (get platform-fee escrow-data))
  )
    ;; Mark escrow as released
    (map-set consultation-escrow
      { consultation-id: consultation-id }
      (merge escrow-data
             {
               released: true,
               release-date: (some stacks-block-height)
             })
    )
    
    ;; Update platform totals
    (var-set total-revenue (+ (var-get total-revenue) doctor-amount))
    (var-set platform-fee-balance (+ (var-get platform-fee-balance) platform-fee))
    
    (ok true)
  )
)

;; Update patient consultation history
(define-private (update-patient-history (patient principal) (amount uint))
  (let (
    (current-history (default-to
      { total-consultations: u0, total-spent: u0, average-rating-given: u0, last-consultation: none }
      (map-get? patient-history { patient: patient })
    ))
  )
    (map-set patient-history
      { patient: patient }
      {
        total-consultations: (+ (get total-consultations current-history) u1),
        total-spent: (+ (get total-spent current-history) amount),
        average-rating-given: (get average-rating-given current-history),
        last-consultation: (some stacks-block-height)
      }
    )
  )
)

;; Update doctor consultation statistics
(define-private (update-doctor-stats (doctor principal) (earnings uint))
  (let (
    (current-stats (default-to
      { total-consultations: u0, total-earnings: u0, average-rating: u0, total-ratings: u0, completion-rate: u0 }
      (map-get? doctor-consultation-stats { doctor: doctor })
    ))
    (new-total (+ (get total-consultations current-stats) u1))
  )
    (map-set doctor-consultation-stats
      { doctor: doctor }
      {
        total-consultations: new-total,
        total-earnings: (+ (get total-earnings current-stats) earnings),
        average-rating: (get average-rating current-stats),
        total-ratings: (get total-ratings current-stats),
        completion-rate: (/ (* new-total u100) new-total) ;; Simplified calculation
      }
    )
  )
)
