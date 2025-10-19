;; Audiobook Credit Guilt Calculator
;; Quantifies the monthly shame coefficient of unused Audible credits versus actual listening time
;; Version: 1.0.0

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-INVALID-INPUT (err u202))
(define-constant ERR-CREDIT-OVERFLOW (err u203))
(define-constant ERR-NEGATIVE-TIME (err u204))

;; Guilt calculation constants
(define-constant BASE-GUILT-MULTIPLIER u10)
(define-constant CREDIT-SHAME-COEFFICIENT u25)
(define-constant LISTENING-TIME-DIVISOR u100)
(define-constant MAX-CREDITS-PER-MONTH u20)
(define-constant MAX-LISTENING-HOURS u744) ;; Maximum hours in a month
(define-constant GUILT-THRESHOLD-LOW u100)
(define-constant GUILT-THRESHOLD-HIGH u500)

;; Subscription service types
(define-constant SERVICE-AUDIBLE u1)
(define-constant SERVICE-LIBRO u2)
(define-constant SERVICE-SCRIBD u3)
(define-constant SERVICE-OTHER u4)

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; User account tracking for audiobook services
(define-map UserAccounts
  { user: principal, service-id: uint }
  {
    service-name: (string-ascii 32),
    monthly-credit-allowance: uint,
    subscription-cost: uint,
    account-created: uint,
    last-activity: uint,
    total-credits-purchased: uint,
    total-credits-used: uint,
    current-credit-balance: uint
  }
)

;; Monthly guilt tracking
(define-map MonthlyGuiltRecords
  { user: principal, month: uint, year: uint }
  {
    credits-gained: uint,
    credits-used: uint,
    total-listening-minutes: uint,
    books-completed: uint,
    books-abandoned: uint,
    guilt-score: uint,
    shame-coefficient: uint,
    procrastination-level: (string-ascii 16),
    subscription-waste: uint,
    listening-efficiency: uint
  }
)

;; Individual audiobook tracking
(define-map AudiobookPurchases
  { user: principal, book-id: uint }
  {
    title: (string-ascii 128),
    author: (string-ascii 64),
    duration-minutes: uint,
    purchase-date: uint,
    credits-spent: uint,
    listening-progress: uint,
    completion-status: (string-ascii 16),
    abandonment-reason: (string-ascii 64),
    guilt-contribution: uint,
    listen-start-date: uint,
    last-listening-date: uint
  }
)

;; User guilt statistics
(define-map UserGuiltStats
  principal
  {
    total-months-tracked: uint,
    lifetime-guilt-score: uint,
    highest-monthly-guilt: uint,
    average-monthly-shame: uint,
    total-wasted-credits: uint,
    total-subscription-waste: uint,
    guilt-trend: (string-ascii 16),
    procrastination-pattern: (string-ascii 32),
    last-guilt-calculation: uint
  }
)

;; Global statistics
(define-data-var total-users-tracked uint u0)
(define-data-var global-guilt-aggregate uint u0)
(define-data-var next-book-id uint u1)
(define-data-var total-wasted-credits uint u0)
(define-data-var global-subscription-waste uint u0)

;; Public function to register a new audiobook service account
(define-public (register-service-account 
    (service-id uint)
    (service-name (string-ascii 32))
    (monthly-credits uint)
    (subscription-cost uint)
  )
  (let (
    (caller tx-sender)
  )
    (asserts! (and (>= service-id SERVICE-AUDIBLE) (<= service-id SERVICE-OTHER)) ERR-INVALID-INPUT)
    (asserts! (> monthly-credits u0) ERR-INVALID-INPUT)
    (asserts! (<= monthly-credits MAX-CREDITS-PER-MONTH) ERR-CREDIT-OVERFLOW)
    (asserts! (> (len service-name) u0) ERR-INVALID-INPUT)
    
    (map-set UserAccounts
      { user: caller, service-id: service-id }
      {
        service-name: service-name,
        monthly-credit-allowance: monthly-credits,
        subscription-cost: subscription-cost,
        account-created: stacks-block-height,
        last-activity: stacks-block-height,
        total-credits-purchased: u0,
        total-credits-used: u0,
        current-credit-balance: monthly-credits
      }
    )
    
    (var-set total-users-tracked (+ (var-get total-users-tracked) u1))
    (ok true)
  )
)

;; Public function to purchase an audiobook
(define-public (purchase-audiobook
    (service-id uint)
    (title (string-ascii 128))
    (author (string-ascii 64))
    (duration-minutes uint)
    (credits-spent uint)
  )
  (let (
    (caller tx-sender)
    (book-id (var-get next-book-id))
    (account (unwrap! (map-get? UserAccounts { user: caller, service-id: service-id }) ERR-NOT-FOUND))
  )
    (asserts! (>= (get current-credit-balance account) credits-spent) ERR-CREDIT-OVERFLOW)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> duration-minutes u0) ERR-INVALID-INPUT)
    
    ;; Record the audiobook purchase
    (map-set AudiobookPurchases
      { user: caller, book-id: book-id }
      {
        title: title,
        author: author,
        duration-minutes: duration-minutes,
        purchase-date: stacks-block-height,
        credits-spent: credits-spent,
        listening-progress: u0,
        completion-status: "Purchased",
        abandonment-reason: "",
        guilt-contribution: (* credits-spent CREDIT-SHAME-COEFFICIENT),
        listen-start-date: u0,
        last-listening-date: u0
      }
    )
    
    ;; Update account balance
    (map-set UserAccounts
      { user: caller, service-id: service-id }
      (merge account {
        total-credits-used: (+ (get total-credits-used account) credits-spent),
        current-credit-balance: (- (get current-credit-balance account) credits-spent),
        last-activity: stacks-block-height
      })
    )
    
    (var-set next-book-id (+ book-id u1))
    (ok book-id)
  )
)

;; Public function to update listening progress
(define-public (update-listening-progress
    (book-id uint)
    (minutes-listened uint)
    (completion-status (string-ascii 16))
  )
  (let (
    (caller tx-sender)
    (book (unwrap! (map-get? AudiobookPurchases { user: caller, book-id: book-id }) ERR-NOT-FOUND))
    (new-progress (+ (get listening-progress book) minutes-listened))
    (progress-percentage (/ (* new-progress u100) (get duration-minutes book)))
  )
    (asserts! (> minutes-listened u0) ERR-INVALID-INPUT)
    
    (map-set AudiobookPurchases
      { user: caller, book-id: book-id }
      (merge book {
        listening-progress: new-progress,
        completion-status: completion-status,
        last-listening-date: stacks-block-height,
        listen-start-date: (if (is-eq (get listen-start-date book) u0) 
                             stacks-block-height 
                             (get listen-start-date book)),
        guilt-contribution: (calculate-book-guilt-contribution 
                            (get credits-spent book) 
                            progress-percentage 
                            completion-status)
      })
    )
    
    (ok progress-percentage)
  )
)

;; Public function to calculate monthly guilt score
(define-public (calculate-monthly-guilt (month uint) (year uint))
  (let (
    (caller tx-sender)
    (guilt-data (generate-monthly-guilt-data caller month year))
  )
    (map-set MonthlyGuiltRecords
      { user: caller, month: month, year: year }
      guilt-data
    )
    
    ;; Update user guilt statistics
    (update-user-guilt-stats caller (get guilt-score guilt-data))
    
    (ok guilt-data)
  )
)

;; Public function to add monthly credits (subscription renewal)
(define-public (add-monthly-credits (service-id uint))
  (let (
    (caller tx-sender)
    (account (unwrap! (map-get? UserAccounts { user: caller, service-id: service-id }) ERR-NOT-FOUND))
  )
    (map-set UserAccounts
      { user: caller, service-id: service-id }
      (merge account {
        current-credit-balance: (+ (get current-credit-balance account) 
                                   (get monthly-credit-allowance account)),
        total-credits-purchased: (+ (get total-credits-purchased account) 
                                    (get monthly-credit-allowance account)),
        last-activity: stacks-block-height
      })
    )
    
    (ok (get current-credit-balance account))
  )
)

;; Read-only function to get account information
(define-read-only (get-account-info (user principal) (service-id uint))
  (map-get? UserAccounts { user: user, service-id: service-id })
)

;; Read-only function to get audiobook information
(define-read-only (get-audiobook-info (user principal) (book-id uint))
  (map-get? AudiobookPurchases { user: user, book-id: book-id })
)

;; Read-only function to get monthly guilt record
(define-read-only (get-monthly-guilt-record (user principal) (month uint) (year uint))
  (map-get? MonthlyGuiltRecords { user: user, month: month, year: year })
)

;; Read-only function to get user guilt statistics
(define-read-only (get-user-guilt-stats (user principal))
  (map-get? UserGuiltStats user)
)

;; Read-only function to calculate shame coefficient
(define-read-only (calculate-shame-coefficient (credits-unused uint) (hours-listened uint) (months-since-last-completion uint))
  (let (
    (base-shame (* credits-unused CREDIT-SHAME-COEFFICIENT))
    (time-penalty (* months-since-last-completion BASE-GUILT-MULTIPLIER))
    (listening-mitigation (/ hours-listened LISTENING-TIME-DIVISOR))
  )
    (+ base-shame time-penalty (if (> listening-mitigation base-shame) u0 (- base-shame listening-mitigation)))
  )
)

;; Read-only function to get global guilt statistics
(define-read-only (get-global-guilt-stats)
  {
    total-users-tracked: (var-get total-users-tracked),
    global-guilt-aggregate: (var-get global-guilt-aggregate),
    total-wasted-credits: (var-get total-wasted-credits),
    global-subscription-waste: (var-get global-subscription-waste)
  }
)

;; Private function to calculate book guilt contribution
(define-private (calculate-book-guilt-contribution (credits-spent uint) (progress-percentage uint) (status (string-ascii 16)))
  (let (
    (base-guilt (* credits-spent CREDIT-SHAME-COEFFICIENT))
    (progress-mitigation (/ (* base-guilt progress-percentage) u100))
  )
    (if (is-eq status "Completed")
      u0  ;; No guilt for completed books
      (- base-guilt progress-mitigation)
    )
  )
)

;; Private function to generate monthly guilt data
(define-private (generate-monthly-guilt-data (user principal) (month uint) (year uint))
  (let (
    ;; Simplified calculation - in real implementation would iterate through user's data
    (estimated-credits-gained u2)
    (estimated-credits-used u0)
    (estimated-listening-minutes u120)
    (estimated-books-completed u0)
    (estimated-books-abandoned u1)
  )
    {
      credits-gained: estimated-credits-gained,
      credits-used: estimated-credits-used,
      total-listening-minutes: estimated-listening-minutes,
      books-completed: estimated-books-completed,
      books-abandoned: estimated-books-abandoned,
      guilt-score: (* (- estimated-credits-gained estimated-credits-used) CREDIT-SHAME-COEFFICIENT),
      shame-coefficient: (calculate-shame-coefficient 
                         (- estimated-credits-gained estimated-credits-used) 
                         (/ estimated-listening-minutes u60) 
                         u3),
      procrastination-level: "High",
      subscription-waste: (* (- estimated-credits-gained estimated-credits-used) u15),
      listening-efficiency: (if (> estimated-listening-minutes u0) 
                           (/ (* estimated-books-completed u100) estimated-listening-minutes) 
                           u0)
    }
  )
)

;; Private function to update user guilt statistics
(define-private (update-user-guilt-stats (user principal) (monthly-guilt uint))
  (let (
    (current-stats (default-to
      {
        total-months-tracked: u0,
        lifetime-guilt-score: u0,
        highest-monthly-guilt: u0,
        average-monthly-shame: u0,
        total-wasted-credits: u0,
        total-subscription-waste: u0,
        guilt-trend: "Stable",
        procrastination-pattern: "Moderate",
        last-guilt-calculation: u0
      }
      (map-get? UserGuiltStats user)
    ))
    (new-total-months (+ (get total-months-tracked current-stats) u1))
    (new-lifetime-guilt (+ (get lifetime-guilt-score current-stats) monthly-guilt))
  )
    (map-set UserGuiltStats user
      (merge current-stats {
        total-months-tracked: new-total-months,
        lifetime-guilt-score: new-lifetime-guilt,
        highest-monthly-guilt: (if (> monthly-guilt (get highest-monthly-guilt current-stats))
                                monthly-guilt
                                (get highest-monthly-guilt current-stats)),
        average-monthly-shame: (/ new-lifetime-guilt new-total-months),
        guilt-trend: (classify-guilt-trend monthly-guilt (get highest-monthly-guilt current-stats)),
        last-guilt-calculation: stacks-block-height
      })
    )
    
    (var-set global-guilt-aggregate (+ (var-get global-guilt-aggregate) monthly-guilt))
    true
  )
)

;; Private function to classify guilt trend
(define-private (classify-guilt-trend (current-guilt uint) (previous-high uint))
  (if (> current-guilt previous-high)
    "Increasing"
    (if (< current-guilt (/ previous-high u2))
      "Decreasing"
      "Stable"
    )
  )
)

