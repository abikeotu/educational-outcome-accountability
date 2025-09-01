;; Educational Outcome Accountability System - Student Achievement Tracking
;; Contract for managing student academic performance and achievements
;; Version: 1.0.0

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-STUDENT-EXISTS (err u101))
(define-constant ERR-STUDENT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-SCORE (err u103))
(define-constant ERR-INVALID-SEMESTER (err u104))
(define-constant ERR-INSUFFICIENT-DATA (err u105))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures
(define-map students
  { student-id: (string-ascii 64) }
  {
    student-hash: (buff 32),
    major: (string-ascii 100),
    enrollment-year: uint,
    total-credits: uint,
    cumulative-gpa: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map academic-records
  { student-id: (string-ascii 64), semester: (string-ascii 20), course-id: (string-ascii 20) }
  {
    score: uint,
    credits: uint,
    grade-points: uint,
    submitted-at: uint,
    verified: bool
  }
)

(define-map semester-summary
  { student-id: (string-ascii 64), semester: (string-ascii 20) }
  {
    total-credits: uint,
    semester-gpa: uint,
    total-courses: uint,
    honors: bool
  }
)

(define-map achievement-milestones
  { student-id: (string-ascii 64), milestone-type: (string-ascii 50) }
  {
    achieved: bool,
    achievement-date: uint,
    description: (string-ascii 200)
  }
)

;; Data variables
(define-data-var total-students uint u0)
(define-data-var total-records uint u0)

;; Helper functions
(define-private (is-valid-score (score uint))
  (and (>= score u0) (<= score u100))
)

(define-private (calculate-grade-points (score uint) (credits uint))
  (if (>= score u90)
    (* credits u400)  ;; A = 4.0
    (if (>= score u80)
      (* credits u300)  ;; B = 3.0
      (if (>= score u70)
        (* credits u200)  ;; C = 2.0
        (if (>= score u60)
          (* credits u100)  ;; D = 1.0
          u0))))  ;; F = 0.0
)

(define-private (hash-student-info (student-id (string-ascii 64)))
  (sha256 (unwrap-panic (to-consensus-buff? student-id)))
)

;; Public functions

;; Register a new student
(define-public (register-student 
  (student-id (string-ascii 64))
  (major (string-ascii 100))
  (enrollment-year uint)
)
  (let (
    (existing-student (map-get? students { student-id: student-id }))
  )
    (asserts! (is-none existing-student) ERR-STUDENT-EXISTS)
    (asserts! (> enrollment-year u2000) (err u106))
    
    (map-set students
      { student-id: student-id }
      {
        student-hash: (hash-student-info student-id),
        major: major,
        enrollment-year: enrollment-year,
        total-credits: u0,
        cumulative-gpa: u0,
        is-active: true,
        created-at: block-height
      }
    )
    (var-set total-students (+ (var-get total-students) u1))
    (ok true)
  )
)

;; Submit academic score for a student
(define-public (submit-score
  (student-id (string-ascii 64))
  (semester (string-ascii 20))
  (course-id (string-ascii 20))
  (score uint)
  (credits uint)
)
  (let (
    (student-data (unwrap! (map-get? students { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
    (grade-points (calculate-grade-points score credits))
  )
    (asserts! (is-valid-score score) ERR-INVALID-SCORE)
    (asserts! (> credits u0) (err u107))
    (asserts! (get is-active student-data) (err u108))
    
    (map-set academic-records
      { student-id: student-id, semester: semester, course-id: course-id }
      {
        score: score,
        credits: credits,
        grade-points: grade-points,
        submitted-at: block-height,
        verified: false
      }
    )
    (var-set total-records (+ (var-get total-records) u1))
    (ok true)
  )
)

;; Verify an academic record
(define-public (verify-record
  (student-id (string-ascii 64))
  (semester (string-ascii 20))
  (course-id (string-ascii 20))
)
  (let (
    (record (unwrap! (map-get? academic-records 
      { student-id: student-id, semester: semester, course-id: course-id }
    ) ERR-STUDENT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set academic-records
      { student-id: student-id, semester: semester, course-id: course-id }
      (merge record { verified: true })
    )
    (ok true)
  )
)

;; Calculate and update semester GPA
(define-public (calculate-semester-gpa
  (student-id (string-ascii 64))
  (semester (string-ascii 20))
  (course-list (list 20 (string-ascii 20)))
)
  (let (
    (semester-data (fold calculate-semester-data course-list 
      { total-credits: u0, total-grade-points: u0, total-courses: u0 }
    ))
    (semester-gpa (if (> (get total-credits semester-data) u0)
      (/ (* (get total-grade-points semester-data) u100) (get total-credits semester-data))
      u0
    ))
  )
    (map-set semester-summary
      { student-id: student-id, semester: semester }
      {
        total-credits: (get total-credits semester-data),
        semester-gpa: semester-gpa,
        total-courses: (get total-courses semester-data),
        honors: (>= semester-gpa u350)
      }
    )
    (ok semester-gpa)
  )
)

;; Helper function for semester calculation
(define-private (calculate-semester-data
  (course-id (string-ascii 20))
  (acc { total-credits: uint, total-grade-points: uint, total-courses: uint })
)
  (let (
    (record (map-get? academic-records 
      { student-id: "", semester: "", course-id: course-id }
    ))
  )
    (match record
      some-record {
        total-credits: (+ (get total-credits acc) (get credits some-record)),
        total-grade-points: (+ (get total-grade-points acc) (get grade-points some-record)),
        total-courses: (+ (get total-courses acc) u1)
      }
      acc
    )
  )
)

;; Record achievement milestone
(define-public (record-achievement
  (student-id (string-ascii 64))
  (milestone-type (string-ascii 50))
  (description (string-ascii 200))
)
  (let (
    (student-data (unwrap! (map-get? students { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
  )
    (asserts! (get is-active student-data) (err u108))
    
    (map-set achievement-milestones
      { student-id: student-id, milestone-type: milestone-type }
      {
        achieved: true,
        achievement-date: block-height,
        description: description
      }
    )
    (ok true)
  )
)

;; Update student status
(define-public (update-student-status
  (student-id (string-ascii 64))
  (is-active bool)
)
  (let (
    (student-data (unwrap! (map-get? students { student-id: student-id }) ERR-STUDENT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set students
      { student-id: student-id }
      (merge student-data { is-active: is-active })
    )
    (ok true)
  )
)

;; Read-only functions

;; Get student information
(define-read-only (get-student (student-id (string-ascii 64)))
  (map-get? students { student-id: student-id })
)

;; Get academic record
(define-read-only (get-academic-record
  (student-id (string-ascii 64))
  (semester (string-ascii 20))
  (course-id (string-ascii 20))
)
  (map-get? academic-records 
    { student-id: student-id, semester: semester, course-id: course-id }
  )
)

;; Get semester summary
(define-read-only (get-semester-summary
  (student-id (string-ascii 64))
  (semester (string-ascii 20))
)
  (map-get? semester-summary { student-id: student-id, semester: semester })
)

;; Get achievement milestone
(define-read-only (get-achievement
  (student-id (string-ascii 64))
  (milestone-type (string-ascii 50))
)
  (map-get? achievement-milestones 
    { student-id: student-id, milestone-type: milestone-type }
  )
)

;; Get total number of students
(define-read-only (get-total-students)
  (var-get total-students)
)

;; Get total number of records
(define-read-only (get-total-records)
  (var-get total-records)
)

;; Check if student exists and is active
(define-read-only (is-student-active (student-id (string-ascii 64)))
  (match (map-get? students { student-id: student-id })
    student-data (get is-active student-data)
    false
  )
)

;; Calculate performance percentile (simplified)
(define-read-only (get-performance-percentile
  (student-id (string-ascii 64))
  (reference-gpa uint)
)
  (let (
    (student-data (unwrap! (map-get? students { student-id: student-id }) (some u0)))
    (student-gpa (get cumulative-gpa student-data))
  )
    (if (> student-gpa reference-gpa)
      (some u75)  ;; Above average
      (if (is-eq student-gpa reference-gpa)
        (some u50)  ;; Average
        (some u25)  ;; Below average
      )
    )
  )
)

;; Get student performance summary
(define-read-only (get-performance-summary (student-id (string-ascii 64)))
  (let (
    (student-data (map-get? students { student-id: student-id }))
  )
    (match student-data
      data (some {
        student-id: student-id,
        major: (get major data),
        enrollment-year: (get enrollment-year data),
        total-credits: (get total-credits data),
        cumulative-gpa: (get cumulative-gpa data),
        is-active: (get is-active data)
      })
      none
    )
  )
)


;; title: students-achievement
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

