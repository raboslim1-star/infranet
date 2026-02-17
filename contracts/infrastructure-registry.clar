;; InfraNet - Blockchain Urban Infrastructure Registry
;; A decentralized registry for mapping and verifying urban infrastructure assets

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_INPUT (err u103))
(define-constant ERR_NOT_VALIDATOR (err u104))
(define-constant ERR_ALREADY_VERIFIED (err u105))
(define-constant ERR_CONTRACT_PAUSED (err u106))
(define-constant ERR_INVALID_STATUS (err u107))
(define-constant ERR_INSUFFICIENT_APPROVALS (err u108))

;; Asset type constants
(define-constant ASSET_TYPE_ROAD u1)
(define-constant ASSET_TYPE_BRIDGE u2)
(define-constant ASSET_TYPE_WATER u3)
(define-constant ASSET_TYPE_ELECTRICAL u4)
(define-constant ASSET_TYPE_FACILITY u5)

;; Asset status constants
(define-constant STATUS_PENDING u1)
(define-constant STATUS_ACTIVE u2)
(define-constant STATUS_MAINTENANCE u3)
(define-constant STATUS_DECOMMISSIONED u4)

;; Minimum validators required for verification
(define-constant MIN_VALIDATOR_APPROVALS u2)

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var asset-nonce uint u0)
(define-data-var maintenance-nonce uint u0)
(define-data-var total-assets uint u0)
(define-data-var total-verified-assets uint u0)

;; Data Maps

;; Infrastructure asset registry
(define-map assets
  { asset-id: uint }
  {
    asset-type: uint,
    latitude: int,
    longitude: int,
    installation-date: uint,
    capacity: uint,
    material: (string-ascii 50),
    dimensions: (string-ascii 100),
    status: uint,
    operator: principal,
    registered-by: principal,
    registered-at: uint,
    verified: bool,
    verification-count: uint,
    last-inspection: uint,
    notes: (string-utf8 500)
  }
)

;; Validator registry
(define-map validators
  { validator: principal }
  {
    active: bool,
    added-by: principal,
    added-at: uint,
    total-verifications: uint
  }
)

;; Asset verification tracking
(define-map asset-verifications
  { asset-id: uint, validator: principal }
  {
    verified: bool,
    verified-at: uint,
    comments: (string-utf8 200)
  }
)

;; Maintenance records
(define-map maintenance-records
  { record-id: uint }
  {
    asset-id: uint,
    maintenance-type: (string-ascii 50),
    performed-by: principal,
    performed-at: uint,
    cost: uint,
    description: (string-utf8 300),
    validator-approved: bool,
    validator: (optional principal)
  }
)

;; Asset maintenance history index
(define-map asset-maintenance-index
  { asset-id: uint, record-id: uint }
  { exists: bool }
)

;; Location index for spatial queries (simplified grid-based indexing)
(define-map location-grid
  { grid-lat: int, grid-lon: int, asset-id: uint }
  { exists: bool }
)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if contract is paused
(define-private (check-not-paused)
  (ok (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED))
)

;; Validate asset type
(define-private (is-valid-asset-type (asset-type uint))
  (or 
    (is-eq asset-type ASSET_TYPE_ROAD)
    (or (is-eq asset-type ASSET_TYPE_BRIDGE)
      (or (is-eq asset-type ASSET_TYPE_WATER)
        (or (is-eq asset-type ASSET_TYPE_ELECTRICAL)
          (is-eq asset-type ASSET_TYPE_FACILITY)
        )
      )
    )
  )
)

;; Validate status
(define-private (is-valid-status (status uint))
  (or 
    (is-eq status STATUS_PENDING)
    (or (is-eq status STATUS_ACTIVE)
      (or (is-eq status STATUS_MAINTENANCE)
        (is-eq status STATUS_DECOMMISSIONED)
      )
    )
  )
)

;; Calculate grid coordinates for spatial indexing
(define-private (calculate-grid-lat (latitude int))
  (/ latitude 1000)
)

(define-private (calculate-grid-lon (longitude int))
  (/ longitude 1000)
)

;; Public Functions - Administrative

;; Add validator to the registry
(define-public (add-validator (validator principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? validators { validator: validator })) ERR_ALREADY_EXISTS)
    (ok (map-set validators
      { validator: validator }
      {
        active: true,
        added-by: tx-sender,
        added-at: stacks-block-height,
        total-verifications: u0
      }
    ))
  )
)

;; Remove validator from the registry
(define-public (remove-validator (validator principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? validators { validator: validator })) ERR_NOT_FOUND)
    (ok (map-set validators
      { validator: validator }
      {
        active: false,
        added-by: tx-sender,
        added-at: stacks-block-height,
        total-verifications: u0
      }
    ))
  )
)

;; Toggle contract pause state
(define-public (toggle-pause)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (var-set contract-paused (not (var-get contract-paused))))
  )
)

;; Public Functions - Asset Management

;; Register a new infrastructure asset
(define-public (register-asset
  (asset-type uint)
  (latitude int)
  (longitude int)
  (installation-date uint)
  (capacity uint)
  (material (string-ascii 50))
  (dimensions (string-ascii 100))
  (operator principal)
  (notes (string-utf8 500))
  )
  (let
    (
      (new-asset-id (+ (var-get asset-nonce) u1))
      (grid-lat (calculate-grid-lat latitude))
      (grid-lon (calculate-grid-lon longitude))
    )
    (try! (check-not-paused))
    (asserts! (is-valid-asset-type asset-type) ERR_INVALID_INPUT)
    (var-set asset-nonce new-asset-id)
    (var-set total-assets (+ (var-get total-assets) u1))
    (map-set assets
      { asset-id: new-asset-id }
      {
        asset-type: asset-type,
        latitude: latitude,
        longitude: longitude,
        installation-date: installation-date,
        capacity: capacity,
        material: material,
        dimensions: dimensions,
        status: STATUS_PENDING,
        operator: operator,
        registered-by: tx-sender,
        registered-at: stacks-block-height,
        verified: false,
        verification-count: u0,
        last-inspection: u0,
        notes: notes
      }
    )
    (map-set location-grid
      { grid-lat: grid-lat, grid-lon: grid-lon, asset-id: new-asset-id }
      { exists: true }
    )
    (ok new-asset-id)
  )
)

;; Verify an asset (requires validator status)
(define-public (verify-asset (asset-id uint) (comments (string-utf8 200)))
  (let
    (
      (asset (unwrap! (map-get? assets { asset-id: asset-id }) ERR_NOT_FOUND))
      (validator-info (unwrap! (map-get? validators { validator: tx-sender }) ERR_NOT_VALIDATOR))
      (existing-verification (map-get? asset-verifications { asset-id: asset-id, validator: tx-sender }))
    )
    (try! (check-not-paused))
    (asserts! (get active validator-info) ERR_NOT_VALIDATOR)
    (asserts! (is-none existing-verification) ERR_ALREADY_VERIFIED)
    (map-set asset-verifications
      { asset-id: asset-id, validator: tx-sender }
      {
        verified: true,
        verified-at: stacks-block-height,
        comments: comments
      }
    )
    (let
      (
        (new-verification-count (+ (get verification-count asset) u1))
        (is-now-verified (>= new-verification-count MIN_VALIDATOR_APPROVALS))
      )
      (map-set assets
        { asset-id: asset-id }
        (merge asset {
          verification-count: new-verification-count,
          verified: is-now-verified,
          status: (if is-now-verified STATUS_ACTIVE (get status asset))
        })
      )
      (if is-now-verified
        (var-set total-verified-assets (+ (var-get total-verified-assets) u1))
        true
      )
      (map-set validators
        { validator: tx-sender }
        (merge validator-info {
          total-verifications: (+ (get total-verifications validator-info) u1)
        })
      )
      (ok new-verification-count)
    )
  )
)

;; Update asset status
(define-public (update-asset-status (asset-id uint) (new-status uint))
  (let
    (
      (asset (unwrap! (map-get? assets { asset-id: asset-id }) ERR_NOT_FOUND))
      (validator-info (map-get? validators { validator: tx-sender }))
    )
    (try! (check-not-paused))
    (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
    (asserts!
      (or
        (is-eq tx-sender (get registered-by asset))
        (is-eq tx-sender (get operator asset))
        (and
          (is-some validator-info)
          (get active (unwrap-panic validator-info))
        )
      )
      ERR_UNAUTHORIZED
    )
    (ok (map-set assets
      { asset-id: asset-id }
      (merge asset { status: new-status })
    ))
  )
)

;; Record maintenance activity
(define-public (record-maintenance
  (asset-id uint)
  (maintenance-type (string-ascii 50))
  (cost uint)
  (description (string-utf8 300))
  )
  (let
    (
      (asset (unwrap! (map-get? assets { asset-id: asset-id }) ERR_NOT_FOUND))
      (new-record-id (+ (var-get maintenance-nonce) u1))
    )
    (try! (check-not-paused))
    (asserts! (get verified asset) ERR_INSUFFICIENT_APPROVALS)
    (var-set maintenance-nonce new-record-id)
    (map-set maintenance-records
      { record-id: new-record-id }
      {
        asset-id: asset-id,
        maintenance-type: maintenance-type,
        performed-by: tx-sender,
        performed-at: stacks-block-height,
        cost: cost,
        description: description,
        validator-approved: false,
        validator: none
      }
    )
    (map-set asset-maintenance-index
      { asset-id: asset-id, record-id: new-record-id }
      { exists: true }
    )
    (map-set assets
      { asset-id: asset-id }
      (merge asset { last-inspection: stacks-block-height })
    )
    (ok new-record-id)
  )
)

;; Approve maintenance record (validator only)
(define-public (approve-maintenance (record-id uint))
  (let
    (
      (record (unwrap! (map-get? maintenance-records { record-id: record-id }) ERR_NOT_FOUND))
      (validator-info (unwrap! (map-get? validators { validator: tx-sender }) ERR_NOT_VALIDATOR))
    )
    (try! (check-not-paused))
    (asserts! (get active validator-info) ERR_NOT_VALIDATOR)
    (ok (map-set maintenance-records
      { record-id: record-id }
      (merge record {
        validator-approved: true,
        validator: (some tx-sender)
      })
    ))
  )
)

;; Read-only Functions

;; Get asset details
(define-read-only (get-asset (asset-id uint))
  (map-get? assets { asset-id: asset-id })
)

;; Get validator information
(define-read-only (get-validator-info (validator principal))
  (map-get? validators { validator: validator })
)

;; Check if an address is an active validator
(define-read-only (is-validator (address principal))
  (match (map-get? validators { validator: address })
    validator-info (get active validator-info)
    false
  )
)

;; Get asset verification by validator
(define-read-only (get-asset-verification (asset-id uint) (validator principal))
  (map-get? asset-verifications { asset-id: asset-id, validator: validator })
)

;; Get maintenance record
(define-read-only (get-maintenance-record (record-id uint))
  (map-get? maintenance-records { record-id: record-id })
)

;; Check if maintenance record exists for asset
(define-read-only (has-maintenance-record (asset-id uint) (record-id uint))
  (default-to false
    (get exists (map-get? asset-maintenance-index { asset-id: asset-id, record-id: record-id }))
  )
)

;; Check if asset exists in location grid
(define-read-only (asset-in-location (grid-lat int) (grid-lon int) (asset-id uint))
  (default-to false
    (get exists (map-get? location-grid { grid-lat: grid-lat, grid-lon: grid-lon, asset-id: asset-id }))
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-assets: (var-get total-assets),
    total-verified-assets: (var-get total-verified-assets),
    asset-nonce: (var-get asset-nonce),
    maintenance-nonce: (var-get maintenance-nonce),
    is-paused: (var-get contract-paused)
  }
)

;; Get current asset nonce
(define-read-only (get-asset-nonce)
  (var-get asset-nonce)
)

;; Get current maintenance nonce
(define-read-only (get-maintenance-nonce)
  (var-get maintenance-nonce)
)

;; Check if contract is paused
(define-read-only (is-paused)
  (var-get contract-paused)
)

;; Check if caller is owner
(define-read-only (check-is-owner (caller principal))
  (is-eq caller CONTRACT_OWNER)
)

