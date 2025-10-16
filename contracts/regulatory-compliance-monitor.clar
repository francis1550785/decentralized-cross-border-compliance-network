;; regulatory-compliance-monitor
;; Monitor regulatory compliance across multiple jurisdictions, track regulation changes,
;; manage compliance deadlines, coordinate filings, and ensure legal adherence

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u3001))
(define-constant ERR_JURISDICTION_NOT_FOUND (err u3002))
(define-constant ERR_REGULATION_NOT_FOUND (err u3003))
(define-constant ERR_INVALID_STATUS (err u3004))
(define-constant ERR_INVALID_DEADLINE (err u3005))
(define-constant ERR_COMPANY_NOT_REGISTERED (err u3006))
(define-constant ERR_COMPLIANCE_CHECK_NOT_FOUND (err u3007))
(define-constant ERR_ALREADY_COMPLIANT (err u3008))
(define-constant ERR_DEADLINE_PASSED (err u3009))
(define-constant ERR_INVALID_PRIORITY (err u3010))
(define-constant ERR_REGULATION_ALREADY_EXISTS (err u3011))

(define-constant COMPLIANCE_STATUS_PENDING u0)
(define-constant COMPLIANCE_STATUS_COMPLIANT u1)
(define-constant COMPLIANCE_STATUS_NON_COMPLIANT u2)
(define-constant COMPLIANCE_STATUS_PARTIAL u3)
(define-constant COMPLIANCE_STATUS_UNDER_REVIEW u4)
(define-constant COMPLIANCE_STATUS_EXPIRED u5)

(define-constant REGULATION_PRIORITY_LOW u1)
(define-constant REGULATION_PRIORITY_MEDIUM u2)
(define-constant REGULATION_PRIORITY_HIGH u3)
(define-constant REGULATION_PRIORITY_CRITICAL u4)

(define-constant MAX_JURISDICTIONS u100)
(define-constant MAX_REGULATIONS_PER_JURISDICTION u500)
(define-constant DEADLINE_WARNING_BLOCKS u14400) ;; ~10 days warning

;; data vars
(define-data-var jurisdiction-counter uint u0)
(define-data-var regulation-counter uint u0)
(define-data-var compliance-check-counter uint u0)
(define-data-var total-companies uint u0)

;; Jurisdiction management
(define-map jurisdictions
  { jurisdiction-id: uint }
  {
    name: (string-ascii 50),
    country-code: (string-ascii 3),
    regulatory-authority: (string-ascii 100),
    active: bool,
    registration-block: uint,
    total-regulations: uint,
    compliance-framework: (string-ascii 50)
  }
)

;; Regulation tracking
(define-map regulations
  { jurisdiction-id: uint, regulation-id: uint }
  {
    regulation-name: (string-ascii 100),
    regulation-type: (string-ascii 50),
    description: (string-ascii 300),
    effective-date: uint,
    last-updated: uint,
    priority-level: uint,
    compliance-deadline: uint,
    status: uint,
    affected-sectors: (string-ascii 200)
  }
)

;; Company registration and compliance tracking
(define-map registered-companies
  { company: principal }
  {
    company-name: (string-ascii 100),
    registration-date: uint,
    jurisdictions: (list 20 uint),
    compliance-officer: principal,
    active-status: bool,
    total-compliance-items: uint
  }
)

;; Company compliance status per regulation
(define-map company-compliance
  { company: principal, jurisdiction-id: uint, regulation-id: uint }
  {
    compliance-status: uint,
    last-check-date: uint,
    compliance-deadline: uint,
    compliance-evidence: (string-ascii 200),
    assigned-officer: principal,
    risk-level: uint,
    notes: (string-ascii 300)
  }
)

;; Compliance check scheduling and tracking
(define-map compliance-checks
  { check-id: uint }
  {
    company: principal,
    jurisdiction-id: uint,
    regulation-id: uint,
    scheduled-date: uint,
    actual-date: uint,
    status: uint,
    findings: (string-ascii 500),
    recommendations: (string-ascii 500),
    next-check-date: uint
  }
)

;; Regulation change tracking
(define-map regulation-changes
  { jurisdiction-id: uint, regulation-id: uint, change-id: uint }
  {
    change-type: (string-ascii 50),
    change-description: (string-ascii 300),
    effective-date: uint,
    impact-assessment: (string-ascii 200),
    notification-sent: bool,
    change-block: uint
  }
)

;; Deadline tracking and alerts
(define-map compliance-deadlines
  { company: principal, deadline-id: uint }
  {
    jurisdiction-id: uint,
    regulation-id: uint,
    deadline-type: (string-ascii 50),
    deadline-date: uint,
    description: (string-ascii 200),
    priority: uint,
    completed: bool,
    alert-sent: bool
  }
)

;; Jurisdiction compliance officers
(define-map compliance-officers
  { officer: principal }
  {
    name: (string-ascii 100),
    jurisdictions: (list 10 uint),
    companies-assigned: (list 50 principal),
    certification-level: uint,
    active: bool
  }
)

;; private functions
(define-private (is-authorized-company (company principal))
  (is-some (map-get? registered-companies { company: company }))
)

(define-private (is-compliance-officer (officer principal))
  (match (map-get? compliance-officers { officer: officer })
    officer-data (get active officer-data)
    false
  )
)

(define-private (is-jurisdiction-active (jurisdiction-id uint))
  (match (map-get? jurisdictions { jurisdiction-id: jurisdiction-id })
    jurisdiction-data (get active jurisdiction-data)
    false
  )
)

(define-private (calculate-compliance-score (company principal) (jurisdiction-id uint))
  (let
    (
      (company-data (unwrap! (map-get? registered-companies { company: company }) u0))
      (total-regulations (default-to u0 (get total-regulations (map-get? jurisdictions { jurisdiction-id: jurisdiction-id }))))
    )
    ;; Simplified compliance score calculation
    (if (> total-regulations u0)
      (/ (* (get total-compliance-items company-data) u100) total-regulations)
      u100
    )
  )
)

(define-private (update-company-compliance-count (company principal) (increment bool))
  (match (map-get? registered-companies { company: company })
    company-data
      (map-set registered-companies
        { company: company }
        (merge company-data {
          total-compliance-items: (if increment 
                                   (+ (get total-compliance-items company-data) u1)
                                   (- (get total-compliance-items company-data) u1))
        })
      )
    false
  )
)

(define-private (check-deadline-warning (deadline uint))
  (<= deadline (+ block-height DEADLINE_WARNING_BLOCKS))
)

;; public functions

;; Register new jurisdiction
(define-public (register-jurisdiction 
  (name (string-ascii 50))
  (country-code (string-ascii 3))
  (regulatory-authority (string-ascii 100))
  (compliance-framework (string-ascii 50))
)
  (let
    (
      (jurisdiction-id (+ (var-get jurisdiction-counter) u1))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (< (var-get jurisdiction-counter) MAX_JURISDICTIONS) ERR_INVALID_STATUS)
    
    (map-set jurisdictions
      { jurisdiction-id: jurisdiction-id }
      {
        name: name,
        country-code: country-code,
        regulatory-authority: regulatory-authority,
        active: true,
        registration-block: block-height,
        total-regulations: u0,
        compliance-framework: compliance-framework
      }
    )
    
    (var-set jurisdiction-counter jurisdiction-id)
    (ok jurisdiction-id)
  )
)

;; Add new regulation to jurisdiction
(define-public (add-regulation
  (jurisdiction-id uint)
  (regulation-name (string-ascii 100))
  (regulation-type (string-ascii 50))
  (description (string-ascii 300))
  (effective-date uint)
  (priority-level uint)
  (compliance-deadline uint)
  (affected-sectors (string-ascii 200))
)
  (match (map-get? jurisdictions { jurisdiction-id: jurisdiction-id })
    jurisdiction-data
      (let
        (
          (regulation-id (+ (get total-regulations jurisdiction-data) u1))
        )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (get active jurisdiction-data) ERR_JURISDICTION_NOT_FOUND)
        (asserts! (<= priority-level REGULATION_PRIORITY_CRITICAL) ERR_INVALID_PRIORITY)
        (asserts! (> compliance-deadline block-height) ERR_INVALID_DEADLINE)
        (asserts! (< (get total-regulations jurisdiction-data) MAX_REGULATIONS_PER_JURISDICTION) ERR_INVALID_STATUS)
        
        ;; Add regulation
        (map-set regulations
          { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id }
          {
            regulation-name: regulation-name,
            regulation-type: regulation-type,
            description: description,
            effective-date: effective-date,
            last-updated: block-height,
            priority-level: priority-level,
            compliance-deadline: compliance-deadline,
            status: COMPLIANCE_STATUS_PENDING,
            affected-sectors: affected-sectors
          }
        )
        
        ;; Update jurisdiction regulation count
        (map-set jurisdictions
          { jurisdiction-id: jurisdiction-id }
          (merge jurisdiction-data { total-regulations: regulation-id })
        )
        
        (var-set regulation-counter (+ (var-get regulation-counter) u1))
        (ok regulation-id)
      )
    ERR_JURISDICTION_NOT_FOUND
  )
)

;; Register company for compliance monitoring
(define-public (register-company
  (company-name (string-ascii 100))
  (jurisdiction-list (list 20 uint))
  (compliance-officer principal)
)
  (begin
    (asserts! (is-none (map-get? registered-companies { company: tx-sender })) ERR_COMPANY_NOT_REGISTERED)
    
    (map-set registered-companies
      { company: tx-sender }
      {
        company-name: company-name,
        registration-date: block-height,
        jurisdictions: jurisdiction-list,
        compliance-officer: compliance-officer,
        active-status: true,
        total-compliance-items: u0
      }
    )
    
    (var-set total-companies (+ (var-get total-companies) u1))
    (ok true)
  )
)

;; Update company compliance status for specific regulation
(define-public (update-compliance-status
  (company principal)
  (jurisdiction-id uint)
  (regulation-id uint)
  (compliance-status uint)
  (compliance-evidence (string-ascii 200))
  (notes (string-ascii 300))
)
  (match (map-get? registered-companies { company: company })
    company-data
      (match (map-get? regulations { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id })
        regulation-data
          (begin
            (asserts! (or 
                      (is-eq tx-sender (get compliance-officer company-data))
                      (is-compliance-officer tx-sender)
                      (is-eq tx-sender CONTRACT_OWNER)
                    ) ERR_UNAUTHORIZED)
            (asserts! (<= compliance-status COMPLIANCE_STATUS_EXPIRED) ERR_INVALID_STATUS)
            (asserts! (is-jurisdiction-active jurisdiction-id) ERR_JURISDICTION_NOT_FOUND)
            
            ;; Update compliance status
            (map-set company-compliance
              { company: company, jurisdiction-id: jurisdiction-id, regulation-id: regulation-id }
              {
                compliance-status: compliance-status,
                last-check-date: block-height,
                compliance-deadline: (get compliance-deadline regulation-data),
                compliance-evidence: compliance-evidence,
                assigned-officer: tx-sender,
                risk-level: (get priority-level regulation-data),
                notes: notes
              }
            )
            
            ;; Update company compliance count if newly compliant
            (if (is-eq compliance-status COMPLIANCE_STATUS_COMPLIANT)
              (update-company-compliance-count company true)
              true
            )
            
            (ok true)
          )
        ERR_REGULATION_NOT_FOUND
      )
    ERR_COMPANY_NOT_REGISTERED
  )
)

;; Schedule compliance check
(define-public (schedule-compliance-check
  (company principal)
  (jurisdiction-id uint)
  (regulation-id uint)
  (scheduled-date uint)
)
  (let
    (
      (check-id (+ (var-get compliance-check-counter) u1))
    )
    (asserts! (or 
              (is-compliance-officer tx-sender)
              (is-eq tx-sender CONTRACT_OWNER)
            ) ERR_UNAUTHORIZED)
    (asserts! (is-authorized-company company) ERR_COMPANY_NOT_REGISTERED)
    (asserts! (> scheduled-date block-height) ERR_INVALID_DEADLINE)
    
    (map-set compliance-checks
      { check-id: check-id }
      {
        company: company,
        jurisdiction-id: jurisdiction-id,
        regulation-id: regulation-id,
        scheduled-date: scheduled-date,
        actual-date: u0,
        status: COMPLIANCE_STATUS_PENDING,
        findings: "",
        recommendations: "",
        next-check-date: u0
      }
    )
    
    (var-set compliance-check-counter check-id)
    (ok check-id)
  )
)

;; Record regulation change
(define-public (record-regulation-change
  (jurisdiction-id uint)
  (regulation-id uint)
  (change-type (string-ascii 50))
  (change-description (string-ascii 300))
  (effective-date uint)
  (impact-assessment (string-ascii 200))
)
  (match (map-get? regulations { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id })
    regulation-data
      (let
        (
          (change-id u1) ;; Simplified change ID
        )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> effective-date block-height) ERR_INVALID_DEADLINE)
        
        (map-set regulation-changes
          { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id, change-id: change-id }
          {
            change-type: change-type,
            change-description: change-description,
            effective-date: effective-date,
            impact-assessment: impact-assessment,
            notification-sent: false,
            change-block: block-height
          }
        )
        
        ;; Update regulation last-updated timestamp
        (map-set regulations
          { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id }
          (merge regulation-data { last-updated: block-height })
        )
        
        (ok change-id)
      )
    ERR_REGULATION_NOT_FOUND
  )
)

;; Generate compliance report for company
(define-public (generate-compliance-report (company principal) (jurisdiction-id uint))
  (match (map-get? registered-companies { company: company })
    company-data
      (begin
        (asserts! (or 
                  (is-eq tx-sender company)
                  (is-eq tx-sender (get compliance-officer company-data))
                  (is-compliance-officer tx-sender)
                ) ERR_UNAUTHORIZED)
        (asserts! (is-jurisdiction-active jurisdiction-id) ERR_JURISDICTION_NOT_FOUND)
        
        (ok {
          company: company,
          jurisdiction: jurisdiction-id,
          report-date: block-height,
          compliance-score: (calculate-compliance-score company jurisdiction-id),
          total-regulations: (default-to u0 (get total-regulations (map-get? jurisdictions { jurisdiction-id: jurisdiction-id }))),
          compliant-items: (get total-compliance-items company-data)
        })
      )
    ERR_COMPANY_NOT_REGISTERED
  )
)

;; Register compliance officer
(define-public (register-compliance-officer
  (officer principal)
  (name (string-ascii 100))
  (officer-jurisdictions (list 10 uint))
  (certification-level uint)
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set compliance-officers
      { officer: officer }
      {
        name: name,
        jurisdictions: officer-jurisdictions,
        companies-assigned: (list),
        certification-level: certification-level,
        active: true
      }
    )
    
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-jurisdiction-info (jurisdiction-id uint))
  (map-get? jurisdictions { jurisdiction-id: jurisdiction-id })
)

(define-read-only (get-regulation-info (jurisdiction-id uint) (regulation-id uint))
  (map-get? regulations { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id })
)

(define-read-only (get-company-info (company principal))
  (map-get? registered-companies { company: company })
)

(define-read-only (get-compliance-status (company principal) (jurisdiction-id uint) (regulation-id uint))
  (map-get? company-compliance { company: company, jurisdiction-id: jurisdiction-id, regulation-id: regulation-id })
)

(define-read-only (get-compliance-check (check-id uint))
  (map-get? compliance-checks { check-id: check-id })
)

(define-read-only (get-regulation-change (jurisdiction-id uint) (regulation-id uint) (change-id uint))
  (map-get? regulation-changes { jurisdiction-id: jurisdiction-id, regulation-id: regulation-id, change-id: change-id })
)

(define-read-only (get-platform-stats)
  {
    total-jurisdictions: (var-get jurisdiction-counter),
    total-regulations: (var-get regulation-counter),
    total-companies: (var-get total-companies),
    total-compliance-checks: (var-get compliance-check-counter)
  }
)

(define-read-only (get-compliance-officer-info (officer principal))
  (map-get? compliance-officers { officer: officer })
)

