declare const __APP_VERSION__: string | undefined

interface RuntimeVersionConfig {
  APP_ENV?: string
}

export function resolveWebAppEnv(): string {
  const runtimeEnv =
    typeof window !== 'undefined'
      ? (window as Window & { __APP_CONFIG__?: RuntimeVersionConfig }).__APP_CONFIG__?.APP_ENV
      : undefined
  const viteEnv = (import.meta.env?.VITE_APP_ENV ?? '').toString()
  return (runtimeEnv ?? viteEnv ?? 'dev').trim() || 'dev'
}

export function formatVersionWithEnv(version: string, appEnv: string): string {
  const cleanVer = version.replace(/^v/i, '').trim() || '1.1.1'
  const cleanEnv = appEnv.trim()
  const lower = cleanEnv.toLowerCase()
  if (!cleanEnv || lower === 'prod' || lower === 'production') {
    return `v${cleanVer}`
  }
  return `v${cleanVer}(env: ${cleanEnv})`
}

export function getWebVersionLabel(): string {
  const version = typeof __APP_VERSION__ === 'string' && __APP_VERSION__ ? __APP_VERSION__ : '1.1.1'
  return formatVersionWithEnv(version, resolveWebAppEnv())
}
