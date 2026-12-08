import { broadcastDomainChange } from '@/shared/sync/crossTabSync'

export interface OfflineReadingRecord {
  client_reading_id: string
  inv_no: string
  meter_id: number
  meternumber: string
  homeowner_name: string
  house_no: string
  period_id: number
  period_name: string
  last_meter: number
  current_meter: number
  water_used: number
  paid: number
  reserve_meter: number
  vat: number
  totalpaid: number
  reading_photo_url: string
  ocr_text: string
  ocr_confidence: number
  recorded_at: string
  sync_status: 'pending' | 'synced'
}

export type NewOfflineReadingInput = Omit<
  OfflineReadingRecord,
  'client_reading_id' | 'recorded_at' | 'sync_status'
>

const OFFLINE_QUEUE_KEY = 'water_smart_bill_offline_readings_v1'
const OFFLINE_LOCK_NAME = 'wsb_offline_queue_lock'

function generateClientReadingId(): string {
  try {
    if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
      return `offline-${crypto.randomUUID()}`
    }
  } catch {
    // fallback below
  }
  return `offline-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`
}

async function withOfflineQueueLock<T>(fn: () => T | Promise<T>): Promise<T> {
  const nav = typeof navigator !== 'undefined' ? (navigator as Navigator & { locks?: { request: <R>(name: string, cb: () => R | Promise<R>) => Promise<R> } }) : undefined
  if (nav?.locks && typeof nav.locks.request === 'function') {
    return nav.locks.request(OFFLINE_LOCK_NAME, fn)
  }
  return await fn()
}

export function getOfflineQueue(): OfflineReadingRecord[] {
  try {
    const raw = localStorage.getItem(OFFLINE_QUEUE_KEY)
    if (!raw) return []
    return JSON.parse(raw) as OfflineReadingRecord[]
  } catch {
    return []
  }
}

function saveOfflineQueue(items: OfflineReadingRecord[]): void {
  localStorage.setItem(OFFLINE_QUEUE_KEY, JSON.stringify(items))
  broadcastDomainChange('offline_queue')
}

export function enqueueOfflineReading(input: NewOfflineReadingInput): OfflineReadingRecord {
  const current = getOfflineQueue()
  const existingIdx = current.findIndex(
    (item) =>
      item.sync_status === 'pending' &&
      item.meter_id === input.meter_id &&
      item.period_id === input.period_id,
  )

  const record: OfflineReadingRecord = {
    ...input,
    client_reading_id:
      existingIdx >= 0 ? current[existingIdx].client_reading_id : generateClientReadingId(),
    recorded_at: new Date().toISOString(),
    sync_status: 'pending',
  }

  if (existingIdx >= 0) {
    const next = [...current]
    next[existingIdx] = record
    saveOfflineQueue(next)
  } else {
    saveOfflineQueue([record, ...current])
  }
  return record
}

export async function enqueueOfflineReadingLocked(
  input: NewOfflineReadingInput,
): Promise<OfflineReadingRecord> {
  return withOfflineQueueLock(() => enqueueOfflineReading(input))
}

export function markReadingsSynced(clientReadingIds: string[]): void {
  const idSet = new Set(clientReadingIds)
  const updated = getOfflineQueue().map((item) =>
    idSet.has(item.client_reading_id) ? { ...item, sync_status: 'synced' as const } : item,
  )
  saveOfflineQueue(updated)
}

export async function markReadingsSyncedLocked(clientReadingIds: string[]): Promise<void> {
  await withOfflineQueueLock(() => {
    markReadingsSynced(clientReadingIds)
  })
}

export function clearOfflineQueue(): void {
  localStorage.removeItem(OFFLINE_QUEUE_KEY)
}
