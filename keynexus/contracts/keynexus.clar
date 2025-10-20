;; Conditional Time-locked Payments
;; Allows users to lock funds that can only be released when both:
;; 1. A specific block height has been reached
;; 2. External conditions (such as oracle data) have been met

(define-data-var tx-counter uint u0)

;; Constants for validation
(define-constant max-block-lock u52560) ;; ~1 year at 10 min blocks
(define-constant min-locked-amount u1)
(define-constant max-locked-amount u1000000000000) ;; 1 million STX

(define-map payment-transactions
  { tx-id: uint }
  {
    from-address: principal,
    to-address: principal,
    locked-amount: uint,
    release-height: uint,
    condition-key: (string-ascii 128),
    required-value: uint,
    is-complete: bool,
    is-revoked: bool
  }
)

;; Map of oracle values that can be set by authorized oracle providers
(define-map data-feed-values
  { feed-key: (string-ascii 128) }
  { current-value: uint, updated-at: uint }
)

;; List of authorized oracle providers
(define-map oracle-providers
  { provider-address: principal }
  { is-authorized: bool }
)

;; Define contract owner (you should replace this with your actual deployment principal)
(define-constant deployer-address tx-sender)

;; Validation functions
(define-private (validate-amount (locked-amount uint))
  (and (>= locked-amount min-locked-amount) (<= locked-amount max-locked-amount))
)

(define-private (validate-lock-duration (block-count uint))
  (and (>= block-count u1) (<= block-count max-block-lock))
)

(define-private (validate-feed-key (feed-key (string-ascii 128)))
  (> (len feed-key) u0)
)

(define-private (validate-tx-id (tx-id uint))
  (< tx-id (var-get tx-counter))
)

;; Create a new conditional payment
(define-public (create-payment (to-address principal) (locked-amount uint) (lock-duration uint) 
                              (condition-key (string-ascii 128)) (required-value uint))
  (let
    ((tx-id (var-get tx-counter))
     (release-height (+ block-height lock-duration)))
    
    ;; Validate all parameters
    (asserts! (validate-amount locked-amount) (err u1)) ;; Invalid amount
    (asserts! (validate-lock-duration lock-duration) (err u2)) ;; Invalid lock period
    (asserts! (validate-feed-key condition-key) (err u3)) ;; Invalid oracle key
    (asserts! (not (is-eq to-address tx-sender)) (err u4)) ;; Cannot send to self
    (asserts! (is-standard to-address) (err u5)) ;; Invalid recipient principal
    
    ;; Transfer STX from sender to contract
    (try! (stx-transfer? locked-amount tx-sender (as-contract tx-sender)))
    
    ;; Create the payment entry with validated data
    (map-set payment-transactions
      { tx-id: tx-id }
      {
        from-address: tx-sender,
        to-address: to-address,
        locked-amount: locked-amount,
        release-height: release-height,
        condition-key: condition-key,
        required-value: required-value,
        is-complete: false,
        is-revoked: false
      }
    )
    
    ;; Increment payment ID counter
    (var-set tx-counter (+ tx-id u1))
    
    (ok tx-id)
  )
)

;; Set an oracle value (only callable by authorized oracles)
(define-public (set-oracle-value (feed-key (string-ascii 128)) (new-value uint))
  (begin
    ;; Validate oracle key
    (asserts! (validate-feed-key feed-key) (err u6)) ;; Invalid oracle key
    
    ;; Check that the caller is an authorized oracle
    (asserts! (check-oracle-auth tx-sender) (err u7)) ;; Not authorized as oracle
    
    ;; Update the oracle value with validated data
    (map-set data-feed-values
      { feed-key: feed-key }
      { current-value: new-value, updated-at: block-height }
    )
    
    (ok true)
  )
)

;; Private function to check if sender is an authorized oracle
(define-private (check-oracle-auth (provider-address principal))
  (default-to false (get is-authorized (map-get? oracle-providers { provider-address: provider-address })))
)

;; Add an authorized oracle (contract owner only)
(define-public (add-authorized-oracle (provider-address principal))
  (begin
    ;; Validate provider principal
    (asserts! (is-standard provider-address) (err u8)) ;; Invalid provider principal
    (asserts! (not (is-eq provider-address (as-contract tx-sender))) (err u9)) ;; Cannot authorize contract itself
    
    ;; Only contract owner can add oracles
    (asserts! (is-eq tx-sender (get-owner-address)) (err u10)) ;; Not authorized
    
    ;; Add the authorized oracle with validated data
    (map-set oracle-providers
      { provider-address: provider-address }
      { is-authorized: true }
    )
    
    (ok true)
  )
)

;; Private function to get contract owner
(define-private (get-owner-address)
  deployer-address
)

;; Claim a payment if conditions are met
(define-public (claim-payment (tx-id uint))
  (let
    ((tx-info (map-get? payment-transactions { tx-id: tx-id })))
    
    ;; Validate payment exists
    (asserts! (is-some tx-info) (err u11)) ;; Payment not found
    
    (let
      ((tx-data (unwrap-panic tx-info))
       (feed-data (unwrap! (map-get? data-feed-values { feed-key: (get condition-key tx-data) }) (err u12)))) ;; Oracle data not found
      
      ;; Validate conditions
      (asserts! (is-eq tx-sender (get to-address tx-data)) (err u13)) ;; Only recipient can claim
      (asserts! (not (get is-complete tx-data)) (err u14)) ;; Payment already fulfilled
      (asserts! (not (get is-revoked tx-data)) (err u15)) ;; Payment was canceled
      (asserts! (>= block-height (get release-height tx-data)) (err u16)) ;; Payment still time-locked
      (asserts! (>= (get current-value feed-data) (get required-value tx-data)) (err u17)) ;; Threshold condition not met
      
      ;; Mark payment as fulfilled with validated payment-id
      (map-set payment-transactions
        { tx-id: tx-id }
        (merge tx-data { is-complete: true })
      )
      
      ;; Transfer STX to recipient
      (try! (as-contract (stx-transfer? (get locked-amount tx-data) tx-sender (get to-address tx-data))))
      
      (ok true)
    )
  )
)

;; Cancel a payment (sender only, before fulfillment)
(define-public (cancel-payment (tx-id uint))
  (let
    ((tx-info (map-get? payment-transactions { tx-id: tx-id })))
    
    ;; Validate payment exists
    (asserts! (is-some tx-info) (err u18)) ;; Payment not found
    
    (let
      ((tx-data (unwrap-panic tx-info)))
      
      ;; Validate conditions
      (asserts! (is-eq tx-sender (get from-address tx-data)) (err u19)) ;; Only sender can cancel
      (asserts! (not (get is-complete tx-data)) (err u20)) ;; Payment already fulfilled
      (asserts! (not (get is-revoked tx-data)) (err u21)) ;; Payment already canceled
      
      ;; Mark payment as canceled with validated payment-id
      (map-set payment-transactions
        { tx-id: tx-id }
        (merge tx-data { is-revoked: true })
      )
      
      ;; Return STX to sender
      (try! (as-contract (stx-transfer? (get locked-amount tx-data) tx-sender (get from-address tx-data))))
      
      (ok true)
    )
  )
)

;; Check payment status
(define-read-only (get-payment-status (tx-id uint))
  (let ((tx-data (map-get? payment-transactions { tx-id: tx-id })))
    (if (is-none tx-data)
        (err u22) ;; Payment not found
        (ok (unwrap-panic tx-data))
    )
  )
)

;; Check if payment is claimable
(define-read-only (is-payment-claimable (tx-id uint))
  (let
    ((tx-info (map-get? payment-transactions { tx-id: tx-id })))
    
    (if (is-none tx-info)
        (err u23) ;; Payment not found
        (let
          ((tx-data (unwrap-panic tx-info))
           (feed-data (map-get? data-feed-values { feed-key: (get condition-key tx-data) })))
          
          (if (and
                (not (get is-complete tx-data))
                (not (get is-revoked tx-data))
                (>= block-height (get release-height tx-data))
                (is-some feed-data)
                (>= (get current-value (unwrap-panic feed-data)) (get required-value tx-data))
              )
              (ok true)
              (ok false)
          )
        )
    )
  )
)

;; Get oracle value
(define-read-only (get-oracle-value (feed-key (string-ascii 128)))
  (map-get? data-feed-values { feed-key: feed-key })
)

;; Check if a principal is an authorized oracle
(define-read-only (check-oracle-authorization (provider-address principal))
  (default-to false (get is-authorized (map-get? oracle-providers { provider-address: provider-address })))
)

;; Get current payment ID nonce
(define-read-only (get-payment-nonce)
  (var-get tx-counter)
)
