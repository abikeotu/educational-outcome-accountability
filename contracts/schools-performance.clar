
;; Educational Outcome Accountability System - School Performance Management
;; Contract for managing school-wide performance metrics and resource allocation
;; Version: 1.0.0

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-SCHOOL-EXISTS (err u301))
(define-constant ERR-SCHOOL-NOT-FOUND (err u302))
(define-constant ERR-INVALID-BUDGET (err u303))
(define-constant ERR-INVALID-TARGET (err u304))
(define-constant ERR-INSUFFICIENT-FUNDS (err u305))
(define-constant ERR-PLAN-EXISTS (err u306))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map schools
  { school-id: (string-ascii 64) }
  {
    school-hash: (buff 32),
    name: (string-ascii 200),
    district: (string-ascii 100),
    school-type: (string-ascii 50),
    student-enrollment: uint,
    total-budget: uint,
    allocated-budget: uint,
    performance-score: uint,
    accreditation-status: (string-ascii 50),
    is-active: bool,
    created-at: uint
  }
)

(define-map annual-targets
  { school-id: (string-ascii 64), academic-year: uint, target-type: (string-ascii 50) }
  {
    target-value: uint,
    current-value: uint,
    target-description: (string-ascii 300),
    priority-level: uint,
    deadline: uint,
    achieved: bool,
    last-updated: uint
  }
)

(define-map budget-allocations
  { school-id: (string-ascii 64), budget-category: (string-ascii 100), academic-year: uint }
  {
    allocated-amount: uint,
    spent-amount: uint,
    approved-by: principal,
    allocation-date: uint,
    description: (string-ascii 300),
    is-emergency: bool
  }
)

(define-map improvement-plans
  { school-id: (string-ascii 64), plan-id: (string-ascii 50) }
  {
    plan-title: (string-ascii 200),
    focus-area: (string-ascii 100),
    objectives: (string-ascii 500),
    timeline: uint,
    budget-required: uint,
    success-metrics: (string-ascii 300),
    status: (string-ascii 50),
    created-at: uint,
    approved: bool
  }
)

(define-map stakeholder-reports
  { school-id: (string-ascii 64), report-period: (string-ascii 20), report-type: (string-ascii 50) }
  {
    report-hash: (buff 32),
    summary: (string-ascii 500),
    key-metrics: (string-ascii 300),
    published-date: uint,
    public-access: bool,
    report-author: principal
  }
)

;; Data variables
(define-data-var total-schools uint u0)
(define-data-var total-budget-allocations uint u0)
(define-data-var total-improvement-plans uint u0)

;; Helper functions
(define-private (is-valid-budget (amount uint))
  (> amount u0)
)

(define-private (hash-school-info (school-id (string-ascii 64)))
  (sha256 (unwrap-panic (to-consensus-buff? school-id)))
)

(define-private (calculate-performance-score
  (budget-efficiency uint)
  (target-achievement uint)
  (student-satisfaction uint)
)
  (let (
    (efficiency-component (* budget-efficiency u40))  ;; 40% weight
    (achievement-component (* target-achievement u35))  ;; 35% weight
    (satisfaction-component (* student-satisfaction u25))  ;; 25% weight
  )
    (/ (+ efficiency-component achievement-component satisfaction-component) u100)
  )
)

;; Public functions

;; Register a new school
(define-public (register-school
  (school-id (string-ascii 64))
  (name (string-ascii 200))
  (district (string-ascii 100))
  (school-type (string-ascii 50))
  (student-enrollment uint)
  (total-budget uint)
)
  (let (
    (existing-school (map-get? schools { school-id: school-id }))
  )
    (asserts! (is-none existing-school) ERR-SCHOOL-EXISTS)
    (asserts! (is-valid-budget total-budget) ERR-INVALID-BUDGET)
    (asserts! (> student-enrollment u0) (err u307))
    
    (map-set schools
      { school-id: school-id }
      {
        school-hash: (hash-school-info school-id),
        name: name,
        district: district,
        school-type: school-type,
        student-enrollment: student-enrollment,
        total-budget: total-budget,
        allocated-budget: u0,
        performance-score: u0,
        accreditation-status: "Pending",
        is-active: true,
        created-at: block-height
      }
    )
    (var-set total-schools (+ (var-get total-schools) u1))
    (ok true)
  )
)

;; Set annual targets
(define-public (set-annual-target
  (school-id (string-ascii 64))
  (academic-year uint)
  (target-type (string-ascii 50))
  (target-value uint)
  (target-description (string-ascii 300))
  (priority-level uint)
  (deadline uint)
)
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) ERR-SCHOOL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active school-data) (err u308))
    (asserts! (> target-value u0) ERR-INVALID-TARGET)
    (asserts! (and (>= priority-level u1) (<= priority-level u5)) (err u309))
    
    (map-set annual-targets
      { school-id: school-id, academic-year: academic-year, target-type: target-type }
      {
        target-value: target-value,
        current-value: u0,
        target-description: target-description,
        priority-level: priority-level,
        deadline: deadline,
        achieved: false,
        last-updated: block-height
      }
    )
    (ok true)
  )
)

;; Allocate budget
(define-public (allocate-budget
  (school-id (string-ascii 64))
  (budget-category (string-ascii 100))
  (academic-year uint)
  (allocated-amount uint)
  (description (string-ascii 300))
  (is-emergency bool)
)
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) ERR-SCHOOL-NOT-FOUND))
    (new-allocated (+ (get allocated-budget school-data) allocated-amount))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active school-data) (err u308))
    (asserts! (is-valid-budget allocated-amount) ERR-INVALID-BUDGET)
    (asserts! (<= new-allocated (get total-budget school-data)) ERR-INSUFFICIENT-FUNDS)
    
    (map-set budget-allocations
      { school-id: school-id, budget-category: budget-category, academic-year: academic-year }
      {
        allocated-amount: allocated-amount,
        spent-amount: u0,
        approved-by: tx-sender,
        allocation-date: block-height,
        description: description,
        is-emergency: is-emergency
      }
    )
    
    (map-set schools
      { school-id: school-id }
      (merge school-data { allocated-budget: new-allocated })
    )
    (var-set total-budget-allocations (+ (var-get total-budget-allocations) u1))
    (ok new-allocated)
  )
)

;; Record budget spending
(define-public (record-spending
  (school-id (string-ascii 64))
  (budget-category (string-ascii 100))
  (academic-year uint)
  (spent-amount uint)
)
  (let (
    (allocation (unwrap! (map-get? budget-allocations 
      { school-id: school-id, budget-category: budget-category, academic-year: academic-year }
    ) ERR-SCHOOL-NOT-FOUND))
    (new-spent (+ (get spent-amount allocation) spent-amount))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-spent (get allocated-amount allocation)) ERR-INSUFFICIENT-FUNDS)
    
    (map-set budget-allocations
      { school-id: school-id, budget-category: budget-category, academic-year: academic-year }
      (merge allocation { spent-amount: new-spent })
    )
    (ok new-spent)
  )
)

;; Create improvement plan
(define-public (create-improvement-plan
  (school-id (string-ascii 64))
  (plan-id (string-ascii 50))
  (plan-title (string-ascii 200))
  (focus-area (string-ascii 100))
  (objectives (string-ascii 500))
  (timeline uint)
  (budget-required uint)
  (success-metrics (string-ascii 300))
)
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) ERR-SCHOOL-NOT-FOUND))
    (existing-plan (map-get? improvement-plans { school-id: school-id, plan-id: plan-id }))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active school-data) (err u308))
    (asserts! (is-none existing-plan) ERR-PLAN-EXISTS)
    (asserts! (> timeline block-height) (err u310))
    
    (map-set improvement-plans
      { school-id: school-id, plan-id: plan-id }
      {
        plan-title: plan-title,
        focus-area: focus-area,
        objectives: objectives,
        timeline: timeline,
        budget-required: budget-required,
        success-metrics: success-metrics,
        status: "Draft",
        created-at: block-height,
        approved: false
      }
    )
    (var-set total-improvement-plans (+ (var-get total-improvement-plans) u1))
    (ok true)
  )
)

;; Approve improvement plan
(define-public (approve-improvement-plan
  (school-id (string-ascii 64))
  (plan-id (string-ascii 50))
)
  (let (
    (plan (unwrap! (map-get? improvement-plans 
      { school-id: school-id, plan-id: plan-id }
    ) ERR-SCHOOL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set improvement-plans
      { school-id: school-id, plan-id: plan-id }
      (merge plan { approved: true, status: "Approved" })
    )
    (ok true)
  )
)

;; Publish stakeholder report
(define-public (publish-stakeholder-report
  (school-id (string-ascii 64))
  (report-period (string-ascii 20))
  (report-type (string-ascii 50))
  (report-hash (buff 32))
  (summary (string-ascii 500))
  (key-metrics (string-ascii 300))
  (public-access bool)
)
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) ERR-SCHOOL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active school-data) (err u308))
    
    (map-set stakeholder-reports
      { school-id: school-id, report-period: report-period, report-type: report-type }
      {
        report-hash: report-hash,
        summary: summary,
        key-metrics: key-metrics,
        published-date: block-height,
        public-access: public-access,
        report-author: tx-sender
      }
    )
    (ok true)
  )
)

;; Update target progress
(define-public (update-target-progress
  (school-id (string-ascii 64))
  (academic-year uint)
  (target-type (string-ascii 50))
  (current-value uint)
)
  (let (
    (target (unwrap! (map-get? annual-targets 
      { school-id: school-id, academic-year: academic-year, target-type: target-type }
    ) ERR-SCHOOL-NOT-FOUND))
    (achieved (>= current-value (get target-value target)))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set annual-targets
      { school-id: school-id, academic-year: academic-year, target-type: target-type }
      (merge target { 
        current-value: current-value, 
        achieved: achieved, 
        last-updated: block-height 
      })
    )
    (ok achieved)
  )
)

;; Update school performance score
(define-public (update-performance-score
  (school-id (string-ascii 64))
  (budget-efficiency uint)
  (target-achievement uint)
  (student-satisfaction uint)
)
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) ERR-SCHOOL-NOT-FOUND))
    (performance-score (calculate-performance-score 
      budget-efficiency target-achievement student-satisfaction
    ))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active school-data) (err u308))
    
    (map-set schools
      { school-id: school-id }
      (merge school-data { performance-score: performance-score })
    )
    (ok performance-score)
  )
)

;; Update accreditation status
(define-public (update-accreditation-status
  (school-id (string-ascii 64))
  (new-status (string-ascii 50))
)
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) ERR-SCHOOL-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set schools
      { school-id: school-id }
      (merge school-data { accreditation-status: new-status })
    )
    (ok true)
  )
)

;; Read-only functions

;; Get school information
(define-read-only (get-school (school-id (string-ascii 64)))
  (map-get? schools { school-id: school-id })
)

;; Get annual target
(define-read-only (get-annual-target
  (school-id (string-ascii 64))
  (academic-year uint)
  (target-type (string-ascii 50))
)
  (map-get? annual-targets 
    { school-id: school-id, academic-year: academic-year, target-type: target-type }
  )
)

;; Get budget allocation
(define-read-only (get-budget-allocation
  (school-id (string-ascii 64))
  (budget-category (string-ascii 100))
  (academic-year uint)
)
  (map-get? budget-allocations 
    { school-id: school-id, budget-category: budget-category, academic-year: academic-year }
  )
)

;; Get improvement plan
(define-read-only (get-improvement-plan
  (school-id (string-ascii 64))
  (plan-id (string-ascii 50))
)
  (map-get? improvement-plans { school-id: school-id, plan-id: plan-id })
)

;; Get stakeholder report
(define-read-only (get-stakeholder-report
  (school-id (string-ascii 64))
  (report-period (string-ascii 20))
  (report-type (string-ascii 50))
)
  (map-get? stakeholder-reports 
    { school-id: school-id, report-period: report-period, report-type: report-type }
  )
)

;; Get total schools count
(define-read-only (get-total-schools)
  (var-get total-schools)
)

;; Get budget utilization ratio
(define-read-only (get-budget-utilization (school-id (string-ascii 64)))
  (let (
    (school-data (unwrap! (map-get? schools { school-id: school-id }) (some u0)))
    (total-budget (get total-budget school-data))
    (allocated-budget (get allocated-budget school-data))
  )
    (if (> total-budget u0)
      (some (/ (* allocated-budget u100) total-budget))
      (some u0)
    )
  )
)

;; Get school performance summary
(define-read-only (get-performance-summary (school-id (string-ascii 64)))
  (let (
    (school-data (map-get? schools { school-id: school-id }))
  )
    (match school-data
      data (some {
        school-id: school-id,
        name: (get name data),
        district: (get district data),
        student-enrollment: (get student-enrollment data),
        performance-score: (get performance-score data),
        accreditation-status: (get accreditation-status data),
        budget-utilization: (if (> (get total-budget data) u0)
          (/ (* (get allocated-budget data) u100) (get total-budget data))
          u0
        )
      })
      none
    )
  )
)

;; Check if school is active
(define-read-only (is-school-active (school-id (string-ascii 64)))
  (match (map-get? schools { school-id: school-id })
    school-data (get is-active school-data)
    false
  )
)

