import { afterEach, describe, expect, it, vi } from 'vitest'
import { renderHook } from '@testing-library/react'
import {
  CROSS_TAB_STORAGE_KEY,
  TAB_ID,
  broadcastDomainChange,
  useCrossTabSync,
} from './crossTabSync'

describe('crossTabSync', () => {
  afterEach(() => {
    vi.restoreAllMocks()
    localStorage.removeItem(CROSS_TAB_STORAGE_KEY)
  })

  it('invokes callback when another tab broadcasts a matching domain via storage event', () => {
    const onSync = vi.fn()
    renderHook(() => useCrossTabSync(['invoices', 'readings'], onSync, true))

    const payload = JSON.stringify({
      domain: 'invoices',
      sourceTabId: 'other-tab-id',
      ts: Date.now(),
    })
    window.dispatchEvent(
      new StorageEvent('storage', {
        key: CROSS_TAB_STORAGE_KEY,
        newValue: payload,
      }),
    )

    expect(onSync).toHaveBeenCalledTimes(1)
  })

  it('ignores events originating from the same tab', () => {
    const onSync = vi.fn()
    renderHook(() => useCrossTabSync(['invoices'], onSync, true))

    const payload = JSON.stringify({
      domain: 'invoices',
      sourceTabId: TAB_ID,
      ts: Date.now(),
    })
    window.dispatchEvent(
      new StorageEvent('storage', {
        key: CROSS_TAB_STORAGE_KEY,
        newValue: payload,
      }),
    )

    expect(onSync).not.toHaveBeenCalled()
  })

  it('writes domain event to localStorage when broadcasting', () => {
    broadcastDomainChange('rate_config')
    const raw = localStorage.getItem(CROSS_TAB_STORAGE_KEY)
    expect(raw).toBeTruthy()
    const parsed = JSON.parse(raw!) as { domain: string; sourceTabId: string }
    expect(parsed.domain).toBe('rate_config')
    expect(parsed.sourceTabId).toBe(TAB_ID)
  })
})
