;; Alertix Alert Registry Contract
;; Manages broadcaster authorization, categories, and geographic zones

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_BROADCASTER_EXISTS (err u201))
(define-constant ERR_BROADCASTER_NOT_FOUND (err u202))
(define-constant ERR_INVALID_AUTHORITY_LEVEL (err u203))
(define-constant ERR_INVALID_CATEGORY (err u204))
(define-constant ERR_CATEGORY_EXISTS (err u205))
(define-constant ERR_ZONE_NOT_FOUND (err u206))
(define-constant ERR_INVALID_ZONE_DATA (err u207))
(define-constant ERR_ALREADY_VERIFIED (err u208))
(define-constant ERR_INSUFFICIENT_PERFORMANCE (err u209))
(define-constant ERR_INVALID_INPUT (err u210))

;; Authority levels
(define-constant AUTHORITY_BASIC u0)     ;; Basic alerts only
(define-constant AUTHORITY_STANDARD u1)  ;; Standard + warning alerts
(define-constant AUTHORITY_ELEVATED u2)  ;; Up to critical alerts
(define-constant AUTHORITY_EMERGENCY u3) ;; All alert levels including extreme

;; Broadcaster status
(define-constant STATUS_PENDING u0)
(define-constant STATUS_VERIFIED u1)
(define-constant STATUS_SUSPENDED u2)
(define-constant STATUS_REVOKED u3)

;; Data variables
(define-data-var registry-admin principal tx-sender)
(define-data-var total-broadcasters uint u0)
(define-data-var total-verified-broadcasters uint u0)
(define-data-var total-categories uint u0)
(define-data-var total-zones uint u0)

;; Broadcaster registry
(define-map registered-broadcasters
  { broadcaster: principal }
  {
    organization-name: (string-ascii 100),
    specialization: (string-ascii 50),
    authority-level: uint,
    verification-status: uint,
    registration-date: uint,
    verification-date: (optional uint),
    last-alert-date: uint,
    total-alerts-sent: uint,
    successful-alerts: uint,
    false-alerts: uint,
    performance-score: uint
  }
)

;; Broadcaster performance metrics
(define-map broadcaster-performance
  { broadcaster: principal, metric-period: uint }
  {
    alerts-sent: uint,
    acknowledgment-rate: uint,
    response-time: uint,
    accuracy-score: uint,
    community-rating: uint
  }
)

;; Alert categories registry
(define-map alert-categories
  { category-name: (string-ascii 50) }
  {
    description: (string-ascii 200),
    min-authority-required: uint,
    active: bool,
    total-alerts: uint,
    average-response-rate: uint
  }
)

;; Geographic zones for alert targeting
(define-map geographic-zones
  { zone-id: (string-ascii 50) }
  {
    zone-name: (string-ascii 100),
    country: (string-ascii 50),
    region: (string-ascii 100),
    population-estimate: uint,
    active-broadcasters: uint,
    alert-history: uint,
    emergency-contacts: (string-ascii 200)
  }
)

;; Broadcaster zone assignments
(define-map broadcaster-zones
  { broadcaster: principal, zone-id: (string-ascii 50) }
  { assigned-date: uint, active: bool }
)

;; Category specialization mapping
(define-map broadcaster-specializations
  { broadcaster: principal, category: (string-ascii 50) }
  {
    certified: bool,
    certification-date: uint,
    expertise-level: uint
  }
)

;; Verification requirements
(define-map verification-requirements
  { authority-level: uint }
  {
    min-performance-score: uint,
    min-successful-alerts: uint,
    max-false-alert-rate: uint,
    required-certifications: uint
  }
)

;; Initialize default categories
(map-set alert-categories { category-name: "Weather" } {
  description: "Meteorological emergencies and severe weather conditions",
  min-authority-required: AUTHORITY_STANDARD,
  active: true,
  total-alerts: u0,
  average-response-rate: u0
})

(map-set alert-categories { category-name: "Safety" } {
  description: "Public safety threats and security incidents",
  min-authority-required: AUTHORITY_ELEVATED,
  active: true,
  total-alerts: u0,
  average-response-rate: u0
})

(map-set alert-categories { category-name: "Health" } {
  description: "Medical emergencies and public health alerts",
  min-authority-required: AUTHORITY_ELEVATED,
  active: true,
  total-alerts: u0,
  average-response-rate: u0
})

(map-set alert-categories { category-name: "Infrastructure" } {
  description: "Utility and transportation disruptions",
  min-authority-required: AUTHORITY_STANDARD,
  active: true,
  total-alerts: u0,
  average-response-rate: u0
})

(map-set alert-categories { category-name: "Natural" } {
  description: "Natural disasters and geological events",
  min-authority-required: AUTHORITY_ELEVATED,
  active: true,
  total-alerts: u0,
  average-response-rate: u0
})

(map-set alert-categories { category-name: "Cyber" } {
  description: "Cybersecurity threats and digital emergencies",
  min-authority-required: AUTHORITY_ELEVATED,
  active: true,
  total-alerts: u0,
  average-response-rate: u0
})

;; Initialize verification requirements
(map-set verification-requirements { authority-level: AUTHORITY_BASIC } {
  min-performance-score: u60,
  min-successful-alerts: u5,
  max-false-alert-rate: u10,
  required-certifications: u1
})

(map-set verification-requirements { authority-level: AUTHORITY_STANDARD } {
  min-performance-score: u75,
  min-successful-alerts: u15,
  max-false-alert-rate: u5,
  required-certifications: u2
})

(map-set verification-requirements { authority-level: AUTHORITY_ELEVATED } {
  min-performance-score: u85,
  min-successful-alerts: u30,
  max-false-alert-rate: u3,
  required-certifications: u3
})

(map-set verification-requirements { authority-level: AUTHORITY_EMERGENCY } {
  min-performance-score: u95,
  min-successful-alerts: u50,
  max-false-alert-rate: u1,
  required-certifications: u5
})

;; Admin functions
(define-public (set-registry-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    (var-set registry-admin new-admin)
    (ok true)
  )
)

(define-read-only (get-registry-admin)
  (ok (var-get registry-admin))
)

;; Broadcaster registration
(define-public (register-broadcaster 
  (organization-name (string-ascii 100))
  (specialization (string-ascii 50))
  (requested-authority uint))
  (begin
    ;; Validation
    (asserts! (> (len organization-name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len specialization) u0) ERR_INVALID_INPUT)
    (asserts! (<= requested-authority AUTHORITY_EMERGENCY) ERR_INVALID_AUTHORITY_LEVEL)
    (asserts! (is-none (map-get? registered-broadcasters { broadcaster: tx-sender })) ERR_BROADCASTER_EXISTS)
    
    ;; Register broadcaster
    (map-set registered-broadcasters
      { broadcaster: tx-sender }
      {
        organization-name: organization-name,
        specialization: specialization,
        authority-level: requested-authority,
        verification-status: STATUS_PENDING,
        registration-date: stacks-block-height,
        verification-date: none,
        last-alert-date: u0,
        total-alerts-sent: u0,
        successful-alerts: u0,
        false-alerts: u0,
        performance-score: u0
      }
    )
    
    ;; Update counter
    (var-set total-broadcasters (+ (var-get total-broadcasters) u1))
    
    (ok tx-sender)
  )
)

;; Verify broadcaster
(define-public (verify-broadcaster (broadcaster principal))
  (let
    (
      (broadcaster-info (unwrap! (map-get? registered-broadcasters { broadcaster: broadcaster }) ERR_BROADCASTER_NOT_FOUND))
      (requirements (unwrap! (map-get? verification-requirements { authority-level: (get authority-level broadcaster-info) }) ERR_INVALID_AUTHORITY_LEVEL))
    )
    ;; Only admin can verify
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    
    ;; Check if not already verified
    (asserts! (not (is-eq (get verification-status broadcaster-info) STATUS_VERIFIED)) ERR_ALREADY_VERIFIED)
    
    ;; Update verification status
    (map-set registered-broadcasters
      { broadcaster: broadcaster }
      (merge broadcaster-info {
        verification-status: STATUS_VERIFIED,
        verification-date: (some stacks-block-height)
      })
    )
    
    ;; Update verified counter
    (var-set total-verified-broadcasters (+ (var-get total-verified-broadcasters) u1))
    
    (ok broadcaster)
  )
)

;; Suspend broadcaster
(define-public (suspend-broadcaster (broadcaster principal) (reason (string-ascii 200)))
  (let
    (
      (broadcaster-info (unwrap! (map-get? registered-broadcasters { broadcaster: broadcaster }) ERR_BROADCASTER_NOT_FOUND))
    )
    ;; Only admin can suspend
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (> (len reason) u0) ERR_INVALID_INPUT)
    
    ;; Update status
    (map-set registered-broadcasters
      { broadcaster: broadcaster }
      (merge broadcaster-info { verification-status: STATUS_SUSPENDED })
    )
    
    ;; Decrease verified count if was verified
    (if (is-eq (get verification-status broadcaster-info) STATUS_VERIFIED)
      (var-set total-verified-broadcasters (- (var-get total-verified-broadcasters) u1))
      true
    )
    
    (ok broadcaster)
  )
)

;; Update broadcaster performance
(define-public (update-broadcaster-performance 
  (broadcaster principal)
  (alerts-sent uint)
  (successful-alerts uint)
  (false-alerts uint))
  (let
    (
      (broadcaster-info (unwrap! (map-get? registered-broadcasters { broadcaster: broadcaster }) ERR_BROADCASTER_NOT_FOUND))
      (new-performance-score (if (> alerts-sent u0)
        (/ (* successful-alerts u100) alerts-sent)
        u0))
    )
    ;; Only admin can update performance
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    
    ;; Update broadcaster stats
    (map-set registered-broadcasters
      { broadcaster: broadcaster }
      (merge broadcaster-info {
        total-alerts-sent: (+ (get total-alerts-sent broadcaster-info) alerts-sent),
        successful-alerts: (+ (get successful-alerts broadcaster-info) successful-alerts),
        false-alerts: (+ (get false-alerts broadcaster-info) false-alerts),
        performance-score: new-performance-score,
        last-alert-date: stacks-block-height
      })
    )
    
    (ok new-performance-score)
  )
)

;; Category management
(define-public (add-alert-category 
  (category-name (string-ascii 50))
  (description (string-ascii 200))
  (min-authority uint))
  (begin
    ;; Only admin can add categories
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (> (len category-name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    (asserts! (<= min-authority AUTHORITY_EMERGENCY) ERR_INVALID_AUTHORITY_LEVEL)
    (asserts! (is-none (map-get? alert-categories { category-name: category-name })) ERR_CATEGORY_EXISTS)
    
    ;; Add category
    (map-set alert-categories
      { category-name: category-name }
      {
        description: description,
        min-authority-required: min-authority,
        active: true,
        total-alerts: u0,
        average-response-rate: u0
      }
    )
    
    ;; Update counter
    (var-set total-categories (+ (var-get total-categories) u1))
    
    (ok category-name)
  )
)

;; Geographic zone management
(define-public (register-geographic-zone 
  (zone-id (string-ascii 50))
  (zone-name (string-ascii 100))
  (country (string-ascii 50))
  (region (string-ascii 100))
  (population-estimate uint))
  (begin
    ;; Only admin can register zones
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (> (len zone-id) u0) ERR_INVALID_INPUT)
    (asserts! (> (len zone-name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len country) u0) ERR_INVALID_INPUT)
    (asserts! (> (len region) u0) ERR_INVALID_INPUT)
    
    ;; Register zone
    (map-set geographic-zones
      { zone-id: zone-id }
      {
        zone-name: zone-name,
        country: country,
        region: region,
        population-estimate: population-estimate,
        active-broadcasters: u0,
        alert-history: u0,
        emergency-contacts: ""
      }
    )
    
    ;; Update counter
    (var-set total-zones (+ (var-get total-zones) u1))
    
    (ok zone-id)
  )
)

;; Assign broadcaster to zone
(define-public (assign-broadcaster-to-zone (broadcaster principal) (zone-id (string-ascii 50)))
  (let
    (
      (broadcaster-info (unwrap! (map-get? registered-broadcasters { broadcaster: broadcaster }) ERR_BROADCASTER_NOT_FOUND))
      (zone-info (unwrap! (map-get? geographic-zones { zone-id: zone-id }) ERR_ZONE_NOT_FOUND))
    )
    ;; Only admin can assign
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    ;; Broadcaster must be verified
    (asserts! (is-eq (get verification-status broadcaster-info) STATUS_VERIFIED) ERR_NOT_AUTHORIZED)
    
    ;; Assign broadcaster to zone
    (map-set broadcaster-zones
      { broadcaster: broadcaster, zone-id: zone-id }
      { assigned-date: stacks-block-height, active: true }
    )
    
    ;; Update zone's active broadcaster count
    (map-set geographic-zones
      { zone-id: zone-id }
      (merge zone-info { active-broadcasters: (+ (get active-broadcasters zone-info) u1) })
    )
    
    (ok true)
  )
)

;; Certify broadcaster for category
(define-public (certify-broadcaster-specialization 
  (broadcaster principal)
  (category (string-ascii 50))
  (expertise-level uint))
  (let
    (
      (broadcaster-info (unwrap! (map-get? registered-broadcasters { broadcaster: broadcaster }) ERR_BROADCASTER_NOT_FOUND))
      (category-info (unwrap! (map-get? alert-categories { category-name: category }) ERR_INVALID_CATEGORY))
    )
    ;; Only admin can certify
    (asserts! (is-eq tx-sender (var-get registry-admin)) ERR_NOT_AUTHORIZED)
    ;; Broadcaster must be verified
    (asserts! (is-eq (get verification-status broadcaster-info) STATUS_VERIFIED) ERR_NOT_AUTHORIZED)
    (asserts! (<= expertise-level u5) ERR_INVALID_INPUT)
    
    ;; Certify specialization
    (map-set broadcaster-specializations
      { broadcaster: broadcaster, category: category }
      {
        certified: true,
        certification-date: stacks-block-height,
        expertise-level: expertise-level
      }
    )
    
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-broadcaster-info (broadcaster principal))
  (ok (map-get? registered-broadcasters { broadcaster: broadcaster }))
)

(define-read-only (get-category-info (category-name (string-ascii 50)))
  (ok (map-get? alert-categories { category-name: category-name }))
)

(define-read-only (get-zone-info (zone-id (string-ascii 50)))
  (ok (map-get? geographic-zones { zone-id: zone-id }))
)

(define-read-only (get-broadcaster-specialization (broadcaster principal) (category (string-ascii 50)))
  (ok (map-get? broadcaster-specializations { broadcaster: broadcaster, category: category }))
)

(define-read-only (get-broadcaster-zone-assignment (broadcaster principal) (zone-id (string-ascii 50)))
  (ok (map-get? broadcaster-zones { broadcaster: broadcaster, zone-id: zone-id }))
)

(define-read-only (get-verification-requirements (authority-level uint))
  (ok (map-get? verification-requirements { authority-level: authority-level }))
)

(define-read-only (get-registry-statistics)
  (ok {
    total-broadcasters: (var-get total-broadcasters),
    total-verified-broadcasters: (var-get total-verified-broadcasters),
    total-categories: (var-get total-categories),
    total-zones: (var-get total-zones)
  })
)

;; Check if broadcaster can create alerts of specific severity
(define-read-only (can-broadcaster-create-alert (broadcaster principal) (category (string-ascii 50)) (severity uint))
  (let
    (
      (broadcaster-info (map-get? registered-broadcasters { broadcaster: broadcaster }))
      (category-info (map-get? alert-categories { category-name: category }))
      (specialization (map-get? broadcaster-specializations { broadcaster: broadcaster, category: category }))
    )
    (match broadcaster-info
      info (match category-info
        cat-info (ok (and
          (is-eq (get verification-status info) STATUS_VERIFIED)
          (>= (get authority-level info) severity)
          (>= (get authority-level info) (get min-authority-required cat-info))
          (match specialization
            spec (get certified spec)
            false
          )
        ))
        (ok false)
      )
      (ok false)
    )
  )
)

;; List all available categories
(define-read-only (get-available-categories)
  (ok (list
    "Weather"
    "Safety"
    "Health"
    "Infrastructure"
    "Natural"
    "Cyber"
  ))
)

;; title: alert-registry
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

