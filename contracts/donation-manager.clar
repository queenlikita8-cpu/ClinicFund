;; Donation Manager Contract for ClinicFund
;; Handles token-based donations and fund distribution for medical equipment campaigns

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u2000))
(define-constant ERR_CAMPAIGN_NOT_FOUND (err u2001))
(define-constant ERR_CAMPAIGN_NOT_ACTIVE (err u2002))
(define-constant ERR_INVALID_AMOUNT (err u2003))
(define-constant ERR_INSUFFICIENT_FUNDS (err u2004))
(define-constant ERR_TRANSFER_FAILED (err u2005))
(define-constant ERR_ALREADY_CLAIMED (err u2006))
(define-constant ERR_CAMPAIGN_NOT_FUNDED (err u2007))
(define-constant ERR_REFUND_NOT_AVAILABLE (err u2008))

;; Data Variables
(define-data-var platform-admin principal CONTRACT_OWNER)
(define-data-var platform-fee-percent uint u250) ;; 2.5% in basis points
(define-data-var total-donations uint u0)
(define-data-var total-fees-collected uint u0)
(define-data-var equipment-registry-contract principal CONTRACT_OWNER)

;; Maps
(define-map donations
  { campaign-id: uint, donor: principal }
  {
    amount: uint,
    donated-at: uint,
    is-refunded: bool
  }
)

(define-map campaign-funds
  { campaign-id: uint }
  {
    total-raised: uint,
    total-donors: uint,
    funds-claimed: bool,
    platform-fee: uint
  }
)

(define-map donor-history
  { donor: principal }
  {
    total-donated: uint,
    campaigns-count: uint,
    total-refunded: uint
  }
)

(define-map refund-requests
  { campaign-id: uint, donor: principal }
  {
    amount: uint,
    requested-at: uint,
    processed: bool
  }
)

;; Public Functions

;; Donate STX tokens to a campaign
(define-public (donate-to-campaign (campaign-id uint) (amount uint))
  (let ((existing-donation (map-get? donations { campaign-id: campaign-id, donor: tx-sender }))
        (campaign-funds-data (default-to 
          { total-raised: u0, total-donors: u0, funds-claimed: false, platform-fee: u0 }
          (map-get? campaign-funds { campaign-id: campaign-id })))
        (donor-data (default-to 
          { total-donated: u0, campaigns-count: u0, total-refunded: u0 }
          (map-get? donor-history { donor: tx-sender }))))
    
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer STX from donor to contract (escrow)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update donation record
    (match existing-donation
      prev-donation (map-set donations
        { campaign-id: campaign-id, donor: tx-sender }
        { amount: (+ (get amount prev-donation) amount),
          donated-at: stacks-block-height,
          is-refunded: false })
      (map-set donations
        { campaign-id: campaign-id, donor: tx-sender }
        { amount: amount,
          donated-at: stacks-block-height,
          is-refunded: false })
    )
    
    ;; Update campaign funds
    (map-set campaign-funds
      { campaign-id: campaign-id }
      { total-raised: (+ (get total-raised campaign-funds-data) amount),
        total-donors: (if (is-none existing-donation) 
                        (+ (get total-donors campaign-funds-data) u1)
                        (get total-donors campaign-funds-data)),
        funds-claimed: (get funds-claimed campaign-funds-data),
        platform-fee: (get platform-fee campaign-funds-data) }
    )
    
    ;; Update donor history
    (map-set donor-history
      { donor: tx-sender }
      { total-donated: (+ (get total-donated donor-data) amount),
        campaigns-count: (if (is-none existing-donation)
                           (+ (get campaigns-count donor-data) u1)
                           (get campaigns-count donor-data)),
        total-refunded: (get total-refunded donor-data) }
    )
    
    ;; Update global stats
    (var-set total-donations (+ (var-get total-donations) amount))
    
    ;; Notify equipment registry of the funding update
    ;; Note: In a real implementation, this would call the equipment registry contract
    ;; For this simplified version, we'll just return success
    (ok { campaign-id: campaign-id, amount: amount, total-raised: (+ (get total-raised campaign-funds-data) amount) })
  )
)

;; Claim funds for a successfully funded campaign (clinic only)
(define-public (claim-campaign-funds (campaign-id uint))
  (let ((campaign-funds-data (unwrap! (map-get? campaign-funds { campaign-id: campaign-id }) ERR_CAMPAIGN_NOT_FOUND))
        (platform-fee-amount (/ (* (get total-raised campaign-funds-data) (var-get platform-fee-percent)) u10000))
        (clinic-amount (- (get total-raised campaign-funds-data) platform-fee-amount)))
    
    (asserts! (not (get funds-claimed campaign-funds-data)) ERR_ALREADY_CLAIMED)
    (asserts! (> (get total-raised campaign-funds-data) u0) ERR_CAMPAIGN_NOT_FUNDED)
    
    ;; Transfer funds to clinic (tx-sender should be the clinic)
    (try! (as-contract (stx-transfer? clinic-amount tx-sender tx-sender)))
    
    ;; Transfer platform fee to admin
    (if (> platform-fee-amount u0)
      (try! (as-contract (stx-transfer? platform-fee-amount tx-sender (var-get platform-admin))))
      true
    )
    
    ;; Mark funds as claimed and record platform fee
    (map-set campaign-funds
      { campaign-id: campaign-id }
      (merge campaign-funds-data { 
        funds-claimed: true,
        platform-fee: platform-fee-amount 
      })
    )
    
    ;; Update global fee collection
    (var-set total-fees-collected (+ (var-get total-fees-collected) platform-fee-amount))
    
    (ok { clinic-amount: clinic-amount, platform-fee: platform-fee-amount })
  )
)

;; Request refund for unfunded campaign
(define-public (request-refund (campaign-id uint))
  (let ((donation-data (unwrap! (map-get? donations { campaign-id: campaign-id, donor: tx-sender }) ERR_CAMPAIGN_NOT_FOUND))
        (existing-refund (map-get? refund-requests { campaign-id: campaign-id, donor: tx-sender })))
    
    (asserts! (not (get is-refunded donation-data)) ERR_ALREADY_CLAIMED)
    (asserts! (is-none existing-refund) ERR_REFUND_NOT_AVAILABLE)
    
    ;; Create refund request
    (map-set refund-requests
      { campaign-id: campaign-id, donor: tx-sender }
      { amount: (get amount donation-data),
        requested-at: stacks-block-height,
        processed: false }
    )
    
    (ok (get amount donation-data))
  )
)

;; Process refund (admin only)
(define-public (process-refund (campaign-id uint) (donor principal))
  (let ((refund-data (unwrap! (map-get? refund-requests { campaign-id: campaign-id, donor: donor }) ERR_CAMPAIGN_NOT_FOUND))
        (donation-data (unwrap! (map-get? donations { campaign-id: campaign-id, donor: donor }) ERR_CAMPAIGN_NOT_FOUND))
        (donor-history-data (unwrap! (map-get? donor-history { donor: donor }) ERR_CAMPAIGN_NOT_FOUND)))
    
    (asserts! (is-eq tx-sender (var-get platform-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get processed refund-data)) ERR_ALREADY_CLAIMED)
    
    ;; Transfer refund to donor
    (try! (as-contract (stx-transfer? (get amount refund-data) tx-sender donor)))
    
    ;; Mark donation as refunded
    (map-set donations
      { campaign-id: campaign-id, donor: donor }
      (merge donation-data { is-refunded: true })
    )
    
    ;; Mark refund as processed
    (map-set refund-requests
      { campaign-id: campaign-id, donor: donor }
      (merge refund-data { processed: true })
    )
    
    ;; Update donor history
    (map-set donor-history
      { donor: donor }
      (merge donor-history-data { 
        total-refunded: (+ (get total-refunded donor-history-data) (get amount refund-data)) 
      })
    )
    
    (ok (get amount refund-data))
  )
)

;; Update platform fee (admin only)
(define-public (update-platform-fee (new-fee-percent uint))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-admin)) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-fee-percent u1000) ERR_INVALID_AMOUNT) ;; Max 10%
    (var-set platform-fee-percent new-fee-percent)
    (ok new-fee-percent)
  )
)

;; Update platform admin (admin only)
(define-public (update-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-admin)) ERR_NOT_AUTHORIZED)
    (var-set platform-admin new-admin)
    (ok true)
  )
)

;; Update equipment registry contract address (admin only)
(define-public (update-registry-contract (new-registry principal))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-admin)) ERR_NOT_AUTHORIZED)
    (var-set equipment-registry-contract new-registry)
    (ok true)
  )
)

;; Read-only functions

;; Get donation details
(define-read-only (get-donation (campaign-id uint) (donor principal))
  (map-get? donations { campaign-id: campaign-id, donor: donor })
)

;; Get campaign funding details
(define-read-only (get-campaign-funds (campaign-id uint))
  (map-get? campaign-funds { campaign-id: campaign-id })
)

;; Get donor history
(define-read-only (get-donor-history (donor principal))
  (map-get? donor-history { donor: donor })
)

;; Get refund request details
(define-read-only (get-refund-request (campaign-id uint) (donor principal))
  (map-get? refund-requests { campaign-id: campaign-id, donor: donor })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-donations: (var-get total-donations),
    total-fees-collected: (var-get total-fees-collected),
    platform-fee-percent: (var-get platform-fee-percent)
  }
)

;; Get current admin
(define-read-only (get-admin)
  (var-get platform-admin)
)

;; Get equipment registry contract
(define-read-only (get-registry-contract)
  (var-get equipment-registry-contract)
)

;; Calculate platform fee for amount
(define-read-only (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percent)) u10000)
)

;; Check if campaign has unclaimed funds
(define-read-only (has-unclaimed-funds (campaign-id uint))
  (match (map-get? campaign-funds { campaign-id: campaign-id })
    funds-data (and (> (get total-raised funds-data) u0)
                   (not (get funds-claimed funds-data)))
    false
  )
)


