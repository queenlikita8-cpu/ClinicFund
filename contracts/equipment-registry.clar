;; Equipment Registry Contract for ClinicFund
;; Manages medical equipment fundraising campaigns for rural clinics

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_INVALID_CAMPAIGN (err u1001))
(define-constant ERR_CAMPAIGN_NOT_FOUND (err u1002))
(define-constant ERR_CAMPAIGN_ENDED (err u1003))
(define-constant ERR_CAMPAIGN_NOT_ENDED (err u1004))
(define-constant ERR_ALREADY_FUNDED (err u1005))
(define-constant ERR_INVALID_AMOUNT (err u1006))
(define-constant ERR_CLINIC_NOT_VERIFIED (err u1007))

;; Data Variables
(define-data-var campaign-counter uint u0)
(define-data-var platform-admin principal CONTRACT_OWNER)
(define-data-var total-campaigns uint u0)
(define-data-var total-funded-amount uint u0)

;; Maps
(define-map campaigns
  { campaign-id: uint }
  {
    clinic: principal,
    clinic-name: (string-ascii 100),
    equipment-name: (string-ascii 100),
    description: (string-ascii 500),
    funding-goal: uint,
    current-funding: uint,
    start-block: uint,
    end-block: uint,
    is-active: bool,
    is-funded: bool,
    equipment-category: (string-ascii 50)
  }
)

(define-map verified-clinics
  { clinic: principal }
  { 
    verified: bool,
    clinic-name: (string-ascii 100),
    location: (string-ascii 200),
    verification-date: uint
  }
)

(define-map campaign-donors
  { campaign-id: uint, donor: principal }
  { amount: uint, donated-at: uint }
)

(define-map donor-totals
  { donor: principal }
  { total-donated: uint, campaigns-supported: uint }
)

(define-map clinic-campaigns
  { clinic: principal }
  { total-campaigns: uint, successful-campaigns: uint }
)

;; Public Functions

;; Verify a clinic (admin only)
(define-public (verify-clinic 
  (clinic principal)
  (clinic-name (string-ascii 100))
  (location (string-ascii 200)))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-admin)) ERR_NOT_AUTHORIZED)
    (map-set verified-clinics
      { clinic: clinic }
      {
        verified: true,
        clinic-name: clinic-name,
        location: location,
        verification-date: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Create a new equipment funding campaign
(define-public (create-campaign
  (equipment-name (string-ascii 100))
  (description (string-ascii 500))
  (funding-goal uint)
  (duration-blocks uint)
  (equipment-category (string-ascii 50)))
  (let ((campaign-id (+ (var-get campaign-counter) u1))
        (clinic-info (unwrap! (map-get? verified-clinics { clinic: tx-sender }) ERR_CLINIC_NOT_VERIFIED)))
    (asserts! (> funding-goal u0) ERR_INVALID_AMOUNT)
    (asserts! (> duration-blocks u0) ERR_INVALID_CAMPAIGN)
    (asserts! (get verified clinic-info) ERR_CLINIC_NOT_VERIFIED)
    
    ;; Create the campaign
    (map-set campaigns
      { campaign-id: campaign-id }
      {
        clinic: tx-sender,
        clinic-name: (get clinic-name clinic-info),
        equipment-name: equipment-name,
        description: description,
        funding-goal: funding-goal,
        current-funding: u0,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration-blocks),
        is-active: true,
        is-funded: false,
        equipment-category: equipment-category
      }
    )
    
    ;; Update clinic campaign statistics
    (let ((clinic-stats (default-to { total-campaigns: u0, successful-campaigns: u0 } 
                                   (map-get? clinic-campaigns { clinic: tx-sender }))))
      (map-set clinic-campaigns
        { clinic: tx-sender }
        { total-campaigns: (+ (get total-campaigns clinic-stats) u1),
          successful-campaigns: (get successful-campaigns clinic-stats) }
      )
    )
    
    ;; Update global counters
    (var-set campaign-counter campaign-id)
    (var-set total-campaigns (+ (var-get total-campaigns) u1))
    (ok campaign-id)
  )
)

;; Update campaign funding (called by donation manager)
(define-public (update-campaign-funding (campaign-id uint) (amount uint) (donor principal))
  (let ((campaign (unwrap! (map-get? campaigns { campaign-id: campaign-id }) ERR_CAMPAIGN_NOT_FOUND))
        (donor-stats (default-to { total-donated: u0, campaigns-supported: u0 }
                                 (map-get? donor-totals { donor: donor }))))
    (asserts! (get is-active campaign) ERR_CAMPAIGN_ENDED)
    (asserts! (<= stacks-block-height (get end-block campaign)) ERR_CAMPAIGN_ENDED)
    (asserts! (not (get is-funded campaign)) ERR_ALREADY_FUNDED)
    
    (let ((new-funding (+ (get current-funding campaign) amount))
          (is-now-funded (>= new-funding (get funding-goal campaign))))
      
      ;; Update campaign
      (map-set campaigns
        { campaign-id: campaign-id }
        (merge campaign {
          current-funding: new-funding,
          is-funded: is-now-funded,
          is-active: (not is-now-funded)
        })
      )
      
      ;; Record donor contribution
      (map-set campaign-donors
        { campaign-id: campaign-id, donor: donor }
        { amount: amount, donated-at: stacks-block-height }
      )
      
      ;; Update donor statistics
      (map-set donor-totals
        { donor: donor }
        { total-donated: (+ (get total-donated donor-stats) amount),
          campaigns-supported: (+ (get campaigns-supported donor-stats) u1) }
      )
      
      ;; Update global funding total
      (var-set total-funded-amount (+ (var-get total-funded-amount) amount))
      
      ;; If campaign is now funded, update clinic success stats
      (if is-now-funded
        (let ((clinic-stats (unwrap! (map-get? clinic-campaigns { clinic: (get clinic campaign) }) ERR_CAMPAIGN_NOT_FOUND)))
          (map-set clinic-campaigns
            { clinic: (get clinic campaign) }
            { total-campaigns: (get total-campaigns clinic-stats),
              successful-campaigns: (+ (get successful-campaigns clinic-stats) u1) }
          )
          (ok { funded: true, new-total: new-funding })
        )
        (ok { funded: false, new-total: new-funding })
      )
    )
  )
)

;; End a campaign (auto-called when time expires or manually by clinic)
(define-public (end-campaign (campaign-id uint))
  (let ((campaign (unwrap! (map-get? campaigns { campaign-id: campaign-id }) ERR_CAMPAIGN_NOT_FOUND)))
    (asserts! (or (is-eq tx-sender (get clinic campaign))
                  (> stacks-block-height (get end-block campaign))) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active campaign) ERR_CAMPAIGN_ENDED)
    
    ;; Deactivate campaign
    (map-set campaigns
      { campaign-id: campaign-id }
      (merge campaign { is-active: false })
    )
    (ok true)
  )
)

;; Update platform admin (current admin only)
(define-public (update-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get platform-admin)) ERR_NOT_AUTHORIZED)
    (var-set platform-admin new-admin)
    (ok true)
  )
)

;; Read-only functions

;; Get campaign details
(define-read-only (get-campaign (campaign-id uint))
  (map-get? campaigns { campaign-id: campaign-id })
)

;; Check if clinic is verified
(define-read-only (is-clinic-verified (clinic principal))
  (match (map-get? verified-clinics { clinic: clinic })
    clinic-info (get verified clinic-info)
    false
  )
)

;; Get clinic information
(define-read-only (get-clinic-info (clinic principal))
  (map-get? verified-clinics { clinic: clinic })
)

;; Get donor contribution to specific campaign
(define-read-only (get-donor-contribution (campaign-id uint) (donor principal))
  (map-get? campaign-donors { campaign-id: campaign-id, donor: donor })
)

;; Get donor statistics
(define-read-only (get-donor-stats (donor principal))
  (map-get? donor-totals { donor: donor })
)

;; Get clinic campaign statistics
(define-read-only (get-clinic-stats (clinic principal))
  (map-get? clinic-campaigns { clinic: clinic })
)

;; Get total campaigns count
(define-read-only (get-total-campaigns)
  (var-get total-campaigns)
)

;; Get total funded amount across all campaigns
(define-read-only (get-total-funded-amount)
  (var-get total-funded-amount)
)

;; Get current admin
(define-read-only (get-admin)
  (var-get platform-admin)
)

;; Check if campaign is active and accepting donations
(define-read-only (is-campaign-active (campaign-id uint))
  (match (map-get? campaigns { campaign-id: campaign-id })
    campaign (and (get is-active campaign)
                  (<= stacks-block-height (get end-block campaign))
                  (not (get is-funded campaign)))
    false
  )
)

;; Get campaign progress percentage (multiply by 100 for percentage)
(define-read-only (get-campaign-progress (campaign-id uint))
  (match (map-get? campaigns { campaign-id: campaign-id })
    campaign (if (> (get funding-goal campaign) u0)
               (/ (* (get current-funding campaign) u100) (get funding-goal campaign))
               u0)
    u0
  )
)


