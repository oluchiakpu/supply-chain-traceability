;; Audit System Contract
;; Smart contract to allow authorized auditors to verify supply chain integrity

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_AUDITOR_NOT_FOUND (err u201))
(define-constant ERR_AUDIT_NOT_FOUND (err u202))
(define-constant ERR_INVALID_INPUT (err u203))
(define-constant ERR_AUDITOR_EXISTS (err u204))
(define-constant ERR_AUDIT_COMPLETE (err u205))
(define-constant ERR_COMPLIANCE_FAILED (err u206))
(define-constant ERR_ISSUE_NOT_FOUND (err u207))

;; Audit Status Constants
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_IN_PROGRESS "in-progress")
(define-constant STATUS_COMPLETED "completed")
(define-constant STATUS_FAILED "failed")

;; Compliance Level Constants
(define-constant COMPLIANCE_EXCELLENT "excellent")
(define-constant COMPLIANCE_GOOD "good")
(define-constant COMPLIANCE_ACCEPTABLE "acceptable")
(define-constant COMPLIANCE_POOR "poor")
(define-constant COMPLIANCE_CRITICAL "critical")

;; Risk Level Constants
(define-constant RISK_LOW "low")
(define-constant RISK_MEDIUM "medium")
(define-constant RISK_HIGH "high")
(define-constant RISK_CRITICAL "critical")

;; Data Variables
(define-data-var auditor-counter uint u0)
(define-data-var audit-counter uint u0)
(define-data-var issue-counter uint u0)
(define-data-var total-audits uint u0)

;; Data Maps
(define-map Auditors
  { auditor: principal }
  {
    name: (string-ascii 100),
    certification: (string-ascii 100),
    specializations: (list 5 (string-ascii 50)),
    is-active: bool,
    reputation-score: uint,
    total-audits: uint,
    successful-audits: uint,
    registration-date: uint
  }
)

(define-map Audits
  { audit-id: uint }
  {
    auditor: principal,
    target-entity: principal,
    audit-type: (string-ascii 50),
    scope: (string-ascii 200),
    start-date: uint,
    end-date: (optional uint),
    status: (string-ascii 20),
    compliance-score: uint,
    risk-level: (string-ascii 10),
    findings: (string-ascii 1000),
    recommendations: (string-ascii 1000),
    is-passed: (optional bool)
  }
)

(define-map AuditChecklist
  { audit-id: uint, check-id: uint }
  {
    description: (string-ascii 200),
    is-compliant: bool,
    evidence: (string-ascii 300),
    notes: (string-ascii 300)
  }
)

(define-map AuditChecklistItems
  { audit-id: uint }
  { check-ids: (list 30 uint) }
)

(define-map ComplianceIssues
  { issue-id: uint }
  {
    audit-id: uint,
    reporter: principal,
    issue-type: (string-ascii 50),
    severity: (string-ascii 10),
    description: (string-ascii 500),
    affected-products: (list 20 uint),
    status: (string-ascii 20),
    resolution: (optional (string-ascii 500)),
    reported-date: uint,
    resolved-date: (optional uint)
  }
)

(define-map RegulatoryCompliance
  { entity: principal, regulation: (string-ascii 50) }
  {
    compliance-status: (string-ascii 20),
    last-audit-date: uint,
    next-audit-due: uint,
    certificate-number: (optional (string-ascii 50)),
    expiry-date: (optional uint)
  }
)

(define-map AuditReports
  { audit-id: uint }
  {
    report-hash: (buff 32),
    generated-date: uint,
    signed-by: principal,
    report-url: (string-ascii 200),
    is-public: bool
  }
)

(define-map EntityAudits
  { entity: principal }
  { audit-ids: (list 50 uint) }
)

;; Private Functions
(define-private (increment-auditor-counter)
  (let ((current-count (var-get auditor-counter)))
    (var-set auditor-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-audit-counter)
  (let ((current-count (var-get audit-counter)))
    (var-set audit-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-issue-counter)
  (let ((current-count (var-get issue-counter)))
    (var-set issue-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (is-authorized-auditor (auditor principal))
  (match (map-get? Auditors { auditor: auditor })
    auditor-data (get is-active auditor-data)
    false
  )
)

(define-private (calculate-compliance-score (check-ids (list 30 uint)) (audit-id uint))
  (let (
    (total-checks (len check-ids))
    (passed-checks (fold count-compliant-checks check-ids { audit-id: audit-id, count: u0 }))
  )
    (if (> total-checks u0)
      (/ (* (get count passed-checks) u100) total-checks)
      u0
    )
  )
)

(define-private (count-compliant-checks (check-id uint) (acc { audit-id: uint, count: uint }))
  (match (map-get? AuditChecklist { audit-id: (get audit-id acc), check-id: check-id })
    check-data
      (if (get is-compliant check-data)
        { audit-id: (get audit-id acc), count: (+ (get count acc) u1) }
        acc
      )
    acc
  )
)

(define-private (add-audit-to-entity (entity principal) (audit-id uint))
  (let (
    (current-audits (default-to (list) (get audit-ids (map-get? EntityAudits { entity: entity }))))
    (updated-audits (unwrap! (as-max-len? (append current-audits audit-id) u50) false))
  )
    (map-set EntityAudits { entity: entity } { audit-ids: updated-audits })
    true
  )
)

(define-private (update-auditor-stats (auditor principal) (is-successful bool))
  (match (map-get? Auditors { auditor: auditor })
    auditor-data
      (let (
        (new-total (+ (get total-audits auditor-data) u1))
        (new-successful (if is-successful (+ (get successful-audits auditor-data) u1) (get successful-audits auditor-data)))
        (new-reputation (if (> new-total u0) (/ (* new-successful u100) new-total) u0))
      )
        (map-set Auditors
          { auditor: auditor }
          (merge auditor-data {
            total-audits: new-total,
            successful-audits: new-successful,
            reputation-score: new-reputation
          })
        )
        true
      )
    false
  )
)

;; Public Functions
(define-public (register-auditor
    (auditor principal)
    (name (string-ascii 100))
    (certification (string-ascii 100))
    (specializations (list 5 (string-ascii 50)))
  )
  (begin
    ;; Only contract owner can register auditors
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Check if auditor doesn't already exist
    (asserts! (is-none (map-get? Auditors { auditor: auditor })) ERR_AUDITOR_EXISTS)
    
    ;; Validate inputs
    (asserts! (> (len name) u0) ERR_INVALID_INPUT)
    (asserts! (> (len certification) u0) ERR_INVALID_INPUT)
    (asserts! (> (len specializations) u0) ERR_INVALID_INPUT)
    
    ;; Register the auditor
    (map-set Auditors
      { auditor: auditor }
      {
        name: name,
        certification: certification,
        specializations: specializations,
        is-active: true,
        reputation-score: u50,
        total-audits: u0,
        successful-audits: u0,
        registration-date: stacks-block-height
      }
    )
    
    (increment-auditor-counter)
    (ok true)
  )
)

(define-public (create-audit
    (target-entity principal)
    (audit-type (string-ascii 50))
    (scope (string-ascii 200))
    (planned-duration uint)
  )
  (let (
    (audit-id (increment-audit-counter))
    (auditor tx-sender)
  )
    ;; Validate auditor authorization
    (asserts! (is-authorized-auditor auditor) ERR_UNAUTHORIZED)
    
    ;; Validate inputs
    (asserts! (> (len audit-type) u0) ERR_INVALID_INPUT)
    (asserts! (> (len scope) u0) ERR_INVALID_INPUT)
    (asserts! (> planned-duration u0) ERR_INVALID_INPUT)
    
    ;; Create the audit
    (map-set Audits
      { audit-id: audit-id }
      {
        auditor: auditor,
        target-entity: target-entity,
        audit-type: audit-type,
        scope: scope,
        start-date: stacks-block-height,
        end-date: none,
        status: STATUS_PENDING,
        compliance-score: u0,
        risk-level: RISK_MEDIUM,
        findings: "",
        recommendations: "",
        is-passed: none
      }
    )
    
    ;; Add audit to entity's history
    (add-audit-to-entity target-entity audit-id)
    
    ;; Increment total audits
    (var-set total-audits (+ (var-get total-audits) u1))
    
    (ok audit-id)
  )
)

(define-public (add-audit-checklist-item
    (audit-id uint)
    (check-id uint)
    (description (string-ascii 200))
  )
  (let (
    (audit-data (unwrap! (map-get? Audits { audit-id: audit-id }) ERR_AUDIT_NOT_FOUND))
  )
    ;; Validate auditor authorization
    (asserts! (is-eq tx-sender (get auditor audit-data)) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq (get status audit-data) STATUS_COMPLETED)) ERR_AUDIT_COMPLETE)
    
    ;; Add checklist item
    (map-set AuditChecklist
      { audit-id: audit-id, check-id: check-id }
      {
        description: description,
        is-compliant: false,
        evidence: "",
        notes: ""
      }
    )
    
    ;; Update checklist items for audit
    (let (
      (current-checks (default-to (list) (get check-ids (map-get? AuditChecklistItems { audit-id: audit-id }))))
      (updated-checks (unwrap! (as-max-len? (append current-checks check-id) u30) ERR_INVALID_INPUT))
    )
      (map-set AuditChecklistItems { audit-id: audit-id } { check-ids: updated-checks })
    )
    
    (ok true)
  )
)

(define-public (update-checklist-item
    (audit-id uint)
    (check-id uint)
    (is-compliant bool)
    (evidence (string-ascii 300))
    (notes (string-ascii 300))
  )
  (let (
    (audit-data (unwrap! (map-get? Audits { audit-id: audit-id }) ERR_AUDIT_NOT_FOUND))
    (check-data (unwrap! (map-get? AuditChecklist { audit-id: audit-id, check-id: check-id }) ERR_INVALID_INPUT))
  )
    ;; Validate auditor authorization
    (asserts! (is-eq tx-sender (get auditor audit-data)) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq (get status audit-data) STATUS_COMPLETED)) ERR_AUDIT_COMPLETE)
    
    ;; Update checklist item
    (map-set AuditChecklist
      { audit-id: audit-id, check-id: check-id }
      (merge check-data {
        is-compliant: is-compliant,
        evidence: evidence,
        notes: notes
      })
    )
    
    (ok true)
  )
)

(define-public (complete-audit
    (audit-id uint)
    (findings (string-ascii 1000))
    (recommendations (string-ascii 1000))
    (risk-level (string-ascii 10))
  )
  (let (
    (audit-data (unwrap! (map-get? Audits { audit-id: audit-id }) ERR_AUDIT_NOT_FOUND))
    (checklist-items (default-to (list) (get check-ids (map-get? AuditChecklistItems { audit-id: audit-id }))))
    (compliance-score (calculate-compliance-score checklist-items audit-id))
    (is-passed (>= compliance-score u70))
  )
    ;; Validate auditor authorization
    (asserts! (is-eq tx-sender (get auditor audit-data)) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq (get status audit-data) STATUS_COMPLETED)) ERR_AUDIT_COMPLETE)
    
    ;; Complete the audit
    (map-set Audits
      { audit-id: audit-id }
      (merge audit-data {
        end-date: (some stacks-block-height),
        status: STATUS_COMPLETED,
        compliance-score: compliance-score,
        risk-level: risk-level,
        findings: findings,
        recommendations: recommendations,
        is-passed: (some is-passed)
      })
    )
    
    ;; Update auditor statistics
    (update-auditor-stats (get auditor audit-data) is-passed)
    
    (ok { compliance-score: compliance-score, is-passed: is-passed })
  )
)

(define-public (flag-compliance-issue
    (audit-id uint)
    (issue-type (string-ascii 50))
    (severity (string-ascii 10))
    (description (string-ascii 500))
    (affected-products (list 20 uint))
  )
  (let (
    (issue-id (increment-issue-counter))
    (audit-data (unwrap! (map-get? Audits { audit-id: audit-id }) ERR_AUDIT_NOT_FOUND))
  )
    ;; Validate auditor authorization
    (asserts! (is-authorized-auditor tx-sender) ERR_UNAUTHORIZED)
    
    ;; Validate inputs
    (asserts! (> (len issue-type) u0) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    
    ;; Record the issue
    (map-set ComplianceIssues
      { issue-id: issue-id }
      {
        audit-id: audit-id,
        reporter: tx-sender,
        issue-type: issue-type,
        severity: severity,
        description: description,
        affected-products: affected-products,
        status: STATUS_PENDING,
        resolution: none,
        reported-date: stacks-block-height,
        resolved-date: none
      }
    )
    
    (ok issue-id)
  )
)

(define-public (resolve-compliance-issue
    (issue-id uint)
    (resolution (string-ascii 500))
  )
  (let (
    (issue-data (unwrap! (map-get? ComplianceIssues { issue-id: issue-id }) ERR_ISSUE_NOT_FOUND))
  )
    ;; Only contract owner or the reporter can resolve issues
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender (get reporter issue-data))) ERR_UNAUTHORIZED)
    
    ;; Resolve the issue
    (map-set ComplianceIssues
      { issue-id: issue-id }
      (merge issue-data {
        status: STATUS_COMPLETED,
        resolution: (some resolution),
        resolved-date: (some stacks-block-height)
      })
    )
    
    (ok true)
  )
)

(define-public (generate-audit-report
    (audit-id uint)
    (report-hash (buff 32))
    (report-url (string-ascii 200))
    (is-public bool)
  )
  (let (
    (audit-data (unwrap! (map-get? Audits { audit-id: audit-id }) ERR_AUDIT_NOT_FOUND))
  )
    ;; Validate auditor authorization
    (asserts! (is-eq tx-sender (get auditor audit-data)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status audit-data) STATUS_COMPLETED) ERR_INVALID_INPUT)
    
    ;; Generate the report
    (map-set AuditReports
      { audit-id: audit-id }
      {
        report-hash: report-hash,
        generated-date: stacks-block-height,
        signed-by: tx-sender,
        report-url: report-url,
        is-public: is-public
      }
    )
    
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-auditor (auditor principal))
  (map-get? Auditors { auditor: auditor })
)

(define-read-only (get-audit (audit-id uint))
  (map-get? Audits { audit-id: audit-id })
)

(define-read-only (get-audit-checklist (audit-id uint))
  (map-get? AuditChecklistItems { audit-id: audit-id })
)

(define-read-only (get-checklist-item (audit-id uint) (check-id uint))
  (map-get? AuditChecklist { audit-id: audit-id, check-id: check-id })
)

(define-read-only (get-compliance-issue (issue-id uint))
  (map-get? ComplianceIssues { issue-id: issue-id })
)

(define-read-only (get-entity-audits (entity principal))
  (map-get? EntityAudits { entity: entity })
)

(define-read-only (get-audit-report (audit-id uint))
  (map-get? AuditReports { audit-id: audit-id })
)

(define-read-only (get-total-audits)
  (var-get total-audits)
)

(define-read-only (get-auditor-counter)
  (var-get auditor-counter)
)

(define-read-only (get-audit-counter)
  (var-get audit-counter)
)

(define-read-only (get-issue-counter)
  (var-get issue-counter)
)

(define-read-only (verify-compliance (entity principal) (regulation (string-ascii 50)))
  (map-get? RegulatoryCompliance { entity: entity, regulation: regulation })
)

