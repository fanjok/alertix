;; Alertix Emergency Alerts Contract
;; Manages emergency alerts, broadcasting, and response tracking

;; Contract owner/admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INVALID_ALERT_DATA (err u101))
(define-constant ERR_ALERT_NOT_FOUND (err u102))
(define-constant ERR_INVALID_SEVERITY (err u103))
(define-constant ERR_INVALID_CATEGORY (err u104))
(define-constant ERR_ALERT_EXPIRED (err u105))
(define-constant ERR_ALREADY_ACKNOWLEDGED (err u106))
(define-constant ERR_RATE_LIMITED (err u107))
(define-constant ERR_INSUFFICIENT_AUTHORITY (err u108))
(define-constant ERR_ALERT_INACTIVE (err u109))

;; Alert severity levels
(define-constant SEVERITY_INFO u0)
(define-constant SEVERITY_WARNING u1)
(define-constant SEVERITY_CRITICAL u2)
(define-constant SEVERITY_EXTREME u3)

;; Alert status
(define-constant STATUS_ACTIVE u0)
(define-constant STATUS_ACKNOWLEDGED u1)
(define-constant STATUS_EXPIRED u2)
(define-constant STATUS_CANCELLED u3)

;; Data variables
(define-data-var contract-admin principal tx-sender)
(define-data-var next-alert-id uint u1)
(define-data-var total-alerts-created uint u0)
(define-data-var total-acknowledgments uint u0)

;; Valid alert categories
(define-map valid-categories (string-ascii 50) bool)

;; Initialize valid categories
(map-set valid-categories "Weather" true)
(map-set valid-categories "Safety" true)
(map-set valid-categories "Health" true)
(map-set valid-categories "Infrastructure" true)
(map-set valid-categories "Natural" true)
(map-set valid-categories "Cyber" true)

;; Main alert storage
(define-map emergency-alerts
  { alert-id: uint }
  {
    category: (string-ascii 50),
    severity: uint,
    message: (string-ascii 500),
    location: (string-ascii 100),
    broadcaster: principal,
    creation-time: uint,
    expiration-time: uint,
    status: uint,
    acknowledgment-count: uint,
    response-count: uint
  }
)

;; Alert acknowledgments tracking
(define-map alert-acknowledgments
  { alert-id: uint, acknowledger: principal }
  {
    acknowledgment-time: uint,
    response-message: (string-ascii 200),
    response-type: (string-ascii 50)
  }
)

;; Broadcaster authorization levels
(define-map broadcaster-authority
  { broadcaster: principal }
  {
    authority-level: uint,
    specialization: (string-ascii 50),
    verified: bool,
    alerts-sent: uint,
    last-alert-time: uint
  }
)

;; Rate limiting for broadcasters
(define-map broadcaster-rate-limits
  { broadcaster: principal, time-window: uint }
  { alert-count: uint }
)

;; Alert response statistics
(define-map alert-statistics
  { alert-id: uint }
  {
    total-views: uint,
    acknowledgments: uint,
    average-response-time: uint,
    effectiveness-score: uint
  }
)

;; Geographic zones for targeting
(define-map geographic-zones
  { zone-id: (string-ascii 50) }
  {
    zone-name: (string-ascii 100),
    population-estimate: uint,
    alert-history: uint
  }
)

;; Admin functions
(define-public (set-contract-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

(define-read-only (get-contract-admin)
  (ok (var-get contract-admin))
)

;; Category management
(define-public (add-alert-category (category (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (> (len category) u0) ERR_INVALID_CATEGORY)
    (map-set valid-categories category true)
    (ok true)
  )
)

(define-read-only (is-valid-category (category (string-ascii 50)))
  (ok (default-to false (map-get? valid-categories category)))
)

;; Broadcaster management
(define-public (register-broadcaster (authority-level uint) (specialization (string-ascii 50)))
  (begin
    (asserts! (<= authority-level u3) ERR_INSUFFICIENT_AUTHORITY)
    (asserts! (> (len specialization) u0) ERR_INVALID_ALERT_DATA)
    (map-set broadcaster-authority
      { broadcaster: tx-sender }
      {
        authority-level: authority-level,
        specialization: specialization,
        verified: false,
        alerts-sent: u0,
        last-alert-time: u0
      }
    )
    (ok tx-sender)
  )
)

(define-public (verify-broadcaster (broadcaster principal))
  (let
    (
      (current-auth (unwrap! (map-get? broadcaster-authority { broadcaster: broadcaster }) ERR_NOT_AUTHORIZED))
    )
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_NOT_AUTHORIZED)
    (map-set broadcaster-authority
      { broadcaster: broadcaster }
      (merge current-auth { verified: true })
    )
    (ok broadcaster)
  )
)

(define-read-only (get-broadcaster-info (broadcaster principal))
  (ok (map-get? broadcaster-authority { broadcaster: broadcaster }))
)

;; Rate limiting check
(define-private (check-rate-limit (broadcaster principal))
  (let
    (
      (current-window (/ stacks-block-height u144)) ;; Approximate 24-hour window
      (current-count (default-to u0 (get alert-count (map-get? broadcaster-rate-limits { broadcaster: broadcaster, time-window: current-window }))))
      (broadcaster-info (unwrap! (map-get? broadcaster-authority { broadcaster: broadcaster }) ERR_NOT_AUTHORIZED))
      (max-alerts (+ u5 (* (get authority-level broadcaster-info) u5))) ;; 5 + (level * 5) alerts per day
    )
    (asserts! (< current-count max-alerts) ERR_RATE_LIMITED)
    ;; Update rate limit counter
    (map-set broadcaster-rate-limits
      { broadcaster: broadcaster, time-window: current-window }
      { alert-count: (+ current-count u1) }
    )
    (ok true)
  )
)

;; Main alert creation function
(define-public (create-alert 
  (category (string-ascii 50))
  (severity uint)
  (message (string-ascii 500))
  (location (string-ascii 100))
  (duration-hours uint))
  (let
    (
      (alert-id (var-get next-alert-id))
      (broadcaster-info (unwrap! (map-get? broadcaster-authority { broadcaster: tx-sender }) ERR_NOT_AUTHORIZED))
      (expiration-time (+ stacks-block-height (* duration-hours u144))) ;; Approximate hours to blocks
    )
    ;; Validation checks
    (asserts! (get verified broadcaster-info) ERR_NOT_AUTHORIZED)
    (asserts! (<= severity u3) ERR_INVALID_SEVERITY)
    (asserts! (default-to false (map-get? valid-categories category)) ERR_INVALID_CATEGORY)
    (asserts! (> (len message) u0) ERR_INVALID_ALERT_DATA)
    (asserts! (> (len location) u0) ERR_INVALID_ALERT_DATA)
    (asserts! (and (>= duration-hours u1) (<= duration-hours u168)) ERR_INVALID_ALERT_DATA) ;; 1 hour to 1 week
    
    ;; Check authority level for severity
    (asserts! (>= (get authority-level broadcaster-info) severity) ERR_INSUFFICIENT_AUTHORITY)
    
    ;; Rate limiting check
    (try! (check-rate-limit tx-sender))
    
    ;; Create alert
    (map-set emergency-alerts
      { alert-id: alert-id }
      {
        category: category,
        severity: severity,
        message: message,
        location: location,
        broadcaster: tx-sender,
        creation-time: stacks-block-height,
        expiration-time: expiration-time,
        status: STATUS_ACTIVE,
        acknowledgment-count: u0,
        response-count: u0
      }
    )
    
    ;; Initialize alert statistics
    (map-set alert-statistics
      { alert-id: alert-id }
      {
        total-views: u0,
        acknowledgments: u0,
        average-response-time: u0,
        effectiveness-score: u0
      }
    )
    
    ;; Update broadcaster stats
    (map-set broadcaster-authority
      { broadcaster: tx-sender }
      (merge broadcaster-info {
        alerts-sent: (+ (get alerts-sent broadcaster-info) u1),
        last-alert-time: stacks-block-height
      })
    )
    
    ;; Update counters
    (var-set next-alert-id (+ alert-id u1))
    (var-set total-alerts-created (+ (var-get total-alerts-created) u1))
    
    (ok alert-id)
  )
)

;; Alert acknowledgment function
(define-public (acknowledge-alert 
  (alert-id uint)
  (response-message (string-ascii 200))
  (response-type (string-ascii 50)))
  (let
    (
      (alert (unwrap! (map-get? emergency-alerts { alert-id: alert-id }) ERR_ALERT_NOT_FOUND))
      (current-stats (unwrap! (map-get? alert-statistics { alert-id: alert-id }) ERR_ALERT_NOT_FOUND))
    )
    ;; Validation checks
    (asserts! (is-eq (get status alert) STATUS_ACTIVE) ERR_ALERT_INACTIVE)
    (asserts! (< stacks-block-height (get expiration-time alert)) ERR_ALERT_EXPIRED)
    (asserts! (is-none (map-get? alert-acknowledgments { alert-id: alert-id, acknowledger: tx-sender })) ERR_ALREADY_ACKNOWLEDGED)
    (asserts! (> (len response-message) u0) ERR_INVALID_ALERT_DATA)
    (asserts! (> (len response-type) u0) ERR_INVALID_ALERT_DATA)
    
    ;; Record acknowledgment
    (map-set alert-acknowledgments
      { alert-id: alert-id, acknowledger: tx-sender }
      {
        acknowledgment-time: stacks-block-height,
        response-message: response-message,
        response-type: response-type
      }
    )
    
    ;; Update alert acknowledgment count
    (map-set emergency-alerts
      { alert-id: alert-id }
      (merge alert { acknowledgment-count: (+ (get acknowledgment-count alert) u1) })
    )
    
    ;; Update statistics
    (map-set alert-statistics
      { alert-id: alert-id }
      (merge current-stats { acknowledgments: (+ (get acknowledgments current-stats) u1) })
    )
    
    ;; Update global counter
    (var-set total-acknowledgments (+ (var-get total-acknowledgments) u1))
    
    (ok alert-id)
  )
)

;; Cancel alert function
(define-public (cancel-alert (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? emergency-alerts { alert-id: alert-id }) ERR_ALERT_NOT_FOUND))
    )
    ;; Only broadcaster or admin can cancel
    (asserts! (or 
      (is-eq tx-sender (get broadcaster alert))
      (is-eq tx-sender (var-get contract-admin))
    ) ERR_NOT_AUTHORIZED)
    
    (asserts! (is-eq (get status alert) STATUS_ACTIVE) ERR_ALERT_INACTIVE)
    
    ;; Update alert status
    (map-set emergency-alerts
      { alert-id: alert-id }
      (merge alert { status: STATUS_CANCELLED })
    )
    
    (ok alert-id)
  )
)

;; Extend alert duration
(define-public (extend-alert (alert-id uint) (additional-hours uint))
  (let
    (
      (alert (unwrap! (map-get? emergency-alerts { alert-id: alert-id }) ERR_ALERT_NOT_FOUND))
      (new-expiration (+ (get expiration-time alert) (* additional-hours u144)))
    )
    ;; Only broadcaster can extend
    (asserts! (is-eq tx-sender (get broadcaster alert)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status alert) STATUS_ACTIVE) ERR_ALERT_INACTIVE)
    (asserts! (and (>= additional-hours u1) (<= additional-hours u72)) ERR_INVALID_ALERT_DATA) ;; 1-72 hours extension
    
    ;; Update expiration time
    (map-set emergency-alerts
      { alert-id: alert-id }
      (merge alert { expiration-time: new-expiration })
    )
    
    (ok new-expiration)
  )
)

;; Read-only functions

(define-read-only (get-alert (alert-id uint))
  (ok (map-get? emergency-alerts { alert-id: alert-id }))
)

(define-read-only (get-alert-acknowledgment (alert-id uint) (acknowledger principal))
  (ok (map-get? alert-acknowledgments { alert-id: alert-id, acknowledger: acknowledger }))
)

(define-read-only (get-alert-statistics (alert-id uint))
  (ok (map-get? alert-statistics { alert-id: alert-id }))
)

(define-read-only (get-system-statistics)
  (ok {
    total-alerts: (var-get total-alerts-created),
    total-acknowledgments: (var-get total-acknowledgments),
    next-alert-id: (var-get next-alert-id)
  })
)

;; Check if alert is active and not expired
(define-read-only (is-alert-active (alert-id uint))
  (match (map-get? emergency-alerts { alert-id: alert-id })
    alert (ok (and 
      (is-eq (get status alert) STATUS_ACTIVE)
      (< stacks-block-height (get expiration-time alert))
    ))
    ERR_ALERT_NOT_FOUND
  )
)

;; Get alerts by category
(define-read-only (get-alerts-by-category (category (string-ascii 50)))
  (ok (default-to false (map-get? valid-categories category)))
)

;; Get broadcaster's alert history
(define-read-only (get-broadcaster-alerts (broadcaster principal))
  (ok (map-get? broadcaster-authority { broadcaster: broadcaster }))
)

;; Check alert severity requirements
(define-read-only (can-create-severity (broadcaster principal) (severity uint))
  (match (map-get? broadcaster-authority { broadcaster: broadcaster })
    auth (ok (and 
      (get verified auth)
      (>= (get authority-level auth) severity)
    ))
    (ok false)
  )
)

;; title: emergency-alerts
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

