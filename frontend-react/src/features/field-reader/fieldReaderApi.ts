import { apiRequest } from '@/shared/api/httpClient'
import type {
  InvoiceItem,
  InvoicePeriodItem,
  MeterReadingStatusItem,
  MeterRoute,
  WaterMeterItem,
} from '@/shared/types/waterSmartBill'
import type { OfflineReadingRecord } from '@/features/offline/offlineStore'

export interface FetchReadingsParams {
  periodId?: number | null
  status?: 'recorded' | 'pending'
  routeId?: number | null
}

export interface RecordMeterReadingPayload {
  client_reading_id: string
  inv_no: string
  meter_id: number
  period_id: number
  current_meter: number
  reading_photo_url?: string
  ocr_text?: string
  ocr_confidence?: number
  recorded_at?: string
}

export interface UpdateMeterReadingPayload {
  current_meter: number
  ocr_text?: string
  ocr_confidence?: number
  version?: number
}

export interface OfflineSyncFailedItem {
  client_reading_id: string
  meter_id: number
  code: string
  message: string
}

export interface OfflineSyncResponse {
  total_received: number
  synced_count: number
  invoices: InvoiceItem[]
  failed_items?: OfflineSyncFailedItem[]
}

export const fieldReaderApi = {
  fetchPeriods: async (token?: string): Promise<InvoicePeriodItem[]> => {
    const res = await apiRequest<{ items: InvoicePeriodItem[] }>('/api/v1/tabwater/periods', {
      method: 'GET',
      token,
    })
    return res.items ?? []
  },
  fetchMeterRoutes: async (token?: string): Promise<MeterRoute[]> => {
    const res = await apiRequest<{ items: MeterRoute[] }>('/api/v1/tabwater/meter-routes', {
      method: 'GET',
      token,
    })
    return res.items ?? []
  },
  fetchMeters: async (routeId?: number | null, token?: string): Promise<WaterMeterItem[]> => {
    const query = routeId != null ? `?route_id=${encodeURIComponent(String(routeId))}` : ''
    const res = await apiRequest<{ items: WaterMeterItem[] }>(`/api/v1/tabwater/meters${query}`, {
      method: 'GET',
      token,
    })
    return res.items ?? []
  },
  fetchReadings: async (
    params?: FetchReadingsParams,
    token?: string,
  ): Promise<MeterReadingStatusItem[]> => {
    const qs = new URLSearchParams()
    if (params?.periodId != null) {
      qs.set('period_id', String(params.periodId))
    }
    if (params?.status) {
      qs.set('status', params.status)
    }
    if (params?.routeId != null) {
      qs.set('route_id', String(params.routeId))
    }
    const suffix = qs.toString() ? `?${qs.toString()}` : ''
    const res = await apiRequest<{ items: MeterReadingStatusItem[] }>(
      `/api/v1/tabwater/readings${suffix}`,
      {
        method: 'GET',
        token,
      },
    )
    return res.items ?? []
  },
  recordMeterReading: (
    payload: RecordMeterReadingPayload,
    token?: string,
    idempotencyKey?: string,
  ) =>
    apiRequest<InvoiceItem>('/api/v1/tabwater/readings', {
      method: 'POST',
      token,
      idempotencyKey: idempotencyKey ?? payload.client_reading_id,
      body: JSON.stringify(payload),
    }),
  updateMeterReading: (
    invoiceId: number,
    payload: UpdateMeterReadingPayload,
    token?: string,
  ) =>
    apiRequest<InvoiceItem>(`/api/v1/tabwater/readings/${invoiceId}`, {
      method: 'PUT',
      token,
      body: JSON.stringify(payload),
    }),
  syncOfflineReadings: (readings: OfflineReadingRecord[], token?: string) =>
    apiRequest<OfflineSyncResponse>('/api/v1/tabwater/readings/sync', {
      method: 'POST',
      token,
      body: JSON.stringify({
        readings: readings.map((r) => ({
          client_reading_id: r.client_reading_id,
          inv_no: r.inv_no,
          meter_id: r.meter_id,
          period_id: r.period_id,
          current_meter: r.current_meter,
          reading_photo_url: r.reading_photo_url,
          ocr_text: r.ocr_text,
          ocr_confidence: r.ocr_confidence,
          recorded_at: r.recorded_at,
        })),
      }),
    }),
  scanMeterOcr: (ocrHint: string, lastMeter: number, token?: string) =>
    apiRequest<{ digits: string; reading: number; confidence: number; warning?: string }>(
      '/api/v1/tabwater/ocr/meter-read',
      {
        method: 'POST',
        token,
        body: JSON.stringify({ ocr_hint: ocrHint, last_meter: lastMeter }),
      },
    ),
}

export const fetchMeterRoutes = fieldReaderApi.fetchMeterRoutes
export const fetchMeters = fieldReaderApi.fetchMeters
export const fetchReadings = fieldReaderApi.fetchReadings
