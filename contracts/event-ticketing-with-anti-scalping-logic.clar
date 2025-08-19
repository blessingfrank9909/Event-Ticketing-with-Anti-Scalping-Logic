(define-non-fungible-token event-ticket uint)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-event-not-found (err u102))
(define-constant err-event-sold-out (err u103))
(define-constant err-event-ended (err u104))
(define-constant err-ticket-already-used (err u105))
(define-constant err-transfer-cooldown (err u106))
(define-constant err-price-too-high (err u107))
(define-constant err-insufficient-payment (err u108))
(define-constant err-ticket-not-found (err u109))
(define-constant err-event-not-active (err u110))

(define-data-var next-event-id uint u1)
(define-data-var next-ticket-id uint u1)

(define-map events
  uint
  {
    creator: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    venue: (string-ascii 64),
    event-time: uint,
    ticket-price: uint,
    max-tickets: uint,
    tickets-sold: uint,
    max-resale-price: uint,
    transfer-cooldown: uint,
    is-active: bool
  }
)

(define-map tickets
  uint
  {
    event-id: uint,
    owner: principal,
    original-owner: principal,
    purchase-time: uint,
    last-transfer-time: uint,
    purchase-price: uint,
    is-used: bool
  }
)

(define-map event-tickets
  {event-id: uint, owner: principal}
  (list 50 uint)
)

(define-map resale-listings
  uint
  {
    seller: principal,
    price: uint,
    listed-at: uint
  }
)

(define-public (create-event 
    (name (string-ascii 64))
    (description (string-ascii 256))
    (venue (string-ascii 64))
    (event-time uint)
    (ticket-price uint)
    (max-tickets uint)
    (max-resale-price uint)
    (transfer-cooldown uint))
  (let
    (
      (event-id (var-get next-event-id))
    )
    (asserts! (> max-tickets u0) (err u111))
    (asserts! (> ticket-price u0) (err u112))
    (asserts! (>= max-resale-price ticket-price) (err u113))
    (asserts! (> event-time stacks-block-height) (err u114))
    
    (map-set events
      event-id
      {
        creator: tx-sender,
        name: name,
        description: description,
        venue: venue,
        event-time: event-time,
        ticket-price: ticket-price,
        max-tickets: max-tickets,
        tickets-sold: u0,
        max-resale-price: max-resale-price,
        transfer-cooldown: transfer-cooldown,
        is-active: true
      }
    )
    
    (var-set next-event-id (+ event-id u1))
    (ok event-id)
  )
)

(define-public (purchase-ticket (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) err-event-not-found))
      (ticket-id (var-get next-ticket-id))
      (current-tickets (default-to (list) (map-get? event-tickets {event-id: event-id, owner: tx-sender})))
    )
    (asserts! (get is-active event) err-event-not-active)
    (asserts! (< (get tickets-sold event) (get max-tickets event)) err-event-sold-out)
    (asserts! (> (get event-time event) stacks-block-height) err-event-ended)
    
    (try! (stx-transfer? (get ticket-price event) tx-sender (get creator event)))
    
    (try! (nft-mint? event-ticket ticket-id tx-sender))
    
    (map-set tickets
      ticket-id
      {
        event-id: event-id,
        owner: tx-sender,
        original-owner: tx-sender,
        purchase-time: stacks-block-height,
        last-transfer-time: stacks-block-height,
        purchase-price: (get ticket-price event),
        is-used: false
      }
    )
    
    (map-set event-tickets
      {event-id: event-id, owner: tx-sender}
      (unwrap! (as-max-len? (append current-tickets ticket-id) u50) (err u115))
    )
    
    (map-set events
      event-id
      (merge event {tickets-sold: (+ (get tickets-sold event) u1)})
    )
    
    (var-set next-ticket-id (+ ticket-id u1))
    (ok ticket-id)
  )
)

(define-public (list-ticket-for-resale (ticket-id uint) (price uint))
  (let
    (
      (ticket (unwrap! (map-get? tickets ticket-id) err-ticket-not-found))
      (event (unwrap! (map-get? events (get event-id ticket)) err-event-not-found))
    )
    (asserts! (is-eq (get owner ticket) tx-sender) err-not-token-owner)
    (asserts! (not (get is-used ticket)) err-ticket-already-used)
    (asserts! (<= price (get max-resale-price event)) err-price-too-high)
    (asserts! (>= stacks-block-height (+ (get last-transfer-time ticket) (get transfer-cooldown event))) err-transfer-cooldown)
    
    (map-set resale-listings
      ticket-id
      {
        seller: tx-sender,
        price: price,
        listed-at: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (purchase-resale-ticket (ticket-id uint))
  (let
    (
      (listing (unwrap! (map-get? resale-listings ticket-id) err-ticket-not-found))
      (ticket (unwrap! (map-get? tickets ticket-id) err-ticket-not-found))
      (event (unwrap! (map-get? events (get event-id ticket)) err-event-not-found))
      (seller (get seller listing))
      (price (get price listing))
      (old-owner-tickets (default-to (list) (map-get? event-tickets {event-id: (get event-id ticket), owner: seller})))
      (new-owner-tickets (default-to (list) (map-get? event-tickets {event-id: (get event-id ticket), owner: tx-sender})))
    )
    (asserts! (not (get is-used ticket)) err-ticket-already-used)
    (asserts! (> (get event-time event) stacks-block-height) err-event-ended)
    
    (try! (stx-transfer? price tx-sender seller))
    (try! (nft-transfer? event-ticket ticket-id seller tx-sender))
    
    (map-set tickets
      ticket-id
      (merge ticket {
        owner: tx-sender,
        last-transfer-time: stacks-block-height
      })
    )
    
    (map-set event-tickets
      {event-id: (get event-id ticket), owner: seller}
      (filter not-ticket-id old-owner-tickets)
    )
    
    (map-set event-tickets
      {event-id: (get event-id ticket), owner: tx-sender}
      (unwrap! (as-max-len? (append new-owner-tickets ticket-id) u50) (err u115))
    )
    
    (map-delete resale-listings ticket-id)
    (ok true)
  )
)

(define-public (use-ticket (ticket-id uint))
  (let
    (
      (ticket (unwrap! (map-get? tickets ticket-id) err-ticket-not-found))
      (event (unwrap! (map-get? events (get event-id ticket)) err-event-not-found))
    )
    (asserts! (is-eq (get owner ticket) tx-sender) err-not-token-owner)
    (asserts! (not (get is-used ticket)) err-ticket-already-used)
    (asserts! (<= stacks-block-height (get event-time event)) err-event-ended)
    
    (map-set tickets
      ticket-id
      (merge ticket {is-used: true})
    )
    (ok true)
  )
)

(define-public (cancel-resale-listing (ticket-id uint))
  (let
    (
      (listing (unwrap! (map-get? resale-listings ticket-id) err-ticket-not-found))
    )
    (asserts! (is-eq (get seller listing) tx-sender) err-not-token-owner)
    (map-delete resale-listings ticket-id)
    (ok true)
  )
)

(define-public (deactivate-event (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) err-event-not-found))
    )
    (asserts! (is-eq (get creator event) tx-sender) err-not-token-owner)
    (map-set events
      event-id
      (merge event {is-active: false})
    )
    (ok true)
  )
)

(define-private (not-ticket-id (ticket-id uint))
  (not (is-eq ticket-id ticket-id))
)

(define-read-only (get-event (event-id uint))
  (map-get? events event-id)
)

(define-read-only (get-ticket (ticket-id uint))
  (map-get? tickets ticket-id)
)

(define-read-only (get-resale-listing (ticket-id uint))
  (map-get? resale-listings ticket-id)
)

(define-read-only (get-user-tickets (event-id uint) (owner principal))
  (map-get? event-tickets {event-id: event-id, owner: owner})
)

(define-read-only (get-next-event-id)
  (var-get next-event-id)
)

(define-read-only (get-next-ticket-id)
  (var-get next-ticket-id)
)

(define-read-only (can-transfer-ticket (ticket-id uint))
  (match (map-get? tickets ticket-id)
    ticket
      (match (map-get? events (get event-id ticket))
        event
          (and
            (not (get is-used ticket))
            (>= stacks-block-height (+ (get last-transfer-time ticket) (get transfer-cooldown event)))
            (> (get event-time event) stacks-block-height)
          )
        false
      )
    false
  )
)

(define-read-only (get-ticket-transfer-cooldown-remaining (ticket-id uint))
  (match (map-get? tickets ticket-id)
    ticket
      (match (map-get? events (get event-id ticket))
        event
          (let
            (
              (cooldown-end (+ (get last-transfer-time ticket) (get transfer-cooldown event)))
            )
            (if (>= stacks-block-height cooldown-end)
              (some u0)
              (some (- cooldown-end stacks-block-height))
            )
          )
        none
      )
    none
  )
)
