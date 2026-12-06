declare const __APP_VERSION__: string | undefined

export function getWebVersionLabel(): string {
  const version = typeof __APP_VERSION__ === 'string' && __APP_VERSION__ ? __APP_VERSION__ : '1.1.0'
  const build = (import.meta.env?.VITE_BUILD_NUMBER ?? '').toString().trim()
  return build ? `Version v${version} (build ${build})` : `Version v${version}`
}
