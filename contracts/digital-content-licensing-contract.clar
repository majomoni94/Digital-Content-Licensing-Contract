(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-license-expired (err u104))
(define-constant err-invalid-license-type (err u105))
(define-constant err-content-not-found (err u106))
(define-constant err-license-not-transferable (err u107))

(define-data-var next-content-id uint u1)
(define-data-var next-license-id uint u1)
(define-data-var platform-fee-percentage uint u250)

(define-map content-registry
  uint
  {
    creator: principal,
    title: (string-ascii 100),
    content-hash: (string-ascii 64),
    base-price: uint,
    royalty-percentage: uint,
    created-at: uint
  }
)

(define-map license-registry
  uint
  {
    content-id: uint,
    licensee: principal,
    license-type: uint,
    price-paid: uint,
    issued-at: uint,
    expires-at: (optional uint),
    transferable: bool,
    active: bool
  }
)

(define-map creator-earnings principal uint)
(define-map platform-earnings principal uint)

(define-non-fungible-token license-nft uint)

(define-read-only (get-content-info (content-id uint))
  (map-get? content-registry content-id)
)

(define-read-only (get-license-info (license-id uint))
  (map-get? license-registry license-id)
)

(define-read-only (get-creator-earnings (creator principal))
  (default-to u0 (map-get? creator-earnings creator))
)

(define-read-only (get-platform-earnings (platform principal))
  (default-to u0 (map-get? platform-earnings platform))
)

(define-read-only (is-license-valid (license-id uint))
  (match (map-get? license-registry license-id)
    license-data
    (and 
      (get active license-data)
      (match (get expires-at license-data)
        expiry (>= expiry stacks-block-height)
        true
      )
    )
    false
  )
)

(define-read-only (get-license-owner (license-id uint))
  (nft-get-owner? license-nft license-id)
)

(define-read-only (has-valid-license (content-id uint) (user principal))
  false
)

(define-public (register-content 
  (title (string-ascii 100))
  (content-hash (string-ascii 64))
  (base-price uint)
  (royalty-percentage uint)
)
  (let
    (
      (content-id (var-get next-content-id))
    )
    (asserts! (<= royalty-percentage u10000) err-invalid-license-type)
    (map-set content-registry content-id
      {
        creator: tx-sender,
        title: title,
        content-hash: content-hash,
        base-price: base-price,
        royalty-percentage: royalty-percentage,
        created-at: stacks-block-height
      }
    )
    (var-set next-content-id (+ content-id u1))
    (ok content-id)
  )
)

(define-public (purchase-license
  (content-id uint)
  (license-type uint)
  (duration-blocks (optional uint))
)
  (let
    (
      (content-info (unwrap! (map-get? content-registry content-id) err-content-not-found))
      (license-id (var-get next-license-id))
      (license-price (calculate-license-price (get base-price content-info) license-type duration-blocks))
      (platform-fee (/ (* license-price (var-get platform-fee-percentage)) u10000))
      (creator-payment (- license-price platform-fee))
      (royalty-amount (/ (* creator-payment (get royalty-percentage content-info)) u10000))
      (creator-final-payment (- creator-payment royalty-amount))
      (expires-at (match duration-blocks
        blocks (some (+ stacks-block-height blocks))
        none
      ))
    )
    (try! (stx-transfer? license-price tx-sender (as-contract tx-sender)))
    
    (map-set license-registry license-id
      {
        content-id: content-id,
        licensee: tx-sender,
        license-type: license-type,
        price-paid: license-price,
        issued-at: stacks-block-height,
        expires-at: expires-at,
        transferable: (is-eq license-type u1),
        active: true
      }
    )
    
    (try! (nft-mint? license-nft license-id tx-sender))
    
    (map-set creator-earnings (get creator content-info)
      (+ (get-creator-earnings (get creator content-info)) creator-final-payment)
    )
    
    (map-set platform-earnings contract-owner
      (+ (get-platform-earnings contract-owner) platform-fee)
    )
    
    (var-set next-license-id (+ license-id u1))
    (ok license-id)
  )
)

(define-private (calculate-license-price (base-price uint) (license-type uint) (duration (optional uint)))
  (let
    (
      (type-multiplier (if (is-eq license-type u1) u200 u100))
      (duration-multiplier (match duration
        blocks (if (> blocks u144) u150 u100)
        u50
      ))
    )
    (/ (* base-price type-multiplier duration-multiplier) u10000)
  )
)

(define-public (transfer-license (license-id uint) (new-owner principal))
  (let
    (
      (license-info (unwrap! (map-get? license-registry license-id) err-not-found))
      (current-owner (unwrap! (nft-get-owner? license-nft license-id) err-not-found))
    )
    (asserts! (is-eq tx-sender current-owner) err-unauthorized)
    (asserts! (get transferable license-info) err-license-not-transferable)
    (asserts! (is-license-valid license-id) err-license-expired)
    
    (try! (nft-transfer? license-nft license-id tx-sender new-owner))
    (ok true)
  )
)

(define-public (revoke-license (license-id uint))
  (let
    (
      (license-info (unwrap! (map-get? license-registry license-id) err-not-found))
      (content-info (unwrap! (map-get? content-registry (get content-id license-info)) err-content-not-found))
    )
    (asserts! (is-eq tx-sender (get creator content-info)) err-unauthorized)
    
    (map-set license-registry license-id
      (merge license-info { active: false })
    )
    (ok true)
  )
)

(define-public (withdraw-creator-earnings)
  (let
    (
      (earnings (get-creator-earnings tx-sender))
    )
    (asserts! (> earnings u0) err-insufficient-funds)
    
    (map-set creator-earnings tx-sender u0)
    (try! (as-contract (stx-transfer? earnings tx-sender tx-sender)))
    (ok earnings)
  )
)

(define-public (withdraw-platform-earnings)
  (let
    (
      (earnings (get-platform-earnings contract-owner))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> earnings u0) err-insufficient-funds)
    
    (map-set platform-earnings contract-owner u0)
    (try! (as-contract (stx-transfer? earnings tx-sender contract-owner)))
    (ok earnings)
  )
)

(define-public (set-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-percentage u1000) err-invalid-license-type)
    (var-set platform-fee-percentage new-fee-percentage)
    (ok true)
  )
)

(define-public (bulk-purchase-two-licenses
  (content-id-1 uint)
  (license-type-1 uint)
  (content-id-2 uint)
  (license-type-2 uint)
)
  (let
    (
      (first-license (try! (purchase-license content-id-1 license-type-1 none)))
      (second-license (try! (purchase-license content-id-2 license-type-2 none)))
    )
    (ok (list first-license second-license))
  )
)

(define-read-only (get-content-license-count (content-id uint))
  (var-get next-license-id)
)

(define-read-only (get-user-content-count (creator principal))
  (var-get next-content-id)
)

(define-public (update-content-price (content-id uint) (new-base-price uint))
  (let
    (
      (content-info (unwrap! (map-get? content-registry content-id) err-content-not-found))
    )
    (asserts! (is-eq tx-sender (get creator content-info)) err-unauthorized)
    
    (map-set content-registry content-id
      (merge content-info { base-price: new-base-price })
    )
    (ok true)
  )
)

(define-public (extend-license (license-id uint) (additional-blocks uint))
  (let
    (
      (license-info (unwrap! (map-get? license-registry license-id) err-not-found))
      (license-owner (unwrap! (nft-get-owner? license-nft license-id) err-not-found))
      (content-info (unwrap! (map-get? content-registry (get content-id license-info)) err-content-not-found))
      (extension-cost (/ (* (get base-price content-info) additional-blocks) u1000))
    )
    (asserts! (is-eq tx-sender license-owner) err-unauthorized)
    (asserts! (get active license-info) err-license-expired)
    
    (try! (stx-transfer? extension-cost tx-sender (as-contract tx-sender)))
    
    (map-set license-registry license-id
      (merge license-info {
        expires-at: (some (match (get expires-at license-info)
          current-expiry (+ current-expiry additional-blocks)
          (+ stacks-block-height additional-blocks)
        ))
      })
    )
    (ok true)
  )
)
