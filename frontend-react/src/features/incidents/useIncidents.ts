import { useCallback, useEffect, useRef, useState } from 'react'
import { isConflictError } from '@/shared/api/httpClient'
import { broadcastDomainChange, useCrossTabSync } from '@/shared/sync/crossTabSync'
import {
  assignIncident,
  fetchIncidentDetail,
  fetchIncidents,
  resolveIncident,
  type Incident,
  type IncidentFilter,
  type IncidentStatusFilter,
} from './incidentsApi'

export interface UseIncidentsOptions {
  token?: string
  initialStatusFilter?: IncidentStatusFilter
}

export function useIncidents(options: UseIncidentsOptions = {}) {
  const { token, initialStatusFilter = 'all' } = options
  const [incidents, setIncidents] = useState<Incident[]>([])
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [statusFilter, setStatusFilter] = useState<IncidentStatusFilter>(initialStatusFilter)
  const loadSeqRef = useRef(0)

  const reload = useCallback(
    async (filterOverride?: IncidentFilter): Promise<Incident[]> => {
      const seq = ++loadSeqRef.current
      setLoading(true)
      setError(null)
      try {
        const effectiveFilter: IncidentFilter = filterOverride ?? {
          status: statusFilter !== 'all' ? statusFilter : undefined,
        }
        const items = await fetchIncidents(effectiveFilter, token)
        if (seq !== loadSeqRef.current) return items
        setIncidents(items)
        return items
      } catch (err) {
        if (seq !== loadSeqRef.current) return []
        const msg = err instanceof Error ? err.message : 'ไม่สามารถโหลดรายการแจ้งเหตุได้'
        setError(msg)
        return []
      } finally {
        if (seq === loadSeqRef.current) {
          setLoading(false)
        }
      }
    },
    [statusFilter, token]
  )

  useEffect(() => {
    void reload()
  }, [reload])

  useCrossTabSync(['incidents'], () => {
    void reload()
  }, Boolean(token))

  const getDetail = useCallback(
    async (id: string): Promise<Incident> => {
      return fetchIncidentDetail(id, token)
    },
    [token]
  )

  const assign = useCallback(
    async (id: string, staffId: number): Promise<Incident> => {
      setError(null)
      const existing = incidents.find((inc) => inc.id === id)
      try {
        const updated = await assignIncident(id, staffId, token, existing?.version)
        setIncidents((prev) => prev.map((inc) => (inc.id === updated.id ? updated : inc)))
        broadcastDomainChange('incidents')
        return updated
      } catch (err) {
        if (isConflictError(err)) {
          const msg = 'สถานะงานแจ้งเหตุมีการเปลี่ยนแปลงจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'
          setError(msg)
          void reload()
          throw new Error(msg)
        }
        throw err
      }
    },
    [token, incidents, reload]
  )

  const resolve = useCallback(
    async (id: string, resolutionNote: string): Promise<Incident> => {
      setError(null)
      const existing = incidents.find((inc) => inc.id === id)
      try {
        const updated = await resolveIncident(id, resolutionNote, token, existing?.version)
        setIncidents((prev) => prev.map((inc) => (inc.id === updated.id ? updated : inc)))
        broadcastDomainChange('incidents')
        return updated
      } catch (err) {
        if (isConflictError(err)) {
          const msg = 'สถานะงานแจ้งเหตุมีการเปลี่ยนแปลงจากหน้าจออื่น ระบบได้อัปเดตข้อมูลล่าสุดแล้ว'
          setError(msg)
          void reload()
          throw new Error(msg)
        }
        throw err
      }
    },
    [token, incidents, reload]
  )

  return {
    incidents,
    loading,
    error,
    statusFilter,
    setStatusFilter,
    reload,
    getDetail,
    assign,
    resolve,
  }
}
