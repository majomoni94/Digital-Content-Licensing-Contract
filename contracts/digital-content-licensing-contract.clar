(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-license-expired (err u104))
(define-constant err-invalid-license-type (err u105))
(define-constant err-content-not-found (err u106))
(define-constant err-license-not-transferable (err u107))
(define-constant err-auction-not-found (err u108))
(define-constant err-auction-ended (err u109))
(define-constant err-auction-not-ended (err u110))
(define-constant err-bid-too-low (err u111))
(define-constant err-auction-active (err u112))
(define-constant err-invalid-rating (err u113))
(define-constant err-rating-already-exists (err u114))
(define-constant err-cannot-rate-self (err u115))
(define-constant err-listing-not-found (err u116))
(define-constant err-listing-exists (err u117))
(define-constant err-seller-only (err u118))
(define-constant err-price-zero (err u119))
(define-constant err-self-referral (err u120))

(define-data-var next-content-id uint u1)
(define-data-var next-license-id uint u1)
(define-data-var next-auction-id uint u1)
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

(define-map auction-registry
  uint
  {
    content-id: uint,
    creator: principal,
    starting-price: uint,
    current-bid: uint,
    current-bidder: (optional principal),
    end-block: uint,
    ended: bool,
    license-duration: (optional uint)
  }
)

(define-map auction-bids
  { auction-id: uint, bidder: principal }
  { amount: uint, refunded: bool }
)

(define-map creator-ratings
  { rater: principal, creator: principal }
  { rating: uint, timestamp: uint }
)

(define-map licensee-ratings
  { rater: principal, licensee: principal }
  { rating: uint, timestamp: uint }
)

(define-map creator-rating-stats
  principal
  { total-ratings: uint, sum-ratings: uint }
)

(define-map licensee-rating-stats
  principal
  { total-ratings: uint, sum-ratings: uint }
)

(define-map market-listings
  uint
  { price: uint, seller: principal }
)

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

(define-read-only (get-auction-info (auction-id uint))
  (map-get? auction-registry auction-id)
)

(define-read-only (quote-license-price (content-id uint) (license-type uint) (duration-blocks (optional uint)))
  (match (map-get? content-registry content-id)
    content-info
    (let
      (
        (base (get base-price content-info))
        (price (calculate-license-price base license-type duration-blocks))
        (fee (/ (* price (var-get platform-fee-percentage)) u10000))
        (creator-payment (- price fee))
        (royalty (/ (* creator-payment (get royalty-percentage content-info)) u10000))
        (creator-net (- creator-payment royalty))
      )
      (some { base-price: base, quote: price, platform-fee: fee, creator-royalty: royalty, creator-net: creator-net })
    )
    none
  )
)

(define-read-only (get-auction-bid (auction-id uint) (bidder principal))
  (map-get? auction-bids { auction-id: auction-id, bidder: bidder })
)

(define-read-only (is-auction-active (auction-id uint))
  (match (map-get? auction-registry auction-id)
    auction-data
    (and
      (not (get ended auction-data))
      (> (get end-block auction-data) stacks-block-height)
    )
    false
  )
)

(define-read-only (get-creator-rating-stats (creator principal))
  (match (map-get? creator-rating-stats creator)
    stats
    (let
      (
        (total (get total-ratings stats))
      )
      (if (> total u0)
        (some { average-rating: (/ (get sum-ratings stats) total), total-ratings: total })
        (some { average-rating: u0, total-ratings: u0 })
      )
    )
    (some { average-rating: u0, total-ratings: u0 })
  )
)

(define-read-only (get-licensee-rating-stats (licensee principal))
  (match (map-get? licensee-rating-stats licensee)
    stats
    (let
      (
        (total (get total-ratings stats))
      )
      (if (> total u0)
        (some { average-rating: (/ (get sum-ratings stats) total), total-ratings: total })
        (some { average-rating: u0, total-ratings: u0 })
      )
    )
    (some { average-rating: u0, total-ratings: u0 })
  )
)

(define-read-only (get-creator-rating (rater principal) (creator principal))
  (map-get? creator-ratings { rater: rater, creator: creator })
)

(define-read-only (get-licensee-rating (rater principal) (licensee principal))
  (map-get? licensee-ratings { rater: rater, licensee: licensee })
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

(define-public (create-auction
  (content-id uint)
  (starting-price uint)
  (duration-blocks uint)
  (license-duration (optional uint))
)
  (let
    (
      (content-info (unwrap! (map-get? content-registry content-id) err-content-not-found))
      (auction-id (var-get next-auction-id))
    )
    (asserts! (is-eq tx-sender (get creator content-info)) err-unauthorized)
    (asserts! (> starting-price u0) err-insufficient-funds)
    (asserts! (> duration-blocks u0) err-invalid-license-type)
    
    (map-set auction-registry auction-id
      {
        content-id: content-id,
        creator: tx-sender,
        starting-price: starting-price,
        current-bid: u0,
        current-bidder: none,
        end-block: (+ stacks-block-height duration-blocks),
        ended: false,
        license-duration: license-duration
      }
    )
    
    (var-set next-auction-id (+ auction-id u1))
    (ok auction-id)
  )
)

(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let
    (
      (auction-info (unwrap! (map-get? auction-registry auction-id) err-auction-not-found))
      (current-bid-key { auction-id: auction-id, bidder: tx-sender })
      (existing-bid (default-to { amount: u0, refunded: false } 
                     (map-get? auction-bids current-bid-key)))
    )
    (asserts! (is-auction-active auction-id) err-auction-ended)
    (asserts! (> bid-amount (get current-bid auction-info)) err-bid-too-low)
    (asserts! (>= bid-amount (get starting-price auction-info)) err-bid-too-low)
    
    (try! (stx-transfer? bid-amount tx-sender (as-contract tx-sender)))
    
    (map-set auction-bids current-bid-key
      { amount: (+ (get amount existing-bid) bid-amount), refunded: false }
    )
    
    (map-set auction-registry auction-id
      (merge auction-info {
        current-bid: bid-amount,
        current-bidder: (some tx-sender)
      })
    )
    
    (ok true)
  )
)

(define-public (end-auction (auction-id uint))
  (let
    (
      (auction-info (unwrap! (map-get? auction-registry auction-id) err-auction-not-found))
      (content-info (unwrap! (map-get? content-registry (get content-id auction-info)) err-content-not-found))
      (final-price (get current-bid auction-info))
      (platform-fee (/ (* final-price (var-get platform-fee-percentage)) u10000))
      (creator-payment (- final-price platform-fee))
      (winner (get current-bidder auction-info))
    )
    (asserts! (not (is-auction-active auction-id)) err-auction-not-ended)
    (asserts! (not (get ended auction-info)) err-auction-ended)
    
    (map-set auction-registry auction-id
      (merge auction-info { ended: true })
    )
    
    (match winner
      winning-bidder
      (begin
        (let
          (
            (license-id (var-get next-license-id))
          )
          (map-set license-registry license-id
            {
              content-id: (get content-id auction-info),
              licensee: winning-bidder,
              license-type: u1,
              price-paid: final-price,
              issued-at: stacks-block-height,
              expires-at: (get license-duration auction-info),
              transferable: true,
              active: true
            }
          )
          
          (try! (nft-mint? license-nft license-id winning-bidder))
          
          (map-set creator-earnings (get creator content-info)
            (+ (get-creator-earnings (get creator content-info)) creator-payment)
          )
          
          (map-set platform-earnings contract-owner
            (+ (get-platform-earnings contract-owner) platform-fee)
          )
          
          (var-set next-license-id (+ license-id u1))
        )
      )
      true
    )
    
    (ok true)
  )
)

(define-public (refund-bid (auction-id uint))
  (let
    (
      (auction-info (unwrap! (map-get? auction-registry auction-id) err-auction-not-found))
      (bid-key { auction-id: auction-id, bidder: tx-sender })
      (bid-info (unwrap! (map-get? auction-bids bid-key) err-not-found))
      (winner (get current-bidder auction-info))
    )
    (asserts! (get ended auction-info) err-auction-active)
    (asserts! (not (get refunded bid-info)) err-insufficient-funds)
    (asserts! (not (is-eq (some tx-sender) winner)) err-unauthorized)

    (map-set auction-bids bid-key
      (merge bid-info { refunded: true })
    )

    (try! (as-contract (stx-transfer? (get amount bid-info) tx-sender tx-sender)))
    (ok true)
  )
)

(define-public (rate-creator (creator principal) (rating uint))
  (let
    (
      (rating-key { rater: tx-sender, creator: creator })
      (existing-rating (map-get? creator-ratings rating-key))
      (current-stats (default-to { total-ratings: u0, sum-ratings: u0 } (map-get? creator-rating-stats creator)))
    )
    (asserts! (not (is-eq tx-sender creator)) err-cannot-rate-self)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (asserts! (is-none existing-rating) err-rating-already-exists)

    (map-set creator-ratings rating-key
      { rating: rating, timestamp: stacks-block-height }
    )

    (map-set creator-rating-stats creator
      {
        total-ratings: (+ (get total-ratings current-stats) u1),
        sum-ratings: (+ (get sum-ratings current-stats) rating)
      }
    )

    (ok true)
  )
)

(define-public (rate-licensee (licensee principal) (rating uint))
  (let
    (
      (rating-key { rater: tx-sender, licensee: licensee })
      (existing-rating (map-get? licensee-ratings rating-key))
      (current-stats (default-to { total-ratings: u0, sum-ratings: u0 } (map-get? licensee-rating-stats licensee)))
    )
    (asserts! (not (is-eq tx-sender licensee)) err-cannot-rate-self)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    (asserts! (is-none existing-rating) err-rating-already-exists)

    (map-set licensee-ratings rating-key
      { rating: rating, timestamp: stacks-block-height }
    )

    (map-set licensee-rating-stats licensee
      {
        total-ratings: (+ (get total-ratings current-stats) u1),
        sum-ratings: (+ (get sum-ratings current-stats) rating)
      }
    )

    (ok true)
  )
)

(define-public (list-license-for-sale (license-id uint) (price uint))
  (let
    (
      (license-owner (unwrap! (nft-get-owner? license-nft license-id) err-not-found))
      (license-info (unwrap! (map-get? license-registry license-id) err-not-found))
    )
    (asserts! (is-eq tx-sender license-owner) err-seller-only)
    (asserts! (get transferable license-info) err-license-not-transferable)
    (asserts! (is-license-valid license-id) err-license-expired)
    (asserts! (> price u0) err-price-zero)
    (asserts! (is-none (map-get? market-listings license-id)) err-listing-exists)

    (try! (nft-transfer? license-nft license-id tx-sender (as-contract tx-sender)))
    
    (map-set market-listings license-id
      { price: price, seller: tx-sender }
    )
    (ok true)
  )
)

(define-public (unlist-license (license-id uint))
  (let
    (
      (listing (unwrap! (map-get? market-listings license-id) err-listing-not-found))
    )
    (asserts! (is-eq tx-sender (get seller listing)) err-seller-only)
    
    (try! (as-contract (nft-transfer? license-nft license-id tx-sender (get seller listing))))
    (map-delete market-listings license-id)
    (ok true)
  )
)

(define-public (buy-license (license-id uint))
  (let
    (
      (buyer tx-sender)
      (listing (unwrap! (map-get? market-listings license-id) err-listing-not-found))
      (price (get price listing))
      (seller (get seller listing))
      (license-info (unwrap! (map-get? license-registry license-id) err-not-found))
      (content-info (unwrap! (map-get? content-registry (get content-id license-info)) err-content-not-found))
      (platform-fee (/ (* price (var-get platform-fee-percentage)) u10000))
      (royalty-amount (/ (* (- price platform-fee) (get royalty-percentage content-info)) u10000))
      (seller-payout (- (- price platform-fee) royalty-amount))
    )
    (asserts! (not (is-eq buyer seller)) err-seller-only)
    
    (try! (stx-transfer? price buyer (as-contract tx-sender)))
    
    (try! (as-contract (stx-transfer? seller-payout tx-sender seller)))
    (try! (as-contract (nft-transfer? license-nft license-id tx-sender buyer)))
    
    (map-set platform-earnings contract-owner
      (+ (get-platform-earnings contract-owner) platform-fee)
    )
    
    (map-set creator-earnings (get creator content-info)
      (+ (get-creator-earnings (get creator content-info)) royalty-amount)
    )
    
    (map-set license-registry license-id
      (merge license-info { licensee: buyer })
    )
    
    (map-delete market-listings license-id)
    (ok true)
  )
)

(define-public (purchase-license-with-referral
  (content-id uint)
  (license-type uint)
  (duration-blocks (optional uint))
  (referrer principal)
)
  (let
    (
      (content-info (unwrap! (map-get? content-registry content-id) err-content-not-found))
      (license-id (var-get next-license-id))
      (license-price (calculate-license-price (get base-price content-info) license-type duration-blocks))
      (platform-fee (/ (* license-price (var-get platform-fee-percentage)) u10000))
      (referral-reward (/ platform-fee u2))
      (platform-net (- platform-fee referral-reward))
      (creator-payment (- license-price platform-fee))
      (royalty-amount (/ (* creator-payment (get royalty-percentage content-info)) u10000))
      (creator-final-payment (- creator-payment royalty-amount))
      (expires-at (match duration-blocks
        blocks (some (+ stacks-block-height blocks))
        none
      ))
    )
    (asserts! (not (is-eq tx-sender referrer)) err-self-referral)
    
    (try! (stx-transfer? license-price tx-sender (as-contract tx-sender)))
    
    (try! (as-contract (stx-transfer? referral-reward tx-sender referrer)))
    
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
      (+ (get-platform-earnings contract-owner) platform-net)
    )
    
    (var-set next-license-id (+ license-id u1))
    (ok license-id)
  )
)