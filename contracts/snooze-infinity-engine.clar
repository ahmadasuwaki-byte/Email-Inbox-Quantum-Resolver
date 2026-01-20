;; title: snooze-infinity-engine
;; version: 1.0.0
;; summary: Schedules emails to reappear at maximally inconvenient moments
;; description: Advanced temporal scheduling system that calculates optimal reappearance
;; times for snoozed emails based on user behavior patterns and inconvenience algorithms

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-time (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-already-snoozed (err u204))
(define-constant err-system-disabled (err u205))

;; Time constants (in blocks)
(define-constant blocks-per-hour u6)
(define-constant blocks-per-day u144)
(define-constant blocks-per-week u1008)
(define-constant max-snooze-duration u10080) ;; ~10 weeks

;; Inconvenience multipliers
(define-constant morning-multiplier u150)
(define-constant afternoon-multiplier u100)
(define-constant evening-multiplier u120)
(define-constant night-multiplier u80)

;; Data Variables
(define-data-var total-snoozes uint u0)
(define-data-var system-enabled bool true)
(define-data-var default-snooze-blocks uint u144) ;; 1 day default
(define-data-var inconvenience-factor uint u100)

;; Data Maps

;; Store snooze schedules with temporal metadata
(define-map snooze-schedules
  { email-id: (buff 32) }
  {
    snooze-until-block: uint,
    original-block: uint,
    snooze-count: uint,
    user: principal,
    inconvenience-score: uint,
    pattern-hash: (buff 32),
    is-active: bool,
    recurrence-interval: uint
  }
)

;; Track user snooze patterns
(define-map user-snooze-patterns
  { user: principal }
  {
    total-snoozes: uint,
    average-duration: uint,
    preferred-time-block: uint,
    inconvenience-tolerance: uint
  }
)

;; Store recurrence rules for infinite snoozing
(define-map recurrence-rules
  { rule-id: (buff 32) }
  {
    interval-blocks: uint,
    max-occurrences: uint,
    current-occurrence: uint,
    active: bool
  }
)

;; Track snooze history for behavioral analysis
(define-map snooze-history
  { email-id: (buff 32), occurrence: uint }
  {
    snoozed-at: uint,
    reappeared-at: uint,
    user-action: (string-ascii 20),
    inconvenience-rating: uint
  }
)

;; Time-based behavior patterns
(define-map time-block-patterns
  { time-block: uint }
  { activity-level: uint, inconvenience-weight: uint }
)

;; Public Functions

;; Schedule a snooze with calculated inconvenience timing
(define-public (schedule-snooze
    (email-id (buff 32))
    (desired-duration uint)
    (pattern-hash (buff 32)))
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
      (adjusted-duration (calculate-inconvenient-duration desired-duration caller))
      (snooze-target (+ current-block adjusted-duration))
      (inconvenience-calc (calculate-inconvenience-score adjusted-duration current-block))
    )
    (asserts! (var-get system-enabled) err-system-disabled)
    (asserts! (<= adjusted-duration max-snooze-duration) err-invalid-time)
    (asserts! (is-none (map-get? snooze-schedules { email-id: email-id })) err-already-snoozed)
    
    ;; Create snooze schedule
    (map-set snooze-schedules
      { email-id: email-id }
      {
        snooze-until-block: snooze-target,
        original-block: current-block,
        snooze-count: u1,
        user: caller,
        inconvenience-score: inconvenience-calc,
        pattern-hash: pattern-hash,
        is-active: true,
        recurrence-interval: u0
      }
    )
    
    ;; Update user patterns
    (update-user-pattern caller adjusted-duration)
    
    ;; Record in history
    (record-snooze-history email-id u1 current-block)
    
    ;; Increment total snoozes
    (var-set total-snoozes (+ (var-get total-snoozes) u1))
    
    (ok snooze-target)
  )
)

;; Reschedule existing snooze
(define-public (reschedule-snooze
    (email-id (buff 32))
    (new-duration uint))
  (let
    (
      (existing (unwrap! (map-get? snooze-schedules { email-id: email-id }) err-not-found))
      (caller tx-sender)
      (current-block stacks-block-height)
      (adjusted-duration (calculate-inconvenient-duration new-duration caller))
      (new-target (+ current-block adjusted-duration))
      (new-count (+ (get snooze-count existing) u1))
    )
    (asserts! (is-eq caller (get user existing)) err-unauthorized)
    (asserts! (get is-active existing) (err u206))
    
    ;; Update snooze schedule
    (map-set snooze-schedules
      { email-id: email-id }
      (merge existing {
        snooze-until-block: new-target,
        snooze-count: new-count,
        inconvenience-score: (calculate-inconvenience-score adjusted-duration current-block)
      })
    )
    
    ;; Record reschedule in history
    (record-snooze-history email-id new-count current-block)
    
    (ok new-target)
  )
)

;; Create infinite snooze with recurrence
(define-public (create-infinite-snooze
    (email-id (buff 32))
    (rule-id (buff 32))
    (interval-blocks uint)
    (max-occurrences uint))
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
      (first-target (+ current-block interval-blocks))
    )
    (asserts! (var-get system-enabled) err-system-disabled)
    (asserts! (<= interval-blocks max-snooze-duration) err-invalid-time)
    (asserts! (> max-occurrences u0) (err u207))
    
    ;; Create recurrence rule
    (map-set recurrence-rules
      { rule-id: rule-id }
      {
        interval-blocks: interval-blocks,
        max-occurrences: max-occurrences,
        current-occurrence: u1,
        active: true
      }
    )
    
    ;; Create initial snooze with recurrence
    (map-set snooze-schedules
      { email-id: email-id }
      {
        snooze-until-block: first-target,
        original-block: current-block,
        snooze-count: u1,
        user: caller,
        inconvenience-score: u100,
        pattern-hash: rule-id,
        is-active: true,
        recurrence-interval: interval-blocks
      }
    )
    
    (ok rule-id)
  )
)

;; Cancel active snooze
(define-public (cancel-snooze (email-id (buff 32)))
  (let
    (
      (existing (unwrap! (map-get? snooze-schedules { email-id: email-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get user existing)) err-unauthorized)
    
    (map-set snooze-schedules
      { email-id: email-id }
      (merge existing { is-active: false })
    )
    (ok true)
  )
)

;; Admin: Toggle system
(define-public (toggle-system)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set system-enabled (not (var-get system-enabled)))
    (ok (var-get system-enabled))
  )
)

;; Admin: Update inconvenience factor
(define-public (set-inconvenience-factor (new-factor uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set inconvenience-factor new-factor)
    (ok true)
  )
)

;; Read-Only Functions

;; Get snooze schedule details
(define-read-only (get-snooze-schedule (email-id (buff 32)))
  (map-get? snooze-schedules { email-id: email-id })
)

;; Get next appearance block
(define-read-only (get-next-appearance (email-id (buff 32)))
  (match (map-get? snooze-schedules { email-id: email-id })
    schedule (ok (get snooze-until-block schedule))
    err-not-found
  )
)

;; Check if email should reappear now
(define-read-only (should-reappear (email-id (buff 32)))
  (match (map-get? snooze-schedules { email-id: email-id })
    schedule (ok (and 
                   (get is-active schedule)
                   (>= stacks-block-height (get snooze-until-block schedule))))
    err-not-found
  )
)

;; Get user snooze pattern
(define-read-only (get-user-pattern (user principal))
  (map-get? user-snooze-patterns { user: user })
)

;; Get recurrence rule
(define-read-only (get-recurrence-rule (rule-id (buff 32)))
  (map-get? recurrence-rules { rule-id: rule-id })
)

;; Get total system snoozes
(define-read-only (get-total-snoozes)
  (ok (var-get total-snoozes))
)

;; Get snooze history entry
(define-read-only (get-snooze-history (email-id (buff 32)) (occurrence uint))
  (map-get? snooze-history { email-id: email-id, occurrence: occurrence })
)

;; Calculate blocks until reappearance
(define-read-only (blocks-until-reappearance (email-id (buff 32)))
  (let
    (
      (next-appearance (get-next-appearance email-id))
    )
    (match next-appearance
      target-block (ok (if (> target-block stacks-block-height)
                          (- target-block stacks-block-height)
                          u0))
      err-code (err err-code)
    )
  )
)

;; Private Functions

;; Calculate inconvenient duration based on user patterns
(define-private (calculate-inconvenient-duration (desired-duration uint) (user principal))
  (let
    (
      (user-pattern (get-user-pattern user))
      (base-duration desired-duration)
      (factor (var-get inconvenience-factor))
    )
    (match user-pattern
      pattern
        (let
          (
            (tolerance (get inconvenience-tolerance pattern))
            (adjusted (/ (* base-duration factor) u100))
          )
          (if (> tolerance u50)
            (+ adjusted (/ adjusted u2))
            adjusted
          )
        )
      base-duration
    )
  )
)

;; Calculate inconvenience score
(define-private (calculate-inconvenience-score (duration uint) (current-block uint))
  (let
    (
      (time-weight (get-time-block-weight current-block))
      (duration-factor (/ (* duration u100) blocks-per-day))
    )
    (/ (* time-weight duration-factor) u100)
  )
)

;; Get time-based inconvenience weight
(define-private (get-time-block-weight (block-num uint))
  (let
    (
      (day-position (mod block-num blocks-per-day))
    )
    (if (< day-position (* blocks-per-hour u6))
      night-multiplier
      (if (< day-position (* blocks-per-hour u12))
        morning-multiplier
        (if (< day-position (* blocks-per-hour u18))
          afternoon-multiplier
          evening-multiplier
        )
      )
    )
  )
)

;; Update user behavior pattern
(define-private (update-user-pattern (user principal) (duration uint))
  (let
    (
      (existing (get-user-pattern user))
    )
    (match existing
      pattern
        (let
          (
            (new-total (+ (get total-snoozes pattern) u1))
            (new-avg (/ (+ (* (get average-duration pattern) (get total-snoozes pattern)) duration) new-total))
          )
          (map-set user-snooze-patterns
            { user: user }
            (merge pattern {
              total-snoozes: new-total,
              average-duration: new-avg
            })
          )
        )
      (map-set user-snooze-patterns
        { user: user }
        {
          total-snoozes: u1,
          average-duration: duration,
          preferred-time-block: stacks-block-height,
          inconvenience-tolerance: u50
        }
      )
    )
  )
)

;; Record snooze in history
(define-private (record-snooze-history (email-id (buff 32)) (occurrence uint) (block-num uint))
  (map-set snooze-history
    { email-id: email-id, occurrence: occurrence }
    {
      snoozed-at: block-num,
      reappeared-at: u0,
      user-action: "snoozed",
      inconvenience-rating: u0
    }
  )
)

