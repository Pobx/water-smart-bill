import { afterEach, describe, expect, it, vi } from 'vitest'
import { act, renderHook, waitFor } from '@testing-library/react'
import { useFinanceCashier } from './useFinanceCashier'
import type { WaterInvoiceItem } from '@/shared/types/waterSmartBill'
import { CROSS_TAB_STORAGE_KEY } from '@/shared/sync/crossTabSync'

const SAMPLE_INVOICE: WaterInvoiceItem = {
  id: 10,
  inv_no: 'INV-2569-0010',
  period_name: '11/2569',
  meter_id: 1,
  meternumber: 'HSG-0001',
  homeowner_name: 'นายสมหมาย ใจดี',
  house_no: '101/1',
  zone_name: 'หมู่ที่ 1',
  lastmeter: 100,
  currentmeter: 110,
  water_used: 10,
  paid: 50,
  reserve_meter: 10,
  vat: 4.2,
  totalpaid: 64.2,
  reading_photo_url: '',
  ocr_text: '00110',
  ocr_confidence: 98,
  status: 'invoice',
  recorded_at: '2026-11-20 10:00',
  version: 1,
}

const INITIAL_INVOICES = [SAMPLE_INVOICE]

describe('useFinanceCashier multi-tab 409 conflict & cross-tab sync', () => {
  afterEach(() => {
    vi.restoreAllMocks()
    localStorage.removeItem(CROSS_TAB_STORAGE_KEY)
  })

  it('does NOT swallow 409 Conflict into a fake receipt when authenticated; alerts and reloads', async () => {
    let listCalls = 0
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input) => {
      const url = String(input)
      if (url.includes('/pay')) {
        return new Response(
          JSON.stringify({
            type: 'about:blank',
            title: 'Conflict',
            status: 409,
            detail: 'invoice 10 is already paid or not payable',
          }),
          { status: 409, headers: { 'Content-Type': 'application/problem+json' } },
        )
      }
      if (url.includes('/tabwater/invoices')) {
        listCalls++
        return new Response(
          JSON.stringify({ items: [{ ...SAMPLE_INVOICE, status: listCalls > 1 ? 'paid' : 'invoice' }] }),
          { status: 200, headers: { 'Content-Type': 'application/json' } },
        )
      }
      return new Response(JSON.stringify({}), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    const { result } = renderHook(() =>
      useFinanceCashier({ token: 'jwt-valid', initialInvoices: INITIAL_INVOICES }),
    )

    await waitFor(() => expect(listCalls).toBeGreaterThanOrEqual(1))

    act(() => {
      result.current.handleOpenPayment(SAMPLE_INVOICE)
    })

    await act(async () => {
      await result.current.handleConfirmPayment()
    })

    expect(result.current.receiptModalInvoice).toBeNull()
    expect(result.current.selectedInvoiceForPayment).toBeNull()
    expect(result.current.message?.type).toBe('error')
    expect(result.current.message?.text).toContain('ถูกชำระเงินแล้ว')
    expect(listCalls).toBeGreaterThanOrEqual(2)
  })

  it('reloads invoices when another tab broadcasts an invoices change', async () => {
    let listCalls = 0
    vi.spyOn(globalThis, 'fetch').mockImplementation(async (input) => {
      const url = String(input)
      if (url.includes('/tabwater/invoices')) {
        listCalls++
        return new Response(JSON.stringify({ items: [SAMPLE_INVOICE] }), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        })
      }
      return new Response(JSON.stringify({}), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
    })

    renderHook(() => useFinanceCashier({ token: 'jwt-valid', initialInvoices: INITIAL_INVOICES }))
    await waitFor(() => expect(listCalls).toBe(1))

    act(() => {
      window.dispatchEvent(
        new StorageEvent('storage', {
          key: CROSS_TAB_STORAGE_KEY,
          newValue: JSON.stringify({
            domain: 'invoices',
            sourceTabId: 'remote-tab',
            ts: Date.now(),
          }),
        }),
      )
    })

    await waitFor(() => expect(listCalls).toBe(2))
  })
})
