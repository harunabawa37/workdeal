
;; title: job-contracts
;; version: 1.0.0
;; summary: NFT-based freelance contract system with escrow and milestone management
;; description: Core contract for creating, managing, and tracking freelance job contracts as NFTs

;; traits
;;

;; token definitions
(define-non-fungible-token job-contract-nft uint)

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_CONTRACT_NOT_FOUND (err u404))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u402))
(define-constant ERR_CONTRACT_ALREADY_ACCEPTED (err u409))
(define-constant ERR_CONTRACT_NOT_ACTIVE (err u410))
(define-constant ERR_INVALID_MILESTONE_COUNT (err u411))
(define-constant ERR_PAYMENT_TRANSFER_FAILED (err u412))
(define-constant ERR_CONTRACT_COMPLETED (err u413))
(define-constant ERR_MILESTONE_NOT_FOUND (err u414))
(define-constant ERR_MILESTONE_ALREADY_COMPLETED (err u415))

;; Contract status constants
(define-constant STATUS_OPEN u0)
(define-constant STATUS_ACCEPTED u1)
(define-constant STATUS_IN_PROGRESS u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_DISPUTED u4)
(define-constant STATUS_CANCELLED u5)

;; data vars
(define-data-var contract-id-nonce uint u0)
(define-data-var total-contracts uint u0)

;; data maps
(define-map job-contracts
    uint ;; contract-id
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        client: principal,
        freelancer: (optional principal),
        total-payment: uint,
        total-milestones: uint,
        completed-milestones: uint,
        status: uint,
        created-at: uint,
        accepted-at: (optional uint),
        completed-at: (optional uint),
        escrow-balance: uint
    }
)

(define-map contract-milestones
    { contract-id: uint, milestone-index: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 300),
        payment-amount: uint,
        completed: bool,
        completed-at: (optional uint),
        approved-by-client: bool,
        submitted-work: (optional (string-ascii 200))
    }
)

(define-map user-contract-counts
    principal
    { client-contracts: uint, freelancer-contracts: uint }
)

;; public functions

;; Create a new job contract
(define-public (create-job-contract (title (string-ascii 100)) 
                                    (description (string-ascii 500)) 
                                    (milestone-count uint) 
                                    (total-payment uint))
    (let 
        (
            (new-contract-id (+ (var-get contract-id-nonce) u1))
            (current-block u1000)
        )
        ;; Validate inputs
        (asserts! (> milestone-count u0) ERR_INVALID_MILESTONE_COUNT)
        (asserts! (> total-payment u0) ERR_INSUFFICIENT_PAYMENT)
        (asserts! (<= milestone-count u10) ERR_INVALID_MILESTONE_COUNT) ;; Max 10 milestones
        
        ;; Transfer payment to escrow
        (try! (stx-transfer? total-payment tx-sender (as-contract tx-sender)))
        
        ;; Create contract entry
        (map-set job-contracts new-contract-id
            {
                title: title,
                description: description,
                client: tx-sender,
                freelancer: none,
                total-payment: total-payment,
                total-milestones: milestone-count,
                completed-milestones: u0,
                status: STATUS_OPEN,
                created-at: current-block,
                accepted-at: none,
                completed-at: none,
                escrow-balance: total-payment
            }
        )
        
        ;; Mint NFT to client
        (try! (nft-mint? job-contract-nft new-contract-id tx-sender))
        
        ;; Update counters
        (var-set contract-id-nonce new-contract-id)
        (var-set total-contracts (+ (var-get total-contracts) u1))
        
        ;; Update user contract counts
        (let ((current-counts (default-to {client-contracts: u0, freelancer-contracts: u0} 
                                         (map-get? user-contract-counts tx-sender))))
            (map-set user-contract-counts tx-sender
                {
                    client-contracts: (+ (get client-contracts current-counts) u1),
                    freelancer-contracts: (get freelancer-contracts current-counts)
                }
            )
        )
        
        (ok new-contract-id)
    )
)

;; Accept a contract as a freelancer
(define-public (accept-contract (contract-id uint))
    (let 
        (
            (contract-data (unwrap! (map-get? job-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
            (current-block u1000)
        )
        ;; Check contract status
        (asserts! (is-eq (get status contract-data) STATUS_OPEN) ERR_CONTRACT_ALREADY_ACCEPTED)
        (asserts! (is-none (get freelancer contract-data)) ERR_CONTRACT_ALREADY_ACCEPTED)
        (asserts! (not (is-eq tx-sender (get client contract-data))) ERR_NOT_AUTHORIZED)
        
        ;; Update contract with freelancer
        (map-set job-contracts contract-id
            (merge contract-data {
                freelancer: (some tx-sender),
                status: STATUS_ACCEPTED,
                accepted-at: (some current-block)
            })
        )
        
        ;; Update freelancer contract counts
        (let ((current-counts (default-to {client-contracts: u0, freelancer-contracts: u0} 
                                         (map-get? user-contract-counts tx-sender))))
            (map-set user-contract-counts tx-sender
                {
                    client-contracts: (get client-contracts current-counts),
                    freelancer-contracts: (+ (get freelancer-contracts current-counts) u1)
                }
            )
        )
        
        (ok true)
    )
)

;; Add milestone to contract (only by client)
(define-public (add-milestone (contract-id uint) 
                             (milestone-title (string-ascii 100))
                             (milestone-description (string-ascii 300))
                             (payment-amount uint))
    (let 
        (
            (contract-data (unwrap! (map-get? job-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
            (milestone-index (get total-milestones contract-data))
        )
        ;; Only client can add milestones
        (asserts! (is-eq tx-sender (get client contract-data)) ERR_NOT_AUTHORIZED)
        (asserts! (< milestone-index u10) ERR_INVALID_MILESTONE_COUNT) ;; Max 10 milestones
        (asserts! (> payment-amount u0) ERR_INSUFFICIENT_PAYMENT)
        
        ;; Create milestone
        (map-set contract-milestones 
            { contract-id: contract-id, milestone-index: milestone-index }
            {
                title: milestone-title,
                description: milestone-description,
                payment-amount: payment-amount,
                completed: false,
                completed-at: none,
                approved-by-client: false,
                submitted-work: none
            }
        )
        
        (ok milestone-index)
    )
)

;; Submit work for milestone (freelancer only)
(define-public (submit-milestone-work (contract-id uint) 
                                     (milestone-index uint)
                                     (work-description (string-ascii 200)))
    (let 
        (
            (contract-data (unwrap! (map-get? job-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? contract-milestones milestone-key) ERR_MILESTONE_NOT_FOUND))
        )
        ;; Only assigned freelancer can submit work
        (asserts! (is-eq (some tx-sender) (get freelancer contract-data)) ERR_NOT_AUTHORIZED)
        (asserts! (not (get completed milestone-data)) ERR_MILESTONE_ALREADY_COMPLETED)
        
        ;; Update milestone with submitted work
        (map-set contract-milestones milestone-key
            (merge milestone-data {
                submitted-work: (some work-description)
            })
        )
        
        (ok true)
    )
)

;; Approve milestone and release payment (client only)
(define-public (approve-milestone (contract-id uint) (milestone-index uint))
    (let 
        (
            (contract-data (unwrap! (map-get? job-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
            (milestone-key { contract-id: contract-id, milestone-index: milestone-index })
            (milestone-data (unwrap! (map-get? contract-milestones milestone-key) ERR_MILESTONE_NOT_FOUND))
            (freelancer (unwrap! (get freelancer contract-data) ERR_NOT_AUTHORIZED))
            (current-block u1000)
        )
        ;; Only client can approve milestones
        (asserts! (is-eq tx-sender (get client contract-data)) ERR_NOT_AUTHORIZED)
        (asserts! (not (get completed milestone-data)) ERR_MILESTONE_ALREADY_COMPLETED)
        (asserts! (is-some (get submitted-work milestone-data)) ERR_NOT_AUTHORIZED)
        
        ;; Release payment to freelancer
        (try! (as-contract (stx-transfer? (get payment-amount milestone-data) tx-sender freelancer)))
        
        ;; Mark milestone as completed
        (map-set contract-milestones milestone-key
            (merge milestone-data {
                completed: true,
                completed-at: (some current-block),
                approved-by-client: true
            })
        )
        
        ;; Update contract milestone count
        (let ((new-completed-count (+ (get completed-milestones contract-data) u1)))
            (map-set job-contracts contract-id
                (merge contract-data {
                    completed-milestones: new-completed-count,
                    status: (if (is-eq new-completed-count (get total-milestones contract-data))
                               STATUS_COMPLETED
                               STATUS_IN_PROGRESS),
                    completed-at: (if (is-eq new-completed-count (get total-milestones contract-data))
                                    (some current-block)
                                    none),
                    escrow-balance: (- (get escrow-balance contract-data) (get payment-amount milestone-data))
                })
            )
        )
        
        (ok true)
    )
)

;; read only functions

(define-read-only (get-contract (contract-id uint))
    (map-get? job-contracts contract-id)
)

(define-read-only (get-milestone (contract-id uint) (milestone-index uint))
    (map-get? contract-milestones { contract-id: contract-id, milestone-index: milestone-index })
)

(define-read-only (get-contract-owner (contract-id uint))
    (nft-get-owner? job-contract-nft contract-id)
)

(define-read-only (get-user-stats (user principal))
    (default-to {client-contracts: u0, freelancer-contracts: u0} 
               (map-get? user-contract-counts user))
)

(define-read-only (get-total-contracts)
    (var-get total-contracts)
)

(define-read-only (get-contract-status (contract-id uint))
    (match (map-get? job-contracts contract-id)
        contract-data (ok (get status contract-data))
        ERR_CONTRACT_NOT_FOUND
    )
)

;; private functions

(define-private (is-contract-client (contract-id uint) (user principal))
    (match (map-get? job-contracts contract-id)
        contract-data (is-eq user (get client contract-data))
        false
    )
)

(define-private (is-contract-freelancer (contract-id uint) (user principal))
    (match (map-get? job-contracts contract-id)
        contract-data (is-eq (some user) (get freelancer contract-data))
        false
    )
)

