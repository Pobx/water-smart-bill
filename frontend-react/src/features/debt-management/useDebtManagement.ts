import { useCallback, useEffect, useState } from 'react'
import { isConflictError } from '@/shared/api/httpClient'
import { broadcastDomainChange, useCrossTabSync } from '@/shared/sync/crossTabSync'
import {
  createDebtNotice,
  cutMeter,
  fetchDebtNotices,
  fetchUserOutstanding,
  restoreMeter,
  type CreateDebtNoticePayload,
  type DebtNotice,
  type DebtNoticeFilter,
  type OutstandingBalanceResponse,
} from './debtManagementApi'

function generateIdempotencyKey(prefix: string): string {
  try {
    if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
      return `${prefix}-${crypto.randomUUID()}`
    }
  } catch {
    // fallback
  }
  return `${prefix}-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`
}

export interface UseDebtManagementOptions {
  token?: string
  initialStatusFilter?: string
}

export function useDebtManagement(options: UseDebtManagementOptions = {}) {
  const { token, initialStatusFilter = '' } = options
  const [notices, setNotices] = useState<DebtNotice[]>([])
  const [loading, setLoading] = useState<boolean>(false)
  const [error, setError] = useState<string | null>(null)
  const [statusFilter, setStatusFilter] = useState<string>(initialStatusFilter)

  const reload = useCallback(
    async (filterOverride?: DebtNoticeFilter): Promise<DebtNotice[]> => {
      setLoading(true)
      setError(null)
      try {
        const effectiveFilter: DebtNoticeFilter = filterOverride ?? {
          status: statusFilter || undefined,
        }
        const items = await fetchDebtNotices(effectiveFilter, token)
        setNotices(items)
        return items
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'ไม่สามารถโหลดรายการใบแจ้งเตือนหนี้ได้'
        setError(msg)
        return []
      } finally {
        setLoading(false)
      }
    },
    [statusFilter, token]
  )

  useEffect(() => {
    void reload()
  }, [reload])

  useCrossTabSync(['debt_notices', 'invoices'], () => {
    void reload()
  }, Boolean(token))

  const getOutstanding = useCallback(
    async (userId: number): Promise<OutstandingBalanceResponse> => {
      return fetchUserOutstanding(userId, token)
    },
    [token]
  )

  const createNotice = useCallback(
    async (payload: CreateDebtNoticePayload, idempotencyKey?: string): Promise<DebtNotice> => {
      setError(null)
      try {
        const key = idempotencyKey ?? generateIdempotencyKey('dn')
        const created = await createDebtNotice(payload, token, key)
        setNotices((prev) => [created, ...prev.filter((n) => n.id !== created.id)])
        broadcastDomainChange('debt_notices')
        return created
      } catch (err) {
        if (isConflictError(err)) {
          const msg = 'รายการนี้ถูกดำเนินการแล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'
          setError(msg)
          void reload()
          throw new Error(msg)
        }
        throw err
      }
    },
    [token, reload]
  )

  const cut = useCallback(
    async (id: string, meterReading: number): Promise<DebtNotice> => {
      setError(null)
      const existing = notices.find((n) => n.id === id)
      try {
        const updated = await cutMeter(id, meterReading, token, existing?.version)
        setNotices((prev) => prev.map((n) => (n.id === updated.id ? updated : n)))
        broadcastDomainChange('debt_notices')
        broadcastDomainChange('invoices')
        return updated
      } catch (err) {
        if (isConflictError(err)) {
          const msg = 'รายการนี้ถูกดำเนินการแล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'
          setError(msg)
          void reload()
          throw new Error(msg)
        }
        throw err
      }
    },
    [token, notices, reload]
  )

  const restore = useCallback(
    async (id: string): Promise<DebtNotice> => {
      setError(null)
      const existing = notices.find((n) => n.id === id)
      try {
        const updated = await restoreMeter(id, token, existing?.version)
        setNotices((prev) => prev.map((n) => (n.id === updated.id ? updated : n)))
        broadcastDomainChange('debt_notices')
        broadcastDomainChange('invoices')
        return updated
      } catch (err) {
        if (isConflictError(err)) {
          const msg = 'รายการนี้ถูกดำเนินการแล้วจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'
          setError(msg)
          void reload()
          throw new Error(msg)
        }
        throw err
      }
    },
    [token, notices, reload]
  )

  return {
    notices,
    loading,
    error,
    statusFilter,
    setStatusFilter,
    reload,
    getOutstanding,
    createNotice,
    cut,
    restore,
  }
}
