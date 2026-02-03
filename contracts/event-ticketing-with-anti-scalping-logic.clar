(define-non-fungible-token event-ticket uint)
(define-data-var next-id uint u0)
(define-data-var max-per-user uint u2)
(define-data-var cooldown-blocks uint u5)
(define-map purchase-count { owner: principal } { count: uint })
(define-map last-transfer-height { token-id: uint } { height: uint })

(define-public (mint-ticket)
  (let
    (
      (existing (map-get? purchase-count { owner: tx-sender }))
      (count (match existing v (get count v) u0))
      (limit (var-get max-per-user))
      (next (+ (var-get next-id) u1))
    )
    (if (<= (+ count u1) limit)
      (let ((result (nft-mint? event-ticket next tx-sender)))
        (begin
          (var-set next-id next)
          (map-set purchase-count { owner: tx-sender } { count: (+ count u1) })
          (map-set last-transfer-height { token-id: next } { height: stacks-block-height })
          result
        )
      )
      (err u100)
    )
  )
)

(define-public (transfer-ticket (token-id uint) (recipient principal))
  (let
    (
      (info (map-get? last-transfer-height { token-id: token-id }))
    )
    (match info v
      (let
        (
          (height (get height v))
          (cool (var-get cooldown-blocks))
        )
        (if (>= (- stacks-block-height height) cool)
          (let ((res (nft-transfer? event-ticket token-id tx-sender recipient)))
            (begin
              (map-set last-transfer-height { token-id: token-id } { height: stacks-block-height })
              res
            )
          )
          (err u102)
        )
      )
      (err u103)
    )
  )
)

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
(define-constant err-event-cancelled (err u116))
(define-constant err-refund-already-claimed (err u117))
(define-constant err-event-not-cancelled (err u118))
(define-constant err-invalid-quantity (err u119))
(define-constant err-exceeds-max-batch (err u120))

(define-data-var next-event-id uint u1)
(define-data-var next-ticket-id uint u1)
(define-data-var max-batch-size uint u10)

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
    is-active: bool,
    is-cancelled: bool,
    cancellation-time: (optional uint)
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

(define-map refund-claims
  {event-id: uint, ticket-id: uint}
  {
    claimer: principal,
    refund-amount: uint,
    claimed-at: uint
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
        is-active: true,
        is-cancelled: false,
        cancellation-time: none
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
    (asserts! (not (get is-cancelled event)) err-event-cancelled)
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
    (asserts! (not (get is-cancelled event)) err-event-cancelled)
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
    (asserts! (not (get is-cancelled event)) err-event-cancelled)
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

(define-public (cancel-event (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) err-event-not-found))
    )
    (asserts! (is-eq (get creator event) tx-sender) err-not-token-owner)
    (asserts! (not (get is-cancelled event)) err-event-cancelled)
    (asserts! (> (get event-time event) stacks-block-height) err-event-ended)
    
    (map-set events
      event-id
      (merge event {
        is-cancelled: true,
        cancellation-time: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

(define-public (claim-refund (event-id uint) (ticket-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) err-event-not-found))
      (ticket (unwrap! (map-get? tickets ticket-id) err-ticket-not-found))
      (refund-key {event-id: event-id, ticket-id: ticket-id})
      (existing-claim (map-get? refund-claims refund-key))
    )
    (asserts! (get is-cancelled event) err-event-not-cancelled)
    (asserts! (is-eq (get event-id ticket) event-id) err-ticket-not-found)
    (asserts! (is-eq (get owner ticket) tx-sender) err-not-token-owner)
    (asserts! (is-none existing-claim) err-refund-already-claimed)
    (asserts! (not (get is-used ticket)) err-ticket-already-used)
    
    (let
      (
        (refund-amount (get purchase-price ticket))
      )
      (try! (stx-transfer? refund-amount (get creator event) tx-sender))
      
      (map-set refund-claims
        refund-key
        {
          claimer: tx-sender,
          refund-amount: refund-amount,
          claimed-at: stacks-block-height
        }
      )
      (ok refund-amount)
    )
  )
)

(define-public (purchase-tickets-batch (event-id uint) (quantity uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) err-event-not-found))
      (total-cost (* (get ticket-price event) quantity))
      (starting-ticket-id (var-get next-ticket-id))
      (current-tickets (default-to (list) (map-get? event-tickets {event-id: event-id, owner: tx-sender})))
      (ticket-price (get ticket-price event))
    )
    (asserts! (> quantity u0) err-invalid-quantity)
    (asserts! (<= quantity (var-get max-batch-size)) err-exceeds-max-batch)
    (asserts! (get is-active event) err-event-not-active)
    (asserts! (not (get is-cancelled event)) err-event-cancelled)
    (asserts! (<= (+ (get tickets-sold event) quantity) (get max-tickets event)) err-event-sold-out)
    (asserts! (> (get event-time event) stacks-block-height) err-event-ended)
    
    (try! (stx-transfer? total-cost tx-sender (get creator event)))
    
    (let
      (
        (ticket-ids (unwrap! (mint-batch-tickets event-id ticket-price quantity starting-ticket-id) (err u121)))
      )
      (map-set event-tickets
        {event-id: event-id, owner: tx-sender}
        (unwrap! (as-max-len? (concat current-tickets ticket-ids) u50) (err u115))
      )
      
      (map-set events
        event-id
        (merge event {tickets-sold: (+ (get tickets-sold event) quantity)})
      )
      
      (var-set next-ticket-id (+ starting-ticket-id quantity))
      (ok ticket-ids)
    )
  )
)

(define-private (mint-batch-tickets (event-id uint) (ticket-price uint) (quantity uint) (starting-id uint))
  (if (is-eq quantity u1)
    (mint-single-ticket event-id ticket-price starting-id)
    (if (is-eq quantity u2)
      (mint-two-tickets event-id ticket-price starting-id)
      (if (is-eq quantity u3)
        (mint-three-tickets event-id ticket-price starting-id)
        (if (is-eq quantity u4)
          (mint-four-tickets event-id ticket-price starting-id)
          (if (is-eq quantity u5)
            (mint-five-tickets event-id ticket-price starting-id)
            (if (is-eq quantity u6)
              (mint-six-tickets event-id ticket-price starting-id)
              (if (is-eq quantity u7)
                (mint-seven-tickets event-id ticket-price starting-id)
                (if (is-eq quantity u8)
                  (mint-eight-tickets event-id ticket-price starting-id)
                  (if (is-eq quantity u9)
                    (mint-nine-tickets event-id ticket-price starting-id)
                    (mint-ten-tickets event-id ticket-price starting-id)
                  )
                )
              )
            )
          )
        )
      )
    )
  )
)

(define-private (mint-ticket-helper (event-id uint) (ticket-price uint) (ticket-id uint))
  (begin
    (unwrap! (nft-mint? event-ticket ticket-id tx-sender) (err u123))
    (map-set tickets
      ticket-id
      {
        event-id: event-id,
        owner: tx-sender,
        original-owner: tx-sender,
        purchase-time: stacks-block-height,
        last-transfer-time: stacks-block-height,
        purchase-price: ticket-price,
        is-used: false
      }
    )
    (ok ticket-id)
  )
)

(define-private (mint-single-ticket (event-id uint) (ticket-price uint) (start-id uint))
  (let ((t1 (try! (mint-ticket-helper event-id ticket-price start-id))))
    (ok (list t1))
  )
)

(define-private (mint-two-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
  )
    (ok (list t1 t2))
  )
)

(define-private (mint-three-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
  )
    (ok (list t1 t2 t3))
  )
)

(define-private (mint-four-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
  )
    (ok (list t1 t2 t3 t4))
  )
)

(define-private (mint-five-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
    (t5 (try! (mint-ticket-helper event-id ticket-price (+ start-id u4))))
  )
    (ok (list t1 t2 t3 t4 t5))
  )
)

(define-private (mint-six-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
    (t5 (try! (mint-ticket-helper event-id ticket-price (+ start-id u4))))
    (t6 (try! (mint-ticket-helper event-id ticket-price (+ start-id u5))))
  )
    (ok (list t1 t2 t3 t4 t5 t6))
  )
)

(define-private (mint-seven-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
    (t5 (try! (mint-ticket-helper event-id ticket-price (+ start-id u4))))
    (t6 (try! (mint-ticket-helper event-id ticket-price (+ start-id u5))))
    (t7 (try! (mint-ticket-helper event-id ticket-price (+ start-id u6))))
  )
    (ok (list t1 t2 t3 t4 t5 t6 t7))
  )
)

(define-private (mint-eight-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
    (t5 (try! (mint-ticket-helper event-id ticket-price (+ start-id u4))))
    (t6 (try! (mint-ticket-helper event-id ticket-price (+ start-id u5))))
    (t7 (try! (mint-ticket-helper event-id ticket-price (+ start-id u6))))
    (t8 (try! (mint-ticket-helper event-id ticket-price (+ start-id u7))))
  )
    (ok (list t1 t2 t3 t4 t5 t6 t7 t8))
  )
)

(define-private (mint-nine-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
    (t5 (try! (mint-ticket-helper event-id ticket-price (+ start-id u4))))
    (t6 (try! (mint-ticket-helper event-id ticket-price (+ start-id u5))))
    (t7 (try! (mint-ticket-helper event-id ticket-price (+ start-id u6))))
    (t8 (try! (mint-ticket-helper event-id ticket-price (+ start-id u7))))
    (t9 (try! (mint-ticket-helper event-id ticket-price (+ start-id u8))))
  )
    (ok (list t1 t2 t3 t4 t5 t6 t7 t8 t9))
  )
)

(define-private (mint-ten-tickets (event-id uint) (ticket-price uint) (start-id uint))
  (let (
    (t1 (try! (mint-ticket-helper event-id ticket-price start-id)))
    (t2 (try! (mint-ticket-helper event-id ticket-price (+ start-id u1))))
    (t3 (try! (mint-ticket-helper event-id ticket-price (+ start-id u2))))
    (t4 (try! (mint-ticket-helper event-id ticket-price (+ start-id u3))))
    (t5 (try! (mint-ticket-helper event-id ticket-price (+ start-id u4))))
    (t6 (try! (mint-ticket-helper event-id ticket-price (+ start-id u5))))
    (t7 (try! (mint-ticket-helper event-id ticket-price (+ start-id u6))))
    (t8 (try! (mint-ticket-helper event-id ticket-price (+ start-id u7))))
    (t9 (try! (mint-ticket-helper event-id ticket-price (+ start-id u8))))
    (t10 (try! (mint-ticket-helper event-id ticket-price (+ start-id u9))))
  )
    (ok (list t1 t2 t3 t4 t5 t6 t7 t8 t9 t10))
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
            (not (get is-cancelled event))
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

(define-read-only (get-refund-claim (event-id uint) (ticket-id uint))
  (map-get? refund-claims {event-id: event-id, ticket-id: ticket-id})
)

(define-read-only (is-event-cancelled (event-id uint))
  (match (map-get? events event-id)
    event (get is-cancelled event)
    false
  )
)

(define-read-only (can-claim-refund (event-id uint) (ticket-id uint) (claimer principal))
  (match (map-get? events event-id)
    event
      (match (map-get? tickets ticket-id)
        ticket
          (and
            (get is-cancelled event)
            (is-eq (get event-id ticket) event-id)
            (is-eq (get owner ticket) claimer)
            (not (get is-used ticket))
            (is-none (map-get? refund-claims {event-id: event-id, ticket-id: ticket-id}))
          )
        false
      )
    false
  )
)

(define-read-only (get-max-batch-size)
  (var-get max-batch-size)
)

(define-read-only (calculate-batch-cost (event-id uint) (quantity uint))
  (match (map-get? events event-id)
    event (some (* (get ticket-price event) quantity))
    none
  )
)

(define-read-only (can-purchase-batch (event-id uint) (quantity uint))
  (match (map-get? events event-id)
    event
      (and
        (> quantity u0)
        (<= quantity (var-get max-batch-size))
        (get is-active event)
        (not (get is-cancelled event))
        (<= (+ (get tickets-sold event) quantity) (get max-tickets event))
        (> (get event-time event) stacks-block-height)
      )
    false
  )
)

(define-map reservations
  {event-id: uint, reserver: principal}
  {
    quantity: uint,
    expires-at: uint,
    reserved-at: uint
  }
)

(define-read-only (get-reservation (event-id uint) (reserver principal))
  (map-get? reservations {event-id: event-id, reserver: reserver})
)

(define-public (reserve-tickets (event-id uint) (reserver principal) (quantity uint) (expires-at uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) (err u130)))
      (remaining (- (get max-tickets event) (get tickets-sold event)))
    )
    (asserts! (is-eq (get creator event) tx-sender) (err u131))
    (asserts! (get is-active event) (err u132))
    (asserts! (not (get is-cancelled event)) (err u133))
    (asserts! (> (get event-time event) stacks-block-height) (err u134))
    (asserts! (> quantity u0) (err u135))
    (asserts! (<= quantity remaining) (err u136))
    (asserts! (> expires-at stacks-block-height) (err u137))
    (map-set reservations {event-id: event-id, reserver: reserver} {quantity: quantity, expires-at: expires-at, reserved-at: stacks-block-height})
    (ok true)
  )
)

(define-public (purchase-reservation (event-id uint))
  (let
    (
      (event (unwrap! (map-get? events event-id) (err u130)))
      (reservation-key {event-id: event-id, reserver: tx-sender})
      (reservation (unwrap! (map-get? reservations reservation-key) (err u138)))
      (quantity (get quantity reservation))
      (remaining (- (get max-tickets event) (get tickets-sold event)))
      (ticket-price (get ticket-price event))
      (starting-ticket-id (var-get next-ticket-id))
      (current-tickets (default-to (list) (map-get? event-tickets {event-id: event-id, owner: tx-sender})))
      (total-cost (* ticket-price quantity))
    )
    (asserts! (get is-active event) (err u132))
    (asserts! (not (get is-cancelled event)) (err u133))
    (asserts! (> (get event-time event) stacks-block-height) (err u134))
    (asserts! (<= quantity remaining) (err u136))
    (asserts! (> (get expires-at reservation) stacks-block-height) (err u139))
    (try! (stx-transfer? total-cost tx-sender (get creator event)))
    (let
      (
        (ticket-ids (unwrap! (mint-batch-tickets event-id ticket-price quantity starting-ticket-id) (err u121)))
      )
      (map-set event-tickets {event-id: event-id, owner: tx-sender} (unwrap! (as-max-len? (concat current-tickets ticket-ids) u50) (err u115)))
      (map-set events event-id (merge event {tickets-sold: (+ (get tickets-sold event) quantity)}))
      (var-set next-ticket-id (+ starting-ticket-id quantity))
      (map-delete reservations reservation-key)
      (ok ticket-ids)
    )
  )
)

(define-public (airdrop-ticket (event-id uint) (recipient principal))
  (let
    (
      (event (unwrap! (map-get? events event-id) err-event-not-found))
      (ticket-id (var-get next-ticket-id))
      (current-tickets (default-to (list) (map-get? event-tickets {event-id: event-id, owner: recipient})))
    )
    (asserts! (is-eq (get creator event) tx-sender) err-not-token-owner)
    (asserts! (get is-active event) err-event-not-active)
    (asserts! (not (get is-cancelled event)) err-event-cancelled)
    (asserts! (< (get tickets-sold event) (get max-tickets event)) err-event-sold-out)
    (asserts! (> (get event-time event) stacks-block-height) err-event-ended)
    
    (try! (nft-mint? event-ticket ticket-id recipient))
    
    (map-set tickets
      ticket-id
      {
        event-id: event-id,
        owner: recipient,
        original-owner: recipient,
        purchase-time: stacks-block-height,
        last-transfer-time: stacks-block-height,
        purchase-price: u0,
        is-used: false
      }
    )
    
    (map-set event-tickets
      {event-id: event-id, owner: recipient}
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
