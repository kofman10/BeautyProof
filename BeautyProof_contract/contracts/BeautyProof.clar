;; BeautyProof
;; Anchors cosmetic ingredient lists and clinical testing data on-chain,
;; enabling cryptographic verification of product claims.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-PRODUCT-NOT-FOUND     (err u101))
(define-constant ERR-PRODUCT-EXISTS        (err u102))
(define-constant ERR-TRIAL-NOT-FOUND       (err u103))
(define-constant ERR-TRIAL-EXISTS          (err u104))
(define-constant ERR-CLAIM-NOT-FOUND       (err u105))
(define-constant ERR-INVALID-STATUS        (err u106))
(define-constant ERR-NOT-REGISTERED        (err u107))
(define-constant ERR-ALREADY-REGISTERED    (err u108))
(define-constant ERR-INVALID-PARAM         (err u109))
(define-constant ERR-CLAIM-ALREADY-VOTED   (err u110))

;; Product status codes
(define-constant STATUS-ACTIVE    u1)
(define-constant STATUS-RECALLED  u2)
(define-constant STATUS-ARCHIVED  u3)

;; Clinical trial status codes
(define-constant TRIAL-PENDING    u1)
(define-constant TRIAL-ONGOING    u2)
(define-constant TRIAL-COMPLETED  u3)
(define-constant TRIAL-RETRACTED  u4)

;; Claim verification status
(define-constant CLAIM-UNVERIFIED u1)
(define-constant CLAIM-VERIFIED   u2)
(define-constant CLAIM-DISPUTED   u3)

;; ============================================================
;; Data Maps and Variables
;; ============================================================

;; Counter for product IDs
(define-data-var product-id-nonce uint u0)

;; Counter for trial IDs
(define-data-var trial-id-nonce uint u0)

;; Counter for claim IDs
(define-data-var claim-id-nonce uint u0)

;; Registered manufacturers
(define-map manufacturers
  { address: principal }
  {
    name:             (string-ascii 128),
    country:          (string-ascii 64),
    registered-at:    uint,
    active:           bool
  }
)

;; Registered auditors / labs that can verify claims
(define-map auditors
  { address: principal }
  {
    name:          (string-ascii 128),
    accreditation: (string-ascii 128),
    added-at:      uint,
    active:        bool
  }
)

;; Core product records
(define-map products
  { product-id: uint }
  {
    manufacturer:        principal,
    name:                (string-ascii 128),
    batch:               (string-ascii 64),
    ;; SHA-256 hex digest of the full ingredient list document
    ingredient-hash:     (buff 32),
    ;; SHA-256 hex digest of the full formulation / safety data sheet
    formulation-hash:    (buff 32),
    status:              uint,
    created-at:          uint,
    updated-at:          uint
  }
)

;; Ingredient entries per product (indexed by ingredient slot)
(define-map product-ingredients
  { product-id: uint, slot: uint }
  {
    inci-name:     (string-ascii 128),
    cas-number:    (string-ascii 32),
    concentration: (string-ascii 32),
    function:      (string-ascii 128),
    safe:          bool
  }
)

;; Number of ingredients registered per product
(define-map product-ingredient-count
  { product-id: uint }
  { count: uint }
)

;; Clinical trial / study records linked to products
(define-map clinical-trials
  { trial-id: uint }
  {
    product-id:      uint,
    sponsor:         principal,
    title:           (string-ascii 256),
    ;; SHA-256 hex digest of the full trial protocol document
    protocol-hash:   (buff 32),
    ;; SHA-256 hex digest of the published results document
    results-hash:    (buff 32),
    participants:    uint,
    duration-days:   uint,
    status:          uint,
    started-at:      uint,
    completed-at:    uint,
    updated-at:      uint
  }
)

;; Product claims (marketing claims backed by trials)
(define-map claims
  { claim-id: uint }
  {
    product-id:    uint,
    trial-id:      uint,
    claimant:      principal,
    description:   (string-ascii 512),
    evidence-uri:  (string-ascii 256),
    ;; SHA-256 hex digest of supporting evidence document
    evidence-hash: (buff 32),
    status:        uint,
    created-at:    uint,
    updated-at:    uint
  }
)

;; Auditor votes on claims
(define-map claim-votes
  { claim-id: uint, auditor: principal }
  {
    approved:  bool,
    comment:   (string-ascii 256),
    voted-at:  uint
  }
)

;; Running tally of votes per claim
(define-map claim-vote-tally
  { claim-id: uint }
  {
    approve-count: uint,
    reject-count:  uint
  }
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-manufacturer (addr principal))
  (match (map-get? manufacturers { address: addr })
    m (get active m)
    false
  )
)

(define-private (is-auditor (addr principal))
  (match (map-get? auditors { address: addr })
    a (get active a)
    false
  )
)

(define-private (is-product-owner (product-id uint) (addr principal))
  (match (map-get? products { product-id: product-id })
    p (is-eq (get manufacturer p) addr)
    false
  )
)

(define-private (product-exists (product-id uint))
  (is-some (map-get? products { product-id: product-id }))
)

(define-private (trial-exists (trial-id uint))
  (is-some (map-get? clinical-trials { trial-id: trial-id }))
)

(define-private (claim-exists (claim-id uint))
  (is-some (map-get? claims { claim-id: claim-id }))
)

(define-private (next-product-id)
  (let ((nonce (var-get product-id-nonce)))
    (var-set product-id-nonce (+ nonce u1))
    nonce
  )
)

(define-private (next-trial-id)
  (let ((nonce (var-get trial-id-nonce)))
    (var-set trial-id-nonce (+ nonce u1))
    nonce
  )
)

(define-private (next-claim-id)
  (let ((nonce (var-get claim-id-nonce)))
    (var-set claim-id-nonce (+ nonce u1))
    nonce
  )
)

;; ============================================================
;; Admin Functions
;; ============================================================

;; Register a new manufacturer
(define-public (register-manufacturer
    (addr principal)
    (name (string-ascii 128))
    (country (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? manufacturers { address: addr })) ERR-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (map-set manufacturers
      { address: addr }
      {
        name:          name,
        country:       country,
        registered-at: stacks-block-height,
        active:        true
      }
    )
    (ok true)
  )
)

;; Deactivate a manufacturer
(define-public (deactivate-manufacturer (addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? manufacturers { address: addr })
      m (begin
          (map-set manufacturers
            { address: addr }
            (merge m { active: false })
          )
          (ok true)
        )
      ERR-NOT-REGISTERED
    )
  )
)

;; Register a new auditor / lab
(define-public (register-auditor
    (addr principal)
    (name (string-ascii 128))
    (accreditation (string-ascii 128)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? auditors { address: addr })) ERR-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (map-set auditors
      { address: addr }
      {
        name:          name,
        accreditation: accreditation,
        added-at:      stacks-block-height,
        active:        true
      }
    )
    (ok true)
  )
)

;; Deactivate an auditor
(define-public (deactivate-auditor (addr principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (match (map-get? auditors { address: addr })
      a (begin
          (map-set auditors
            { address: addr }
            (merge a { active: false })
          )
          (ok true)
        )
      ERR-NOT-REGISTERED
    )
  )
)

;; ============================================================
;; Product Functions
;; ============================================================

;; Register a new cosmetic product
(define-public (register-product
    (name (string-ascii 128))
    (batch (string-ascii 64))
    (ingredient-hash (buff 32))
    (formulation-hash (buff 32)))
  (let ((pid (next-product-id)))
    (asserts! (is-manufacturer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAM)
    (map-set products
      { product-id: pid }
      {
        manufacturer:     tx-sender,
        name:             name,
        batch:            batch,
        ingredient-hash:  ingredient-hash,
        formulation-hash: formulation-hash,
        status:           STATUS-ACTIVE,
        created-at:       stacks-block-height,
        updated-at:       stacks-block-height
      }
    )
    (map-set product-ingredient-count
      { product-id: pid }
      { count: u0 }
    )
    (ok pid)
  )
)

;; Update hashes when a formulation revision is made
(define-public (update-product-hashes
    (product-id uint)
    (ingredient-hash (buff 32))
    (formulation-hash (buff 32)))
  (begin
    (asserts! (product-exists product-id) ERR-PRODUCT-NOT-FOUND)
    (asserts! (is-product-owner product-id tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? products { product-id: product-id })
      p (begin
          (map-set products
            { product-id: product-id }
            (merge p {
              ingredient-hash:  ingredient-hash,
              formulation-hash: formulation-hash,
              updated-at:       stacks-block-height
            })
          )
          (ok true)
        )
      ERR-PRODUCT-NOT-FOUND
    )
  )
)

;; Update product status (recall or archive)
(define-public (update-product-status (product-id uint) (new-status uint))
  (begin
    (asserts! (product-exists product-id) ERR-PRODUCT-NOT-FOUND)
    (asserts!
      (or (is-product-owner product-id tx-sender) (is-contract-owner))
      ERR-NOT-AUTHORIZED
    )
    (asserts!
      (or (is-eq new-status STATUS-ACTIVE)
          (is-eq new-status STATUS-RECALLED)
          (is-eq new-status STATUS-ARCHIVED))
      ERR-INVALID-STATUS
    )
    (match (map-get? products { product-id: product-id })
      p (begin
          (map-set products
            { product-id: product-id }
            (merge p {
              status:     new-status,
              updated-at: stacks-block-height
            })
          )
          (ok true)
        )
      ERR-PRODUCT-NOT-FOUND
    )
  )
)

;; ============================================================
;; Ingredient Functions
;; ============================================================

;; Add a single ingredient entry to a product
(define-public (add-ingredient
    (product-id uint)
    (inci-name (string-ascii 128))
    (cas-number (string-ascii 32))
    (concentration (string-ascii 32))
    (function (string-ascii 128))
    (safe bool))
  (begin
    (asserts! (product-exists product-id) ERR-PRODUCT-NOT-FOUND)
    (asserts! (is-product-owner product-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len inci-name) u0) ERR-INVALID-PARAM)
    (let ((current-count
            (get count
              (default-to { count: u0 }
                (map-get? product-ingredient-count { product-id: product-id })))))
      (map-set product-ingredients
        { product-id: product-id, slot: current-count }
        {
          inci-name:     inci-name,
          cas-number:    cas-number,
          concentration: concentration,
          function:      function,
          safe:          safe
        }
      )
      (map-set product-ingredient-count
        { product-id: product-id }
        { count: (+ current-count u1) }
      )
      (ok current-count)
    )
  )
)

;; Update safety flag on an existing ingredient slot
(define-public (update-ingredient-safety
    (product-id uint)
    (slot uint)
    (safe bool))
  (begin
    (asserts! (product-exists product-id) ERR-PRODUCT-NOT-FOUND)
    (asserts! (is-product-owner product-id tx-sender) ERR-NOT-AUTHORIZED)
    (match (map-get? product-ingredients { product-id: product-id, slot: slot })
      ing (begin
            (map-set product-ingredients
              { product-id: product-id, slot: slot }
              (merge ing { safe: safe })
            )
            (ok true)
          )
      ERR-INVALID-PARAM
    )
  )
)

;; ============================================================
;; Clinical Trial Functions
;; ============================================================

;; Register a clinical trial / study linked to a product
(define-public (register-trial
    (product-id uint)
    (title (string-ascii 256))
    (protocol-hash (buff 32))
    (participants uint)
    (duration-days uint))
  (let ((tid (next-trial-id)))
    (asserts! (product-exists product-id) ERR-PRODUCT-NOT-FOUND)
    (asserts!
      (or (is-manufacturer tx-sender) (is-auditor tx-sender))
      ERR-NOT-AUTHORIZED
    )
    (asserts! (> (len title) u0) ERR-INVALID-PARAM)
    (asserts! (> participants u0) ERR-INVALID-PARAM)
    (map-set clinical-trials
      { trial-id: tid }
      {
        product-id:    product-id,
        sponsor:       tx-sender,
        title:         title,
        protocol-hash: protocol-hash,
        results-hash:  0x0000000000000000000000000000000000000000000000000000000000000000,
        participants:  participants,
        duration-days: duration-days,
        status:        TRIAL-PENDING,
        started-at:    stacks-block-height,
        completed-at:  u0,
        updated-at:    stacks-block-height
      }
    )
    (ok tid)
  )
)

;; Advance trial to ongoing
(define-public (start-trial (trial-id uint))
  (begin
    (asserts! (trial-exists trial-id) ERR-TRIAL-NOT-FOUND)
    (match (map-get? clinical-trials { trial-id: trial-id })
      t (begin
          (asserts! (is-eq (get sponsor t) tx-sender) ERR-NOT-AUTHORIZED)
          (asserts! (is-eq (get status t) TRIAL-PENDING) ERR-INVALID-STATUS)
          (map-set clinical-trials
            { trial-id: trial-id }
            (merge t {
              status:     TRIAL-ONGOING,
              updated-at: stacks-block-height
            })
          )
          (ok true)
        )
      ERR-TRIAL-NOT-FOUND
    )
  )
)

;; Complete a trial and publish results hash
(define-public (complete-trial (trial-id uint) (results-hash (buff 32)))
  (begin
    (asserts! (trial-exists trial-id) ERR-TRIAL-NOT-FOUND)
    (match (map-get? clinical-trials { trial-id: trial-id })
      t (begin
          (asserts! (is-eq (get sponsor t) tx-sender) ERR-NOT-AUTHORIZED)
          (asserts! (is-eq (get status t) TRIAL-ONGOING) ERR-INVALID-STATUS)
          (map-set clinical-trials
            { trial-id: trial-id }
            (merge t {
              results-hash: results-hash,
              status:       TRIAL-COMPLETED,
              completed-at: stacks-block-height,
              updated-at:   stacks-block-height
            })
          )
          (ok true)
        )
      ERR-TRIAL-NOT-FOUND
    )
  )
)

;; Retract a trial (sponsor or contract admin)
(define-public (retract-trial (trial-id uint))
  (begin
    (asserts! (trial-exists trial-id) ERR-TRIAL-NOT-FOUND)
    (match (map-get? clinical-trials { trial-id: trial-id })
      t (begin
          (asserts!
            (or (is-eq (get sponsor t) tx-sender) (is-contract-owner))
            ERR-NOT-AUTHORIZED
          )
          (map-set clinical-trials
            { trial-id: trial-id }
            (merge t {
              status:     TRIAL-RETRACTED,
              updated-at: stacks-block-height
            })
          )
          (ok true)
        )
      ERR-TRIAL-NOT-FOUND
    )
  )
)

;; ============================================================
;; Claim Functions
;; ============================================================

;; Submit a marketing claim backed by a completed trial
(define-public (submit-claim
    (product-id uint)
    (trial-id uint)
    (description (string-ascii 512))
    (evidence-uri (string-ascii 256))
    (evidence-hash (buff 32)))
  (let ((cid (next-claim-id)))
    (asserts! (product-exists product-id) ERR-PRODUCT-NOT-FOUND)
    (asserts! (trial-exists trial-id) ERR-TRIAL-NOT-FOUND)
    (asserts! (is-manufacturer tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-product-owner product-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len description) u0) ERR-INVALID-PARAM)
    ;; Only allow claims backed by completed trials
    (match (map-get? clinical-trials { trial-id: trial-id })
      t (asserts! (is-eq (get status t) TRIAL-COMPLETED) ERR-INVALID-STATUS)
      (asserts! false ERR-TRIAL-NOT-FOUND)
    )
    (map-set claims
      { claim-id: cid }
      {
        product-id:    product-id,
        trial-id:      trial-id,
        claimant:      tx-sender,
        description:   description,
        evidence-uri:  evidence-uri,
        evidence-hash: evidence-hash,
        status:        CLAIM-UNVERIFIED,
        created-at:    stacks-block-height,
        updated-at:    stacks-block-height
      }
    )
    (map-set claim-vote-tally
      { claim-id: cid }
      { approve-count: u0, reject-count: u0 }
    )
    (ok cid)
  )
)

;; Auditor casts a vote on a claim
(define-public (vote-on-claim
    (claim-id uint)
    (approved bool)
    (comment (string-ascii 256)))
  (begin
    (asserts! (claim-exists claim-id) ERR-CLAIM-NOT-FOUND)
    (asserts! (is-auditor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts!
      (is-none (map-get? claim-votes { claim-id: claim-id, auditor: tx-sender }))
      ERR-CLAIM-ALREADY-VOTED
    )
    (map-set claim-votes
      { claim-id: claim-id, auditor: tx-sender }
      {
        approved:  approved,
        comment:   comment,
        voted-at:  stacks-block-height
      }
    )
    ;; Update tally
    (match (map-get? claim-vote-tally { claim-id: claim-id })
      tally (begin
              (map-set claim-vote-tally
                { claim-id: claim-id }
                (if approved
                  (merge tally { approve-count: (+ (get approve-count tally) u1) })
                  (merge tally { reject-count:  (+ (get reject-count  tally) u1) })
                )
              )
              (ok true)
            )
      ERR-CLAIM-NOT-FOUND
    )
  )
)

;; Finalize claim status based on vote tally (callable by anyone).
;; A claim is VERIFIED if approve-count > reject-count, else DISPUTED.
(define-public (finalize-claim (claim-id uint))
  (begin
    (asserts! (claim-exists claim-id) ERR-CLAIM-NOT-FOUND)
    (match (map-get? claim-vote-tally { claim-id: claim-id })
      tally (let ((approve (get approve-count tally))
                  (reject  (get reject-count  tally)))
              (asserts! (> (+ approve reject) u0) ERR-INVALID-PARAM)
              (match (map-get? claims { claim-id: claim-id })
                c (begin
                    (map-set claims
                      { claim-id: claim-id }
                      (merge c {
                        status:     (if (> approve reject)
                                      CLAIM-VERIFIED
                                      CLAIM-DISPUTED),
                        updated-at: stacks-block-height
                      })
                    )
                    (ok (> approve reject))
                  )
                ERR-CLAIM-NOT-FOUND
              )
            )
      ERR-CLAIM-NOT-FOUND
    )
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

(define-read-only (get-manufacturer (addr principal))
  (map-get? manufacturers { address: addr })
)

(define-read-only (get-auditor (addr principal))
  (map-get? auditors { address: addr })
)

(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

(define-read-only (get-ingredient (product-id uint) (slot uint))
  (map-get? product-ingredients { product-id: product-id, slot: slot })
)

(define-read-only (get-ingredient-count (product-id uint))
  (default-to { count: u0 }
    (map-get? product-ingredient-count { product-id: product-id }))
)

(define-read-only (get-trial (trial-id uint))
  (map-get? clinical-trials { trial-id: trial-id })
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-claim-vote (claim-id uint) (auditor principal))
  (map-get? claim-votes { claim-id: claim-id, auditor: auditor })
)

(define-read-only (get-claim-tally (claim-id uint))
  (map-get? claim-vote-tally { claim-id: claim-id })
)

;; Verify that a provided hash matches the on-chain ingredient hash for a product
(define-read-only (verify-ingredient-hash (product-id uint) (provided-hash (buff 32)))
  (match (map-get? products { product-id: product-id })
    p (ok (is-eq (get ingredient-hash p) provided-hash))
    ERR-PRODUCT-NOT-FOUND
  )
)

;; Verify that a provided hash matches the on-chain formulation hash for a product
(define-read-only (verify-formulation-hash (product-id uint) (provided-hash (buff 32)))
  (match (map-get? products { product-id: product-id })
    p (ok (is-eq (get formulation-hash p) provided-hash))
    ERR-PRODUCT-NOT-FOUND
  )
)

;; Verify that a provided hash matches the on-chain results hash for a trial
(define-read-only (verify-trial-results-hash (trial-id uint) (provided-hash (buff 32)))
  (match (map-get? clinical-trials { trial-id: trial-id })
    t (ok (is-eq (get results-hash t) provided-hash))
    ERR-TRIAL-NOT-FOUND
  )
)

;; Verify that a provided hash matches the on-chain evidence hash for a claim
(define-read-only (verify-claim-evidence-hash (claim-id uint) (provided-hash (buff 32)))
  (match (map-get? claims { claim-id: claim-id })
    c (ok (is-eq (get evidence-hash c) provided-hash))
    ERR-CLAIM-NOT-FOUND
  )
)

;; Return total counts for off-chain indexers
(define-read-only (get-totals)
  (ok {
    products: (var-get product-id-nonce),
    trials:   (var-get trial-id-nonce),
    claims:   (var-get claim-id-nonce)
  })
)
