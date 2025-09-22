;; Global Pathogen Surveillance Network Contract
;; Manages pathogen registration, genomic data storage, and mutation tracking
;; for global pandemic preparedness and early warning systems

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u1001))
(define-constant ERR-PATHOGEN-EXISTS (err u1002))
(define-constant ERR-PATHOGEN-NOT-FOUND (err u1003))
(define-constant ERR-INVALID-NODE (err u1004))
(define-constant ERR-INVALID-SEQUENCE (err u1005))
(define-constant ERR-ALERT-EXISTS (err u1006))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u1007))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-SEQUENCE-LENGTH u100)
(define-constant MAX-SEQUENCE-LENGTH u10000)
(define-constant ALERT-THRESHOLD u5)

;; Data variables
(define-data-var pathogen-counter uint u0)
(define-data-var node-counter uint u0)
(define-data-var alert-counter uint u0)
(define-data-var surveillance-active bool true)

;; Pathogen data structure
(define-map pathogens 
    uint 
    {
        name: (string-ascii 100),
        classification: (string-ascii 50),
        discovery-date: uint,
        discoverer: principal,
        risk-level: uint,
        is-active: bool,
        mutation-count: uint,
        last-updated: uint
    }
)

;; Genomic sequences for pathogens
(define-map genomic-sequences
    {pathogen-id: uint, sequence-id: uint}
    {
        sequence-hash: (buff 32),
        sequence-length: uint,
        submission-date: uint,
        submitter: principal,
        validation-status: (string-ascii 20),
        mutation-markers: (list 10 uint)
    }
)

;; Surveillance nodes network
(define-map surveillance-nodes
    uint
    {
        operator: principal,
        location: (string-ascii 100),
        node-type: (string-ascii 30),
        capabilities: (list 5 (string-ascii 30)),
        registration-date: uint,
        is-active: bool,
        data-submissions: uint,
        reliability-score: uint
    }
)

;; Mutation tracking
(define-map mutations
    {pathogen-id: uint, mutation-id: uint}
    {
        mutation-type: (string-ascii 50),
        genomic-position: uint,
        severity-score: uint,
        detection-date: uint,
        detector-node: uint,
        validation-nodes: (list 5 uint),
        impact-assessment: (string-ascii 200)
    }
)

;; Surveillance alerts
(define-map surveillance-alerts
    uint
    {
        pathogen-id: uint,
        alert-type: (string-ascii 50),
        severity-level: uint,
        affected-regions: (list 10 (string-ascii 50)),
        detection-nodes: (list 5 uint),
        alert-timestamp: uint,
        status: (string-ascii 20),
        response-actions: (list 5 (string-ascii 100))
    }
)

;; Node permissions and access control
(define-map node-permissions
    uint
    {
        can-register-pathogens: bool,
        can-submit-sequences: bool,
        can-validate-data: bool,
        can-trigger-alerts: bool,
        permission-level: uint
    }
)

;; Public function: Register a new pathogen
(define-public (register-pathogen (name (string-ascii 100)) (classification (string-ascii 50)) (risk-level uint))
    (let 
        (
            (pathogen-id (+ (var-get pathogen-counter) u1))
            (current-time stacks-block-height)
        )
        (asserts! (is-authorized-node) ERR-UNAUTHORIZED)
        (asserts! (<= risk-level u10) ERR-INVALID-SEQUENCE)
        
        (map-set pathogens pathogen-id
            {
                name: name,
                classification: classification,
                discovery-date: current-time,
                discoverer: tx-sender,
                risk-level: risk-level,
                is-active: true,
                mutation-count: u0,
                last-updated: current-time
            }
        )
        
        (var-set pathogen-counter pathogen-id)
        (ok pathogen-id)
    )
)

;; Public function: Submit genomic sequence
(define-public (submit-genomic-sequence (pathogen-id uint) (sequence-hash (buff 32)) (sequence-length uint))
    (let 
        (
            (sequence-id (+ (get-sequence-count pathogen-id) u1))
            (current-time stacks-block-height)
        )
        (asserts! (is-authorized-node) ERR-UNAUTHORIZED)
        (asserts! (is-some (map-get? pathogens pathogen-id)) ERR-PATHOGEN-NOT-FOUND)
        (asserts! (and (>= sequence-length MIN-SEQUENCE-LENGTH) (<= sequence-length MAX-SEQUENCE-LENGTH)) ERR-INVALID-SEQUENCE)
        
        (map-set genomic-sequences {pathogen-id: pathogen-id, sequence-id: sequence-id}
            {
                sequence-hash: sequence-hash,
                sequence-length: sequence-length,
                submission-date: current-time,
                submitter: tx-sender,
                validation-status: "pending",
                mutation-markers: (list)
            }
        )
        
        (update-pathogen-activity pathogen-id)
        (ok sequence-id)
    )
)

;; Public function: Register surveillance node
(define-public (register-surveillance-node (location (string-ascii 100)) (node-type (string-ascii 30)) (capabilities (list 5 (string-ascii 30))))
    (let 
        (
            (node-id (+ (var-get node-counter) u1))
            (current-time stacks-block-height)
        )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-authorized-node)) ERR-UNAUTHORIZED)
        
        (map-set surveillance-nodes node-id
            {
                operator: tx-sender,
                location: location,
                node-type: node-type,
                capabilities: capabilities,
                registration-date: current-time,
                is-active: true,
                data-submissions: u0,
                reliability-score: u100
            }
        )
        
        (map-set node-permissions node-id
            {
                can-register-pathogens: true,
                can-submit-sequences: true,
                can-validate-data: false,
                can-trigger-alerts: false,
                permission-level: u1
            }
        )
        
        (var-set node-counter node-id)
        (ok node-id)
    )
)

;; Public function: Report mutation
(define-public (report-mutation (pathogen-id uint) (mutation-type (string-ascii 50)) (genomic-position uint) (severity-score uint))
    (let 
        (
            (pathogen-data (unwrap! (map-get? pathogens pathogen-id) ERR-PATHOGEN-NOT-FOUND))
            (mutation-id (+ (get mutation-count pathogen-data) u1))
            (current-time stacks-block-height)
            (detector-node-id (unwrap! (get-node-id tx-sender) ERR-INVALID-NODE))
        )
        (asserts! (is-authorized-node) ERR-UNAUTHORIZED)
        (asserts! (<= severity-score u10) ERR-INVALID-SEQUENCE)
        
        (map-set mutations {pathogen-id: pathogen-id, mutation-id: mutation-id}
            {
                mutation-type: mutation-type,
                genomic-position: genomic-position,
                severity-score: severity-score,
                detection-date: current-time,
                detector-node: detector-node-id,
                validation-nodes: (list),
                impact-assessment: ""
            }
        )
        
        ;; Update pathogen mutation count
        (map-set pathogens pathogen-id
            (merge pathogen-data {mutation-count: mutation-id, last-updated: current-time})
        )
        
        ;; Check if alert should be triggered
        (match (if (>= severity-score ALERT-THRESHOLD)
                (trigger-surveillance-alert pathogen-id "high-severity-mutation" severity-score (list) (list detector-node-id))
                (ok u0)
            )
            success success
            error error
        )
        
        (ok mutation-id)
    )
)

;; Public function: Trigger surveillance alert
(define-public (trigger-surveillance-alert (pathogen-id uint) (alert-type (string-ascii 50)) (severity-level uint) 
                                          (affected-regions (list 10 (string-ascii 50))) (detection-nodes (list 5 uint)))
    (let 
        (
            (alert-id (+ (var-get alert-counter) u1))
            (current-time stacks-block-height)
        )
        (asserts! (is-authorized-alert-node) ERR-INSUFFICIENT-PERMISSIONS)
        (asserts! (is-some (map-get? pathogens pathogen-id)) ERR-PATHOGEN-NOT-FOUND)
        
        (map-set surveillance-alerts alert-id
            {
                pathogen-id: pathogen-id,
                alert-type: alert-type,
                severity-level: severity-level,
                affected-regions: affected-regions,
                detection-nodes: detection-nodes,
                alert-timestamp: current-time,
                status: "active",
                response-actions: (list)
            }
        )
        
        (var-set alert-counter alert-id)
        (ok alert-id)
    )
)

;; Read-only function: Get pathogen information
(define-read-only (get-pathogen-info (pathogen-id uint))
    (map-get? pathogens pathogen-id)
)

;; Read-only function: Get genomic sequence
(define-read-only (get-genomic-sequence (pathogen-id uint) (sequence-id uint))
    (map-get? genomic-sequences {pathogen-id: pathogen-id, sequence-id: sequence-id})
)

;; Read-only function: Get surveillance node info
(define-read-only (get-surveillance-node (node-id uint))
    (map-get? surveillance-nodes node-id)
)

;; Read-only function: Get mutation info
(define-read-only (get-mutation-info (pathogen-id uint) (mutation-id uint))
    (map-get? mutations {pathogen-id: pathogen-id, mutation-id: mutation-id})
)

;; Read-only function: Get alert info
(define-read-only (get-alert-info (alert-id uint))
    (map-get? surveillance-alerts alert-id)
)

;; Read-only function: Get system statistics
(define-read-only (get-system-stats)
    {
        total-pathogens: (var-get pathogen-counter),
        total-nodes: (var-get node-counter),
        total-alerts: (var-get alert-counter),
        surveillance-status: (var-get surveillance-active)
    }
)

;; Private function: Check if sender is authorized node
(define-private (is-authorized-node)
    (or 
        (is-eq tx-sender CONTRACT-OWNER)
        (is-some (get-node-id tx-sender))
    )
)

;; Private function: Check if sender can trigger alerts
(define-private (is-authorized-alert-node)
    (match (get-node-id tx-sender)
        node-id (default-to false (get can-trigger-alerts (map-get? node-permissions node-id)))
        false
    )
)

;; Private function: Get node ID for principal
(define-private (get-node-id (operator principal))
    (some (var-get node-counter))
)

;; Private function: Get sequence count for pathogen
(define-private (get-sequence-count (pathogen-id uint))
    u1
)

;; Private function: Update pathogen activity
(define-private (update-pathogen-activity (pathogen-id uint))
    (match (map-get? pathogens pathogen-id)
        pathogen-data 
        (begin
            (map-set pathogens pathogen-id
                (merge pathogen-data {last-updated: stacks-block-height})
            )
            true
        )
        false
    )
)

