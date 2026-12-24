import { Fragment, useCallback, useEffect, useMemo, useState } from 'react'
import {
  Activity,
  AlertTriangle,
  ArrowDownLeft,
  ArrowUpRight,
  ClipboardCheck,
  CheckCircle2,
  PauseCircle,
  Plus,
  RefreshCw,
  Save,
  Search,
  ShieldCheck,
  Wallet,
  X,
  XCircle
} from 'lucide-react'
import { useAuth } from '../context/AuthContext'
import { supabase } from '../lib/supabase'

const STATUS_LABELS = {
  DRAFT: 'Draft',
  INFORMATION_REQUIRED: 'Information required',
  READY_FOR_REVIEW: 'Ready for review',
  APPROVED: 'Approved',
  REJECTED: 'Rejected',
  ON_HOLD: 'On hold',
  SENT: 'Sent',
  ACKNOWLEDGED: 'Acknowledged',
  FAILED: 'Failed',
  CANCELLED: 'Cancelled'
}

const STATUS_TONES = {
  APPROVED: 'success',
  ACKNOWLEDGED: 'success',
  READY_FOR_REVIEW: 'info',
  SENT: 'info',
  ON_HOLD: 'warning',
  INFORMATION_REQUIRED: 'warning',
  REJECTED: 'danger',
  FAILED: 'danger',
  CANCELLED: 'muted',
  DRAFT: 'muted'
}

function formatDate(value) {
  if (!value) return '—'
  return new Date(value).toLocaleString('en-GB', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit'
  })
}

function formatTHB(value) {
  return new Intl.NumberFormat('th-TH', {
    style: 'currency',
    currency: 'THB',
    maximumFractionDigits: 2
  }).format(Number(value || 0))
}

function shortAddress(value) {
  if (!value) return 'Not linked'
  return value.length > 18 ? `${value.slice(0, 9)}…${value.slice(-6)}` : value
}

export default function TravelRule() {
  const { profile } = useAuth()
  const [cases, setCases] = useState([])
  const [transactions, setTransactions] = useState([])
  const [accounts, setAccounts] = useState([])
  const [addresses, setAddresses] = useState([])
  const [blockchainTransfers, setBlockchainTransfers] = useState([])
  const [policyProfiles, setPolicyProfiles] = useState([])
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')
  const [notice, setNotice] = useState('')
  const [query, setQuery] = useState('')
  const [statusFilter, setStatusFilter] = useState('ALL')
  const [showCreate, setShowCreate] = useState(false)
  const [selectedTransactionId, setSelectedTransactionId] = useState('')
  const [originatorAddressId, setOriginatorAddressId] = useState('')
  const [beneficiaryAddressId, setBeneficiaryAddressId] = useState('')
  const [policyProfileCode, setPolicyProfileCode] = useState('TH_SEC_VASP_TRAVEL_RULE_2027')
  const [expandedCaseId, setExpandedCaseId] = useState(null)
  const [assessmentDrafts, setAssessmentDrafts] = useState({})

  const loadData = useCallback(async () => {
    setLoading(true)
    setError('')
    setNotice('')

    const results = await Promise.all([
      supabase.from('travel_rule_transfers').select('*').order('created_at', { ascending: false }).limit(200),
      supabase.from('transactions')
        .select('transaction_id,reference_code,transaction_type,amount,amount_fiat_value_thb,initiated_at,from_account_id,to_account_id')
        .in('transaction_type', ['DEPOSIT', 'WITHDRAWAL'])
        .order('initiated_at', { ascending: false })
        .limit(200),
      supabase.from('accounts').select('account_id,customer_id,account_number').limit(500),
      supabase.from('blockchain_addresses')
        .select('address_id,address,wallet_type,ownership_type,customer_id,account_id,address_type')
        .order('created_at', { ascending: false })
        .limit(500),
      supabase.from('blockchain_transfers').select('transfer_id,transaction_id,from_address_id,to_address_id').limit(500),
      supabase.from('travel_rule_policy_profiles')
        .select('profile_code,rule_scope,profile_status,threshold_thb,is_enforced')
        .eq('rule_scope', 'CEX')
        .order('profile_code')
    ])

    const failed = results.find(result => result.error)
    if (failed) {
      setCases([])
      setError(
        failed.error.message.includes('travel_rule_')
          ? 'Travel Rule database migrations are not installed in this Supabase project. Apply all three migrations from supabase/migrations on a separate development project first.'
          : failed.error.message
      )
      setLoading(false)
      return
    }

    setCases(results[0].data || [])
    setTransactions(results[1].data || [])
    setAccounts(results[2].data || [])
    setAddresses(results[3].data || [])
    setBlockchainTransfers(results[4].data || [])
    setPolicyProfiles(results[5].data || [])
    setLoading(false)
  }, [])

  useEffect(() => {
    loadData()
  }, [loadData])

  const transactionById = useMemo(
    () => new Map(transactions.map(item => [item.transaction_id, item])),
    [transactions]
  )

  const accountById = useMemo(
    () => new Map(accounts.map(item => [item.account_id, item])),
    [accounts]
  )

  const filteredCases = useMemo(() => {
    const normalizedQuery = query.trim().toLowerCase()
    return cases.filter(item => {
      const matchesStatus = statusFilter === 'ALL' || item.workflow_status === statusFilter
      const tx = transactionById.get(item.transaction_id)
      const searchable = [
        item.travel_rule_transfer_id,
        item.transaction_id,
        item.policy_profile_code,
        tx?.reference_code,
        item.direction,
        item.workflow_status
      ].join(' ').toLowerCase()
      return matchesStatus && (!normalizedQuery || searchable.includes(normalizedQuery))
    })
  }, [cases, query, statusFilter, transactionById])

  const selectedTransaction = transactions.find(
    item => item.transaction_id === selectedTransactionId
  )
  const selectedChainTransfer = blockchainTransfers.find(
    item => item.transaction_id === selectedTransactionId
  )
  const selectedOriginAddress = addresses.find(
    item => item.address_id === originatorAddressId
  )
  const selectedBeneficiaryAddress = addresses.find(
    item => item.address_id === beneficiaryAddressId
  )
  const selectedPolicy = policyProfiles.find(
    item => item.profile_code === policyProfileCode
  )

  function handleTransactionChange(transactionId) {
    setSelectedTransactionId(transactionId)
    const chainTransfer = blockchainTransfers.find(item => item.transaction_id === transactionId)
    setOriginatorAddressId(chainTransfer?.from_address_id || '')
    setBeneficiaryAddressId(chainTransfer?.to_address_id || '')
  }

  async function createCase(event) {
    event.preventDefault()
    if (!selectedTransaction || !profile?.user_id) return

    if (!selectedPolicy || selectedPolicy.profile_status !== 'CONFIG_REQUIRED') {
      setError('The CEX reference profile is not available or is not configured for this prototype.')
      return
    }

    const amountThb = Number(selectedTransaction.amount_fiat_value_thb)
    if (!Number.isFinite(amountThb) || amountThb < 0) {
      setError('This demo transaction has no valid THB value snapshot. Do not create a policy review case until its valuation data is available.')
      return
    }

    setSaving(true)
    setError('')
    setNotice('')

    const isInbound = selectedTransaction.transaction_type === 'DEPOSIT'
    const fromAccount = accountById.get(selectedTransaction.from_account_id)
    const toAccount = accountById.get(selectedTransaction.to_account_id)
    const payload = {
      transaction_id: selectedTransaction.transaction_id,
      blockchain_transfer_id: selectedChainTransfer?.transfer_id || null,
      direction: isInbound ? 'INBOUND' : 'OUTBOUND',
      purpose: 'EXCHANGE_TRANSFER',
      originator_customer_id: isInbound
        ? selectedOriginAddress?.customer_id || null
        : fromAccount?.customer_id || null,
      beneficiary_customer_id: isInbound
        ? toAccount?.customer_id || null
        : selectedBeneficiaryAddress?.customer_id || null,
      originator_address_id: originatorAddressId || null,
      beneficiary_address_id: beneficiaryAddressId || null,
      originator_wallet_type: selectedOriginAddress?.wallet_type || 'UNKNOWN',
      beneficiary_wallet_type: selectedBeneficiaryAddress?.wallet_type || 'UNKNOWN',
      amount_thb_snapshot: amountThb,
      policy_profile_code: policyProfileCode,
      policy_profile_version: 1,
      data_completeness_status: 'NOT_ASSESSED',
      screening_status: 'NOT_RUN',
      ownership_verification_status: 'NOT_REQUIRED',
      workflow_status: 'DRAFT',
      decision: 'PENDING',
      created_by_user_id: profile.user_id
    }

    const { error: insertError } = await supabase
      .from('travel_rule_transfers')
      .insert(payload)

    if (insertError) {
      setError(insertError.message)
      setSaving(false)
      return
    }

    setShowCreate(false)
    setSelectedTransactionId('')
    setOriginatorAddressId('')
    setBeneficiaryAddressId('')
    await loadData()
    setNotice('Travel Rule review case created. Database event history was recorded automatically.')
    setSaving(false)
  }

  function toggleReview(item) {
    const caseId = item.travel_rule_transfer_id
    if (expandedCaseId === caseId) {
      setExpandedCaseId(null)
      return
    }

    setExpandedCaseId(caseId)
    setAssessmentDrafts(current => ({
      ...current,
      [caseId]: current[caseId] || {
        data_completeness_status: item.data_completeness_status,
        screening_status: item.screening_status,
        ownership_verification_status: item.ownership_verification_status,
        review_note: item.review_note || ''
      }
    }))
  }

  function updateAssessmentDraft(caseId, field, value) {
    setAssessmentDrafts(current => ({
      ...current,
      [caseId]: {
        ...current[caseId],
        [field]: value
      }
    }))
  }

  function canApprove(item, draft) {
    const hasSelfHostedWallet = [
      item.originator_wallet_type,
      item.beneficiary_wallet_type
    ].includes('SELF_HOSTED')
    const linkedWalletUnclassified = (
      (item.originator_address_id && item.originator_wallet_type === 'UNKNOWN')
      || (item.beneficiary_address_id && item.beneficiary_wallet_type === 'UNKNOWN')
    )

    return draft.data_completeness_status === 'COMPLETE'
      && draft.screening_status === 'CLEAR'
      && !linkedWalletUnclassified
      && (!hasSelfHostedWallet || draft.ownership_verification_status === 'VERIFIED')
  }

  async function saveAssessment(item) {
    const caseId = item.travel_rule_transfer_id
    const draft = assessmentDrafts[caseId]
    if (!draft) return

    setSaving(true)
    setError('')
    setNotice('')

    const { error: updateError } = await supabase
      .from('travel_rule_transfers')
      .update({
        data_completeness_status: draft.data_completeness_status,
        screening_status: draft.screening_status,
        ownership_verification_status: draft.ownership_verification_status,
        review_note: draft.review_note.trim() || null
      })
      .eq('travel_rule_transfer_id', caseId)

    if (updateError) {
      setError(updateError.message)
      setSaving(false)
      return
    }

    await loadData()
    setNotice('Assessment checks saved. Changes were added to the database event history.')
    setSaving(false)
  }

  async function transitionCase(item, nextStatus) {
    const caseId = item.travel_rule_transfer_id
    const draft = assessmentDrafts[caseId] || {
      review_note: item.review_note || ''
    }

    setSaving(true)
    setError('')
    setNotice('')

    const { error: updateError } = await supabase
      .from('travel_rule_transfers')
      .update({
        workflow_status: nextStatus,
        review_note: draft.review_note?.trim() || item.review_note || null
      })
      .eq('travel_rule_transfer_id', caseId)

    if (updateError) {
      setError(updateError.message)
      setSaving(false)
      return
    }

    await loadData()
    setNotice(`Case status updated to ${STATUS_LABELS[nextStatus] || nextStatus}. A database event was recorded.`)
    setSaving(false)
  }

  const statusOptions = [
    'DRAFT',
    'INFORMATION_REQUIRED',
    'READY_FOR_REVIEW',
    'APPROVED',
    'REJECTED',
    'ON_HOLD',
    'SENT',
    'ACKNOWLEDGED',
    'FAILED',
    'CANCELLED'
  ]

  const summary = useMemo(() => ({
    total: cases.length,
    review: cases.filter(item => ['DRAFT', 'INFORMATION_REQUIRED', 'READY_FOR_REVIEW'].includes(item.workflow_status)).length,
    hold: cases.filter(item => item.workflow_status === 'ON_HOLD').length,
    decided: cases.filter(item => ['APPROVED', 'REJECTED', 'ACKNOWLEDGED'].includes(item.workflow_status)).length
  }), [cases])

  return (
    <main className="travel-rule-page">
      <header className="tr-page-heading">
        <div>
          <div className="tr-eyebrow"><ShieldCheck size={14} /> COMPLIANCE WORKSPACE · PROTOTYPE</div>
          <h2>Travel Rule Review</h2>
          <p>Review transfer information and prepare a compliance case linked to an existing CRYPTEX transaction.</p>
        </div>
        <div className="tr-heading-actions">
          <button className="tr-button tr-button-secondary" onClick={loadData} disabled={loading}>
            <RefreshCw size={16} /> Refresh
          </button>
          <button className="tr-button tr-button-primary" onClick={() => setShowCreate(current => !current)}>
            {showCreate ? <X size={16} /> : <Plus size={16} />}
            {showCreate ? 'Close form' : 'New review case'}
          </button>
        </div>
      </header>

      <div className="tr-prototype-notice">
        <AlertTriangle size={17} />
        <div>
          <strong>Research prototype — no live transfer or regulatory decision</strong>
          <p>Screening and wallet ownership checks are not connected to external providers yet. Cases start as Draft and must not be treated as approved transactions.</p>
        </div>
      </div>

      {error && <div className="tr-feedback tr-feedback-error">{error}</div>}
      {notice && <div className="tr-feedback tr-feedback-success">{notice}</div>}

      <section className="tr-summary-grid">
        <article className="tr-summary-card">
          <span>Total cases</span>
          <strong>{summary.total}</strong>
          <small>All recorded review cases</small>
        </article>
        <article className="tr-summary-card">
          <span>Pending review</span>
          <strong>{summary.review}</strong>
          <small>Draft or awaiting information/review</small>
        </article>
        <article className="tr-summary-card">
          <span>On hold</span>
          <strong>{summary.hold}</strong>
          <small>Requires further assessment</small>
        </article>
        <article className="tr-summary-card">
          <span>Decided</span>
          <strong>{summary.decided}</strong>
          <small>Approved, rejected or acknowledged</small>
        </article>
      </section>

      {showCreate && (
        <section className="tr-panel tr-create-panel">
          <div className="tr-panel-heading">
            <div>
              <h3><Plus size={17} /> Create review case</h3>
              <p>Select a sample deposit or withdrawal already stored in CRYPTEX.</p>
            </div>
          </div>
          <form className="tr-form" onSubmit={createCase}>
            <label className="tr-field tr-field-wide">
              <span>Source transaction</span>
              <select
                required
                value={selectedTransactionId}
                onChange={event => handleTransactionChange(event.target.value)}
              >
                <option value="">Select a deposit or withdrawal</option>
                {transactions.map(item => (
                  <option key={item.transaction_id} value={item.transaction_id}>
                    {item.reference_code} · {item.transaction_type} · {Number(item.amount).toLocaleString('en-US')}
                  </option>
                ))}
              </select>
            </label>

            <div className="tr-field">
              <span>Direction</span>
              <div className="tr-readonly-value">
                {selectedTransaction
                  ? selectedTransaction.transaction_type === 'DEPOSIT' ? 'INBOUND' : 'OUTBOUND'
                  : 'Select a transaction'}
              </div>
            </div>
            <div className="tr-field">
              <span>THB value snapshot</span>
              <div className="tr-readonly-value">
                {selectedTransaction ? formatTHB(selectedTransaction.amount_fiat_value_thb) : '—'}
              </div>
            </div>

            <label className="tr-field">
              <span>Originator address (optional)</span>
              <select
                value={originatorAddressId}
                onChange={event => setOriginatorAddressId(event.target.value)}
              >
                <option value="">Not linked</option>
                {addresses.map(item => (
                  <option key={item.address_id} value={item.address_id}>
                    {shortAddress(item.address)} · {item.wallet_type || 'UNKNOWN'}
                  </option>
                ))}
              </select>
            </label>

            <label className="tr-field">
              <span>Beneficiary address (optional)</span>
              <select
                value={beneficiaryAddressId}
                onChange={event => setBeneficiaryAddressId(event.target.value)}
              >
                <option value="">Not linked</option>
                {addresses.map(item => (
                  <option key={item.address_id} value={item.address_id}>
                    {shortAddress(item.address)} · {item.wallet_type || 'UNKNOWN'}
                  </option>
                ))}
              </select>
            </label>

            <label className="tr-field tr-field-wide">
              <span>Policy profile</span>
              <select
                value={policyProfileCode}
                onChange={event => setPolicyProfileCode(event.target.value)}
                required
              >
                {policyProfiles.map(item => (
                  <option key={item.profile_code} value={item.profile_code}>
                    {item.profile_code} · {item.profile_status} · {item.is_enforced ? 'Enforced' : 'Not enforced'}
                  </option>
                ))}
              </select>
              <small>The CEX profile is a configuration placeholder. No threshold or automatic legal rule is enforced.</small>
            </label>

            <div className="tr-form-summary tr-field-wide">
              <Wallet size={17} />
              <span>
                {selectedOriginAddress?.wallet_type || 'Originator wallet: unknown'} → {selectedBeneficiaryAddress?.wallet_type || 'Beneficiary wallet: unknown'}
              </span>
              {selectedChainTransfer && <small>Matched blockchain transfer record found.</small>}
            </div>

            <div className="tr-form-actions tr-field-wide">
              <button type="button" className="tr-button tr-button-secondary" onClick={() => setShowCreate(false)}>
                Cancel
              </button>
              <button type="submit" className="tr-button tr-button-primary" disabled={saving || !selectedTransaction || !policyProfiles.length}>
                {saving ? 'Creating…' : 'Create draft case'}
              </button>
            </div>
          </form>
        </section>
      )}

      <section className="tr-panel">
        <div className="tr-panel-heading tr-list-heading">
          <div>
            <h3><ClipboardCheck size={17} /> Transfer review queue</h3>
            <p>{loading ? 'Loading cases…' : `${filteredCases.length} of ${cases.length} cases`}</p>
          </div>
          <div className="tr-filters">
            <label className="tr-search">
              <Search size={15} />
              <input value={query} onChange={event => setQuery(event.target.value)} placeholder="Search reference or ID" />
            </label>
            <select value={statusFilter} onChange={event => setStatusFilter(event.target.value)} aria-label="Filter by workflow status">
              <option value="ALL">All statuses</option>
              {statusOptions.map(status => <option key={status} value={status}>{STATUS_LABELS[status]}</option>)}
            </select>
          </div>
        </div>

        {loading ? (
          <div className="tr-empty"><Activity size={22} /> Loading Travel Rule cases…</div>
        ) : filteredCases.length === 0 ? (
          <div className="tr-empty">
            <ClipboardCheck size={25} />
            <strong>No review cases found</strong>
            <span>Create a draft case from an existing deposit or withdrawal to begin testing the workflow.</span>
          </div>
        ) : (
          <div className="tr-table-wrap">
            <table className="tr-table">
              <thead>
                <tr>
                  <th>Transaction</th>
                  <th>Direction</th>
                  <th>THB value</th>
                  <th>Wallet ownership</th>
                  <th>Screening</th>
                  <th>Workflow</th>
                  <th>Created</th>
                  <th>Review</th>
                </tr>
              </thead>
              <tbody>
                {filteredCases.map(item => {
                  const transaction = transactionById.get(item.transaction_id)
                  const caseId = item.travel_rule_transfer_id
                  const draft = assessmentDrafts[caseId] || {
                    data_completeness_status: item.data_completeness_status,
                    screening_status: item.screening_status,
                    ownership_verification_status: item.ownership_verification_status,
                    review_note: item.review_note || ''
                  }
                  return (
                    <Fragment key={caseId}>
                    <tr>
                      <td>
                        <strong>{transaction?.reference_code || shortAddress(item.transaction_id)}</strong>
                        <small>{transaction?.transaction_type || 'TRANSACTION'}</small>
                      </td>
                      <td>
                        <span className="tr-direction">
                          {item.direction === 'INBOUND' ? <ArrowDownLeft size={14} /> : <ArrowUpRight size={14} />}
                          {item.direction}
                        </span>
                      </td>
                      <td>{formatTHB(item.amount_thb_snapshot)}</td>
                      <td>{item.ownership_verification_status.replaceAll('_', ' ')}</td>
                      <td>{item.screening_status.replaceAll('_', ' ')}</td>
                      <td>
                        <span className={`tr-status tr-status-${STATUS_TONES[item.workflow_status] || 'muted'}`}>
                          {STATUS_LABELS[item.workflow_status] || item.workflow_status}
                        </span>
                      </td>
                      <td>{formatDate(item.created_at)}</td>
                      <td>
                        <button className="tr-review-toggle" onClick={() => toggleReview(item)}>
                          {expandedCaseId === caseId ? 'Close' : 'Review'}
                        </button>
                      </td>
                    </tr>
                    {expandedCaseId === caseId && (
                      <tr className="tr-review-row">
                        <td colSpan="8">
                          <div className="tr-review-form">
                            <div className="tr-review-form-heading">
                              <div>
                                <strong>Case assessment</strong>
                                <span>Manual prototype checks — not live sanctions or KYT screening.</span>
                              </div>
                              <span className="tr-case-id">{shortAddress(caseId)}</span>
                            </div>
                            <div className="tr-review-fields">
                              <label className="tr-field">
                                <span>Data completeness</span>
                                <select
                                  value={draft.data_completeness_status}
                                  onChange={event => updateAssessmentDraft(caseId, 'data_completeness_status', event.target.value)}
                                >
                                  <option value="NOT_ASSESSED">Not assessed</option>
                                  <option value="INCOMPLETE">Incomplete</option>
                                  <option value="COMPLETE">Complete</option>
                                </select>
                              </label>
                              <label className="tr-field">
                                <span>Screening result</span>
                                <select
                                  value={draft.screening_status}
                                  onChange={event => updateAssessmentDraft(caseId, 'screening_status', event.target.value)}
                                >
                                  <option value="NOT_RUN">Not run</option>
                                  <option value="CLEAR">Clear (manual test)</option>
                                  <option value="POTENTIAL_MATCH">Potential match</option>
                                  <option value="CONFIRMED_MATCH">Confirmed match</option>
                                  <option value="ERROR">Error</option>
                                </select>
                              </label>
                              <label className="tr-field">
                                <span>Wallet ownership</span>
                                <select
                                  value={draft.ownership_verification_status}
                                  onChange={event => updateAssessmentDraft(caseId, 'ownership_verification_status', event.target.value)}
                                >
                                  <option value="NOT_REQUIRED">Not required</option>
                                  <option value="PENDING">Pending</option>
                                  <option value="VERIFIED">Verified (manual test)</option>
                                  <option value="FAILED">Failed</option>
                                  <option value="MANUAL_REVIEW">Manual review</option>
                                </select>
                              </label>
                              <label className="tr-field tr-review-note-field">
                                <span>Review note</span>
                                <input
                                  value={draft.review_note}
                                  onChange={event => updateAssessmentDraft(caseId, 'review_note', event.target.value)}
                                  placeholder="Record evidence reference or reviewer notes"
                                  maxLength={1000}
                                />
                              </label>
                            </div>
                            {item.workflow_status === 'READY_FOR_REVIEW' && (
                              <p className="tr-approval-hint">
                                {canApprove(item, draft)
                                  ? 'Required prototype checks are complete. A reviewer may record an internal approval.'
                                  : 'Approval is blocked until data is complete, screening is clear, linked wallets are classified, and any self-hosted wallet is verified.'}
                              </p>
                            )}
                            <div className="tr-review-actions">
                              <button className="tr-button tr-button-secondary" onClick={() => saveAssessment(item)} disabled={saving}>
                                <Save size={14} /> Save checks
                              </button>
                              {['DRAFT', 'INFORMATION_REQUIRED'].includes(item.workflow_status) && (
                                <button className="tr-button tr-button-primary" onClick={() => transitionCase(item, 'READY_FOR_REVIEW')} disabled={saving}>
                                  <ClipboardCheck size={14} /> Mark ready for review
                                </button>
                              )}
                              {item.workflow_status === 'READY_FOR_REVIEW' && (
                                <>
                                  <button className="tr-button tr-button-primary" onClick={() => transitionCase(item, 'APPROVED')} disabled={saving || !canApprove(item, draft)}>
                                    <CheckCircle2 size={14} /> Approve prototype case
                                  </button>
                                  <button className="tr-button tr-button-danger" onClick={() => transitionCase(item, 'REJECTED')} disabled={saving}>
                                    <XCircle size={14} /> Reject
                                  </button>
                                </>
                              )}
                              {!['REJECTED', 'ACKNOWLEDGED', 'CANCELLED', 'FAILED', 'ON_HOLD'].includes(item.workflow_status) && (
                                <button className="tr-button tr-button-warning" onClick={() => transitionCase(item, 'ON_HOLD')} disabled={saving}>
                                  <PauseCircle size={14} /> Put on hold
                                </button>
                              )}
                              {item.workflow_status === 'ON_HOLD' && (
                                <button className="tr-button tr-button-secondary" onClick={() => transitionCase(item, 'DRAFT')} disabled={saving}>
                                  Return to draft
                                </button>
                              )}
                            </div>
                          </div>
                        </td>
                      </tr>
                    )}
                    </Fragment>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
      </section>

      <footer className="tr-page-footnote">
        Travel Rule case records are linked to CRYPTEX synthetic/demo transactions. The policy profile is configuration-only; this page does not send messages to another VASP, screen live wallet data, or execute blockchain transfers.
      </footer>
    </main>
  )
}
