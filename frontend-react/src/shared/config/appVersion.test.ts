import { describe, expect, it } from 'vitest'
import { formatVersionWithEnv } from './appVersion'

describe('formatVersionWithEnv', () => {
  it('appends (env: <env>) for non-prod environments (dev, sit, staging)', () => {
    expect(formatVersionWithEnv('1.1.1', 'staging')).toBe('v1.1.1(env: staging)')
    expect(formatVersionWithEnv('1.1.1', 'dev')).toBe('v1.1.1(env: dev)')
    expect(formatVersionWithEnv('1.1.1', 'sit')).toBe('v1.1.1(env: sit)')
  })

  it('omits env suffix for prod / production', () => {
    expect(formatVersionWithEnv('1.1.1', 'prod')).toBe('v1.1.1')
    expect(formatVersionWithEnv('1.1.1', 'production')).toBe('v1.1.1')
    expect(formatVersionWithEnv('1.1.1', 'PROD')).toBe('v1.1.1')
  })
})
