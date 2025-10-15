;; title: doctor-registry
;; version: 1.0.0
;; summary: Doctor Registry Contract for MedLink - Manages healthcare provider registration
;; description: This contract handles doctor registration, verification, specialization tracking,
;;              and consultation rate management for the MedLink telemedicine platform.

;; Constants
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_ALREADY_REGISTERED (err u101))
(define-constant ERR_DOCTOR_NOT_FOUND (err u102))
(define-constant ERR_INVALID_SPECIALIZATION (err u103))
(define-constant ERR_INVALID_RATE (err u104))
(define-constant ERR_NOT_AVAILABLE (err u105))
(define-constant ERR_INVALID_LICENSE (err u106))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant MIN_CONSULTATION_RATE u1000000) ;; 10 STX minimum
(define-constant MAX_CONSULTATION_RATE u10000000000) ;; 100,000 STX maximum

;; Valid medical specializations
(define-constant SPEC_GENERAL "general-medicine")
(define-constant SPEC_CARDIOLOGY "cardiology")
(define-constant SPEC_DERMATOLOGY "dermatology")
(define-constant SPEC_NEUROLOGY "neurology")
(define-constant SPEC_PSYCHIATRY "psychiatry")
(define-constant SPEC_PEDIATRICS "pediatrics")
(define-constant SPEC_ORTHOPEDICS "orthopedics")
(define-constant SPEC_GYNECOLOGY "gynecology")

;; Data Variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var total-doctors uint u0)
(define-data-var next-doctor-id uint u1)
(define-data-var platform-active bool true)

;; Data Maps

;; Main doctor registry
(define-map doctors 
  { doctor: principal }
  {
    doctor-id: uint,
    name: (string-ascii 100),
    specialization: (string-ascii 50),
    license-number: (string-ascii 50),
    consultation-rate: uint,
    verified: bool,
    active: bool,
    registration-date: uint,
    total-consultations: uint,
    average-rating: uint,
    rating-count: uint
  }
)

;; Doctor availability schedule
(define-map doctor-availability 
  { doctor: principal, day: uint }
  {
    start-time: uint,
    end-time: uint,
    available: bool,
    max-consultations: uint,
    booked-consultations: uint
  }
)

;; Doctor specialization statistics
(define-map specialization-stats 
  { specialization: (string-ascii 50) }
  {
    doctor-count: uint,
    average-rate: uint,
    total-consultations: uint,
    average-rating: uint
  }
)

;; Doctor verification requests
(define-map verification-requests 
  { doctor: principal }
  {
    request-date: uint,
    verification-documents: (string-ascii 200),
    status: (string-ascii 20),
    reviewer: (optional principal),
    review-date: (optional uint)
  }
)

;; Public Functions

;; Register as a doctor on the platform
(define-public (register-doctor (name (string-ascii 100))
                                (specialization (string-ascii 50))
                                (license-number (string-ascii 50))
                                (consultation-rate uint))
  (let (
    (doctor tx-sender)
    (doctor-id (var-get next-doctor-id))
  )
    ;; Check platform is active
    (asserts! (var-get platform-active) ERR_NOT_AUTHORIZED)
    
    ;; Check if doctor is already registered
    (asserts! (is-none (map-get? doctors { doctor: doctor })) ERR_ALREADY_REGISTERED)
    
    ;; Validate specialization
    (asserts! (is-valid-specialization specialization) ERR_INVALID_SPECIALIZATION)
    
    ;; Validate consultation rate
    (asserts! (and (>= consultation-rate MIN_CONSULTATION_RATE)
                   (<= consultation-rate MAX_CONSULTATION_RATE)) ERR_INVALID_RATE)
    
    ;; Validate license number format
    (asserts! (> (len license-number) u5) ERR_INVALID_LICENSE)
    
    ;; Register doctor
    (map-set doctors
      { doctor: doctor }
      {
        doctor-id: doctor-id,
        name: name,
        specialization: specialization,
        license-number: license-number,
        consultation-rate: consultation-rate,
        verified: false,
        active: true,
        registration-date: stacks-block-height,
        total-consultations: u0,
        average-rating: u0,
        rating-count: u0
      }
    )
    
    ;; Update statistics
    (var-set total-doctors (+ (var-get total-doctors) u1))
    (var-set next-doctor-id (+ doctor-id u1))
    
    ;; Update specialization statistics
    (update-specialization-stats specialization consultation-rate)
    
    (ok doctor-id)
  )
)

;; Update consultation rate
(define-public (update-consultation-rate (new-rate uint))
  (let (
    (doctor tx-sender)
    (doctor-data (unwrap! (map-get? doctors { doctor: doctor }) ERR_DOCTOR_NOT_FOUND))
  )
    ;; Check doctor is registered and active
    (asserts! (get active doctor-data) ERR_NOT_AVAILABLE)
    
    ;; Validate new rate
    (asserts! (and (>= new-rate MIN_CONSULTATION_RATE)
                   (<= new-rate MAX_CONSULTATION_RATE)) ERR_INVALID_RATE)
    
    ;; Update consultation rate
    (map-set doctors
      { doctor: doctor }
      (merge doctor-data { consultation-rate: new-rate })
    )
    
    (ok new-rate)
  )
)

;; Set availability for a specific day
(define-public (set-availability (day uint) 
                                 (start-time uint) 
                                 (end-time uint) 
                                 (max-consultations uint))
  (let (
    (doctor tx-sender)
    (doctor-data (unwrap! (map-get? doctors { doctor: doctor }) ERR_DOCTOR_NOT_FOUND))
  )
    ;; Check doctor is registered and active
    (asserts! (get active doctor-data) ERR_NOT_AVAILABLE)
    
    ;; Validate time parameters
    (asserts! (< start-time end-time) ERR_NOT_AUTHORIZED)
    (asserts! (> max-consultations u0) ERR_NOT_AUTHORIZED)
    
    ;; Set availability
    (map-set doctor-availability
      { doctor: doctor, day: day }
      {
        start-time: start-time,
        end-time: end-time,
        available: true,
        max-consultations: max-consultations,
        booked-consultations: u0
      }
    )
    
    (ok true)
  )
)

;; Request verification (submit documents)
(define-public (request-verification (verification-documents (string-ascii 200)))
  (let (
    (doctor tx-sender)
    (doctor-data (unwrap! (map-get? doctors { doctor: doctor }) ERR_DOCTOR_NOT_FOUND))
  )
    ;; Check doctor is registered
    (asserts! (get active doctor-data) ERR_NOT_AVAILABLE)
    
    ;; Submit verification request
    (map-set verification-requests
      { doctor: doctor }
      {
        request-date: stacks-block-height,
        verification-documents: verification-documents,
        status: "pending",
        reviewer: none,
        review-date: none
      }
    )
    
    (ok true)
  )
)

;; Verify a doctor (admin function)
(define-public (verify-doctor (doctor principal) (approved bool))
  (let (
    (doctor-data (unwrap! (map-get? doctors { doctor: doctor }) ERR_DOCTOR_NOT_FOUND))
    (verification-request (unwrap! (map-get? verification-requests { doctor: doctor }) ERR_NOT_AUTHORIZED))
  )
    ;; Only contract owner can verify doctors
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_NOT_AUTHORIZED)
    
    ;; Update doctor verification status
    (map-set doctors
      { doctor: doctor }
      (merge doctor-data { verified: approved })
    )
    
    ;; Update verification request
    (map-set verification-requests
      { doctor: doctor }
      (merge verification-request
             {
               status: (if approved "approved" "rejected"),
               reviewer: (some tx-sender),
               review-date: (some stacks-block-height)
             })
    )
    
    (ok approved)
  )
)

;; Update doctor rating after consultation
(define-public (update-doctor-rating (doctor principal) (rating uint))
  (let (
    (doctor-data (unwrap! (map-get? doctors { doctor: doctor }) ERR_DOCTOR_NOT_FOUND))
    (current-total (get rating-count doctor-data))
    (current-avg (get average-rating doctor-data))
    (new-count (+ current-total u1))
    (new-avg (/ (+ (* current-avg current-total) rating) new-count))
  )
    ;; Only allow ratings between 1-5
    (asserts! (and (>= rating u1) (<= rating u5)) ERR_NOT_AUTHORIZED)
    
    ;; Update doctor rating
    (map-set doctors
      { doctor: doctor }
      (merge doctor-data
             {
               average-rating: new-avg,
               rating-count: new-count,
               total-consultations: (+ (get total-consultations doctor-data) u1)
             })
    )
    
    (ok new-avg)
  )
)

;; Read-only Functions

;; Get doctor information
(define-read-only (get-doctor-info (doctor principal))
  (map-get? doctors { doctor: doctor })
)

;; Get doctor availability
(define-read-only (get-doctor-availability (doctor principal) (day uint))
  (map-get? doctor-availability { doctor: doctor, day: day })
)

;; Get specialization statistics
(define-read-only (get-specialization-stats (specialization (string-ascii 50)))
  (default-to
    { doctor-count: u0, average-rate: u0, total-consultations: u0, average-rating: u0 }
    (map-get? specialization-stats { specialization: specialization })
  )
)

;; Get platform summary
(define-read-only (get-platform-summary)
  {
    total-doctors: (var-get total-doctors),
    platform-active: (var-get platform-active),
    next-doctor-id: (var-get next-doctor-id),
    contract-owner: (var-get contract-owner)
  }
)

;; Check if doctor is available for consultation
(define-read-only (is-doctor-available (doctor principal) (day uint))
  (match (map-get? doctor-availability { doctor: doctor, day: day })
    availability-data
    {
      available: (get available availability-data),
      slots-remaining: (- (get max-consultations availability-data) 
                          (get booked-consultations availability-data)),
      start-time: (get start-time availability-data),
      end-time: (get end-time availability-data)
    }
    { available: false, slots-remaining: u0, start-time: u0, end-time: u0 }
  )
)

;; Get verification request status
(define-read-only (get-verification-status (doctor principal))
  (map-get? verification-requests { doctor: doctor })
)

;; Private Functions

;; Check if specialization is valid
(define-private (is-valid-specialization (specialization (string-ascii 50)))
  (or (is-eq specialization SPEC_GENERAL)
      (is-eq specialization SPEC_CARDIOLOGY)
      (is-eq specialization SPEC_DERMATOLOGY)
      (is-eq specialization SPEC_NEUROLOGY)
      (is-eq specialization SPEC_PSYCHIATRY)
      (is-eq specialization SPEC_PEDIATRICS)
      (is-eq specialization SPEC_ORTHOPEDICS)
      (is-eq specialization SPEC_GYNECOLOGY))
)

;; Update specialization statistics
(define-private (update-specialization-stats (specialization (string-ascii 50)) (rate uint))
  (let (
    (current-stats (default-to
      { doctor-count: u0, average-rate: u0, total-consultations: u0, average-rating: u0 }
      (map-get? specialization-stats { specialization: specialization })
    ))
    (new-count (+ (get doctor-count current-stats) u1))
    (new-avg-rate (/ (+ (* (get average-rate current-stats) (get doctor-count current-stats)) rate)
                     new-count))
  )
    (map-set specialization-stats
      { specialization: specialization }
      {
        doctor-count: new-count,
        average-rate: new-avg-rate,
        total-consultations: (get total-consultations current-stats),
        average-rating: (get average-rating current-stats)
      }
    )
  )
)
