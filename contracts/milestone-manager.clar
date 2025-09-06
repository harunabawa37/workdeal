
;; title: milestone-manager
;; version: 1.0.0
;; summary: Advanced milestone tracking and management system for job contracts
;; description: Manages milestone lifecycles, disputes, time tracking, and payment releases

;; traits
;;

;; token definitions
;;

;; constants
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_MILESTONE_NOT_FOUND (err u404))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_MILESTONE_COMPLETED (err u409))
(define-constant ERR_DEADLINE_PASSED (err u408))
(define-constant ERR_PAYMENT_FAILED (err u402))
(define-constant ERR_DISPUTE_ALREADY_OPEN (err u410))
(define-constant ERR_NO_WORK_SUBMITTED (err u411))
(define-constant ERR_INSUFFICIENT_TIME (err u412))
(define-constant ERR_CONTRACT_NOT_FOUND (err u413))
(define-constant ERR_INVALID_STATUS (err u414))

;; Milestone status constants
(define-constant MILESTONE_STATUS_PENDING u0)
(define-constant MILESTONE_STATUS_IN_PROGRESS u1)
(define-constant MILESTONE_STATUS_SUBMITTED u2)
(define-constant MILESTONE_STATUS_COMPLETED u3)
(define-constant MILESTONE_STATUS_DISPUTED u4)
(define-constant MILESTONE_STATUS_OVERDUE u5)

;; Dispute status constants
(define-constant DISPUTE_STATUS_OPEN u0)
(define-constant DISPUTE_STATUS_UNDER_REVIEW u1)
(define-constant DISPUTE_STATUS_RESOLVED_CLIENT u2)
(define-constant DISPUTE_STATUS_RESOLVED_FREELANCER u3)
(define-constant DISPUTE_STATUS_CLOSED u4)

;; Time constants (in blocks)
(define-constant BLOCKS_PER_DAY u144) ;; Assuming 10-minute block times
(define-constant DEFAULT_MILESTONE_DEADLINE (* BLOCKS_PER_DAY u7)) ;; 7 days default
(define-constant DISPUTE_RESOLUTION_TIME (* BLOCKS_PER_DAY u3)) ;; 3 days for dispute resolution

;; data vars
(define-data-var milestone-dispute-nonce uint u0)
(define-data-var total-milestones-created uint u0)
(define-data-var total-disputes uint u0)

;; data maps
(define-map milestone-details
    { contract-id: uint, milestone-index: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 300),
        payment-amount: uint,
        deadline: uint,
        status: uint,
        created-at: uint,
        started-at: (optional uint),
        submitted-at: (optional uint),
        completed-at: (optional uint),
        estimated-hours: uint,
        actual-hours: (optional uint),
        difficulty-level: uint, ;; 1-5 scale
        priority: uint, ;; 1-5 scale
        tags: (list 5 (string-ascii 20))
    }
)

(define-map milestone-work-submissions
    { contract-id: uint, milestone-index: uint }
    {
        work-description: (string-ascii 500),
        deliverable-links: (list 3 (string-ascii 100)),
        submission-notes: (string-ascii 200),
        hours-worked: uint,
        submitted-by: principal,
        submission-timestamp: uint,
        revision-count: uint
    }
)

(define-map milestone-disputes
    uint ;; dispute-id
    {
        contract-id: uint,
        milestone-index: uint,
        raised-by: principal, ;; client or freelancer
        dispute-reason: (string-ascii 300),
        dispute-details: (string-ascii 500),
        status: uint,
        created-at: uint,
        resolved-at: (optional uint),
        resolution-notes: (optional (string-ascii 300)),
        resolved-in-favor-of: (optional principal)
    }
)

(define-map milestone-feedback
    { contract-id: uint, milestone-index: uint }
    {
        client-rating: (optional uint), ;; 1-5 stars
        freelancer-rating: (optional uint), ;; 1-5 stars
        client-feedback: (optional (string-ascii 300)),
        freelancer-feedback: (optional (string-ascii 300)),
        quality-score: (optional uint), ;; 1-100
        timeliness-score: (optional uint), ;; 1-100
        communication-score: (optional uint) ;; 1-100
    }
)

(define-map milestone-revisions
    { contract-id: uint, milestone-index: uint, revision-number: uint }
    {
        revision-description: (string-ascii 300),
        requested-by: principal,
        requested-at: uint,
        completed-at: (optional uint),
        revision-notes: (string-ascii 200)
    }
)

(define-map contract-milestone-stats
    uint ;; contract-id
    {
        total-milestones: uint,
        completed-milestones: uint,
        disputed-milestones: uint,
        overdue-milestones: uint,
        average-completion-time: uint,
        total-revision-requests: uint
    }
)

;; public functions

;; Create detailed milestone with enhanced metadata
(define-public (create-milestone (contract-id uint)
                                (milestone-index uint)
                                (title (string-ascii 100))
                                (description (string-ascii 300))
                                (payment-amount uint)
                                (estimated-hours uint)
                                (difficulty-level uint)
                                (priority uint)
                                (deadline-days uint)
                                (tags (list 5 (string-ascii 20))))
    (let 
        (
            (current-block u1000)
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (deadline (+ current-block (* deadline-days BLOCKS_PER_DAY)))
        )
        ;; Validate inputs
        (asserts! (> payment-amount u0) ERR_INVALID_INPUT)
        (asserts! (and (>= difficulty-level u1) (<= difficulty-level u5)) ERR_INVALID_INPUT)
        (asserts! (and (>= priority u1) (<= priority u5)) ERR_INVALID_INPUT)
        (asserts! (> deadline-days u0) ERR_INVALID_INPUT)
        (asserts! (> estimated-hours u0) ERR_INVALID_INPUT)
        
        ;; Create milestone
        (map-set milestone-details milestone-key
            {
                title: title,
                description: description,
                payment-amount: payment-amount,
                deadline: deadline,
                status: MILESTONE_STATUS_PENDING,
                created-at: current-block,
                started-at: none,
                submitted-at: none,
                completed-at: none,
                estimated-hours: estimated-hours,
                actual-hours: none,
                difficulty-level: difficulty-level,
                priority: priority,
                tags: tags
            }
        )
        
        ;; Initialize feedback map
        (map-set milestone-feedback milestone-key
            {
                client-rating: none,
                freelancer-rating: none,
                client-feedback: none,
                freelancer-feedback: none,
                quality-score: none,
                timeliness-score: none,
                communication-score: none
            }
        )
        
        ;; Update counters
        (var-set total-milestones-created (+ (var-get total-milestones-created) u1))
        
        (ok true)
    )
)

;; Start working on milestone
(define-public (start-milestone (contract-id uint) (milestone-index uint))
    (let 
        (
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? milestone-details milestone-key) ERR_MILESTONE_NOT_FOUND))
            (current-block u1000)
        )
        ;; Validate milestone status
        (asserts! (is-eq (get status milestone-data) MILESTONE_STATUS_PENDING) ERR_INVALID_STATUS)
        (asserts! (< current-block (get deadline milestone-data)) ERR_DEADLINE_PASSED)
        
        ;; Update milestone to in-progress
        (map-set milestone-details milestone-key
            (merge milestone-data {
                status: MILESTONE_STATUS_IN_PROGRESS,
                started-at: (some current-block)
            })
        )
        
        (ok true)
    )
)

;; Submit work with detailed information
(define-public (submit-milestone-work-detailed (contract-id uint)
                                              (milestone-index uint)
                                              (work-description (string-ascii 500))
                                              (deliverable-links (list 3 (string-ascii 100)))
                                              (submission-notes (string-ascii 200))
                                              (hours-worked uint))
    (let 
        (
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? milestone-details milestone-key) ERR_MILESTONE_NOT_FOUND))
            (current-block u1000)
            (current-submission (map-get? milestone-work-submissions milestone-key))
        )
        ;; Validate milestone status
        (asserts! (or (is-eq (get status milestone-data) MILESTONE_STATUS_IN_PROGRESS)
                     (is-eq (get status milestone-data) MILESTONE_STATUS_SUBMITTED)) ERR_INVALID_STATUS)
        (asserts! (> hours-worked u0) ERR_INVALID_INPUT)
        
        ;; Create or update work submission
        (map-set milestone-work-submissions milestone-key
            {
                work-description: work-description,
                deliverable-links: deliverable-links,
                submission-notes: submission-notes,
                hours-worked: hours-worked,
                submitted-by: tx-sender,
                submission-timestamp: current-block,
                revision-count: (match current-submission
                    submission (+ (get revision-count submission) u1)
                    u0)
            }
        )
        
        ;; Update milestone status
        (map-set milestone-details milestone-key
            (merge milestone-data {
                status: MILESTONE_STATUS_SUBMITTED,
                submitted-at: (some current-block),
                actual-hours: (some hours-worked)
            })
        )
        
        (ok true)
    )
)

;; Request revision
(define-public (request-milestone-revision (contract-id uint)
                                          (milestone-index uint)
                                          (revision-description (string-ascii 300))
                                          (revision-notes (string-ascii 200)))
    (let 
        (
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? milestone-details milestone-key) ERR_MILESTONE_NOT_FOUND))
            (current-submission (unwrap! (map-get? milestone-work-submissions milestone-key) ERR_NO_WORK_SUBMITTED))
            (current-block u1000)
            (revision-number (+ (get revision-count current-submission) u1))
        )
        ;; Validate milestone status
        (asserts! (is-eq (get status milestone-data) MILESTONE_STATUS_SUBMITTED) ERR_INVALID_STATUS)
        
        ;; Create revision request
        (map-set milestone-revisions 
            { contract-id: contract-id, milestone-index: milestone-index, revision-number: revision-number }
            {
                revision-description: revision-description,
                requested-by: tx-sender,
                requested-at: current-block,
                completed-at: none,
                revision-notes: revision-notes
            }
        )
        
        ;; Update milestone status back to in-progress
        (map-set milestone-details milestone-key
            (merge milestone-data {
                status: MILESTONE_STATUS_IN_PROGRESS
            })
        )
        
        (ok revision-number)
    )
)

;; Raise dispute
(define-public (raise-milestone-dispute (contract-id uint)
                                       (milestone-index uint)
                                       (dispute-reason (string-ascii 300))
                                       (dispute-details (string-ascii 500)))
    (let 
        (
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? milestone-details milestone-key) ERR_MILESTONE_NOT_FOUND))
            (new-dispute-id (+ (var-get milestone-dispute-nonce) u1))
            (current-block u1000)
        )
        ;; Validate milestone is not already completed
        (asserts! (not (is-eq (get status milestone-data) MILESTONE_STATUS_COMPLETED)) ERR_MILESTONE_COMPLETED)
        
        ;; Create dispute
        (map-set milestone-disputes new-dispute-id
            {
                contract-id: contract-id,
                milestone-index: milestone-index,
                raised-by: tx-sender,
                dispute-reason: dispute-reason,
                dispute-details: dispute-details,
                status: DISPUTE_STATUS_OPEN,
                created-at: current-block,
                resolved-at: none,
                resolution-notes: none,
                resolved-in-favor-of: none
            }
        )
        
        ;; Update milestone status
        (map-set milestone-details milestone-key
            (merge milestone-data {
                status: MILESTONE_STATUS_DISPUTED
            })
        )
        
        ;; Update counters
        (var-set milestone-dispute-nonce new-dispute-id)
        (var-set total-disputes (+ (var-get total-disputes) u1))
        
        (ok new-dispute-id)
    )
)

;; Submit feedback after milestone completion
(define-public (submit-milestone-feedback (contract-id uint)
                                         (milestone-index uint)
                                         (rating uint)
                                         (feedback-text (string-ascii 300))
                                         (quality-score uint)
                                         (timeliness-score uint)
                                         (communication-score uint))
    (let 
        (
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? milestone-details milestone-key) ERR_MILESTONE_NOT_FOUND))
            (current-feedback (unwrap! (map-get? milestone-feedback milestone-key) ERR_MILESTONE_NOT_FOUND))
        )
        ;; Validate inputs
        (asserts! (is-eq (get status milestone-data) MILESTONE_STATUS_COMPLETED) ERR_INVALID_STATUS)
        (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
        (asserts! (and (>= quality-score u1) (<= quality-score u100)) ERR_INVALID_INPUT)
        (asserts! (and (>= timeliness-score u1) (<= timeliness-score u100)) ERR_INVALID_INPUT)
        (asserts! (and (>= communication-score u1) (<= communication-score u100)) ERR_INVALID_INPUT)
        
        ;; Update feedback based on who is submitting
        ;; Note: In a real implementation, you'd check if tx-sender is client or freelancer
        (map-set milestone-feedback milestone-key
            (merge current-feedback {
                client-rating: (some rating),
                client-feedback: (some feedback-text),
                quality-score: (some quality-score),
                timeliness-score: (some timeliness-score),
                communication-score: (some communication-score)
            })
        )
        
        (ok true)
    )
)

;; read only functions

(define-read-only (get-milestone-details (contract-id uint) (milestone-index uint))
    (map-get? milestone-details { contract-id: contract-id, milestone-index: milestone-index })
)

(define-read-only (get-milestone-submission (contract-id uint) (milestone-index uint))
    (map-get? milestone-work-submissions { contract-id: contract-id, milestone-index: milestone-index })
)

(define-read-only (get-milestone-feedback (contract-id uint) (milestone-index uint))
    (map-get? milestone-feedback { contract-id: contract-id, milestone-index: milestone-index })
)

(define-read-only (get-dispute-details (dispute-id uint))
    (map-get? milestone-disputes dispute-id)
)

(define-read-only (get-milestone-revision (contract-id uint) (milestone-index uint) (revision-number uint))
    (map-get? milestone-revisions { contract-id: contract-id, milestone-index: milestone-index, revision-number: revision-number })
)

(define-read-only (is-milestone-overdue (contract-id uint) (milestone-index uint))
    (match (map-get? milestone-details { contract-id: contract-id, milestone-index: milestone-index })
        milestone-data 
            (let ((current-block u1000))
                (and (> current-block (get deadline milestone-data))
                     (not (is-eq (get status milestone-data) MILESTONE_STATUS_COMPLETED))))
        false
    )
)

(define-read-only (get-contract-milestone-summary (contract-id uint))
    (map-get? contract-milestone-stats contract-id)
)

(define-read-only (get-total-milestones)
    (var-get total-milestones-created)
)

(define-read-only (get-total-disputes)
    (var-get total-disputes)
)

;; private functions

(define-private (calculate-completion-time (started-at uint) (completed-at uint))
    (- completed-at started-at)
)

(define-private (is-milestone-deadline-approaching (deadline uint) (warning-days uint))
    (let ((current-block u1000)
          (warning-block (- deadline (* warning-days BLOCKS_PER_DAY))))
        (>= current-block warning-block)
    )
)

