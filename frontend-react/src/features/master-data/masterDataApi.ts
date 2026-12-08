import { apiRequest } from '@/shared/api/httpClient'
import type { QrPaymentMode } from '@/shared/types/waterSmartBill'

export interface BackendOrganizationResponse {
  id?: number
  org_code: string
  org_name: string
  org_address?: string
  tambon_name?: string
  district_name?: string
  province_name?: string
  org_zipcode?: string
  org_phone?: string
  org_dept_name?: string
  org_logo_img?: string
  vat: number
  qr_payment_mode?: QrPaymentMode
  qr_biller_id?: string
  qr_promptpay_id?: string
  qr_merchant_name?: string
  payment_due_days?: number
  version?: number
}

export interface UpsertOrganizationPayload {
  org_code: string
  org_name: string
  org_address?: string
  org_zipcode?: string
  org_phone?: string
  org_dept_name?: string
  org_logo_img?: string
  vat: number
  qr_payment_mode?: QrPaymentMode
  qr_biller_id?: string
  qr_promptpay_id?: string
  qr_merchant_name?: string
  payment_due_days?: number
  version?: number
}

export const masterDataApi = {
  getOrganization: (token?: string) =>
    apiRequest<BackendOrganizationResponse>('/api/v1/organizations', { token }),
  upsertOrganization: (payload: UpsertOrganizationPayload, token?: string) =>
    apiRequest<BackendOrganizationResponse>('/api/v1/organizations', {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    }),
}
