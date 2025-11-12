;; Hospital Pressure Injury Prevention Program - Pressure Injury Coordinator Contract
;; Assess patient risk, implement prevention measures, document injury staging, 
;; track healing progress, and reduce hospital-acquired wounds

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-patient-not-found (err u102))
(define-constant err-assessment-not-found (err u103))
(define-constant err-injury-not-found (err u104))
(define-constant err-invalid-stage (err u105))
(define-constant err-invalid-risk-score (err u106))
(define-constant err-provider-not-registered (err u107))
(define-constant err-already-exists (err u108))

;; Risk levels
(define-constant risk-low u1)
(define-constant risk-moderate u2)
(define-constant risk-high u3)
(define-constant risk-very-high u4)

;; Pressure injury stages
(define-constant stage-none u0)
(define-constant stage-1 u1)
(define-constant stage-2 u2)
(define-constant stage-3 u3)
(define-constant stage-4 u4)
(define-constant stage-unstageable u5)
(define-constant stage-deep-tissue u6)

;; Data Variables
(define-data-var next-patient-id uint u1)
(define-data-var next-assessment-id uint u1)
(define-data-var next-injury-id uint u1)
(define-data-var next-prevention-id uint u1)

;; Data Maps

;; Healthcare provider registry
(define-map healthcare-providers
  principal
  {
    name: (string-ascii 100),
    role: (string-ascii 50),
    registered-at: uint,
    active: bool
  }
)

;; Patient records
(define-map patients
  uint ;; patient-id
  {
    admission-date: uint,
    current-risk-level: uint,
    total-assessments: uint,
    active-injuries: uint,
    registered-by: principal,
    last-updated: uint
  }
)

;; Risk assessments
(define-map risk-assessments
  uint ;; assessment-id
  {
    patient-id: uint,
    risk-score: uint,
    risk-level: uint,
    mobility-score: uint,
    nutrition-score: uint,
    moisture-score: uint,
    assessed-by: principal,
    assessment-date: uint,
    notes: (string-utf8 500)
  }
)

;; Prevention measures
(define-map prevention-measures
  uint ;; prevention-id
  {
    patient-id: uint,
    measure-type: (string-ascii 100),
    frequency: (string-ascii 50),
    implemented-date: uint,
    implemented-by: principal,
    compliance-rate: uint,
    active: bool
  }
)

;; Pressure injury records
(define-map pressure-injuries
  uint ;; injury-id
  {
    patient-id: uint,
    location: (string-ascii 100),
    stage: uint,
    length-cm: uint,
    width-cm: uint,
    depth-cm: uint,
    documented-by: principal,
    documented-date: uint,
    hospital-acquired: bool,
    healing-status: (string-ascii 50)
  }
)

;; Healing progress tracking
(define-map healing-progress
  { injury-id: uint, progress-date: uint }
  {
    stage: uint,
    length-cm: uint,
    width-cm: uint,
    depth-cm: uint,
    documented-by: principal,
    improvement-noted: bool,
    notes: (string-utf8 500)
  }
)

;; Patient assessment history
(define-map patient-assessments
  { patient-id: uint, assessment-index: uint }
  uint ;; assessment-id
)

;; Patient injury history
(define-map patient-injuries
  { patient-id: uint, injury-index: uint }
  uint ;; injury-id
)

;; Read-only functions

(define-read-only (get-patient (patient-id uint))
  (map-get? patients patient-id)
)

(define-read-only (get-risk-assessment (assessment-id uint))
  (map-get? risk-assessments assessment-id)
)

(define-read-only (get-pressure-injury (injury-id uint))
  (map-get? pressure-injuries injury-id)
)

(define-read-only (get-prevention-measure (prevention-id uint))
  (map-get? prevention-measures prevention-id)
)

(define-read-only (get-provider (provider principal))
  (map-get? healthcare-providers provider)
)

(define-read-only (is-authorized-provider (provider principal))
  (match (map-get? healthcare-providers provider)
    provider-data (get active provider-data)
    false
  )
)

(define-read-only (get-patient-assessment (patient-id uint) (assessment-index uint))
  (map-get? patient-assessments { patient-id: patient-id, assessment-index: assessment-index })
)

(define-read-only (get-patient-injury (patient-id uint) (injury-index uint))
  (map-get? patient-injuries { patient-id: patient-id, injury-index: injury-index })
)

(define-read-only (get-healing-progress (injury-id uint) (progress-date uint))
  (map-get? healing-progress { injury-id: injury-id, progress-date: progress-date })
)

(define-read-only (calculate-risk-level (risk-score uint))
  (if (<= risk-score u10)
    risk-low
    (if (<= risk-score u15)
      risk-moderate
      (if (<= risk-score u20)
        risk-high
        risk-very-high
      )
    )
  )
)

;; Public functions

;; Register healthcare provider
(define-public (register-provider (provider principal) (name (string-ascii 100)) (role (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? healthcare-providers provider)) err-already-exists)
    (ok (map-set healthcare-providers provider {
      name: name,
      role: role,
      registered-at: block-height,
      active: true
    }))
  )
)

;; Deactivate provider
(define-public (deactivate-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (match (map-get? healthcare-providers provider)
      provider-data
        (ok (map-set healthcare-providers provider
          (merge provider-data { active: false })
        ))
      err-provider-not-registered
    )
  )
)

;; Register new patient
(define-public (register-patient)
  (let
    (
      (patient-id (var-get next-patient-id))
    )
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    (map-set patients patient-id {
      admission-date: block-height,
      current-risk-level: risk-low,
      total-assessments: u0,
      active-injuries: u0,
      registered-by: tx-sender,
      last-updated: block-height
    })
    (var-set next-patient-id (+ patient-id u1))
    (ok patient-id)
  )
)

;; Document risk assessment
(define-public (document-risk-assessment
  (patient-id uint)
  (mobility-score uint)
  (nutrition-score uint)
  (moisture-score uint)
  (notes (string-utf8 500))
)
  (let
    (
      (assessment-id (var-get next-assessment-id))
      (risk-score (+ (+ mobility-score nutrition-score) moisture-score))
      (risk-level (calculate-risk-level risk-score))
    )
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    (asserts! (is-some (map-get? patients patient-id)) err-patient-not-found)
    (asserts! (<= risk-score u100) err-invalid-risk-score)
    
    ;; Update patient record
    (match (map-get? patients patient-id)
      patient-data
        (begin
          (map-set patients patient-id
            (merge patient-data {
              current-risk-level: risk-level,
              total-assessments: (+ (get total-assessments patient-data) u1),
              last-updated: block-height
            })
          )
          
          ;; Store assessment
          (map-set risk-assessments assessment-id {
            patient-id: patient-id,
            risk-score: risk-score,
            risk-level: risk-level,
            mobility-score: mobility-score,
            nutrition-score: nutrition-score,
            moisture-score: moisture-score,
            assessed-by: tx-sender,
            assessment-date: block-height,
            notes: notes
          })
          
          ;; Link assessment to patient
          (map-set patient-assessments
            { patient-id: patient-id, assessment-index: (get total-assessments patient-data) }
            assessment-id
          )
          
          (var-set next-assessment-id (+ assessment-id u1))
          (ok assessment-id)
        )
      err-patient-not-found
    )
  )
)

;; Implement prevention measure
(define-public (implement-prevention-measure
  (patient-id uint)
  (measure-type (string-ascii 100))
  (frequency (string-ascii 50))
)
  (let
    (
      (prevention-id (var-get next-prevention-id))
    )
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    (asserts! (is-some (map-get? patients patient-id)) err-patient-not-found)
    
    (map-set prevention-measures prevention-id {
      patient-id: patient-id,
      measure-type: measure-type,
      frequency: frequency,
      implemented-date: block-height,
      implemented-by: tx-sender,
      compliance-rate: u100,
      active: true
    })
    
    (var-set next-prevention-id (+ prevention-id u1))
    (ok prevention-id)
  )
)

;; Document pressure injury
(define-public (document-pressure-injury
  (patient-id uint)
  (location (string-ascii 100))
  (stage uint)
  (length-cm uint)
  (width-cm uint)
  (depth-cm uint)
  (hospital-acquired bool)
)
  (let
    (
      (injury-id (var-get next-injury-id))
    )
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    (asserts! (is-some (map-get? patients patient-id)) err-patient-not-found)
    (asserts! (<= stage stage-deep-tissue) err-invalid-stage)
    
    ;; Update patient record
    (match (map-get? patients patient-id)
      patient-data
        (begin
          (map-set patients patient-id
            (merge patient-data {
              active-injuries: (+ (get active-injuries patient-data) u1),
              last-updated: block-height
            })
          )
          
          ;; Store injury record
          (map-set pressure-injuries injury-id {
            patient-id: patient-id,
            location: location,
            stage: stage,
            length-cm: length-cm,
            width-cm: width-cm,
            depth-cm: depth-cm,
            documented-by: tx-sender,
            documented-date: block-height,
            hospital-acquired: hospital-acquired,
            healing-status: "active"
          })
          
          ;; Link injury to patient
          (map-set patient-injuries
            { patient-id: patient-id, injury-index: (get active-injuries patient-data) }
            injury-id
          )
          
          (var-set next-injury-id (+ injury-id u1))
          (ok injury-id)
        )
      err-patient-not-found
    )
  )
)

;; Update healing progress
(define-public (update-healing-progress
  (injury-id uint)
  (new-stage uint)
  (length-cm uint)
  (width-cm uint)
  (depth-cm uint)
  (improvement-noted bool)
  (notes (string-utf8 500))
)
  (begin
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    (asserts! (is-some (map-get? pressure-injuries injury-id)) err-injury-not-found)
    (asserts! (<= new-stage stage-deep-tissue) err-invalid-stage)
    
    ;; Record progress
    (map-set healing-progress
      { injury-id: injury-id, progress-date: block-height }
      {
        stage: new-stage,
        length-cm: length-cm,
        width-cm: width-cm,
        depth-cm: depth-cm,
        documented-by: tx-sender,
        improvement-noted: improvement-noted,
        notes: notes
      }
    )
    
    ;; Update injury record if healed
    (if (is-eq new-stage stage-none)
      (match (map-get? pressure-injuries injury-id)
        injury-data
          (ok (map-set pressure-injuries injury-id
            (merge injury-data { healing-status: "healed" })
          ))
        err-injury-not-found
      )
      (ok true)
    )
  )
)

;; Update prevention measure compliance
(define-public (update-prevention-compliance (prevention-id uint) (compliance-rate uint))
  (begin
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    (asserts! (<= compliance-rate u100) (err u109))
    
    (match (map-get? prevention-measures prevention-id)
      measure-data
        (ok (map-set prevention-measures prevention-id
          (merge measure-data { compliance-rate: compliance-rate })
        ))
      (err u110)
    )
  )
)

;; Deactivate prevention measure
(define-public (deactivate-prevention-measure (prevention-id uint))
  (begin
    (asserts! (is-authorized-provider tx-sender) err-not-authorized)
    
    (match (map-get? prevention-measures prevention-id)
      measure-data
        (ok (map-set prevention-measures prevention-id
          (merge measure-data { active: false })
        ))
      (err u111)
    )
  )
)


;; title: pressure-injury-coordinator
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

