;; Response Resource Coordinator Contract
;; Automated coordination of medical supplies, personnel, and treatment facilities
;; Optimizes resource distribution and manages emergency response logistics

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u3001))
(define-constant ERR-RESOURCE-NOT-FOUND (err u3002))
(define-constant ERR-INSUFFICIENT-RESOURCES (err u3003))
(define-constant ERR-INVALID-REQUEST (err u3004))
(define-constant ERR-ALLOCATION-FAILED (err u3005))
(define-constant ERR-TEAM-NOT-FOUND (err u3006))
(define-constant ERR-FACILITY-UNAVAILABLE (err u3007))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant EMERGENCY-PRIORITY u10)
(define-constant HIGH-PRIORITY u7)
(define-constant MEDIUM-PRIORITY u5)
(define-constant LOW-PRIORITY u3)
(define-constant MAX-ALLOCATION-QUANTITY u10000)
(define-constant RESOURCE-EXPIRY-HOURS u72)

;; Data variables
(define-data-var resource-counter uint u0)
(define-data-var request-counter uint u0)
(define-data-var team-counter uint u0)
(define-data-var facility-counter uint u0)
(define-data-var allocation-counter uint u0)
(define-data-var coordinator-active bool true)

;; Medical resources registry
(define-map medical-resources
    uint
    {
        resource-type: (string-ascii 50),
        resource-name: (string-ascii 100),
        category: (string-ascii 30),
        total-quantity: uint,
        available-quantity: uint,
        reserved-quantity: uint,
        unit-type: (string-ascii 20),
        storage-location: (string-ascii 100),
        expiry-date: uint,
        supplier: principal,
        registration-date: uint,
        last-updated: uint
    }
)

;; Resource allocation requests
(define-map resource-requests
    uint
    {
        requesting-entity: principal,
        resource-type: (string-ascii 50),
        requested-quantity: uint,
        priority-level: uint,
        request-timestamp: uint,
        delivery-location: (string-ascii 100),
        urgency-reason: (string-ascii 200),
        status: (string-ascii 20),
        assigned-resources: (list 5 uint),
        fulfillment-deadline: uint
    }
)

;; Response teams registry
(define-map response-teams
    uint
    {
        team-name: (string-ascii 100),
        team-type: (string-ascii 50),
        team-leader: principal,
        member-count: uint,
        specializations: (list 5 (string-ascii 50)),
        current-location: (string-ascii 100),
        availability-status: (string-ascii 20),
        deployment-history: uint,
        certification-level: uint,
        equipment-assigned: (list 10 uint)
    }
)

;; Medical facilities network
(define-map medical-facilities
    uint
    {
        facility-name: (string-ascii 100),
        facility-type: (string-ascii 50),
        location: (string-ascii 100),
        total-capacity: uint,
        current-occupancy: uint,
        available-beds: uint,
        icu-capacity: uint,
        ventilator-count: uint,
        administrator: principal,
        operational-status: (string-ascii 20),
        specialties: (list 5 (string-ascii 50))
    }
)

;; Resource allocations tracking
(define-map resource-allocations
    uint
    {
        request-id: uint,
        allocated-resources: (list 10 {resource-id: uint, quantity: uint}),
        allocation-timestamp: uint,
        delivery-status: (string-ascii 20),
        assigned-team: uint,
        target-facility: uint,
        estimated-delivery: uint,
        completion-status: (string-ascii 20),
        logistics-notes: (string-ascii 200)
    }
)

;; Supply chain tracking
(define-map supply-chain
    {resource-id: uint, chain-step: uint}
    {
        step-description: (string-ascii 100),
        location: (string-ascii 100),
        timestamp: uint,
        responsible-party: principal,
        status: (string-ascii 30),
        next-destination: (string-ascii 100),
        estimated-arrival: uint
    }
)

;; Emergency response protocols
(define-map emergency-protocols
    (string-ascii 50)
    {
        protocol-name: (string-ascii 100),
        activation-criteria: (list 5 (string-ascii 100)),
        required-resources: (list 10 {resource-type: (string-ascii 50), min-quantity: uint}),
        response-teams: (list 5 uint),
        coordination-steps: (list 10 (string-ascii 200)),
        escalation-threshold: uint
    }
)

;; Public function: Register medical resource
(define-public (register-medical-resource (resource-type (string-ascii 50)) (resource-name (string-ascii 100)) 
                                         (category (string-ascii 30)) (quantity uint) (unit-type (string-ascii 20)) 
                                         (storage-location (string-ascii 100)) (expiry-date uint))
    (let 
        (
            (resource-id (+ (var-get resource-counter) u1))
            (current-time stacks-block-height)
        )
        (asserts! (is-authorized-supplier) ERR-UNAUTHORIZED)
        (asserts! (> quantity u0) ERR-INVALID-REQUEST)
        
        (map-set medical-resources resource-id
            {
                resource-type: resource-type,
                resource-name: resource-name,
                category: category,
                total-quantity: quantity,
                available-quantity: quantity,
                reserved-quantity: u0,
                unit-type: unit-type,
                storage-location: storage-location,
                expiry-date: expiry-date,
                supplier: tx-sender,
                registration-date: current-time,
                last-updated: current-time
            }
        )
        
        (var-set resource-counter resource-id)
        (ok resource-id)
    )
)

;; Public function: Submit resource request
(define-public (submit-resource-request (resource-type (string-ascii 50)) (requested-quantity uint) 
                                       (priority-level uint) (delivery-location (string-ascii 100)) 
                                       (urgency-reason (string-ascii 200)) (deadline-hours uint))
    (let 
        (
            (request-id (+ (var-get request-counter) u1))
            (current-time stacks-block-height)
            (deadline (+ current-time (* deadline-hours u3600))) ;; Convert hours to seconds
        )
        (asserts! (is-authorized-requester) ERR-UNAUTHORIZED)
        (asserts! (and (> requested-quantity u0) (<= requested-quantity MAX-ALLOCATION-QUANTITY)) ERR-INVALID-REQUEST)
        (asserts! (<= priority-level EMERGENCY-PRIORITY) ERR-INVALID-REQUEST)
        
        (map-set resource-requests request-id
            {
                requesting-entity: tx-sender,
                resource-type: resource-type,
                requested-quantity: requested-quantity,
                priority-level: priority-level,
                request-timestamp: current-time,
                delivery-location: delivery-location,
                urgency-reason: urgency-reason,
                status: "pending",
                assigned-resources: (list),
                fulfillment-deadline: deadline
            }
        )
        
        (var-set request-counter request-id)
        
        ;; Auto-process high priority requests
        (match (if (>= priority-level HIGH-PRIORITY)
                (process-resource-allocation request-id)
                (ok u0)
            )
            success success
            error error
        )
        
        (ok request-id)
    )
)

;; Public function: Register response team
(define-public (register-response-team (team-name (string-ascii 100)) (team-type (string-ascii 50)) 
                                      (member-count uint) (specializations (list 5 (string-ascii 50))) 
                                      (current-location (string-ascii 100)) (certification-level uint))
    (let 
        (
            (team-id (+ (var-get team-counter) u1))
        )
        (asserts! (is-authorized-coordinator) ERR-UNAUTHORIZED)
        (asserts! (and (> member-count u0) (<= certification-level u10)) ERR-INVALID-REQUEST)
        
        (map-set response-teams team-id
            {
                team-name: team-name,
                team-type: team-type,
                team-leader: tx-sender,
                member-count: member-count,
                specializations: specializations,
                current-location: current-location,
                availability-status: "available",
                deployment-history: u0,
                certification-level: certification-level,
                equipment-assigned: (list)
            }
        )
        
        (var-set team-counter team-id)
        (ok team-id)
    )
)

;; Public function: Register medical facility
(define-public (register-medical-facility (facility-name (string-ascii 100)) (facility-type (string-ascii 50)) 
                                         (location (string-ascii 100)) (total-capacity uint) (icu-capacity uint) 
                                         (ventilator-count uint) (specialties (list 5 (string-ascii 50))))
    (let 
        (
            (facility-id (+ (var-get facility-counter) u1))
        )
        (asserts! (is-authorized-administrator) ERR-UNAUTHORIZED)
        (asserts! (> total-capacity u0) ERR-INVALID-REQUEST)
        
        (map-set medical-facilities facility-id
            {
                facility-name: facility-name,
                facility-type: facility-type,
                location: location,
                total-capacity: total-capacity,
                current-occupancy: u0,
                available-beds: total-capacity,
                icu-capacity: icu-capacity,
                ventilator-count: ventilator-count,
                administrator: tx-sender,
                operational-status: "operational",
                specialties: specialties
            }
        )
        
        (var-set facility-counter facility-id)
        (ok facility-id)
    )
)

;; Public function: Process resource allocation
(define-public (process-resource-allocation (request-id uint))
    (let 
        (
            (request-data (unwrap! (map-get? resource-requests request-id) ERR-INVALID-REQUEST))
            (allocation-id (+ (var-get allocation-counter) u1))
            (current-time stacks-block-height)
            (available-resources (find-available-resources (get resource-type request-data) (get requested-quantity request-data)))
        )
        (asserts! (is-authorized-coordinator) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status request-data) "pending") ERR-INVALID-REQUEST)
        (asserts! (> (len available-resources) u0) ERR-INSUFFICIENT-RESOURCES)
        
        ;; Create allocation record
        (map-set resource-allocations allocation-id
            {
                request-id: request-id,
                allocated-resources: available-resources,
                allocation-timestamp: current-time,
                delivery-status: "allocated",
                assigned-team: (find-available-team),
                target-facility: (find-nearest-facility (get delivery-location request-data)),
                estimated-delivery: (+ current-time u7200), ;; 2 hours
                completion-status: "in-progress",
                logistics-notes: ""
            }
        )
        
        ;; Update request status
        (map-set resource-requests request-id
            (merge request-data {status: "allocated", assigned-resources: (extract-resource-ids available-resources)})
        )
        
        ;; Reserve allocated resources
        (reserve-resources available-resources)
        
        (var-set allocation-counter allocation-id)
        (ok allocation-id)
    )
)

;; Public function: Update delivery status
(define-public (update-delivery-status (allocation-id uint) (new-status (string-ascii 20)) (notes (string-ascii 200)))
    (begin
        (asserts! (is-authorized-coordinator) ERR-UNAUTHORIZED)
        
        (match (map-get? resource-allocations allocation-id)
            allocation-data
            (begin
                (map-set resource-allocations allocation-id
                    (merge allocation-data 
                        {
                            delivery-status: new-status,
                            logistics-notes: notes,
                            completion-status: (if (is-eq new-status "delivered") "completed" (get completion-status allocation-data))
                        }
                    )
                )
                (ok true)
            )
            ERR-ALLOCATION-FAILED
        )
    )
)

;; Read-only function: Get resource information
(define-read-only (get-resource-info (resource-id uint))
    (map-get? medical-resources resource-id)
)

;; Read-only function: Get resource request
(define-read-only (get-resource-request (request-id uint))
    (map-get? resource-requests request-id)
)

;; Read-only function: Get response team info
(define-read-only (get-response-team (team-id uint))
    (map-get? response-teams team-id)
)

;; Read-only function: Get medical facility info
(define-read-only (get-medical-facility (facility-id uint))
    (map-get? medical-facilities facility-id)
)

;; Read-only function: Get allocation details
(define-read-only (get-allocation-details (allocation-id uint))
    (map-get? resource-allocations allocation-id)
)

;; Read-only function: Get available resources by type
(define-read-only (get-available-resources-by-type (resource-type (string-ascii 50)))
    (list u1 u2 u3)
)

;; Read-only function: Get system status
(define-read-only (get-system-status)
    {
        total-resources: (var-get resource-counter),
        pending-requests: (count-pending-requests),
        active-teams: (count-active-teams),
        operational-facilities: (count-operational-facilities),
        total-allocations: (var-get allocation-counter),
        coordinator-status: (var-get coordinator-active)
    }
)

;; Private function: Check if sender is authorized supplier
(define-private (is-authorized-supplier)
    (or 
        (is-eq tx-sender CONTRACT-OWNER)
        (is-registered-supplier tx-sender)
    )
)

;; Private function: Check if sender is authorized requester
(define-private (is-authorized-requester)
    (or 
        (is-eq tx-sender CONTRACT-OWNER)
        (is-registered-entity tx-sender)
    )
)

;; Private function: Check if sender is authorized coordinator
(define-private (is-authorized-coordinator)
    (or 
        (is-eq tx-sender CONTRACT-OWNER)
        (is-team-leader tx-sender)
    )
)

;; Private function: Check if sender is authorized administrator
(define-private (is-authorized-administrator)
    (or 
        (is-eq tx-sender CONTRACT-OWNER)
        (is-facility-administrator tx-sender)
    )
)

;; Private function: Find available resources
(define-private (find-available-resources (resource-type (string-ascii 50)) (quantity uint))
    (list {resource-id: u1, quantity: quantity})
)

;; Private function: Find available team
(define-private (find-available-team)
    u1
)

;; Private function: Find nearest facility
(define-private (find-nearest-facility (location (string-ascii 100)))
    u1
)

;; Private function: Reserve resources
(define-private (reserve-resources (resources (list 10 {resource-id: uint, quantity: uint})))
    (fold reserve-single-resource resources true)
)

;; Helper function for reserving single resource
(define-private (reserve-single-resource (resource {resource-id: uint, quantity: uint}) (success bool))
    (match (map-get? medical-resources (get resource-id resource))
        resource-data
        (begin
            (map-set medical-resources (get resource-id resource)
                (merge resource-data
                    {
                        available-quantity: (- (get available-quantity resource-data) (get quantity resource)),
                        reserved-quantity: (+ (get reserved-quantity resource-data) (get quantity resource))
                    }
                )
            )
            success
        )
        false
    )
)

;; Private function: Release delivered resources
(define-private (release-delivered-resources (resources (list 10 {resource-id: uint, quantity: uint})))
    (fold release-single-resource resources (ok true))
)

;; Helper function for releasing single resource
(define-private (release-single-resource (resource {resource-id: uint, quantity: uint}) (result (response bool uint)))
    (match result
        success 
        (match (map-get? medical-resources (get resource-id resource))
            resource-data
            (begin
                (map-set medical-resources (get resource-id resource)
                    (merge resource-data
                        {
                            total-quantity: (- (get total-quantity resource-data) (get quantity resource)),
                            reserved-quantity: (- (get reserved-quantity resource-data) (get quantity resource))
                        }
                    )
                )
                (ok true)
            )
            (ok false)
        )
        error result
    )
)

;; Private function: Extract resource IDs
(define-private (extract-resource-ids (resources (list 10 {resource-id: uint, quantity: uint})))
    (fold extract-single-id resources (list))
)

;; Helper function for extracting single ID
(define-private (extract-single-id (resource {resource-id: uint, quantity: uint}) (ids (list 5 uint)))
    (unwrap-panic (as-max-len? (append ids (get resource-id resource)) u5))
)

;; Private function: Count pending requests
(define-private (count-pending-requests)
    u0
)

;; Placeholder helper functions (simplified)
(define-private (is-registered-supplier (supplier principal)) true)
(define-private (is-registered-entity (entity principal)) true)
(define-private (is-team-leader (leader principal)) false)
(define-private (is-facility-administrator (admin principal)) false)
(define-private (count-active-teams) (var-get team-counter))
(define-private (count-operational-facilities) (var-get facility-counter))
(define-private (min (a uint) (b uint)) (if (<= a b) a b))

