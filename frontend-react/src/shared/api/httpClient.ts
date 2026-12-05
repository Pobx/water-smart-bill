export interface ApiRequestOptions extends RequestInit {
  token?: string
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
  const headers = new Headers(options.headers ?? {})
  if (!headers.has('Content-Type') && options.body && !(options.body instanceof FormData)) {
    headers.set('Content-Type', 'application/json')
  }
  if (options.token) {
    headers.set('Authorization', `Bearer ${options.token}`)
  }
  const response = await fetch(resolveApiUrl(path), {
    ...options,
    headers,
  })
  if (!response.ok) {
    throw new Error(`HTTP ${response.status}`)
  }
  return (await response.json()) as T
}
