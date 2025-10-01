;; auto-insurer
;; Autonomous Vehicle Insurance Smart Contract
;; Assess real-time driving data from autonomous vehicles, calculate dynamic premiums, 
;; automatically process accident claims, determine liability between human and AI drivers, 
;; and manage fleet insurance policies

;; constants
(define-constant contract-owner tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED (err u102))
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-CLAIM-EXPIRED (err u105))
(define-constant ERR-ALREADY-PROCESSED (err u106))
(define-constant ERR-INVALID-DATA (err u107))

;; Policy status constants
(define-constant STATUS-ACTIVE u0)
(define-constant STATUS-SUSPENDED u1)
(define-constant STATUS-CANCELLED u2)
(define-constant STATUS-EXPIRED u3)

;; Claim status constants
(define-constant CLAIM-PENDING u0)
(define-constant CLAIM-APPROVED u1)
(define-constant CLAIM-REJECTED u2)
(define-constant CLAIM-PAID u3)

;; Liability types
(define-constant LIABILITY-HUMAN u0)
(define-constant LIABILITY-AI u1)
(define-constant LIABILITY-MANUFACTURER u2)
(define-constant LIABILITY-SHARED u3)

;; Risk assessment constants
(define-constant BASE-PREMIUM u1000) ;; Base premium amount
(define-constant MAX-RISK-MULTIPLIER u300) ;; 3x multiplier max
(define-constant CLAIM-PERIOD u4320) ;; blocks (~30 days)

;; data vars
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-premium-pool uint u0)
(define-data-var total-claims-paid uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; data maps
;; Vehicle insurance policies
(define-map insurance-policies uint {
    vehicle-owner: principal,
    vehicle-id: (string-ascii 50),
    vehicle-type: uint, ;; 0: personal, 1: commercial, 2: fleet
    policy-start: uint,
    policy-end: uint,
    base-premium: uint,
    current-premium: uint,
    status: uint,
    coverage-amount: uint,
    deductible: uint,
    risk-score: uint,
    miles-driven: uint,
    ai-mode-percentage: uint
})

;; Real-time vehicle data for risk assessment
(define-map vehicle-telemetry {policy-id: uint, timestamp: uint} {
    speed: uint,
    acceleration: uint,
    braking-force: uint,
    weather-conditions: uint, ;; 0: clear, 1: rain, 2: snow, 3: fog
    traffic-density: uint,
    ai-control: bool,
    location-risk: uint, ;; 1-10 scale
    system-health: uint, ;; 1-10 scale
    driver-interventions: uint
})

;; Insurance claims management
(define-map insurance-claims uint {
    policy-id: uint,
    claimant: principal,
    incident-timestamp: uint,
    claim-amount: uint,
    status: uint,
    liability-type: uint,
    damage-assessment: uint,
    ai-confidence: uint, ;; AI's confidence in assessment
    witness-count: uint,
    police-report: bool,
    approved-amount: uint,
    processed-at: uint
})

;; Fleet management for commercial operators
(define-map fleet-policies {owner: principal, fleet-id: (string-ascii 30)} {
    total-vehicles: uint,
    active-policies: uint,
    total-premium: uint,
    risk-rating: uint,
    claims-history: uint,
    discount-percentage: uint,
    last-updated: uint
})

;; Risk assessment factors and scoring
(define-map risk-factors uint {
    base-vehicle-score: uint,
    driver-history-score: uint,
    environmental-score: uint,
    technology-score: uint,
    usage-pattern-score: uint,
    maintenance-score: uint,
    location-score: uint,
    total-risk-score: uint
})

;; Premium payment tracking
(define-map premium-payments {policy-id: uint, payment-period: uint} {
    amount-due: uint,
    amount-paid: uint,
    due-date: uint,
    paid-date: uint,
    late-fee: uint,
    payment-method: uint
})

;; Liability determination records
(define-map liability-assessments uint {
    claim-id: uint,
    human-factor: uint, ;; percentage
    ai-factor: uint, ;; percentage
    environmental-factor: uint, ;; percentage
    mechanical-factor: uint, ;; percentage
    assessment-confidence: uint,
    reviewer: principal,
    final-determination: uint
})

;; public functions

;; Register a new insurance policy
(define-public (create-policy 
    (vehicle-id (string-ascii 50))
    (vehicle-type uint)
    (coverage-amount uint)
    (policy-duration uint))
    (let (
        (policy-id (var-get next-policy-id))
        (current-time stacks-block-height)
        (base-premium-calc (calculate-base-premium vehicle-type coverage-amount))
    )
        ;; Validate inputs
        (asserts! (> coverage-amount u0) ERR-INVALID-DATA)
        (asserts! (> policy-duration u0) ERR-INVALID-DATA)
        
        ;; Create the policy
        (map-set insurance-policies policy-id {
            vehicle-owner: tx-sender,
            vehicle-id: vehicle-id,
            vehicle-type: vehicle-type,
            policy-start: current-time,
            policy-end: (+ current-time policy-duration),
            base-premium: base-premium-calc,
            current-premium: base-premium-calc,
            status: STATUS-ACTIVE,
            coverage-amount: coverage-amount,
            deductible: (/ coverage-amount u10), ;; 10% deductible
            risk-score: u100, ;; Start with neutral score
            miles-driven: u0,
            ai-mode-percentage: u0
        })
        
        ;; Initialize risk factors
        (map-set risk-factors policy-id {
            base-vehicle-score: u100,
            driver-history-score: u100,
            environmental-score: u100,
            technology-score: u100,
            usage-pattern-score: u100,
            maintenance-score: u100,
            location-score: u100,
            total-risk-score: u100
        })
        
        ;; Update policy counter
        (var-set next-policy-id (+ policy-id u1))
        
        (ok policy-id)
    )
)

;; Submit real-time driving data for risk assessment
(define-public (submit-telemetry-data
    (policy-id uint)
    (speed uint)
    (acceleration uint)
    (braking-force uint)
    (weather-conditions uint)
    (traffic-density uint)
    (ai-control bool)
    (location-risk uint)
    (system-health uint)
    (driver-interventions uint))
    (let (
        (policy (unwrap! (map-get? insurance-policies policy-id) ERR-NOT-FOUND))
        (current-time stacks-block-height)
    )
        ;; Verify policy owner or authorized data source
        (asserts! (is-eq tx-sender (get vehicle-owner policy)) ERR-UNAUTHORIZED)
        
        ;; Validate policy is active
        (asserts! (is-eq (get status policy) STATUS-ACTIVE) ERR-INVALID-STATUS)
        
        ;; Store telemetry data
        (map-set vehicle-telemetry {policy-id: policy-id, timestamp: current-time} {
            speed: speed,
            acceleration: acceleration,
            braking-force: braking-force,
            weather-conditions: weather-conditions,
            traffic-density: traffic-density,
            ai-control: ai-control,
            location-risk: location-risk,
            system-health: system-health,
            driver-interventions: driver-interventions
        })
        
        ;; Update risk assessment and premium
        (let ((risk-result (update-risk-assessment policy-id)))
            (ok true))
    )
)

;; File an insurance claim
(define-public (file-claim 
    (policy-id uint)
    (incident-timestamp uint)
    (claim-amount uint)
    (damage-assessment uint)
    (witness-count uint)
    (police-report bool))
    (let (
        (claim-id (var-get next-claim-id))
        (policy (unwrap! (map-get? insurance-policies policy-id) ERR-NOT-FOUND))
    )
        ;; Verify policy owner
        (asserts! (is-eq tx-sender (get vehicle-owner policy)) ERR-UNAUTHORIZED)
        
        ;; Validate claim amount doesn't exceed coverage
        (asserts! (<= claim-amount (get coverage-amount policy)) ERR-INVALID-DATA)
        
        ;; Check claim is within reporting period
        (asserts! (<= (- stacks-block-height incident-timestamp) CLAIM-PERIOD) ERR-CLAIM-EXPIRED)
        
        ;; Create the claim
        (map-set insurance-claims claim-id {
            policy-id: policy-id,
            claimant: tx-sender,
            incident-timestamp: incident-timestamp,
            claim-amount: claim-amount,
            status: CLAIM-PENDING,
            liability-type: LIABILITY-HUMAN, ;; Default, will be assessed
            damage-assessment: damage-assessment,
            ai-confidence: u0,
            witness-count: witness-count,
            police-report: police-report,
            approved-amount: u0,
            processed-at: u0
        })
        
        ;; Trigger automated assessment
        (try! (assess-claim-automatically claim-id))
        
        ;; Update claim counter
        (var-set next-claim-id (+ claim-id u1))
        
        (ok claim-id)
    )
)

;; Process approved claim payment
(define-public (process-claim-payment (claim-id uint))
    (let (
        (claim (unwrap! (map-get? insurance-claims claim-id) ERR-NOT-FOUND))
    )
        ;; Only owner or automated system can process
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        
        ;; Check claim is approved
        (asserts! (is-eq (get status claim) CLAIM-APPROVED) ERR-INVALID-STATUS)
        
        ;; Update claim status
        (map-set insurance-claims claim-id 
            (merge claim {
                status: CLAIM-PAID,
                processed-at: stacks-block-height
            })
        )
        
        ;; Update total claims paid
        (var-set total-claims-paid (+ (var-get total-claims-paid) (get approved-amount claim)))
        
        (ok (get approved-amount claim))
    )
)

;; Update premium based on risk assessment
(define-public (update-premium (policy-id uint) (new-premium uint))
    (let (
        (policy (unwrap! (map-get? insurance-policies policy-id) ERR-NOT-FOUND))
    )
        ;; Only owner can update premiums
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        
        ;; Validate new premium is reasonable (within 300% of base)
        (asserts! (<= new-premium (* (get base-premium policy) u3)) ERR-INVALID-DATA)
        
        ;; Update policy premium
        (map-set insurance-policies policy-id 
            (merge policy {current-premium: new-premium})
        )
        
        (ok new-premium)
    )
)

;; read only functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
    (map-get? insurance-policies policy-id)
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
    (map-get? insurance-claims claim-id)
)

;; Get latest telemetry data
(define-read-only (get-telemetry (policy-id uint) (timestamp uint))
    (map-get? vehicle-telemetry {policy-id: policy-id, timestamp: timestamp})
)

;; Get risk assessment
(define-read-only (get-risk-factors (policy-id uint))
    (map-get? risk-factors policy-id)
)

;; Calculate premium quote
(define-read-only (calculate-premium-quote (vehicle-type uint) (coverage-amount uint) (risk-score uint))
    (let (
        (base-calc (calculate-base-premium vehicle-type coverage-amount))
        (risk-multiplier (/ (+ risk-score u50) u100))
    )
        (ok (* base-calc risk-multiplier))
    )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
    (ok {
        total-premium-pool: (var-get total-premium-pool),
        total-claims-paid: (var-get total-claims-paid),
        active-policies: (- (var-get next-policy-id) u1),
        total-claims: (- (var-get next-claim-id) u1),
        platform-fee: (var-get platform-fee-percentage)
    })
)

;; private functions

;; Calculate base premium based on vehicle type and coverage
(define-private (calculate-base-premium (vehicle-type uint) (coverage-amount uint))
    (let (
        (type-multiplier (if (is-eq vehicle-type u0) u1 ;; personal
                           (if (is-eq vehicle-type u1) u2 ;; commercial
                               u3))) ;; fleet
        (coverage-factor (/ coverage-amount u10000))
    )
        (+ BASE-PREMIUM (* type-multiplier coverage-factor))
    )
)

;; Update risk assessment based on telemetry data
(define-private (update-risk-assessment (policy-id uint))
    (let (
        (current-risk (default-to 
            {base-vehicle-score: u100, driver-history-score: u100, environmental-score: u100,
             technology-score: u100, usage-pattern-score: u100, maintenance-score: u100,
             location-score: u100, total-risk-score: u100}
            (map-get? risk-factors policy-id)
        ))
        ;; Calculate new total risk score (simplified)
        (new-total-score (/ (+ (get base-vehicle-score current-risk)
                              (get driver-history-score current-risk)
                              (get environmental-score current-risk)
                              (get technology-score current-risk)
                              (get usage-pattern-score current-risk)
                              (get maintenance-score current-risk)
                              (get location-score current-risk)) u7))
    )
        ;; Update risk factors
        (map-set risk-factors policy-id 
            (merge current-risk {total-risk-score: new-total-score})
        )
        
        (ok new-total-score)
    )
)

;; Automated claim assessment using AI
(define-private (assess-claim-automatically (claim-id uint))
    (let (
        (claim (unwrap! (map-get? insurance-claims claim-id) ERR-NOT-FOUND))
        ;; Simplified automated assessment logic
        (ai-confidence (+ u70 (get witness-count claim) (if (get police-report claim) u10 u0)))
        (approved-amount (if (> ai-confidence u80) 
                           (get claim-amount claim)
                           (/ (* (get claim-amount claim) u80) u100)))
    )
        ;; Update claim with assessment
        (map-set insurance-claims claim-id 
            (merge claim {
                status: (if (> ai-confidence u75) CLAIM-APPROVED CLAIM-PENDING),
                ai-confidence: ai-confidence,
                approved-amount: approved-amount
            })
        )
        
        (ok ai-confidence)
    )
)

