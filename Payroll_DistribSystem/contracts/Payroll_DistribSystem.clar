;; Payroll Distribution System Contract
;; Manages employee payments with batch processing and payment schedules

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-already-paid (err u106))
(define-constant err-not-active (err u107))
(define-constant err-invalid-percentage (err u108))

;; Data Variables
(define-data-var employee-counter uint u0)
(define-data-var payroll-counter uint u0)
(define-data-var company-balance uint u0)
(define-data-var sequence-counter uint u0)

;; Payment schedule types
(define-constant schedule-weekly u1)
(define-constant schedule-biweekly u2)
(define-constant schedule-monthly u3)

;; Employee status
(define-constant status-active u1)
(define-constant status-inactive u0)

;; Payroll status
(define-constant payroll-pending u0)
(define-constant payroll-processing u1)
(define-constant payroll-completed u2)

;; Data Maps
(define-map employees
  { employee-id: uint }
  {
    wallet: principal,
    salary: uint,
    tax-rate: uint,
    schedule: uint,
    status: uint,
    added-at: uint,
    last-payment: (optional uint)
  }
)

(define-map employee-by-wallet
  { wallet: principal }
  { employee-id: uint }
)

(define-map payroll-runs
  { payroll-id: uint }
  {
    created-by: principal,
    total-gross: uint,
    total-net: uint,
    total-tax: uint,
    employee-count: uint,
    status: uint,
    created-at: uint,
    completed-at: (optional uint)
  }
)

(define-map payroll-payments
  { payroll-id: uint, employee-id: uint }
  {
    gross-amount: uint,
    tax-amount: uint,
    net-amount: uint,
    paid: bool
  }
)

(define-map administrators
  { admin: principal }
  { is-active: bool }
)

;; Authorization Functions
(define-read-only (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-read-only (is-admin (user principal))
  (default-to false (get is-active (map-get? administrators { admin: user })))
)

(define-private (increment-sequence)
  (let ((current (var-get sequence-counter)))
    (var-set sequence-counter (+ current u1))
    (+ current u1)
  )
)

;; Admin Management
(define-public (add-administrator (admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set administrators { admin: admin } { is-active: true }))
  )
)

(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set administrators { admin: admin } { is-active: false }))
  )
)

;; Company Fund Management
(define-public (deposit-funds (amount uint))
  (begin
    (asserts! (is-admin tx-sender) err-unauthorized)
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set company-balance (+ (var-get company-balance) amount))
    (ok amount)
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (>= (var-get company-balance) amount) err-insufficient-balance)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set company-balance (- (var-get company-balance) amount))
    (ok amount)
  )
)

;; Employee Management
(define-public (add-employee (wallet principal) (salary uint) (tax-rate uint) (schedule uint))
  (let
    (
      (employee-id (+ (var-get employee-counter) u1))
      (current-seq (increment-sequence))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    (asserts! (> salary u0) err-invalid-amount)
    (asserts! (<= tax-rate u100) err-invalid-percentage)
    (asserts! (is-none (map-get? employee-by-wallet { wallet: wallet })) err-already-exists)
    
    ;; Create employee record
    (map-set employees
      { employee-id: employee-id }
      {
        wallet: wallet,
        salary: salary,
        tax-rate: tax-rate,
        schedule: schedule,
        status: status-active,
        added-at: current-seq,
        last-payment: none
      }
    )
    
    ;; Map wallet to employee-id
    (map-set employee-by-wallet
      { wallet: wallet }
      { employee-id: employee-id }
    )
    
    (var-set employee-counter employee-id)
    (ok employee-id)
  )
)

(define-public (update-employee-salary (employee-id uint) (new-salary uint))
  (let
    (
      (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    (asserts! (> new-salary u0) err-invalid-amount)
    
    (map-set employees
      { employee-id: employee-id }
      (merge employee { salary: new-salary })
    )
    (ok true)
  )
)

(define-public (deactivate-employee (employee-id uint))
  (let
    (
      (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    
    (map-set employees
      { employee-id: employee-id }
      (merge employee { status: status-inactive })
    )
    (ok true)
  )
)

(define-public (reactivate-employee (employee-id uint))
  (let
    (
      (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    
    (map-set employees
      { employee-id: employee-id }
      (merge employee { status: status-active })
    )
    (ok true)
  )
)

;; Payroll Processing
(define-public (create-payroll-run)
  (let
    (
      (payroll-id (+ (var-get payroll-counter) u1))
      (current-seq (increment-sequence))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    
    (map-set payroll-runs
      { payroll-id: payroll-id }
      {
        created-by: tx-sender,
        total-gross: u0,
        total-net: u0,
        total-tax: u0,
        employee-count: u0,
        status: payroll-pending,
        created-at: current-seq,
        completed-at: none
      }
    )
    
    (var-set payroll-counter payroll-id)
    (ok payroll-id)
  )
)

(define-public (add-employee-to-payroll (payroll-id uint) (employee-id uint))
  (let
    (
      (payroll (unwrap! (map-get? payroll-runs { payroll-id: payroll-id }) err-not-found))
      (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
      (gross-amount (get salary employee))
      (tax-amount (/ (* gross-amount (get tax-rate employee)) u100))
      (net-amount (- gross-amount tax-amount))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    (asserts! (is-eq (get status employee) status-active) err-not-active)
    (asserts! (is-eq (get status payroll) payroll-pending) err-unauthorized)
    
    ;; Add payment record
    (map-set payroll-payments
      { payroll-id: payroll-id, employee-id: employee-id }
      {
        gross-amount: gross-amount,
        tax-amount: tax-amount,
        net-amount: net-amount,
        paid: false
      }
    )
    
    ;; Update payroll totals
    (map-set payroll-runs
      { payroll-id: payroll-id }
      (merge payroll {
        total-gross: (+ (get total-gross payroll) gross-amount),
        total-net: (+ (get total-net payroll) net-amount),
        total-tax: (+ (get total-tax payroll) tax-amount),
        employee-count: (+ (get employee-count payroll) u1)
      })
    )
    
    (ok true)
  )
)

(define-public (process-payroll-payment (payroll-id uint) (employee-id uint))
  (let
    (
      (payroll (unwrap! (map-get? payroll-runs { payroll-id: payroll-id }) err-not-found))
      (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
      (payment (unwrap! (map-get? payroll-payments { payroll-id: payroll-id, employee-id: employee-id }) err-not-found))
      (current-seq (increment-sequence))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    (asserts! (not (get paid payment)) err-already-paid)
    (asserts! (>= (var-get company-balance) (get net-amount payment)) err-insufficient-balance)
    
    ;; Transfer payment
    (try! (as-contract (stx-transfer? (get net-amount payment) tx-sender (get wallet employee))))
    
    ;; Update payment status
    (map-set payroll-payments
      { payroll-id: payroll-id, employee-id: employee-id }
      (merge payment { paid: true })
    )
    
    ;; Update employee last payment
    (map-set employees
      { employee-id: employee-id }
      (merge employee { last-payment: (some current-seq) })
    )
    
    ;; Update company balance
    (var-set company-balance (- (var-get company-balance) (get net-amount payment)))
    
    (ok true)
  )
)

(define-public (complete-payroll-run (payroll-id uint))
  (let
    (
      (payroll (unwrap! (map-get? payroll-runs { payroll-id: payroll-id }) err-not-found))
      (current-seq (increment-sequence))
    )
    (asserts! (is-admin tx-sender) err-unauthorized)
    
    (map-set payroll-runs
      { payroll-id: payroll-id }
      (merge payroll {
        status: payroll-completed,
        completed-at: (some current-seq)
      })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-employee (employee-id uint))
  (map-get? employees { employee-id: employee-id })
)

(define-read-only (get-employee-by-wallet (wallet principal))
  (match (map-get? employee-by-wallet { wallet: wallet })
    record (map-get? employees { employee-id: (get employee-id record) })
    none
  )
)

(define-read-only (get-payroll-run (payroll-id uint))
  (map-get? payroll-runs { payroll-id: payroll-id })
)

(define-read-only (get-payroll-payment (payroll-id uint) (employee-id uint))
  (map-get? payroll-payments { payroll-id: payroll-id, employee-id: employee-id })
)

(define-read-only (get-company-balance)
  (ok (var-get company-balance))
)

(define-read-only (get-employee-count)
  (ok (var-get employee-counter))
)

(define-read-only (get-payroll-count)
  (ok (var-get payroll-counter))
)

(define-read-only (calculate-net-pay (gross uint) (tax-rate uint))
  (let
    (
      (tax-amount (/ (* gross tax-rate) u100))
      (net-amount (- gross tax-amount))
    )
    (ok { gross: gross, tax: tax-amount, net: net-amount })
  )
)

;; Initialize contract owner as first admin
(map-set administrators { admin: contract-owner } { is-active: true })