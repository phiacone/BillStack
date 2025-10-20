;; title: BillStack
;; version: 1.0.0
;; summary: Automated billing protocol for recurring invoices with subscription management
;; description: BillStack enables automated recurring payments, subscription management, and payment scheduling on Stacks blockchain

;; traits
;;

;; token definitions
;;

;; constants
;;

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-SUBSCRIPTION-NOT-FOUND (err u101))
(define-constant ERR-SUBSCRIPTION-INACTIVE (err u102))
(define-constant ERR-PAYMENT-NOT-DUE (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-INVALID-INTERVAL (err u105))
(define-constant ERR-SUBSCRIPTION-ALREADY-EXISTS (err u106))
(define-constant ERR-INSUFFICIENT-BALANCE (err u107))
(define-constant ERR-INVOICE-NOT-FOUND (err u108))
(define-constant ERR-INVOICE-ALREADY-PAID (err u109))
(define-constant ERR-SUBSCRIPTION-ALREADY-CANCELLED (err u110))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Minimum payment interval (in blocks, ~10 minutes = 1 block)
(define-constant MIN-INTERVAL u144) ;; ~1 day

;; data vars
;;

;; Subscription counter
(define-data-var subscription-nonce uint u0)

;; Invoice counter
(define-data-var invoice-nonce uint u0)

;; Platform fee (in basis points, 100 = 1%)
(define-data-var platform-fee uint u100) ;; 1% fee

;; data maps
;;

;; Subscription data structure
(define-map subscriptions
    { subscription-id: uint }
    {
        merchant: principal,
        customer: principal,
        amount: uint,
        interval: uint, ;; in blocks
        next-payment-block: uint,
        is-active: bool,
        created-at: uint,
        cancelled-at: (optional uint)
    }
)

;; Invoice data structure
(define-map invoices
    { invoice-id: uint }
    {
        subscription-id: uint,
        merchant: principal,
        customer: principal,
        amount: uint,
        due-block: uint,
        paid-at: (optional uint),
        is-paid: bool,
        created-at: uint
    }
)

;; Track customer subscriptions
(define-map customer-subscriptions
    { customer: principal, subscription-id: uint }
    { exists: bool }
)

;; Track merchant subscriptions
(define-map merchant-subscriptions
    { merchant: principal, subscription-id: uint }
    { exists: bool }
)

;; Track merchant revenue
(define-map merchant-revenue
    { merchant: principal }
    { total-earned: uint }
)

;; public functions
;;

;; Create a new subscription
(define-public (create-subscription (customer principal) (amount uint) (interval uint))
    (let
        (
            (subscription-id (+ (var-get subscription-nonce) u1))
            (current-block block-height)
        )
        ;; Validate inputs
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (>= interval MIN-INTERVAL) ERR-INVALID-INTERVAL)
        (asserts! (not (is-eq tx-sender customer)) ERR-NOT-AUTHORIZED)

        ;; Create subscription
        (map-set subscriptions
            { subscription-id: subscription-id }
            {
                merchant: tx-sender,
                customer: customer,
                amount: amount,
                interval: interval,
                next-payment-block: (+ current-block interval),
                is-active: true,
                created-at: current-block,
                cancelled-at: none
            }
        )

        ;; Track customer subscription
        (map-set customer-subscriptions
            { customer: customer, subscription-id: subscription-id }
            { exists: true }
        )

        ;; Track merchant subscription
        (map-set merchant-subscriptions
            { merchant: tx-sender, subscription-id: subscription-id }
            { exists: true }
        )

        ;; Update nonce
        (var-set subscription-nonce subscription-id)

        (ok subscription-id)
    )
)

;; Process a payment for a subscription
(define-public (process-payment (subscription-id uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
            (customer (get customer subscription))
            (merchant (get merchant subscription))
            (amount (get amount subscription))
            (next-payment (get next-payment-block subscription))
            (interval (get interval subscription))
            (current-block block-height)
            (platform-fee-amount (/ (* amount (var-get platform-fee)) u10000))
            (merchant-amount (- amount platform-fee-amount))
            (invoice-id (+ (var-get invoice-nonce) u1))
        )
        ;; Validate subscription
        (asserts! (get is-active subscription) ERR-SUBSCRIPTION-INACTIVE)
        (asserts! (>= current-block next-payment) ERR-PAYMENT-NOT-DUE)
        (asserts! (is-eq tx-sender customer) ERR-NOT-AUTHORIZED)

        ;; Transfer payment from customer to merchant
        (try! (stx-transfer? merchant-amount tx-sender merchant))

        ;; Transfer platform fee to contract owner
        (try! (stx-transfer? platform-fee-amount tx-sender CONTRACT-OWNER))

        ;; Create invoice record
        (map-set invoices
            { invoice-id: invoice-id }
            {
                subscription-id: subscription-id,
                merchant: merchant,
                customer: customer,
                amount: amount,
                due-block: next-payment,
                paid-at: (some current-block),
                is-paid: true,
                created-at: current-block
            }
        )

        ;; Update invoice nonce
        (var-set invoice-nonce invoice-id)

        ;; Update subscription next payment
        (map-set subscriptions
            { subscription-id: subscription-id }
            (merge subscription { next-payment-block: (+ next-payment interval) })
        )

        ;; Update merchant revenue
        (map-set merchant-revenue
            { merchant: merchant }
            {
                total-earned: (+
                    merchant-amount
                    (default-to u0 (get total-earned (map-get? merchant-revenue { merchant: merchant })))
                )
            }
        )

        (ok invoice-id)
    )
)

;; Cancel a subscription (by customer)
(define-public (cancel-subscription (subscription-id uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
            (customer (get customer subscription))
            (current-block block-height)
        )
        ;; Only customer can cancel
        (asserts! (is-eq tx-sender customer) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active subscription) ERR-SUBSCRIPTION-ALREADY-CANCELLED)

        ;; Update subscription
        (map-set subscriptions
            { subscription-id: subscription-id }
            (merge subscription {
                is-active: false,
                cancelled-at: (some current-block)
            })
        )

        (ok true)
    )
)

;; Update subscription amount (by merchant)
(define-public (update-subscription-amount (subscription-id uint) (new-amount uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
            (merchant (get merchant subscription))
        )
        ;; Only merchant can update
        (asserts! (is-eq tx-sender merchant) ERR-NOT-AUTHORIZED)
        (asserts! (> new-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (get is-active subscription) ERR-SUBSCRIPTION-INACTIVE)

        ;; Update subscription
        (map-set subscriptions
            { subscription-id: subscription-id }
            (merge subscription { amount: new-amount })
        )

        (ok true)
    )
)

;; Update subscription interval (by merchant)
(define-public (update-subscription-interval (subscription-id uint) (new-interval uint))
    (let
        (
            (subscription (unwrap! (map-get? subscriptions { subscription-id: subscription-id }) ERR-SUBSCRIPTION-NOT-FOUND))
            (merchant (get merchant subscription))
        )
        ;; Only merchant can update
        (asserts! (is-eq tx-sender merchant) ERR-NOT-AUTHORIZED)
        (asserts! (>= new-interval MIN-INTERVAL) ERR-INVALID-INTERVAL)
        (asserts! (get is-active subscription) ERR-SUBSCRIPTION-INACTIVE)

        ;; Update subscription
        (map-set subscriptions
            { subscription-id: subscription-id }
            (merge subscription { interval: new-interval })
        )

        (ok true)
    )
)

;; Update platform fee (owner only)
(define-public (update-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (<= new-fee u1000) ERR-INVALID-AMOUNT) ;; Max 10% fee
        (var-set platform-fee new-fee)
        (ok true)
    )
)

;; read only functions
;;

;; Get subscription details
(define-read-only (get-subscription (subscription-id uint))
    (map-get? subscriptions { subscription-id: subscription-id })
)

;; Get invoice details
(define-read-only (get-invoice (invoice-id uint))
    (map-get? invoices { invoice-id: invoice-id })
)

;; Check if payment is due
(define-read-only (is-payment-due (subscription-id uint))
    (match (map-get? subscriptions { subscription-id: subscription-id })
        subscription (ok (and
            (get is-active subscription)
            (>= block-height (get next-payment-block subscription))
        ))
        ERR-SUBSCRIPTION-NOT-FOUND
    )
)

;; Get merchant revenue
(define-read-only (get-merchant-revenue (merchant principal))
    (default-to u0 (get total-earned (map-get? merchant-revenue { merchant: merchant })))
)

;; Get current subscription count
(define-read-only (get-subscription-count)
    (ok (var-get subscription-nonce))
)

;; Get current invoice count
(define-read-only (get-invoice-count)
    (ok (var-get invoice-nonce))
)

;; Get platform fee
(define-read-only (get-platform-fee)
    (ok (var-get platform-fee))
)

;; Check if customer has subscription
(define-read-only (has-customer-subscription (customer principal) (subscription-id uint))
    (default-to false (get exists (map-get? customer-subscriptions { customer: customer, subscription-id: subscription-id })))
)

;; Check if merchant has subscription
(define-read-only (has-merchant-subscription (merchant principal) (subscription-id uint))
    (default-to false (get exists (map-get? merchant-subscriptions { merchant: merchant, subscription-id: subscription-id })))
)

;; private functions
;;
