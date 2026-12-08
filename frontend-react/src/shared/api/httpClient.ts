export interface ApiRequestOptions extends RequestInit {
  token?: string
  idempotencyKey?: string
}

export class ApiError extends Error {
  readonly status: number
  readonly title?: string
  readonly detail?: string

  constructor(status: number, message: string, title?: string, detail?: string) {
    super(message)
    this.name = 'ApiError'
    this.status = status
    this.title = title
    this.detail = detail
  }
}

export function isConflictError(err: unknown): boolean {
  return err instanceof ApiError && err.status === 409
}

interface RuntimeAppConfig {
  API_BASE_URL?: string
}

/**
 * Resolves relative `/api/...` paths against `window.__APP_CONFIG__.API_BASE_URL`
 * when configured with an absolute origin (e.g. `https://api.wsbill.tech` on
 * Firebase Hosting), while keeping relative paths untouched for local reverse-proxy
 * dev and unit tests.
 */
export function resolveApiUrl(path: string): string {
  if (/^https?:\/\//i.test(path)) {
    return path
  }
  const rawBase =
    typeof window !== 'undefined'
      ? (window as Window & { __APP_CONFIG__?: RuntimeAppConfig }).__APP_CONFIG__
          ?.API_BASE_URL
      : undefined
  const base = rawBase?.trim().replace(/\/+$/, '') ?? ''
  if (/^https?:\/\//i.test(base)) {
    const normalizedPath = path.startsWith('/') ? path : `/${path}`
    return `${base}${normalizedPath}`
  }
  return path
}

export async function apiRequest<T>(path: string, options: ApiRequestOptions = {}): Promise<T> {
  const { token, idempotencyKey, ...fetchOptions } = options
  const headers = new Headers(fetchOptions.headers ?? {})
  if (!headers.has('Content-Type') && fetchOptions.body && !(fetchOptions.body instanceof FormData)) {
    headers.set('Content-Type', 'application/json')
  }
  if (token) {
    headers.set('Authorization', `Bearer ${token}`)
  }
  if (idempotencyKey && idempotencyKey.trim() !== '') {
    headers.set('Idempotency-Key', idempotencyKey.trim())
  }
  const response = await fetch(resolveApiUrl(path), {
    ...fetchOptions,
    headers,
  })
  if (!response.ok) {
    let title: string | undefined
    let detail: string | undefined
    try {
      const text = await response.text()
      if (text) {
        const parsed = JSON.parse(text) as { title?: string; detail?: string; message?: string }
        title = parsed.title
        detail = parsed.detail ?? parsed.message
      }
    } catch {
      // Non-JSON error body
    }
    throw new ApiError(response.status, detail || `HTTP ${response.status}`, title, detail)
  }
  return (await response.json()) as T
}
