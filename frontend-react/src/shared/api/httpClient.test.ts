import { afterEach, describe, expect, it } from 'vitest'
import { resolveApiUrl } from './httpClient'

type WindowWithConfig = Window & {
  __APP_CONFIG__?: {
    API_BASE_URL?: string
  }
}

describe('resolveApiUrl', () => {
  afterEach(() => {
    delete (window as WindowWithConfig).__APP_CONFIG__
  })

  it('prepends absolute API_BASE_URL from window.__APP_CONFIG__ for cross-origin Firebase Hosting', () => {
    ;(window as WindowWithConfig).__APP_CONFIG__ = {
      API_BASE_URL: 'https://api.wsbill.tech/',
    }
    expect(resolveApiUrl('/api/v1/debt-notices')).toBe(
      'https://api.wsbill.tech/api/v1/debt-notices',
    )
  })

  it('keeps relative path unchanged when API_BASE_URL is unset or relative /api', () => {
    expect(resolveApiUrl('/api/v1/debt-notices')).toBe('/api/v1/debt-notices')
    ;(window as WindowWithConfig).__APP_CONFIG__ = { API_BASE_URL: '/api' }
    expect(resolveApiUrl('/api/v1/debt-notices')).toBe('/api/v1/debt-notices')
  })

  it('returns already-absolute URLs unchanged', () => {
    ;(window as WindowWithConfig).__APP_CONFIG__ = {
      API_BASE_URL: 'https://api.wsbill.tech',
    }
    expect(resolveApiUrl('https://other.example/test')).toBe(
      'https://other.example/test',
    )
  })
})
