;; title: ParamVote
;; version: 1.0.0
;; summary: DeFi Protocol Governance Contract
;; description: Specialized governance contract for DeFi protocol configuration,
;;              fee adjustment voting, and oracle parameter updates through
;;              on-chain proposal mechanisms.

;; ============================================================================
;; TRAITS
;; ============================================================================

;; ============================================================================
;; CONSTANTS
;; ============================================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u101))
(define-constant ERR-PROPOSAL-EXPIRED (err u102))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u103))
(define-constant ERR-ALREADY-VOTED (err u104))
(define-constant ERR-INVALID-PARAMETER (err u105))
(define-constant ERR-VOTING-NOT-ENDED (err u106))
(define-constant ERR-PROPOSAL-NOT-PASSED (err u107))
(define-constant ERR-ALREADY-EXECUTED (err u108))
(define-constant ERR-INVALID-PROPOSAL-TYPE (err u109))
(define-constant ERR-VALUE-OUT-OF-RANGE (err u110))
(define-constant ERR-TIMELOCK-NOT-EXPIRED (err u111))
(define-constant ERR-INSUFFICIENT-VOTING-POWER (err u112))

;; Proposal types
(define-constant PROPOSAL-TYPE-FEE u1)
(define-constant PROPOSAL-TYPE-ORACLE u2)
(define-constant PROPOSAL-TYPE-CONFIG u3)

;; Governance parameters
(define-constant VOTING-PERIOD u144) ;; ~24 hours in blocks (10 min blocks)
(define-constant EXECUTION-DELAY u72) ;; ~12 hours timelock
(define-constant QUORUM-THRESHOLD u1000000) ;; Minimum votes required (in micro-units)
(define-constant APPROVAL-THRESHOLD u51) ;; 51% approval needed
(define-constant MIN-PROPOSAL-STAKE u100000000) ;; 100 STX minimum to create proposal

;; Parameter bounds
(define-constant MAX-FEE-BPS u1000) ;; Max 10% fee
(define-constant MIN-FEE-BPS u1) ;; Min 0.01% fee
(define-constant MAX-ORACLE-DEVIATION u1000) ;; Max 10% deviation
(define-constant MIN-ORACLE-DEVIATION u10) ;; Min 0.1% deviation

;; ============================================================================
;; DATA VARIABLES
;; ============================================================================

;; Contract owner/admin
(define-data-var contract-owner principal tx-sender)

;; Proposal counter
(define-data-var proposal-counter uint u0)

;; Protocol fee parameters (in basis points, 100 = 1%)
(define-data-var swap-fee-bps uint u30) ;; 0.3% default
(define-data-var withdrawal-fee-bps uint u10) ;; 0.1% default
(define-data-var flash-loan-fee-bps uint u9) ;; 0.09% default

;; Oracle parameters
(define-data-var oracle-update-frequency uint u6) ;; blocks between updates
(define-data-var price-deviation-threshold uint u100) ;; 1% max deviation
(define-data-var oracle-staleness-threshold uint u100) ;; blocks before stale

;; Protocol configuration
(define-data-var protocol-paused bool false)
(define-data-var emergency-admin (optional principal) none)
(define-data-var min-liquidity uint u1000000) ;; minimum liquidity requirement

;; ============================================================================
;; DATA MAPS
;; ============================================================================

;; Proposal storage
(define-map proposals
    uint ;; proposal-id
    {
        proposer: principal,
        proposal-type: uint,
        parameter-name: (string-ascii 32),
        current-value: uint,
        proposed-value: uint,
        start-block: uint,
        end-block: uint,
        votes-for: uint,
        votes-against: uint,
        executed: bool,
        description: (string-utf8 256)
    }
)

;; Track individual votes
(define-map votes
    { proposal-id: uint, voter: principal }
    { amount: uint, support: bool }
)

;; Voting power (could be based on token holdings, staked amount, etc.)
(define-map voting-power
    principal
    uint
)

;; Delegate voting power
(define-map vote-delegates
    principal ;; delegator
    principal ;; delegate
)

;; Historical parameter changes
(define-map parameter-history
    { parameter-name: (string-ascii 32), change-index: uint }
    { old-value: uint, new-value: uint, block-height: uint, proposal-id: uint }
)

;; Parameter change counters
(define-map parameter-change-count
    (string-ascii 32)
    uint
)

;; ============================================================================
;; AUTHORIZATION FUNCTIONS
;; ============================================================================

(define-private (is-owner)
    (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-emergency-admin)
    (match (var-get emergency-admin)
        admin (is-eq tx-sender admin)
        false
    )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - VOTING POWER MANAGEMENT
;; ============================================================================

;; Register voting power for a user (admin function for initial setup)
(define-public (set-voting-power (user principal) (power uint))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (map-set voting-power user power))
    )
)

;; Delegate voting power to another address
(define-public (delegate-votes (delegate principal))
    (ok (map-set vote-delegates tx-sender delegate))
)

;; Remove delegation
(define-public (revoke-delegation)
    (ok (map-delete vote-delegates tx-sender))
)

;; ============================================================================
;; PUBLIC FUNCTIONS - PROPOSAL CREATION
;; ============================================================================

;; Create a fee adjustment proposal
(define-public (propose-fee-change
    (fee-type (string-ascii 32))
    (new-value uint)
    (description (string-utf8 256)))
    (let
        (
            (proposal-id (+ (var-get proposal-counter) u1))
            (current-value (get-fee-value fee-type))
            (voter-power (get-effective-voting-power tx-sender))
        )
        ;; Validate proposer has enough voting power
        (asserts! (>= voter-power MIN-PROPOSAL-STAKE) ERR-INSUFFICIENT-VOTING-POWER)
        ;; Validate fee type
        (asserts! (is-valid-fee-type fee-type) ERR-INVALID-PARAMETER)
        ;; Validate new value is within bounds
        (asserts! (and (>= new-value MIN-FEE-BPS) (<= new-value MAX-FEE-BPS)) ERR-VALUE-OUT-OF-RANGE)

        ;; Create proposal
        (map-set proposals proposal-id {
            proposer: tx-sender,
            proposal-type: PROPOSAL-TYPE-FEE,
            parameter-name: fee-type,
            current-value: current-value,
            proposed-value: new-value,
            start-block: stacks-block-height,
            end-block: (+ stacks-block-height VOTING-PERIOD),
            votes-for: u0,
            votes-against: u0,
            executed: false,
            description: description
        })

        ;; Update counter
        (var-set proposal-counter proposal-id)

        (ok proposal-id)
    )
)

;; Create an oracle parameter proposal
(define-public (propose-oracle-change
    (param-type (string-ascii 32))
    (new-value uint)
    (description (string-utf8 256)))
    (let
        (
            (proposal-id (+ (var-get proposal-counter) u1))
            (current-value (get-oracle-value param-type))
            (voter-power (get-effective-voting-power tx-sender))
        )
        ;; Validate proposer has enough voting power
        (asserts! (>= voter-power MIN-PROPOSAL-STAKE) ERR-INSUFFICIENT-VOTING-POWER)
        ;; Validate parameter type
        (asserts! (is-valid-oracle-param param-type) ERR-INVALID-PARAMETER)
        ;; Validate new value is within bounds for deviation
        (asserts! (or
            (not (is-eq param-type "deviation-threshold"))
            (and (>= new-value MIN-ORACLE-DEVIATION) (<= new-value MAX-ORACLE-DEVIATION))
        ) ERR-VALUE-OUT-OF-RANGE)

        ;; Create proposal
        (map-set proposals proposal-id {
            proposer: tx-sender,
            proposal-type: PROPOSAL-TYPE-ORACLE,
            parameter-name: param-type,
            current-value: current-value,
            proposed-value: new-value,
            start-block: stacks-block-height,
            end-block: (+ stacks-block-height VOTING-PERIOD),
            votes-for: u0,
            votes-against: u0,
            executed: false,
            description: description
        })

        ;; Update counter
        (var-set proposal-counter proposal-id)

        (ok proposal-id)
    )
)

;; Create a protocol configuration proposal
(define-public (propose-config-change
    (param-type (string-ascii 32))
    (new-value uint)
    (description (string-utf8 256)))
    (let
        (
            (proposal-id (+ (var-get proposal-counter) u1))
            (current-value (get-config-value param-type))
            (voter-power (get-effective-voting-power tx-sender))
        )
        ;; Validate proposer has enough voting power
        (asserts! (>= voter-power MIN-PROPOSAL-STAKE) ERR-INSUFFICIENT-VOTING-POWER)
        ;; Validate parameter type
        (asserts! (is-valid-config-param param-type) ERR-INVALID-PARAMETER)

        ;; Create proposal
        (map-set proposals proposal-id {
            proposer: tx-sender,
            proposal-type: PROPOSAL-TYPE-CONFIG,
            parameter-name: param-type,
            current-value: current-value,
            proposed-value: new-value,
            start-block: stacks-block-height,
            end-block: (+ stacks-block-height VOTING-PERIOD),
            votes-for: u0,
            votes-against: u0,
            executed: false,
            description: description
        })

        ;; Update counter
        (var-set proposal-counter proposal-id)

        (ok proposal-id)
    )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - VOTING
;; ============================================================================

;; Cast a vote on a proposal
(define-public (vote (proposal-id uint) (support bool))
    (let
        (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (voter-power (get-effective-voting-power tx-sender))
            (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
        )
        ;; Check proposal is still active
        (asserts! (< stacks-block-height (get end-block proposal)) ERR-PROPOSAL-EXPIRED)
        (asserts! (>= stacks-block-height (get start-block proposal)) ERR-PROPOSAL-NOT-ACTIVE)
        ;; Check hasn't already voted
        (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
        ;; Check has voting power
        (asserts! (> voter-power u0) ERR-INSUFFICIENT-VOTING-POWER)

        ;; Record vote
        (map-set votes
            { proposal-id: proposal-id, voter: tx-sender }
            { amount: voter-power, support: support }
        )

        ;; Update proposal vote counts
        (map-set proposals proposal-id
            (merge proposal {
                votes-for: (if support
                    (+ (get votes-for proposal) voter-power)
                    (get votes-for proposal)),
                votes-against: (if support
                    (get votes-against proposal)
                    (+ (get votes-against proposal) voter-power))
            })
        )

        (ok true)
    )
)

;; ============================================================================
;; PUBLIC FUNCTIONS - PROPOSAL EXECUTION
;; ============================================================================

;; Execute a passed proposal after timelock
(define-public (execute-proposal (proposal-id uint))
    (let
        (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
            (approval-percentage (if (> total-votes u0)
                (/ (* (get votes-for proposal) u100) total-votes)
                u0))
        )
        ;; Check voting period has ended
        (asserts! (>= stacks-block-height (get end-block proposal)) ERR-VOTING-NOT-ENDED)
        ;; Check timelock has passed
        (asserts! (>= stacks-block-height (+ (get end-block proposal) EXECUTION-DELAY)) ERR-TIMELOCK-NOT-EXPIRED)
        ;; Check not already executed
        (asserts! (not (get executed proposal)) ERR-ALREADY-EXECUTED)
        ;; Check quorum reached
        (asserts! (>= total-votes QUORUM-THRESHOLD) ERR-PROPOSAL-NOT-PASSED)
        ;; Check approval threshold met
        (asserts! (>= approval-percentage APPROVAL-THRESHOLD) ERR-PROPOSAL-NOT-PASSED)

        ;; Execute based on proposal type
        (try! (execute-parameter-change
            (get proposal-type proposal)
            (get parameter-name proposal)
            (get proposed-value proposal)
            (get current-value proposal)
            proposal-id
        ))

        ;; Mark as executed
        (map-set proposals proposal-id
            (merge proposal { executed: true })
        )

        (ok true)
    )
)

;; ============================================================================
;; PRIVATE FUNCTIONS - PARAMETER EXECUTION
;; ============================================================================

(define-private (execute-parameter-change
    (proposal-type uint)
    (param-name (string-ascii 32))
    (new-value uint)
    (old-value uint)
    (proposal-id uint))
    (begin
        ;; Record history
        (record-parameter-change param-name old-value new-value proposal-id)

        ;; Execute based on type
        (if (is-eq proposal-type PROPOSAL-TYPE-FEE)
            (execute-fee-change param-name new-value)
            (if (is-eq proposal-type PROPOSAL-TYPE-ORACLE)
                (execute-oracle-change param-name new-value)
                (if (is-eq proposal-type PROPOSAL-TYPE-CONFIG)
                    (execute-config-change param-name new-value)
                    ERR-INVALID-PROPOSAL-TYPE
                )
            )
        )
    )
)

(define-private (execute-fee-change (param-name (string-ascii 32)) (new-value uint))
    (begin
        (if (is-eq param-name "swap-fee")
            (var-set swap-fee-bps new-value)
            (if (is-eq param-name "withdrawal-fee")
                (var-set withdrawal-fee-bps new-value)
                (if (is-eq param-name "flash-loan-fee")
                    (var-set flash-loan-fee-bps new-value)
                    false
                )
            )
        )
        (ok true)
    )
)

(define-private (execute-oracle-change (param-name (string-ascii 32)) (new-value uint))
    (begin
        (if (is-eq param-name "update-frequency")
            (var-set oracle-update-frequency new-value)
            (if (is-eq param-name "deviation-threshold")
                (var-set price-deviation-threshold new-value)
                (if (is-eq param-name "staleness-threshold")
                    (var-set oracle-staleness-threshold new-value)
                    false
                )
            )
        )
        (ok true)
    )
)

(define-private (execute-config-change (param-name (string-ascii 32)) (new-value uint))
    (begin
        (if (is-eq param-name "min-liquidity")
            (var-set min-liquidity new-value)
            false
        )
        (ok true)
    )
)

(define-private (record-parameter-change
    (param-name (string-ascii 32))
    (old-value uint)
    (new-value uint)
    (proposal-id uint))
    (let
        (
            (current-count (default-to u0 (map-get? parameter-change-count param-name)))
        )
        (map-set parameter-history
            { parameter-name: param-name, change-index: current-count }
            { old-value: old-value, new-value: new-value, block-height: stacks-block-height, proposal-id: proposal-id }
        )
        (map-set parameter-change-count param-name (+ current-count u1))
        true
    )
)

;; ============================================================================
;; PRIVATE HELPER FUNCTIONS
;; ============================================================================

(define-private (is-valid-fee-type (fee-type (string-ascii 32)))
    (or
        (is-eq fee-type "swap-fee")
        (or
            (is-eq fee-type "withdrawal-fee")
            (is-eq fee-type "flash-loan-fee")
        )
    )
)

(define-private (is-valid-oracle-param (param-type (string-ascii 32)))
    (or
        (is-eq param-type "update-frequency")
        (or
            (is-eq param-type "deviation-threshold")
            (is-eq param-type "staleness-threshold")
        )
    )
)

(define-private (is-valid-config-param (param-type (string-ascii 32)))
    (is-eq param-type "min-liquidity")
)

(define-private (get-fee-value (fee-type (string-ascii 32)))
    (if (is-eq fee-type "swap-fee")
        (var-get swap-fee-bps)
        (if (is-eq fee-type "withdrawal-fee")
            (var-get withdrawal-fee-bps)
            (if (is-eq fee-type "flash-loan-fee")
                (var-get flash-loan-fee-bps)
                u0
            )
        )
    )
)

(define-private (get-oracle-value (param-type (string-ascii 32)))
    (if (is-eq param-type "update-frequency")
        (var-get oracle-update-frequency)
        (if (is-eq param-type "deviation-threshold")
            (var-get price-deviation-threshold)
            (if (is-eq param-type "staleness-threshold")
                (var-get oracle-staleness-threshold)
                u0
            )
        )
    )
)

(define-private (get-config-value (param-type (string-ascii 32)))
    (if (is-eq param-type "min-liquidity")
        (var-get min-liquidity)
        u0
    )
)

(define-private (get-effective-voting-power (voter principal))
    (let
        (
            (direct-power (default-to u0 (map-get? voting-power voter)))
            (delegate (map-get? vote-delegates voter))
        )
        ;; If delegated, return 0 (power goes to delegate)
        ;; Otherwise return direct power
        (match delegate
            delegated-to u0
            direct-power
        )
    )
)

;; ============================================================================
;; READ-ONLY FUNCTIONS
;; ============================================================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get vote for a specific voter on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get current voting power of an address
(define-read-only (get-voting-power-of (user principal))
    (default-to u0 (map-get? voting-power user))
)

;; Get delegate for a user
(define-read-only (get-delegate (user principal))
    (map-get? vote-delegates user)
)

;; Get current protocol fees
(define-read-only (get-protocol-fees)
    {
        swap-fee: (var-get swap-fee-bps),
        withdrawal-fee: (var-get withdrawal-fee-bps),
        flash-loan-fee: (var-get flash-loan-fee-bps)
    }
)

;; Get current oracle parameters
(define-read-only (get-oracle-params)
    {
        update-frequency: (var-get oracle-update-frequency),
        deviation-threshold: (var-get price-deviation-threshold),
        staleness-threshold: (var-get oracle-staleness-threshold)
    }
)

;; Get current protocol configuration
(define-read-only (get-protocol-config)
    {
        paused: (var-get protocol-paused),
        min-liquidity: (var-get min-liquidity),
        emergency-admin: (var-get emergency-admin)
    }
)

;; Get proposal count
(define-read-only (get-proposal-count)
    (var-get proposal-counter)
)

;; Check if proposal has passed
(define-read-only (has-proposal-passed (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let
                (
                    (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
                    (approval-percentage (if (> total-votes u0)
                        (/ (* (get votes-for proposal) u100) total-votes)
                        u0))
                )
                (and
                    (>= stacks-block-height (get end-block proposal))
                    (>= total-votes QUORUM-THRESHOLD)
                    (>= approval-percentage APPROVAL-THRESHOLD)
                )
            )
        false
    )
)

;; Check if proposal is executable (passed and timelock expired)
(define-read-only (is-proposal-executable (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (and
                (has-proposal-passed proposal-id)
                (>= stacks-block-height (+ (get end-block proposal) EXECUTION-DELAY))
                (not (get executed proposal))
            )
        false
    )
)

;; Get parameter change history count
(define-read-only (get-parameter-change-count (param-name (string-ascii 32)))
    (default-to u0 (map-get? parameter-change-count param-name))
)

;; Get specific parameter change from history
(define-read-only (get-parameter-change (param-name (string-ascii 32)) (index uint))
    (map-get? parameter-history { parameter-name: param-name, change-index: index })
)

;; Get governance parameters
(define-read-only (get-governance-params)
    {
        voting-period: VOTING-PERIOD,
        execution-delay: EXECUTION-DELAY,
        quorum-threshold: QUORUM-THRESHOLD,
        approval-threshold: APPROVAL-THRESHOLD,
        min-proposal-stake: MIN-PROPOSAL-STAKE
    }
)

;; ============================================================================
;; ADMIN FUNCTIONS
;; ============================================================================

;; Transfer ownership
(define-public (set-contract-owner (new-owner principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (var-set contract-owner new-owner))
    )
)

;; Set emergency admin
(define-public (set-emergency-admin (admin (optional principal)))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (var-set emergency-admin admin))
    )
)

;; Emergency pause (only emergency admin or owner)
(define-public (emergency-pause)
    (begin
        (asserts! (or (is-owner) (is-emergency-admin)) ERR-NOT-AUTHORIZED)
        (ok (var-set protocol-paused true))
    )
)

;; Emergency unpause (only owner)
(define-public (emergency-unpause)
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (ok (var-set protocol-paused false))
    )
)

;; Get contract owner
(define-read-only (get-contract-owner)
    (var-get contract-owner)
)

;; Check if protocol is paused
(define-read-only (is-protocol-paused)
    (var-get protocol-paused)
)
