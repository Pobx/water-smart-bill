import { afterEach, describe, expect, it, vi } from 'vitest'
import { ApiError, apiRequest, isConflictError } from './httpClient'

describe('httpClient ApiError & Idempotency-Key', () => {
  afterEach(() => {
    vi.restoreAllMocks()
  })

  it('parses ProblemDetail JSON into ApiError and detects 409 Conflict', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(
      new Response(
        JSON.stringify({
          type: 'about:blank',
          title: 'Conflict',
          status: 409,
          detail: 'invoice 1 is already paid or not payable',
        }),
        { status: 409, headers: { 'Content-Type': 'application/problem+json' } },
      ),
    )

    let caught: unknown
    try {
      await apiRequest('/api/v1/tabwater/invoices/1/pay', {
        method: 'POST',
        token: 'jwt-abc',
        body: JSON.stringify({ payment_method: 'cash' }),
      })
    } catch (err) {
      caught = err
    }

    expect(caught).toBeInstanceOf(ApiError)
    expect(isConflictError(caught)).toBe(true)
    expect((caught as ApiError).status).toBe(409)
    expect((caught as ApiError).detail).toBe('invoice 1 is already paid or not payable')
    expect((caught as ApiError).message).toBe('invoice 1 is already paid or not payable')
  })

  it('sends Idempotency-Key header when idempotencyKey option is provided', async () => {
    const fetchSpy = vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce(
      new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      }),
    )

    await apiRequest('/api/v1/debt-notices', {
      method: 'POST',
      token: 'jwt-abc',
      idempotencyKey: 'idem-key-123',
      body: JSON.stringify({ user_id: 1, invoice_ids: [1] }),
    })

    const [, init] = fetchSpy.mock.calls[0]
    const headers = new Headers(init?.headers)
    expect(headers.get('Idempotency-Key')).toBe('idem-key-123')
    expect(headers.get('Authorization')).toBe('Bearer jwt-abc')
  })
})
