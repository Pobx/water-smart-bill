import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { act, renderHook, waitFor } from '@testing-library/react'
import { useFieldReader } from './useFieldReader'
import { clearOfflineQueue, enqueueOfflineReading, getOfflineQueue } from '@/features/offline/offlineStore'
import type { InvoiceItem, OrganizationInfo, WaterMeterItem } from '@/shared/types/waterSmartBill'

const ORG: OrganizationInfo = {
  org_code: 'HSG1',
  org_name: 'อบต.ห้องแซง',
  tambon_name: 'ห้องแซง',
  district_name: 'เลิงนกทา',
  province_name: 'ยโสธร',
  zipcode: '35120',
  phone: '045-777-111',
  dept_name: 'กองการประปา',
  vat: 7,
}

const METER: WaterMeterItem = {
  meter_id: 1,
  meternumber: 'HSG-0001',
  factory_no: 'SN-1',
  user_id: 1,
  homeowner_name: 'นายสมหมาย ใจดี',
  house_no: '101/1',
  zone_id: 1,
  zone_name: 'หมู่ที่ 1',
  last_meter_recording: 120,
  status: 'active',
}

describe('useFieldReader real API wiring, 409 conflict & offline sync', () => {
  beforeEach(() => {
    clearOfflineQueue()
  })

  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('calls POST /api/v1/tabwater/readings when online with token and surfaces 409 Conflict', async () => {
    let postCalled = false
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
      const url = String(input)
      const method = (init?.method ?? 'GET').toUpperCase()
      if (url.includes('/tabwater/periods')) {
        return new Response(
          JSON.stringify({ items: [{ id: 5, org_id: 1, period_name: '11/2569', start_date: '2026-11-01', end_date: '2026-11-30', status: 'active' }] }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      if (url.includes('/tabwater/readings') && method === 'POST') {
        postCalled = true
        return new Response(
          JSON.stringify({
            type: 'about:blank',
            title: 'Conflict',
            status: 409,
            detail: 'conflict: meter reading already recorded for this period',
          }),
          { status: 409, headers: { 'Content-Type': 'application/problem+json' } },
        )
      }
      return new Response(JSON.stringify({ items: [] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const setMeters = vi.fn()
    const setInvoices = vi.fn()
    const { result } = renderHook(() =>
      useFieldReader({
        orgInfo: ORG,
        meters: [METER],
        setMeters,
        tiers: [{ tier_order: 1, min_units: 1, max_units: null, rate_per_unit: 5 }],
        reserveFee: 10,
        periods: ['11/2569'],
        invoices: [] as InvoiceItem[],
        setInvoices,
        token: 'jwt-valid',
      }),
    )

    act(() => {
      result.current.setIsOfflineMode(false)
    })

    await act(async () => {
      await result.current.handleRecordReadingAndOpenBluetooth({
        preventDefault: () => {},
      } as unknown as React.FormEvent)
    })

    expect(postCalled).toBe(true)
    expect(result.current.readingError).toContain('มิเตอร์นี้ถูกบันทึกในรอบบิลนี้แล้ว')
    expect(setInvoices).not.toHaveBeenCalled()
  })

  it('calls POST /api/v1/tabwater/readings/sync when syncing offline queue with token', async () => {
    const queued = enqueueOfflineReading({
      inv_no: 'INV-OFF-99',
      meter_id: 1,
      meternumber: 'HSG-0001',
      homeowner_name: 'นายสมหมาย ใจดี',
      house_no: '101/1',
      period_id: 1,
      period_name: '11/2569',
      last_meter: 120,
      current_meter: 135,
      water_used: 15,
      paid: 85,
      reserve_meter: 10,
      vat: 6.65,
      totalpaid: 101.65,
      reading_photo_url: '',
      ocr_text: '00135',
      ocr_confidence: 97,
    })

    let syncCalled = false
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input, init) => {
      const url = String(input)
      const method = (init?.method ?? 'GET').toUpperCase()
      if (url.includes('/tabwater/readings/sync') && method === 'POST') {
        syncCalled = true
        return new Response(
          JSON.stringify({
            total_received: 1,
            synced_count: 1,
            invoices: [{ id: 99, client_reading_id: queued.client_reading_id, inv_no: 'INV-OFF-99', status: 'invoice' }],
            failed_items: [],
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      return new Response(JSON.stringify({ items: [] }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const { result } = renderHook(() =>
      useFieldReader({
        orgInfo: ORG,
        meters: [METER],
        setMeters: vi.fn(),
        tiers: [{ tier_order: 1, min_units: 1, max_units: null, rate_per_unit: 5 }],
        reserveFee: 10,
        periods: ['11/2569'],
        invoices: [] as InvoiceItem[],
        setInvoices: vi.fn(),
        token: 'jwt-valid',
      }),
    )

    await act(async () => {
      await result.current.handleSyncOfflineQueue()
    })

    await waitFor(() => expect(syncCalled).toBe(true))
    expect(getOfflineQueue()[0].sync_status).toBe('synced')
  })
})
