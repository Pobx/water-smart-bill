/// Compile-time environment configuration injected via `--dart-define` or
/// `--dart-define-from-file=env/staging.json`.
abstract final class AppConfig {
  /// Base URL of the Go backend API.
  /// - Default (staging) -> `https://staging.api.wsbill.tech`
  /// - Android Emulator -> `http://10.0.2.2:8080` (`env/local-emulator.json`)
  /// - Physical Android via USB `adb reverse` -> `http://localhost:8080` (`env/local-usb.json`)
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://staging.api.wsbill.tech',
  );

  /// Keycloak OIDC issuer URL for the `water-mobile` PKCE client.
  static const String keycloakIssuer = String.fromEnvironment(
    'KEYCLOAK_ISSUER',
    defaultValue: 'https://staging.auth.wsbill.tech/realms/water-smart-bill',
  );

  /// Optional demo bearer token for local `APP_ENV=local` testing
  /// (e.g. `demo-jwt-role-tabwater_staff-local`) when Keycloak login is not
  /// used yet. Always empty in staging/production builds.
  static const String devDemoToken = String.fromEnvironment(
    'DEV_DEMO_TOKEN',
    defaultValue: '',
  );

  /// Deployment environment name (e.g. `local`, `dev`, `sit`, `staging`, `prod`).
  static const String appEnv = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'staging',
  );

  /// Semantic version (SemVer 2.0.0) injected at release build time.
  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.1.1',
  );

  /// CI build number injected at release build time.
  static const String appBuildNumber = String.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: '',
  );

  /// Whether HTTP (cleartext) OIDC discovery/token requests are allowed
  /// (only true when `KEYCLOAK_ISSUER` explicitly uses `http://`).
  static bool get allowInsecureOidc => keycloakIssuer.startsWith('http://');
}
