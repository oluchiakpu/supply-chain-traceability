;; Product Registry Contract
;; Smart contract for registering and updating product lifecycle data

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PRODUCT_NOT_FOUND (err u101))
(define-constant ERR_PRODUCT_EXISTS (err u102))
(define-constant ERR_INVALID_INPUT (err u103))
(define-constant ERR_INVALID_STATUS (err u104))
(define-constant ERR_INVALID_PARTY (err u105))
(define-constant ERR_EVENT_EXISTS (err u106))

;; Product Status Constants
(define-constant STATUS_MANUFACTURED "manufactured")
(define-constant STATUS_SHIPPED "shipped")
(define-constant STATUS_IN_TRANSIT "in-transit")
(define-constant STATUS_DELIVERED "delivered")
(define-constant STATUS_RECALLED "recalled")
(define-constant STATUS_DISPOSED "disposed")

;; Data Variables
(define-data-var product-counter uint u0)
(define-data-var event-counter uint u0)
(define-data-var total-products uint u0)

;; Data Maps
(define-map Products
  { product-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    manufacturer: principal,
    batch-id: (string-ascii 50),
    manufacturing-date: uint,
    expiry-date: (optional uint),
    current-status: (string-ascii 20),
    current-location: (string-ascii 100),
    current-holder: principal,
    quality-grade: (string-ascii 10),
    certifications: (list 5 (string-ascii 50)),
    metadata: (string-ascii 500)
  }
)

(define-map ProductEvents
  { event-id: uint }
  {
    product-id: uint,
    event-type: (string-ascii 30),
    description: (string-ascii 200),
    location: (string-ascii 100),
    timestamp: uint,
    party: principal,
    temperature: (optional int),
    humidity: (optional uint),
    additional-data: (string-ascii 300)
  }
)

(define-map ProductEventHistory
  { product-id: uint }
  { event-ids: (list 50 uint) }
)

(define-map QualityChecks
  { product-id: uint, check-id: uint }
  {
    inspector: principal,
    timestamp: uint,
    test-results: (list 10 (string-ascii 100)),
    passed: bool,
    grade: (string-ascii 10),
    notes: (string-ascii 300)
  }
)

(define-map ProductQualityHistory
  { product-id: uint }
  { check-ids: (list 20 uint) }
)

(define-map AuthorizedParties
  { party: principal }
  {
    name: (string-ascii 100),
    role: (string-ascii 30),
    authorized-actions: (list 10 (string-ascii 30)),
    is-active: bool,
    registration-date: uint
  }
)

(define-map BatchInfo
  { batch-id: (string-ascii 50) }
  {
    manufacturer: principal,
    production-date: uint,
    product-ids: (list 100 uint),
    total-quantity: uint,
    raw-materials: (list 10 (string-ascii 100))
  }
)

;; Private Functions
(define-private (increment-product-counter)
  (let ((current-count (var-get product-counter)))
    (var-set product-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-event-counter)
  (let ((current-count (var-get event-counter)))
    (var-set event-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (is-authorized-party (party principal) (action (string-ascii 30)))
  (match (map-get? AuthorizedParties { party: party })
    party-data
      (and 
        (get is-active party-data)
        (is-some (index-of (get authorized-actions party-data) action))
      )
    false
  )
)

(define-private (add-event-to-history (product-id uint) (event-id uint))
  (let (
    (current-events (default-to (list) (get event-ids (map-get? ProductEventHistory { product-id: product-id }))))
    (updated-events (unwrap! (as-max-len? (append current-events event-id) u50) false))
  )
    (map-set ProductEventHistory { product-id: product-id } { event-ids: updated-events })
    true
  )
)

(define-private (add-quality-check-to-history (product-id uint) (check-id uint))
  (let (
    (current-checks (default-to (list) (get check-ids (map-get? ProductQualityHistory { product-id: product-id }))))
    (updated-checks (unwrap! (as-max-len? (append current-checks check-id) u20) false))
  )
    (map-set ProductQualityHistory { product-id: product-id } { check-ids: updated-checks })
    true
  )
)

;; Public Functions
(define-public (register-party
    (party principal)
    (name (string-ascii 100))
    (role (string-ascii 30))
    (authorized-actions (list 10 (string-ascii 30)))
  )
  (begin
    ;; Only contract owner can register parties
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len role) u0) ERR_INVALID_INPUT)
    (asserts! (> (len authorized-actions) u0) ERR_INVALID_INPUT)
    
    ;; Register the party
    (map-set AuthorizedParties
      { party: party }
      {
        name: name,
        role: role,
        authorized-actions: authorized-actions,
        is-active: true,
        registration-date: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (register-product
    (name (string-ascii 100))
    (category (string-ascii 50))
    (batch-id (string-ascii 50))
    (expiry-date (optional uint))
    (quality-grade (string-ascii 10))
    (certifications (list 5 (string-ascii 50)))
    (metadata (string-ascii 500))
  )
  (let (
    (product-id (increment-product-counter))
    (manufacturer tx-sender)
  )
    ;; Validate authorization
    (asserts! (is-authorized-party tx-sender "register") ERR_UNAUTHORIZED)
    
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len category) u0) ERR_INVALID_INPUT)
    (asserts! (> (len batch-id) u0) ERR_INVALID_INPUT)
    
    ;; Register the product
    (map-set Products
      { product-id: product-id }
      {
        name: name,
        category: category,
        manufacturer: manufacturer,
        batch-id: batch-id,
        manufacturing-date: stacks-block-height,
        expiry-date: expiry-date,
        current-status: STATUS_MANUFACTURED,
        current-location: "Manufacturing Facility",
        current-holder: manufacturer,
        quality-grade: quality-grade,
        certifications: certifications,
        metadata: metadata
      }
    )
    
    ;; Update batch information
    (let (
      (current-batch (default-to 
        { manufacturer: manufacturer, production-date: stacks-block-height, product-ids: (list), total-quantity: u0, raw-materials: (list) }
        (map-get? BatchInfo { batch-id: batch-id })
      ))
      (updated-product-ids (unwrap! (as-max-len? (append (get product-ids current-batch) product-id) u100) ERR_INVALID_INPUT))
    )
      (map-set BatchInfo
        { batch-id: batch-id }
        (merge current-batch {
          product-ids: updated-product-ids,
          total-quantity: (+ (get total-quantity current-batch) u1)
        })
      )
    )
    
    ;; Create initial manufacturing event
    (let (
      (event-id (increment-event-counter))
    )
      (map-set ProductEvents
        { event-id: event-id }
        {
          product-id: product-id,
          event-type: "manufacturing",
          description: "Product manufactured",
          location: "Manufacturing Facility",
          timestamp: stacks-block-height,
          party: manufacturer,
          temperature: none,
          humidity: none,
          additional-data: (default-to "" (as-max-len? metadata u300))
        }
      )
      
      (add-event-to-history product-id event-id)
    )
    
    ;; Increment total products
    (var-set total-products (+ (var-get total-products) u1))
    
    (ok product-id)
  )
)

(define-public (update-product-location
    (product-id uint)
    (new-location (string-ascii 100))
    (new-holder principal)
    (temperature (optional int))
    (humidity (optional uint))
    (notes (string-ascii 300))
  )
  (let (
    (product-data (unwrap! (map-get? Products { product-id: product-id }) ERR_PRODUCT_NOT_FOUND))
    (event-id (increment-event-counter))
  )
    ;; Validate authorization
    (asserts! (is-authorized-party tx-sender "update") ERR_UNAUTHORIZED)
    
    ;; Update product location and holder
    (map-set Products
      { product-id: product-id }
      (merge product-data {
        current-location: new-location,
        current-holder: new-holder
      })
    )
    
    ;; Create location update event
    (map-set ProductEvents
      { event-id: event-id }
      {
        product-id: product-id,
        event-type: "location-update",
        description: "Product location updated",
        location: new-location,
        timestamp: stacks-block-height,
        party: tx-sender,
        temperature: temperature,
        humidity: humidity,
        additional-data: notes
      }
    )
    
    (add-event-to-history product-id event-id)
    (ok event-id)
  )
)

(define-public (update-product-status
    (product-id uint)
    (new-status (string-ascii 20))
    (description (string-ascii 200))
  )
  (let (
    (product-data (unwrap! (map-get? Products { product-id: product-id }) ERR_PRODUCT_NOT_FOUND))
    (event-id (increment-event-counter))
  )
    ;; Validate authorization
    (asserts! (is-authorized-party tx-sender "update") ERR_UNAUTHORIZED)
    
    ;; Update product status
    (map-set Products
      { product-id: product-id }
      (merge product-data { current-status: new-status })
    )
    
    ;; Create status update event
    (map-set ProductEvents
      { event-id: event-id }
      {
        product-id: product-id,
        event-type: "status-update",
        description: description,
        location: (get current-location product-data),
        timestamp: stacks-block-height,
        party: tx-sender,
        temperature: none,
        humidity: none,
        additional-data: new-status
      }
    )
    
    (add-event-to-history product-id event-id)
    (ok true)
  )
)

(define-public (add-quality-check
    (product-id uint)
    (test-results (list 10 (string-ascii 100)))
    (passed bool)
    (grade (string-ascii 10))
    (notes (string-ascii 300))
  )
  (let (
    (product-data (unwrap! (map-get? Products { product-id: product-id }) ERR_PRODUCT_NOT_FOUND))
    (check-id stacks-block-height) ;; Using block height as unique check ID
    (event-id (increment-event-counter))
  )
    ;; Validate authorization
    (asserts! (is-authorized-party tx-sender "inspect") ERR_UNAUTHORIZED)
    
    ;; Record quality check
    (map-set QualityChecks
      { product-id: product-id, check-id: check-id }
      {
        inspector: tx-sender,
        timestamp: stacks-block-height,
        test-results: test-results,
        passed: passed,
        grade: grade,
        notes: notes
      }
    )
    
    ;; Update product quality grade if check passed
    (if passed
      (map-set Products
        { product-id: product-id }
        (merge product-data { quality-grade: grade })
      )
      true
    )
    
    ;; Create quality check event
    (map-set ProductEvents
      { event-id: event-id }
      {
        product-id: product-id,
        event-type: "quality-check",
        description: (if passed "Quality check passed" "Quality check failed"),
        location: (get current-location product-data),
        timestamp: stacks-block-height,
        party: tx-sender,
        temperature: none,
        humidity: none,
        additional-data: notes
      }
    )
    
    (add-quality-check-to-history product-id check-id)
    (add-event-to-history product-id event-id)
    (ok check-id)
  )
)

;; Read-only functions
(define-read-only (get-product (product-id uint))
  (map-get? Products { product-id: product-id })
)

(define-read-only (get-product-events (product-id uint))
  (map-get? ProductEventHistory { product-id: product-id })
)

(define-read-only (get-event (event-id uint))
  (map-get? ProductEvents { event-id: event-id })
)

(define-read-only (get-quality-check (product-id uint) (check-id uint))
  (map-get? QualityChecks { product-id: product-id, check-id: check-id })
)

(define-read-only (get-product-quality-history (product-id uint))
  (map-get? ProductQualityHistory { product-id: product-id })
)

(define-read-only (get-authorized-party (party principal))
  (map-get? AuthorizedParties { party: party })
)

(define-read-only (get-batch-info (batch-id (string-ascii 50)))
  (map-get? BatchInfo { batch-id: batch-id })
)

(define-read-only (get-total-products)
  (var-get total-products)
)

(define-read-only (get-product-counter)
  (var-get product-counter)
)

(define-read-only (get-event-counter)
  (var-get event-counter)
)

(define-read-only (verify-product-authenticity (product-id uint))
  (match (map-get? Products { product-id: product-id })
    product-data (some {
      is-authentic: true,
      manufacturer: (get manufacturer product-data),
      manufacturing-date: (get manufacturing-date product-data),
      current-status: (get current-status product-data)
    })
    none
  )
)

