
;; Educational Outcome Accountability System - Teacher Effectiveness Tracking
;; Contract for managing teacher performance and professional development
;; Version: 1.0.0

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-TEACHER-EXISTS (err u201))
(define-constant ERR-TEACHER-NOT-FOUND (err u202))
(define-constant ERR-INVALID-RATING (err u203))
(define-constant ERR-INVALID-HOURS (err u204))
(define-constant ERR-EVALUATION-EXISTS (err u205))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map teachers
  { teacher-id: (string-ascii 64) }
  {
    teacher-hash: (buff 32),
    name: (string-ascii 100),
    department: (string-ascii 100),
    hire-date: uint,
    certification-level: (string-ascii 50),
    total-pd-hours: uint,
    effectiveness-score: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map evaluations
  { teacher-id: (string-ascii 64), evaluation-period: (string-ascii 20), evaluator-id: (string-ascii 64) }
  {
    teaching-quality: uint,
    student-engagement: uint,
    classroom-management: uint,
    curriculum-knowledge: uint,
    professional-growth: uint,
    overall-rating: uint,
    comments: (string-ascii 500),
    evaluation-date: uint,
    verified: bool
  }
)

(define-map professional-development
  { teacher-id: (string-ascii 64), activity-id: (string-ascii 50) }
  {
    activity-type: (string-ascii 100),
    provider: (string-ascii 100),
    hours-completed: uint,
    completion-date: uint,
    certificate-hash: (buff 32),
    approved: bool
  }
)

(define-map teacher-metrics
  { teacher-id: (string-ascii 64), academic-year: uint }
  {
    total-evaluations: uint,
    average-rating: uint,
    pd-hours-completed: uint,
    student-satisfaction: uint,
    improvement-goals-met: uint,
    effectiveness-index: uint
  }
)

;; Data variables
(define-data-var total-teachers uint u0)
(define-data-var total-evaluations uint u0)
(define-data-var total-pd-activities uint u0)

;; Helper functions
(define-private (is-valid-rating (rating uint))
  (and (>= rating u1) (<= rating u5))
)

(define-private (calculate-overall-rating
  (teaching-quality uint)
  (student-engagement uint)
  (classroom-management uint)
  (curriculum-knowledge uint)
  (professional-growth uint)
)
  (/ (+ teaching-quality student-engagement classroom-management curriculum-knowledge professional-growth) u5)
)

(define-private (hash-teacher-info (teacher-id (string-ascii 64)))
  (sha256 (unwrap-panic (to-consensus-buff? teacher-id)))
)

(define-private (calculate-effectiveness-index
  (average-rating uint)
  (pd-hours uint)
  (student-satisfaction uint)
)
  (let (
    (rating-component (* average-rating u40))  ;; 40% weight
    (capped-pd-hours (if (> pd-hours u100) u100 pd-hours))  ;; Cap at 100 hours
    (pd-component (* capped-pd-hours u30))  ;; 30% weight
    (satisfaction-component (* student-satisfaction u30))  ;; 30% weight
  )
    (/ (+ rating-component pd-component satisfaction-component) u100)
  )
)

;; Public functions

;; Register a new teacher
(define-public (register-teacher
  (teacher-id (string-ascii 64))
  (name (string-ascii 100))
  (department (string-ascii 100))
  (certification-level (string-ascii 50))
)
  (let (
    (existing-teacher (map-get? teachers { teacher-id: teacher-id }))
  )
    (asserts! (is-none existing-teacher) ERR-TEACHER-EXISTS)
    
    (map-set teachers
      { teacher-id: teacher-id }
      {
        teacher-hash: (hash-teacher-info teacher-id),
        name: name,
        department: department,
        hire-date: block-height,
        certification-level: certification-level,
        total-pd-hours: u0,
        effectiveness-score: u0,
        is-active: true,
        created-at: block-height
      }
    )
    (var-set total-teachers (+ (var-get total-teachers) u1))
    (ok true)
  )
)

;; Submit teacher evaluation
(define-public (submit-evaluation
  (teacher-id (string-ascii 64))
  (evaluation-period (string-ascii 20))
  (evaluator-id (string-ascii 64))
  (teaching-quality uint)
  (student-engagement uint)
  (classroom-management uint)
  (curriculum-knowledge uint)
  (professional-growth uint)
  (comments (string-ascii 500))
)
  (let (
    (teacher-data (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
    (overall-rating (calculate-overall-rating 
      teaching-quality student-engagement classroom-management 
      curriculum-knowledge professional-growth
    ))
    (existing-eval (map-get? evaluations 
      { teacher-id: teacher-id, evaluation-period: evaluation-period, evaluator-id: evaluator-id }
    ))
  )
    (asserts! (get is-active teacher-data) (err u208))
    (asserts! (is-valid-rating teaching-quality) ERR-INVALID-RATING)
    (asserts! (is-valid-rating student-engagement) ERR-INVALID-RATING)
    (asserts! (is-valid-rating classroom-management) ERR-INVALID-RATING)
    (asserts! (is-valid-rating curriculum-knowledge) ERR-INVALID-RATING)
    (asserts! (is-valid-rating professional-growth) ERR-INVALID-RATING)
    (asserts! (is-none existing-eval) ERR-EVALUATION-EXISTS)
    
    (map-set evaluations
      { teacher-id: teacher-id, evaluation-period: evaluation-period, evaluator-id: evaluator-id }
      {
        teaching-quality: teaching-quality,
        student-engagement: student-engagement,
        classroom-management: classroom-management,
        curriculum-knowledge: curriculum-knowledge,
        professional-growth: professional-growth,
        overall-rating: overall-rating,
        comments: comments,
        evaluation-date: block-height,
        verified: false
      }
    )
    (var-set total-evaluations (+ (var-get total-evaluations) u1))
    (ok overall-rating)
  )
)

;; Log professional development activity
(define-public (log-pd-activity
  (teacher-id (string-ascii 64))
  (activity-id (string-ascii 50))
  (activity-type (string-ascii 100))
  (provider (string-ascii 100))
  (hours-completed uint)
  (certificate-hash (buff 32))
)
  (let (
    (teacher-data (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
    (new-total-hours (+ (get total-pd-hours teacher-data) hours-completed))
  )
    (asserts! (get is-active teacher-data) (err u208))
    (asserts! (> hours-completed u0) ERR-INVALID-HOURS)
    
    (map-set professional-development
      { teacher-id: teacher-id, activity-id: activity-id }
      {
        activity-type: activity-type,
        provider: provider,
        hours-completed: hours-completed,
        completion-date: block-height,
        certificate-hash: certificate-hash,
        approved: false
      }
    )
    
    (map-set teachers
      { teacher-id: teacher-id }
      (merge teacher-data { total-pd-hours: new-total-hours })
    )
    (var-set total-pd-activities (+ (var-get total-pd-activities) u1))
    (ok new-total-hours)
  )
)

;; Approve professional development activity
(define-public (approve-pd-activity
  (teacher-id (string-ascii 64))
  (activity-id (string-ascii 50))
)
  (let (
    (pd-activity (unwrap! (map-get? professional-development 
      { teacher-id: teacher-id, activity-id: activity-id }
    ) ERR-TEACHER-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set professional-development
      { teacher-id: teacher-id, activity-id: activity-id }
      (merge pd-activity { approved: true })
    )
    (ok true)
  )
)

;; Update teacher effectiveness score
(define-public (update-effectiveness-score
  (teacher-id (string-ascii 64))
  (academic-year uint)
  (average-rating uint)
  (student-satisfaction uint)
  (goals-met uint)
)
  (let (
    (teacher-data (unwrap! (map-get? teachers { teacher-id: teacher-id }) ERR-TEACHER-NOT-FOUND))
    (effectiveness-index (calculate-effectiveness-index 
      average-rating (get total-pd-hours teacher-data) student-satisfaction
    ))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active teacher-data) (err u208))
    
    (map-set teacher-metrics
      { teacher-id: teacher-id, academic-year: academic-year }
      {
        total-evaluations: u1,
        average-rating: average-rating,
        pd-hours-completed: (get total-pd-hours teacher-data),
        student-satisfaction: student-satisfaction,
        improvement-goals-met: goals-met,
        effectiveness-index: effectiveness-index
      }
    )
    
    (map-set teachers
      { teacher-id: teacher-id }
      (merge teacher-data { effectiveness-score: effectiveness-index })
    )
    (ok effectiveness-index)
  )
)

;; Read-only functions

;; Get teacher information
(define-read-only (get-teacher (teacher-id (string-ascii 64)))
  (map-get? teachers { teacher-id: teacher-id })
)

;; Get evaluation details
(define-read-only (get-evaluation
  (teacher-id (string-ascii 64))
  (evaluation-period (string-ascii 20))
  (evaluator-id (string-ascii 64))
)
  (map-get? evaluations 
    { teacher-id: teacher-id, evaluation-period: evaluation-period, evaluator-id: evaluator-id }
  )
)

;; Get professional development activity
(define-read-only (get-pd-activity
  (teacher-id (string-ascii 64))
  (activity-id (string-ascii 50))
)
  (map-get? professional-development 
    { teacher-id: teacher-id, activity-id: activity-id }
  )
)

;; Get teacher metrics for academic year
(define-read-only (get-teacher-metrics
  (teacher-id (string-ascii 64))
  (academic-year uint)
)
  (map-get? teacher-metrics { teacher-id: teacher-id, academic-year: academic-year })
)

;; Get total teachers count
(define-read-only (get-total-teachers)
  (var-get total-teachers)
)

;; Get total evaluations count
(define-read-only (get-total-evaluations)
  (var-get total-evaluations)
)

;; Get total PD activities count
(define-read-only (get-total-pd-activities)
  (var-get total-pd-activities)
)

;; Check if teacher is active
(define-read-only (is-teacher-active (teacher-id (string-ascii 64)))
  (match (map-get? teachers { teacher-id: teacher-id })
    teacher-data (get is-active teacher-data)
    false
  )
)

;; Get teacher effectiveness summary
(define-read-only (get-effectiveness-summary (teacher-id (string-ascii 64)))
  (let (
    (teacher-data (map-get? teachers { teacher-id: teacher-id }))
  )
    (match teacher-data
      data (some {
        teacher-id: teacher-id,
        name: (get name data),
        department: (get department data),
        certification-level: (get certification-level data),
        total-pd-hours: (get total-pd-hours data),
        effectiveness-score: (get effectiveness-score data),
        is-active: (get is-active data)
      })
      none
    )
  )
)

