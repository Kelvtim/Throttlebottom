;; Throttlebottom - Weather Derivatives Smart Contract
;; A decentralized platform for weather-based financial instruments
;; Enables hedging against weather risks for agriculture and energy sectors

;; ============================================================================
;; Constants & Error Codes
;; ============================================================================

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_PARAMS (err u101))
(define-constant ERR_CONTRACT_NOT_FOUND (err u102))
(define-constant ERR_CONTRACT_EXPIRED (err u103))
(define-constant ERR_CONTRACT_ALREADY_SETTLED (err u104))
(define-constant ERR_CONTRACT_NOT_EXPIRED (err u105))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u106))
(define-constant ERR_ORACLE_NOT_AUTHORIZED (err u107))
(define-constant ERR_INVALID_WEATHER_DATA (err u108))
(define-constant ERR_POSITION_NOT_FOUND (err u109))
(define-constant ERR_CANNOT_CLOSE_POSITION (err u110))
(define-constant ERR_TRANSFER_FAILED (err u111))
(define-constant ERR_CONTRACT_PAUSED (err u112))

;; Contract parameters
(define-constant MIN_CONTRACT_DURATION u144) ;; ~1 day in blocks
(define-constant MAX_CONTRACT_DURATION u52560) ;; ~1 year in blocks
(define-constant MIN_STRIKE_VALUE u0)
(define-constant MAX_STRIKE_VALUE u1000000) ;; Max weather value
(define-constant COLLATERAL_RATIO u150) ;; 150% collateralization
(define-constant BASIS_POINTS u10000)

;; Weather metric types
(define-constant METRIC_TEMPERATURE u1)
(define-constant METRIC_RAINFALL u2)
(define-constant METRIC_WIND_SPEED u3)
(define-constant METRIC_HUMIDITY u4)
(define-constant METRIC_SOLAR_RADIATION u5)

;; Contract types
(define-constant TYPE_CALL u1) ;; Pays when weather exceeds strike
(define-constant TYPE_PUT u2)  ;; Pays when weather below strike

;; Position types
(define-constant POSITION_LONG u1)
(define-constant POSITION_SHORT u2)

;; ============================================================================
;; Data Variables
;; ============================================================================

(define-data-var contract-nonce uint u0)
(define-data-var position-nonce uint u0)
(define-data-var protocol-fee-bps uint u50) ;; 0.5% fee
(define-data-var contract-paused bool false)
(define-data-var treasury principal CONTRACT_OWNER)

;; ============================================================================
;; Data Maps
;; ============================================================================

;; Weather derivative contracts
(define-map weather-contracts
  uint ;; contract-id
  {
    creator: principal,
    metric-type: uint,
    location-id: (string-ascii 50), ;; Geographic identifier
    strike-value: uint,
    contract-type: uint, ;; call or put
    premium: uint,
    payout-cap: uint,
    start-block: uint,
    expiry-block: uint,
    collateral: uint,
    settled: bool,
    final-value: (optional uint),
    total-long-positions: uint,
    total-short-positions: uint
  }
)

;; Individual positions in contracts
(define-map positions
  uint ;; position-id
  {
    contract-id: uint,
    holder: principal,
    position-type: uint, ;; 1=long, 2=short
    size: uint,
    entry-premium: uint,
    collateral-locked: uint,
    active: bool
  }
)

;; User position tracking
(define-map user-positions
  { user: principal, contract-id: uint }
  (list 100 uint) ;; List of position IDs
)

;; Authorized oracles
(define-map authorized-oracles principal bool)

;; Weather data submissions
(define-map weather-data
  { contract-id: uint, oracle: principal }
  {
    value: uint,
    timestamp: uint,
    verified: bool
  }
)

;; ============================================================================
;; Authorization & Access Control
;; ============================================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-authorized-oracle)
  (default-to false (map-get? authorized-oracles tx-sender))
)

(define-read-only (is-oracle (address principal))
  (default-to false (map-get? authorized-oracles address))
)

;; ============================================================================
;; Administrative Functions
;; ============================================================================

(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (map-set authorized-oracles oracle true))
  )
)

(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (map-delete authorized-oracles oracle))
  )
)

(define-public (set-protocol-fee (fee-bps uint))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (<= fee-bps u500) ERR_INVALID_PARAMS) ;; Max 5%
    (ok (var-set protocol-fee-bps fee-bps))
  )
)

(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (var-set contract-paused true))
  )
)

(define-public (resume-contract)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (var-set contract-paused false))
  )
)

(define-public (set-treasury (new-treasury principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok (var-set treasury new-treasury))
  )
)

;; ============================================================================
;; Helper Functions
;; ============================================================================

(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

(define-private (max (a uint) (b uint))
  (if (>= a b) a b)
)

;; Helper function to track user positions
(define-private (update-user-positions (user principal) (contract-id uint) (position-id uint))
  (let
    (
      (current-positions (default-to (list) 
        (map-get? user-positions { user: user, contract-id: contract-id })))
    )
    (map-set user-positions 
      { user: user, contract-id: contract-id }
      (unwrap-panic (as-max-len? (append current-positions position-id) u100))
    )
  )
)

;; ============================================================================
;; Core Contract Functions
;; ============================================================================

;; Create a new weather derivative contract
(define-public (create-weather-contract
    (metric-type uint)
    (location-id (string-ascii 50))
    (strike-value uint)
    (contract-type uint)
    (premium uint)
    (payout-cap uint)
    (duration uint)
    (collateral-amount uint))
  (let
    (
      (contract-id (var-get contract-nonce))
      (current-block stacks-block-height)
      (expiry-block (+ current-block duration))
      (required-collateral (/ (* payout-cap COLLATERAL_RATIO) u100))
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (or (is-eq metric-type METRIC_TEMPERATURE)
                  (is-eq metric-type METRIC_RAINFALL)
                  (is-eq metric-type METRIC_WIND_SPEED)
                  (is-eq metric-type METRIC_HUMIDITY)
                  (is-eq metric-type METRIC_SOLAR_RADIATION))
              ERR_INVALID_PARAMS)
    (asserts! (and (>= duration MIN_CONTRACT_DURATION)
                   (<= duration MAX_CONTRACT_DURATION))
              ERR_INVALID_PARAMS)
    (asserts! (and (>= strike-value MIN_STRIKE_VALUE)
                   (<= strike-value MAX_STRIKE_VALUE))
              ERR_INVALID_PARAMS)
    (asserts! (or (is-eq contract-type TYPE_CALL)
                  (is-eq contract-type TYPE_PUT))
              ERR_INVALID_PARAMS)
    (asserts! (> premium u0) ERR_INVALID_PARAMS)
    (asserts! (> payout-cap u0) ERR_INVALID_PARAMS)
    (asserts! (>= collateral-amount required-collateral) ERR_INSUFFICIENT_COLLATERAL)
    
    ;; Lock collateral
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    
    ;; Create contract
    (map-set weather-contracts contract-id
      {
        creator: tx-sender,
        metric-type: metric-type,
        location-id: location-id,
        strike-value: strike-value,
        contract-type: contract-type,
        premium: premium,
        payout-cap: payout-cap,
        start-block: current-block,
        expiry-block: expiry-block,
        collateral: collateral-amount,
        settled: false,
        final-value: none,
        total-long-positions: u0,
        total-short-positions: u0
      }
    )
    
    (var-set contract-nonce (+ contract-id u1))
    (ok contract-id)
  )
)

;; Open a long position (buyer - pays premium, receives payout)
(define-public (open-long-position (contract-id uint) (size uint))
  (let
    (
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (position-id (var-get position-nonce))
      (premium-payment (* (get premium contract) size))
      (fee (/ (* premium-payment (var-get protocol-fee-bps)) BASIS_POINTS))
      (total-payment (+ premium-payment fee))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (not (get settled contract)) ERR_CONTRACT_ALREADY_SETTLED)
    (asserts! (< current-block (get expiry-block contract)) ERR_CONTRACT_EXPIRED)
    (asserts! (> size u0) ERR_INVALID_PARAMS)
    
    ;; Transfer premium + fee
    (try! (stx-transfer? total-payment tx-sender (as-contract tx-sender)))
    
    ;; Create position
    (map-set positions position-id
      {
        contract-id: contract-id,
        holder: tx-sender,
        position-type: POSITION_LONG,
        size: size,
        entry-premium: premium-payment,
        collateral-locked: u0,
        active: true
      }
    )
    
    ;; Update contract totals
    (map-set weather-contracts contract-id
      (merge contract { 
        total-long-positions: (+ (get total-long-positions contract) size)
      })
    )
    
    ;; Track user positions
    (update-user-positions tx-sender contract-id position-id)
    
    (var-set position-nonce (+ position-id u1))
    (ok position-id)
  )
)

;; Open a short position (seller - receives premium, provides payout)
(define-public (open-short-position (contract-id uint) (size uint))
  (let
    (
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (position-id (var-get position-nonce))
      (max-payout (* (get payout-cap contract) size))
      (required-collateral (/ (* max-payout COLLATERAL_RATIO) u100))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (not (get settled contract)) ERR_CONTRACT_ALREADY_SETTLED)
    (asserts! (< current-block (get expiry-block contract)) ERR_CONTRACT_EXPIRED)
    (asserts! (> size u0) ERR_INVALID_PARAMS)
    
    ;; Lock collateral
    (try! (stx-transfer? required-collateral tx-sender (as-contract tx-sender)))
    
    ;; Create position
    (map-set positions position-id
      {
        contract-id: contract-id,
        holder: tx-sender,
        position-type: POSITION_SHORT,
        size: size,
        entry-premium: u0,
        collateral-locked: required-collateral,
        active: true
      }
    )
    
    ;; Update contract totals
    (map-set weather-contracts contract-id
      (merge contract { 
        total-short-positions: (+ (get total-short-positions contract) size)
      })
    )
    
    ;; Track user positions
    (update-user-positions tx-sender contract-id position-id)
    
    (var-set position-nonce (+ position-id u1))
    (ok position-id)
  )
)

;; ============================================================================
;; Oracle & Settlement Functions
;; ============================================================================

;; Submit weather data (oracle only)
(define-public (submit-weather-data (contract-id uint) (value uint))
  (let
    (
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (is-authorized-oracle) ERR_ORACLE_NOT_AUTHORIZED)
    (asserts! (not (get settled contract)) ERR_CONTRACT_ALREADY_SETTLED)
    (asserts! (>= current-block (get expiry-block contract)) ERR_CONTRACT_NOT_EXPIRED)
    (asserts! (<= value MAX_STRIKE_VALUE) ERR_INVALID_WEATHER_DATA)
    
    ;; Store weather data
    (map-set weather-data 
      { contract-id: contract-id, oracle: tx-sender }
      {
        value: value,
        timestamp: current-block,
        verified: true
      }
    )
    
    (ok true)
  )
)

;; Settle contract using oracle data
(define-public (settle-contract (contract-id uint) (final-weather-value uint))
  (let
    (
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (weather-submission (map-get? weather-data 
        { contract-id: contract-id, oracle: tx-sender }))
      (current-block stacks-block-height)
    )
    ;; Validations
    (asserts! (is-authorized-oracle) ERR_ORACLE_NOT_AUTHORIZED)
    (asserts! (not (get settled contract)) ERR_CONTRACT_ALREADY_SETTLED)
    (asserts! (>= current-block (get expiry-block contract)) ERR_CONTRACT_NOT_EXPIRED)
    (asserts! (is-some weather-submission) ERR_INVALID_WEATHER_DATA)
    (asserts! (is-eq final-weather-value 
      (get value (unwrap-panic weather-submission))) ERR_INVALID_WEATHER_DATA)
    
    ;; Update contract with final value
    (map-set weather-contracts contract-id
      (merge contract {
        settled: true,
        final-value: (some final-weather-value)
      })
    )
    
    (ok true)
  )
)

;; Calculate payout for a position
(define-private (calculate-payout (contract {
    creator: principal,
    metric-type: uint,
    location-id: (string-ascii 50),
    strike-value: uint,
    contract-type: uint,
    premium: uint,
    payout-cap: uint,
    start-block: uint,
    expiry-block: uint,
    collateral: uint,
    settled: bool,
    final-value: (optional uint),
    total-long-positions: uint,
    total-short-positions: uint
  })
  (position {
    contract-id: uint,
    holder: principal,
    position-type: uint,
    size: uint,
    entry-premium: uint,
    collateral-locked: uint,
    active: bool
  }))
  (let
    (
      (final-value (unwrap-panic (get final-value contract)))
      (strike (get strike-value contract))
      (contract-type (get contract-type contract))
      (size (get size position))
      (cap (get payout-cap contract))
    )
    (if (is-eq (get position-type position) POSITION_LONG)
      (if (is-eq contract-type TYPE_CALL)
        ;; Call option: pays when final > strike
        (if (> final-value strike)
          (let ((diff (- final-value strike)))
            (min (* diff size) (* cap size))
          )
          u0
        )
        ;; Put option: pays when final < strike
        (if (< final-value strike)
          (let ((diff (- strike final-value)))
            (min (* diff size) (* cap size))
          )
          u0
        )
      )
      ;; Short position: loses what long positions gain
      u0
    )
  )
)

;; Claim payout for a position
(define-public (claim-payout (position-id uint))
  (let
    (
      (position (unwrap! (map-get? positions position-id) ERR_POSITION_NOT_FOUND))
      (contract-id (get contract-id position))
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (payout (calculate-payout contract position))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get holder position)) ERR_UNAUTHORIZED)
    (asserts! (get active position) ERR_POSITION_NOT_FOUND)
    (asserts! (get settled contract) ERR_CONTRACT_NOT_EXPIRED)
    
    ;; Mark position as inactive
    (map-set positions position-id
      (merge position { active: false })
    )
    
    ;; Transfer payout if any
    (if (> payout u0)
      (try! (as-contract (stx-transfer? payout tx-sender (get holder position))))
      true
    )
    
    ;; Return unused collateral for short positions
    (if (is-eq (get position-type position) POSITION_SHORT)
      (let ((collateral-return (- (get collateral-locked position) payout)))
        (if (> collateral-return u0)
          (try! (as-contract (stx-transfer? collateral-return tx-sender (get holder position))))
          true
        )
      )
      true
    )
    
    (ok payout)
  )
)

;; ============================================================================
;; Read-Only Functions
;; ============================================================================

(define-read-only (get-contract (contract-id uint))
  (map-get? weather-contracts contract-id)
)

(define-read-only (get-position (position-id uint))
  (map-get? positions position-id)
)

(define-read-only (get-user-positions (user principal) (contract-id uint))
  (map-get? user-positions { user: user, contract-id: contract-id })
)

(define-read-only (get-weather-data (contract-id uint) (oracle principal))
  (map-get? weather-data { contract-id: contract-id, oracle: oracle })
)

(define-read-only (get-protocol-fee)
  (var-get protocol-fee-bps)
)

(define-read-only (is-paused)
  (var-get contract-paused)
)

(define-read-only (get-contract-count)
  (var-get contract-nonce)
)

(define-read-only (get-position-count)
  (var-get position-nonce)
)

(define-read-only (get-treasury)
  (var-get treasury)
)

;; Calculate potential payout for a long position
(define-read-only (calculate-potential-payout 
    (contract-id uint) 
    (size uint) 
    (hypothetical-value uint))
  (let
    (
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (strike (get strike-value contract))
      (contract-type (get contract-type contract))
      (cap (get payout-cap contract))
    )
    (ok
      (if (is-eq contract-type TYPE_CALL)
        (if (> hypothetical-value strike)
          (min (* (- hypothetical-value strike) size) (* cap size))
          u0
        )
        (if (< hypothetical-value strike)
          (min (* (- strike hypothetical-value) size) (* cap size))
          u0
        )
      )
    )
  )
)

;; Get current block height
(define-read-only (get-current-block)
  (ok stacks-block-height)
)

;; Check if contract is expired
(define-read-only (is-contract-expired (contract-id uint))
  (let
    (
      (contract (unwrap! (map-get? weather-contracts contract-id) ERR_CONTRACT_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (ok (>= current-block (get expiry-block contract)))
  )
)

;; ============================================================================
;; Initialization
;; ============================================================================

;; Initialize contract owner as first oracle
(map-set authorized-oracles CONTRACT_OWNER true)