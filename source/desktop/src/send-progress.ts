import { summarizeTransferFiles, transferActive, type ProductState, type Transfer } from './product'

export type SendProgressTarget = { peerId: string; alias: string; total: number }

export type TransferProgressRow = SendProgressTarget & {
  id?: string
  active: boolean
  status: string
  bytes: number
  delivered: boolean
  clipboardReady?: boolean
  error?: string
}

export type SendProgress = {
  rows: Map<string, TransferProgressRow>
  previousIds: Set<string>
  previousBatch: number
  revision?: number
  retry: boolean
}

export function beginSendProgress(state: ProductState, targets: SendProgressTarget[], retry = false): SendProgress {
  return {
    rows: new Map(targets.map(target => [target.peerId, {
      ...target, active: true, status: 'waiting', bytes: 0, delivered: false,
    }])),
    previousIds: new Set(state.transfers?.map(task => task.id)),
    previousBatch: state.sendBatchStarted?.revision ?? 0,
    retry,
  }
}

function taskProgress(row: SendProgressTarget, task: Transfer): TransferProgressRow {
  const active = transferActive(task)
  const summary = task.totalBytes === undefined || task.transferredBytes === undefined || !active
    ? summarizeTransferFiles(task.files) : undefined
  const delivered = (summary?.finished ?? 0) > 0
  const skipped = !!summary && summary.count !== task.files.length
  const status = !active && delivered && (task.status !== 'finished' || (task.direction === 'send' && skipped)) ? 'partial'
    : task.status === 'finished' && skipped && !delivered ? 'skipped' : task.status
  return {
    ...row,
    id: task.id,
    active,
    status,
    total: task.totalBytes ?? summary?.total ?? row.total,
    bytes: task.transferredBytes ?? summary?.bytes ?? 0,
    delivered,
    clipboardReady: task.files.some(item => item.status === 'finished' && !!item.file.clipboardKind),
    error: task.error,
  }
}

export function transferProgressStatus(rows: TransferProgressRow[]) {
  const statuses = new Set(rows.map(row => row.status))
  if (rows.every(row => !row.active) && statuses.size === 1) return rows[0]?.status ?? 'failed'
  if (rows.some(row => row.active)) {
    if (statuses.has('receiving')) return 'receiving'
    return statuses.has('sending') ? 'sending' : 'waiting'
  }
  return rows.some(row => row.delivered) ? 'partial' : 'failed'
}

export function updateSendProgress(progress: SendProgress, state: ProductState) {
  const started = state.sendBatchStarted
  if (!progress.retry && !progress.revision && started && started.revision > progress.previousBatch &&
      started.peerIds.length === progress.rows.size && started.peerIds.every(id => progress.rows.has(id))) {
    progress.revision = started.revision
  }

  const ended = state.sendBatchEnded
  for (const task of state.transfers ?? []) {
    const row = progress.rows.get(task.peerId ?? '')
    if (!row?.active || task.direction !== 'send' || progress.previousIds.has(task.id)) continue
    if (row.id && row.id !== task.id) continue
    if (!progress.retry && (!progress.revision || (task.sendBatchRevision !== undefined && task.sendBatchRevision !== progress.revision))) continue
    progress.rows.set(row.peerId, taskProgress(row, task))
  }

  if (!progress.retry && progress.revision && ended?.batch.revision === progress.revision) {
    // Full snapshots can arrive after an automatically removed successful task.
    // The marker's success flag is sufficient evidence for that case. Keep
    // actual per-device results whenever the records were observed.
    for (const [peerId, row] of progress.rows) {
      if (!row.active) continue
      progress.rows.set(peerId, ended.success
        ? { ...row, active: false, status: 'finished', bytes: row.total, delivered: true }
        : { ...row, active: false, status: 'failed' })
    }
  }
}

export function finishUnstartedSend(progress: SendProgress, error?: string) {
  if (progress.revision || [...progress.rows.values()].some(row => row.id)) return
  for (const [peerId, row] of progress.rows) progress.rows.set(peerId, { ...row, active: false, status: 'failed', error })
}

function acceptedReceive(task: Transfer) {
  return task.direction === 'receive' && (task.receiveAccepted === true ||
    task.status === 'receiving' || (task.status === 'finished' && task.files.some(file => file.status === 'finished')))
}

export function updateReceiveProgress(rows: TransferProgressRow[], previous: ProductState, current: ProductState) {
  if (previous.transfers === current.transfers) return rows
  const before = new Map(previous.transfers?.map(task => [task.id, task]))
  const next = new Map(current.transfers?.map(task => [task.id, task]))
  const shown = new Set(rows.map(row => row.id))
  let changed = false
  const updated = rows.map(row => {
    if (!row.active || !row.id) return row
    const task = next.get(row.id)
    if (task && before.get(row.id) === task) return row
    changed = true
    return task ? taskProgress(row, task) : { ...row, active: false, status: 'cancelled' }
  })
  for (const task of next.values()) {
    const prior = before.get(task.id)
    if (!shown.has(task.id) && acceptedReceive(task) && (!prior || !acceptedReceive(prior))) {
      updated.push(taskProgress({ peerId: task.peerId ?? task.id, alias: task.peerAlias, total: 0 }, task))
      changed = true
    }
  }
  return changed ? updated : rows
}
