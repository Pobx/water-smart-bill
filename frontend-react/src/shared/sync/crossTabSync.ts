import { useEffect, useRef } from 'react'

export type SyncDomain =
  | 'invoices'
  | 'readings'
  | 'rate_config'
  | 'master_data'
  | 'debt_notices'
  | 'incidents'
  | 'offline_queue'

export interface CrossTabSyncMessage {
  domain: SyncDomain
  sourceTabId: string
  ts: number
}

export const CROSS_TAB_CHANNEL_NAME = 'wsb_cross_tab_v1'
export const CROSS_TAB_STORAGE_KEY = 'wsb_cross_tab_event_v1'

function generateTabId(): string {
  try {
    if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
      return crypto.randomUUID()
    }
  } catch {
    // fallback below
  }
  return `tab-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`
}

export const TAB_ID = generateTabId()

let sharedChannel: BroadcastChannel | null = null

function getChannel(): BroadcastChannel | null {
  if (typeof BroadcastChannel === 'undefined') return null
  if (!sharedChannel) {
    try {
      sharedChannel = new BroadcastChannel(CROSS_TAB_CHANNEL_NAME)
    } catch {
      return null
    }
  }
  return sharedChannel
}

export function broadcastDomainChange(domain: SyncDomain): void {
  const payload: CrossTabSyncMessage = {
    domain,
    sourceTabId: TAB_ID,
    ts: Date.now(),
  }

  const ch = getChannel()
  if (ch) {
    try {
      ch.postMessage(payload)
    } catch {
      // ignore closed channel errors
    }
  }

  try {
    if (typeof localStorage !== 'undefined') {
      localStorage.setItem(CROSS_TAB_STORAGE_KEY, JSON.stringify(payload))
    }
  } catch {
    // ignore storage quota/privacy mode errors
  }
}

export function useCrossTabSync(
  domains: SyncDomain[],
  onSync: () => void,
  enabled = true,
  visibilityCooldownMs = 2000,
): void {
  const onSyncRef = useRef(onSync)
  onSyncRef.current = onSync

  const domainsKey = domains.join(',')
  const lastSyncTsRef = useRef<number>(0)

  useEffect(() => {
    if (!enabled || typeof window === 'undefined') return
    const domainSet = new Set(domainsKey.split(',').filter(Boolean))

    const triggerSync = (force = false) => {
      const now = Date.now()
      if (!force && now - lastSyncTsRef.current < visibilityCooldownMs) {
        return
      }
      lastSyncTsRef.current = now
      onSyncRef.current()
    }

    const handlePayload = (msg: CrossTabSyncMessage | null | undefined) => {
      if (!msg || msg.sourceTabId === TAB_ID) return
      if (!domainSet.has(msg.domain)) return
      triggerSync(true)
    }

    let channel: BroadcastChannel | null = null
    if (typeof BroadcastChannel !== 'undefined') {
      try {
        channel = new BroadcastChannel(CROSS_TAB_CHANNEL_NAME)
        channel.onmessage = (event: MessageEvent<CrossTabSyncMessage>) => {
          handlePayload(event.data)
        }
      } catch {
        channel = null
      }
    }

    const handleStorage = (event: StorageEvent) => {
      if (event.key !== CROSS_TAB_STORAGE_KEY || !event.newValue) return
      try {
        const parsed = JSON.parse(event.newValue) as CrossTabSyncMessage
        handlePayload(parsed)
      } catch {
        // ignore malformed JSON
      }
    }

    const handleVisibility = () => {
      if (document.visibilityState === 'visible') {
        triggerSync(false)
      }
    }

    window.addEventListener('storage', handleStorage)
    document.addEventListener('visibilitychange', handleVisibility)

    return () => {
      window.removeEventListener('storage', handleStorage)
      document.removeEventListener('visibilitychange', handleVisibility)
      if (channel) {
        try {
          channel.close()
        } catch {
          // ignore
        }
      }
    }
  }, [domainsKey, enabled, visibilityCooldownMs])
}
