;; title: urgent-classifier
;; version: 1.0.0
;; summary: Determines email importance through emoji density and ALL CAPS detection
;; description: Smart contract that analyzes email patterns to assign urgency scores
;; based on emoji density, capitalization patterns, and content characteristics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-score (err u102))
(define-constant err-invalid-email (err u103))
(define-constant err-unauthorized (err u104))

;; Urgency level thresholds
(define-constant urgency-low u25)
(define-constant urgency-medium u50)
(define-constant urgency-high u75)
(define-constant max-urgency-score u100)

;; Pattern detection weights
(define-constant emoji-weight u30)
(define-constant caps-weight u40)
(define-constant length-weight u30)

;; Data Variables
(define-data-var total-classifications uint u0)
(define-data-var system-enabled bool true)
(define-data-var classification-fee uint u0)

;; Data Maps
;; Store email classifications with urgency metadata
(define-map email-classifications
  { email-id: (buff 32) }
  {
    urgency-score: uint,
    emoji-density: uint,
    caps-percentage: uint,
    content-length: uint,
    classifier: principal,
    block-height: uint,
    timestamp: uint
  }
)

;; Track user classification history
(define-map user-classification-count
  { user: principal }
  { count: uint }
)

;; Store urgency level mappings
(define-map urgency-levels
  { level: (string-ascii 10) }
  { min-score: uint, max-score: uint }
)

;; Email metadata for extended analysis
(define-map email-metadata
  { email-id: (buff 32) }
  {
    sender-hash: (buff 32),
    subject-hash: (buff 32),
    has-attachments: bool,
    priority-flag: bool
  }
)

;; Initialize urgency levels
(map-set urgency-levels { level: "critical" } { min-score: u90, max-score: u100 })
(map-set urgency-levels { level: "high" } { min-score: u75, max-score: u89 })
(map-set urgency-levels { level: "medium" } { min-score: u50, max-score: u74 })
(map-set urgency-levels { level: "low" } { min-score: u25, max-score: u49 })
(map-set urgency-levels { level: "minimal" } { min-score: u0, max-score: u24 })

;; Public Functions

;; Classify email with urgency score calculation
(define-public (classify-email 
    (email-id (buff 32))
    (emoji-count uint)
    (total-chars uint)
    (caps-chars uint)
    (content-length uint))
  (let
    (
      (caller tx-sender)
      (emoji-density-calc (calculate-emoji-density emoji-count total-chars))
      (caps-percentage-calc (calculate-caps-percentage caps-chars total-chars))
      (urgency-score-calc (calculate-urgency-score emoji-density-calc caps-percentage-calc content-length))
      (current-height stacks-block-height)
    )
    (asserts! (var-get system-enabled) (err u105))
    (asserts! (> total-chars u0) err-invalid-email)
    (asserts! (<= urgency-score-calc max-urgency-score) err-invalid-score)
    
    ;; Store classification data
    (map-set email-classifications
      { email-id: email-id }
      {
        urgency-score: urgency-score-calc,
        emoji-density: emoji-density-calc,
        caps-percentage: caps-percentage-calc,
        content-length: content-length,
        classifier: caller,
        block-height: current-height,
        timestamp: u0
      }
    )
    
    ;; Update user classification count
    (update-user-count caller)
    
    ;; Increment total classifications
    (var-set total-classifications (+ (var-get total-classifications) u1))
    
    (ok urgency-score-calc)
  )
)

;; Store additional email metadata
(define-public (store-email-metadata
    (email-id (buff 32))
    (sender-hash (buff 32))
    (subject-hash (buff 32))
    (has-attachments bool)
    (priority-flag bool))
  (begin
    (asserts! (var-get system-enabled) (err u105))
    (map-set email-metadata
      { email-id: email-id }
      {
        sender-hash: sender-hash,
        subject-hash: subject-hash,
        has-attachments: has-attachments,
        priority-flag: priority-flag
      }
    )
    (ok true)
  )
)

;; Update urgency score for existing email
(define-public (update-urgency-score
    (email-id (buff 32))
    (new-score uint))
  (let
    (
      (existing (unwrap! (map-get? email-classifications { email-id: email-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get classifier existing)) err-unauthorized)
    (asserts! (<= new-score max-urgency-score) err-invalid-score)
    
    (map-set email-classifications
      { email-id: email-id }
      (merge existing { urgency-score: new-score })
    )
    (ok true)
  )
)

;; Admin function to toggle system state
(define-public (toggle-system)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set system-enabled (not (var-get system-enabled)))
    (ok (var-get system-enabled))
  )
)

;; Read-Only Functions

;; Get email classification details
(define-read-only (get-email-classification (email-id (buff 32)))
  (map-get? email-classifications { email-id: email-id })
)

;; Get urgency score only
(define-read-only (get-urgency-score (email-id (buff 32)))
  (match (map-get? email-classifications { email-id: email-id })
    classification (ok (get urgency-score classification))
    err-not-found
  )
)

;; Get urgency level as string
(define-read-only (get-urgency-level (email-id (buff 32)))
  (match (get-urgency-score email-id)
    score (ok (score-to-level score))
    error (err u106)
  )
)

;; Get email metadata
(define-read-only (get-email-metadata (email-id (buff 32)))
  (map-get? email-metadata { email-id: email-id })
)

;; Get user classification count
(define-read-only (get-user-classification-count (user principal))
  (default-to { count: u0 } (map-get? user-classification-count { user: user }))
)

;; Get total system classifications
(define-read-only (get-total-classifications)
  (ok (var-get total-classifications))
)

;; Check if system is enabled
(define-read-only (is-system-enabled)
  (ok (var-get system-enabled))
)

;; Private Functions

;; Calculate emoji density (emoji count / total chars * 100)
(define-private (calculate-emoji-density (emoji-count uint) (total-chars uint))
  (if (is-eq total-chars u0)
    u0
    (/ (* emoji-count u100) total-chars)
  )
)

;; Calculate capitalization percentage
(define-private (calculate-caps-percentage (caps-chars uint) (total-chars uint))
  (if (is-eq total-chars u0)
    u0
    (/ (* caps-chars u100) total-chars)
  )
)

;; Calculate overall urgency score using weighted algorithm
(define-private (calculate-urgency-score
    (emoji-density uint)
    (caps-percentage uint)
    (content-length uint))
  (let
    (
      (emoji-score (/ (* emoji-density emoji-weight) u100))
      (caps-score (/ (* caps-percentage caps-weight) u100))
      (length-score (calculate-length-score content-length))
      (total-score (+ emoji-score (+ caps-score length-score)))
    )
    (if (> total-score max-urgency-score)
      max-urgency-score
      total-score
    )
  )
)

;; Calculate length-based score component
(define-private (calculate-length-score (content-length uint))
  (if (< content-length u50)
    (/ (* length-weight u80) u100)
    (if (< content-length u200)
      (/ (* length-weight u50) u100)
      (/ (* length-weight u20) u100)
    )
  )
)

;; Convert numeric score to urgency level string
(define-private (score-to-level (score uint))
  (if (>= score u90)
    "critical"
    (if (>= score u75)
      "high"
      (if (>= score u50)
        "medium"
        (if (>= score u25)
          "low"
          "minimal"
        )
      )
    )
  )
)

;; Update user classification count
(define-private (update-user-count (user principal))
  (let
    (
      (current-count (get count (get-user-classification-count user)))
    )
    (map-set user-classification-count
      { user: user }
      { count: (+ current-count u1) }
    )
  )
)

