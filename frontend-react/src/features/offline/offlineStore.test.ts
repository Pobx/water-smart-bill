import { beforeEach, describe, expect, it, vi } from 'vitest'
import {
  clearOfflineQueue,
  enqueueOfflineReading,
  enqueueOfflineReadingLocked,
  getOfflineQueue,
  markReadingsSynced,
} from './offlineStore'

describe('Offline-first meter reading queue', () => {
  beforeEach(() => {
    clearOfflineQueue()
  })

  it('enqueues offline reading with idempotency client_reading_id and marks synced', () => {
    const item = enqueueOfflineReading({
      inv_no: 'INV-OFFLINE-001',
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
      reading_photo_url: 'data:image/png;base64,iVBORw0KGgo=',
      ocr_text: '00135',
      ocr_confidence: 96.4,
    })

    expect(item.client_reading_id).toMatch(/^offline-/)
    expect(item.sync_status).toBe('pending')

    const queue = getOfflineQueue()
    expect(queue).toHaveLength(1)
    expect(queue[0].totalpaid).toBe(101.65)

    markReadingsSynced([item.client_reading_id])
    const updated = getOfflineQueue()
    expect(updated[0].sync_status).toBe('synced')
  })

  it('upserts pending queue item for the same (meter_id, period_id) and uses navigator.locks when available', async () => {
    const lockSpy = vi.fn(async (_name: string, cb: () => unknown) => cb())
    const originalLocks = (navigator as Navigator & { locks?: unknown }).locks
    Object.defineProperty(navigator, 'locks', {
      configurable: true,
      value: { request: lockSpy },
    })
    try {
      const first = await enqueueOfflineReadingLocked({
        inv_no: 'INV-OFF-1',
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
        ocr_confidence: 96.4,
      })

      const second = await enqueueOfflineReadingLocked({
        inv_no: 'INV-OFF-1',
        meter_id: 1,
        meternumber: 'HSG-0001',
        homeowner_name: 'นายสมหมาย ใจดี',
        house_no: '101/1',
        period_id: 1,
        period_name: '11/2569',
        last_meter: 120,
        current_meter: 140,
        water_used: 20,
        paid: 120,
        reserve_meter: 10,
        vat: 9.1,
        totalpaid: 139.1,
        reading_photo_url: '',
        ocr_text: '00140',
        ocr_confidence: 98.0,
      })

      expect(lockSpy).toHaveBeenCalledTimes(2)
      expect(second.client_reading_id).toBe(first.client_reading_id)
      const queue = getOfflineQueue()
      expect(queue).toHaveLength(1)
      expect(queue[0].current_meter).toBe(140)
    } finally {
      Object.defineProperty(navigator, 'locks', {
        configurable: true,
        value: originalLocks,
      })
    }
  })
})
