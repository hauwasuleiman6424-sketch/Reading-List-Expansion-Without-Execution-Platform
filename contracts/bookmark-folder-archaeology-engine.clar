;; Bookmark Folder Archaeology Engine
;; Excavates layers of saved articles from previous years that were definitely going to change your life
;; Version: 1.0.0

;; Constants for archaeology classification
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-INPUT (err u103))
(define-constant ERR-FOLDER-LIMIT-EXCEEDED (err u104))

(define-constant MAX-FOLDERS-PER-USER u50)
(define-constant MAX-ARTICLES-PER-FOLDER u1000)
(define-constant VINTAGE-MULTIPLIER u10)
(define-constant IMPORTANCE-BASE u100)

;; Contract owner for administrative functions
(define-constant CONTRACT-OWNER tx-sender)

;; Data structures for archaeological artifacts (saved articles)
(define-map BookmarkFolders 
  { user: principal, folder-id: uint }
  { 
    name: (string-ascii 64),
    created-at: uint,
    last-accessed: uint,
    article-count: uint,
    total-importance: uint,
    archaeological-layer: uint
  }
)

(define-map SavedArticles
  { user: principal, article-id: uint }
  {
    title: (string-ascii 128),
    source: (string-ascii 64),
    url-hash: (buff 32),
    folder-id: uint,
    saved-at: uint,
    vintage-year: uint,
    importance-score: uint,
    definitely-will-read: bool,
    reading-probability: uint,
    archaeological-value: uint
  }
)

(define-map UserStats
  principal
  {
    total-folders: uint,
    total-articles: uint,
    oldest-unread: uint,
    newest-unread: uint,
    average-importance: uint,
    total-guilt-score: uint,
    last-excavation: uint
  }
)

;; Data variables for global statistics
(define-data-var total-archaeological-sites uint u0)
(define-data-var total-digital-artifacts uint u0)
(define-data-var next-folder-id uint u1)
(define-data-var next-article-id uint u1)
(define-data-var global-guilt-coefficient uint u0)

;; Public function to create a new bookmark folder (archaeological site)
(define-public (create-bookmark-folder (name (string-ascii 64)))
  (let (
    (caller tx-sender)
    (folder-id (var-get next-folder-id))
    (user-stats (default-to 
      { total-folders: u0, total-articles: u0, oldest-unread: u0, 
        newest-unread: u0, average-importance: u0, total-guilt-score: u0, 
        last-excavation: u0 }
      (map-get? UserStats caller)
    ))
  )
    (asserts! (< (get total-folders user-stats) MAX-FOLDERS-PER-USER) ERR-FOLDER-LIMIT-EXCEEDED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (is-none (map-get? BookmarkFolders { user: caller, folder-id: folder-id })) ERR-ALREADY-EXISTS)
    
    (map-set BookmarkFolders 
      { user: caller, folder-id: folder-id }
      {
        name: name,
        created-at: stacks-block-height,
        last-accessed: stacks-block-height,
        article-count: u0,
        total-importance: u0,
        archaeological-layer: (calculate-archaeological-layer stacks-block-height)
      }
    )
    
    (map-set UserStats caller 
      (merge user-stats { 
        total-folders: (+ (get total-folders user-stats) u1),
        last-excavation: stacks-block-height 
      })
    )
    
    (var-set next-folder-id (+ folder-id u1))
    (var-set total-archaeological-sites (+ (var-get total-archaeological-sites) u1))
    
    (ok folder-id)
  )
)

;; Public function to save an article (archaeological artifact)
(define-public (save-article 
    (title (string-ascii 128))
    (source (string-ascii 64))
    (url-hash (buff 32))
    (folder-id uint)
    (vintage-year uint)
    (definitely-will-read bool)
  )
  (let (
    (caller tx-sender)
    (article-id (var-get next-article-id))
    (folder (unwrap! (map-get? BookmarkFolders { user: caller, folder-id: folder-id }) ERR-NOT-FOUND))
    (importance-score (calculate-importance-score vintage-year definitely-will-read))
    (reading-probability (calculate-reading-probability vintage-year definitely-will-read))
    (archaeological-value (calculate-archaeological-value vintage-year importance-score))
    (user-stats (default-to 
      { total-folders: u0, total-articles: u0, oldest-unread: u0, 
        newest-unread: u0, average-importance: u0, total-guilt-score: u0, 
        last-excavation: u0 }
      (map-get? UserStats caller)
    ))
  )
    (asserts! (< (get article-count folder) MAX-ARTICLES-PER-FOLDER) ERR-FOLDER-LIMIT-EXCEEDED)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> vintage-year u2010) ERR-INVALID-INPUT)
    
    ;; Save the archaeological artifact
    (map-set SavedArticles
      { user: caller, article-id: article-id }
      {
        title: title,
        source: source,
        url-hash: url-hash,
        folder-id: folder-id,
        saved-at: stacks-block-height,
        vintage-year: vintage-year,
        importance-score: importance-score,
        definitely-will-read: definitely-will-read,
        reading-probability: reading-probability,
        archaeological-value: archaeological-value
      }
    )
    
    ;; Update folder statistics
    (map-set BookmarkFolders
      { user: caller, folder-id: folder-id }
      (merge folder {
        article-count: (+ (get article-count folder) u1),
        total-importance: (+ (get total-importance folder) importance-score),
        last-accessed: stacks-block-height
      })
    )
    
    ;; Update user statistics
    (map-set UserStats caller
      (merge user-stats {
        total-articles: (+ (get total-articles user-stats) u1),
        oldest-unread: (if (is-eq (get oldest-unread user-stats) u0) 
                         stacks-block-height 
                         (get oldest-unread user-stats)),
        newest-unread: stacks-block-height,
        average-importance: (/ (+ (* (get average-importance user-stats) (get total-articles user-stats)) importance-score)
                              (+ (get total-articles user-stats) u1)),
        total-guilt-score: (+ (get total-guilt-score user-stats) archaeological-value),
        last-excavation: stacks-block-height
      })
    )
    
    (var-set next-article-id (+ article-id u1))
    (var-set total-digital-artifacts (+ (var-get total-digital-artifacts) u1))
    
    (ok article-id)
  )
)

;; Public function to perform archaeological excavation (analyze saved content)
(define-public (excavate-bookmark-layers (user principal))
  (let (
    (user-stats (unwrap! (map-get? UserStats user) ERR-NOT-FOUND))
    (excavation-report (generate-excavation-report user))
  )
    (map-set UserStats user
      (merge user-stats { last-excavation: stacks-block-height })
    )
    
    (ok excavation-report)
  )
)

;; Read-only function to get folder information
(define-read-only (get-folder-info (user principal) (folder-id uint))
  (map-get? BookmarkFolders { user: user, folder-id: folder-id })
)

;; Read-only function to get article information
(define-read-only (get-article-info (user principal) (article-id uint))
  (map-get? SavedArticles { user: user, article-id: article-id })
)

;; Read-only function to get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? UserStats user)
)

;; Read-only function to calculate vintage multiplier
(define-read-only (calculate-vintage-multiplier (vintage-year uint))
  (let (
    (current-year u2025)
    (age (* (- current-year vintage-year) VINTAGE-MULTIPLIER))
  )
    (if (> age u100) u100 age)
  )
)

;; Read-only function to get global statistics
(define-read-only (get-global-stats)
  {
    total-archaeological-sites: (var-get total-archaeological-sites),
    total-digital-artifacts: (var-get total-digital-artifacts),
    global-guilt-coefficient: (var-get global-guilt-coefficient)
  }
)

;; Private function to calculate importance score
(define-private (calculate-importance-score (vintage-year uint) (definitely-will-read bool))
  (let (
    (vintage-bonus (calculate-vintage-multiplier vintage-year))
    (intention-bonus (if definitely-will-read u50 u0))
  )
    (+ IMPORTANCE-BASE vintage-bonus intention-bonus)
  )
)

;; Private function to calculate reading probability (decreases over time)
(define-private (calculate-reading-probability (vintage-year uint) (definitely-will-read bool))
  (let (
    (base-probability (if definitely-will-read u80 u30))
    (age-penalty (calculate-vintage-multiplier vintage-year))
  )
    (if (> age-penalty base-probability) u1 (- base-probability age-penalty))
  )
)

;; Private function to calculate archaeological value (guilt coefficient)
(define-private (calculate-archaeological-value (vintage-year uint) (importance-score uint))
  (* importance-score (calculate-vintage-multiplier vintage-year))
)

;; Private function to calculate archaeological layer based on creation time
(define-private (calculate-archaeological-layer (created-at uint))
  (/ created-at u1000)
)

;; Private function to generate excavation report
(define-private (generate-excavation-report (user principal))
  (let (
    (stats (unwrap-panic (map-get? UserStats user)))
  )
    {
      user: user,
      total-layers: (get total-folders stats),
      total-artifacts: (get total-articles stats),
      excavation-depth: (- (get newest-unread stats) (get oldest-unread stats)),
      guilt-coefficient: (get total-guilt-score stats),
      archaeological-significance: (if (> (get total-articles stats) u100) "High" "Moderate"),
      recommendation: "Consider implementing a systematic reading protocol"
    }
  )
)

