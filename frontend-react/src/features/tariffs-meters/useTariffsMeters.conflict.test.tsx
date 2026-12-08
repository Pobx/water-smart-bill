import { afterEach, describe, expect, it, vi } from 'vitest'
import { act, renderHook, waitFor } from '@testing-library/react'
import { useTariffsMeters } from './useTariffsMeters'
import { useMasterData } from '@/features/master-data/useMasterData'
import { useDebtManagement } from '@/features/debt-management/useDebtManagement'
import { useIncidents } from '@/features/incidents/useIncidents'

describe('Optimistic locking (version) & 409 conflict handling across tariffs, master-data, debt, incidents', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('useTariffsMeters sends version on PUT rate-configs and reloads on 409 Conflict', async () => {
    let getCalls = 0
    let sentVersion: number | undefined
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
      const url = String(input)
      const method = (init?.method ?? 'GET').toUpperCase()
      if (url.includes('/tabwater/rate-configs') && method === 'GET') {
        getCalls++
        return new Response(
          JSON.stringify({
            id: 1,
            reserve_fee: 10,
            vat: 7,
            version: getCalls === 1 ? 1 : 2,
            tiers: [{ tier_order: 1, min_units: 1, max_units: null, rate_per_unit: 5 }],
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      if (url.includes('/tabwater/rate-configs/1') && method === 'PUT') {
        const body = JSON.parse(String(init?.body)) as { version?: number }
        sentVersion = body.version
        return new Response(
          JSON.stringify({
            title: 'Conflict',
            status: 409,
            detail: 'record was modified by another screen',
          }),
          { status: 409, headers: { 'Content-Type': 'application/problem+json' } },
        )
      }
      return new Response(JSON.stringify({ items: [] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const { result } = renderHook(() => useTariffsMeters([], 'jwt-admin'))
    await waitFor(() => expect(getCalls).toBe(1))

    await act(async () => {
      await result.current.handleSaveRateConfig({
        reserve_fee: 15,
        vat: 7,
        tiers: [{ tier_order: 1, min_units: 1, max_units: null, rate_per_unit: 6 }],
      })
    })

    expect(sentVersion).toBe(1)
    expect(result.current.rateConfigError).toContain('หน้าจออื่น')
    await waitFor(() => expect(getCalls).toBe(2))
  })

  it('useMasterData sends version on POST /organizations and reloads on 409 Conflict', async () => {
    let getOrgCalls = 0
    let sentVersion: number | undefined
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
      const url = String(input)
      const method = (init?.method ?? 'GET').toUpperCase()
      if (url.includes('/api/v1/organizations') && method === 'GET') {
        getOrgCalls++
        return new Response(
          JSON.stringify({
            org_code: 'HSG1',
            org_name: getOrgCalls === 1 ? 'อบต.เดิม' : 'อบต.ใหม่จาก Tab 1',
            tambon_name: 'ห้องแซง',
            district_name: 'เลิงนกทา',
            province_name: 'ยโสธร',
            org_zipcode: '35120',
            org_phone: '045-777-111',
            org_dept_name: 'กองการประปา',
            vat: 7,
            version: getOrgCalls === 1 ? 1 : 2,
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      if (url.includes('/api/v1/organizations') && method === 'POST') {
        const body = JSON.parse(String(init?.body)) as { version?: number }
        sentVersion = body.version
        return new Response(
          JSON.stringify({ title: 'Conflict', status: 409, detail: 'stale version' }),
          { status: 409, headers: { 'Content-Type': 'application/problem+json' } },
        )
      }
      return new Response(JSON.stringify({ items: [] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const { result } = renderHook(() => useMasterData('jwt-admin'))
    await waitFor(() => expect(getOrgCalls).toBe(1))

    await act(async () => {
      await result.current.handleSaveOrganization()
    })

    expect(sentVersion).toBe(1)
    expect(result.current.masterError).toContain('หน้าจออื่น')
    await waitFor(() => expect(getOrgCalls).toBe(2))
  })

  it('useDebtManagement sends Idempotency-Key on createNotice and version on cut/restore', async () => {
    let capturedIdemKey: string | null = null
    let capturedCutVersion: number | undefined
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
      const url = String(input)
      const method = (init?.method ?? 'GET').toUpperCase()
      if (url.endsWith('/api/v1/debt-notices') && method === 'POST') {
        capturedIdemKey = new Headers(init?.headers).get('Idempotency-Key')
        return new Response(
          JSON.stringify({
            id: 'dn-1',
            org_id: 1,
            user_id: 1,
            invoice_ids: [1],
            total_overdue_amount: 100,
            status: 'sent',
            created_at: '2026-12-08T00:00:00Z',
            version: 1,
          }),
          { status: 201, headers: { 'Content-Type': 'application/json' } },
        )
      }
      if (url.includes('/cut') && method === 'PATCH') {
        capturedCutVersion = (JSON.parse(String(init?.body)) as { version?: number }).version
        return new Response(
          JSON.stringify({
            id: 'dn-1',
            org_id: 1,
            user_id: 1,
            invoice_ids: [1],
            total_overdue_amount: 100,
            status: 'cut',
            created_at: '2026-12-08T00:00:00Z',
            version: 2,
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      return new Response(JSON.stringify({ items: [] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const { result } = renderHook(() => useDebtManagement({ token: 'jwt-admin' }))
    await act(async () => {
      await result.current.createNotice({ user_id: 1, invoice_ids: [1] })
    })
    expect(capturedIdemKey).toBeTruthy()

    await act(async () => {
      await result.current.cut('dn-1', 150)
    })
    expect(capturedCutVersion).toBe(1)
  })

  it('useIncidents sends version on assign and reloads on 409 Conflict', async () => {
    let listCalls = 0
    let capturedVersion: number | undefined
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
      const url = String(input)
      const method = (init?.method ?? 'GET').toUpperCase()
      if (url.includes('/api/v1/incidents') && method === 'GET') {
        listCalls++
        return new Response(
          JSON.stringify({
            items: [
              {
                id: 'inc-1',
                org_id: 1,
                reporter_user_id: 1,
                incident_type: 'broken_pipe',
                status: 'open',
                created_at: '2026-12-08T00:00:00Z',
                version: 1,
              },
            ],
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      if (url.includes('/assign') && method === 'PATCH') {
        capturedVersion = (JSON.parse(String(init?.body)) as { version?: number }).version
        return new Response(
          JSON.stringify({ title: 'Conflict', status: 409, detail: 'stale incident version' }),
          { status: 409, headers: { 'Content-Type': 'application/problem+json' } },
        )
      }
      return new Response(JSON.stringify({ items: [] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const { result } = renderHook(() => useIncidents({ token: 'jwt-admin' }))
    await waitFor(() => expect(listCalls).toBe(1))

    await expect(
      act(async () => {
        await result.current.assign('inc-1', 2)
      }),
    ).rejects.toThrow()

    expect(capturedVersion).toBe(1)
    await waitFor(() => expect(listCalls).toBe(2))
  })
})
