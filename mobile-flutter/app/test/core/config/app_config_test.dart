import 'package:app/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig staging defaults', () {
    test('defaults to staging API, Keycloak issuer, and APP_ENV', () {
      expect(AppConfig.apiBaseUrl, 'https://staging.api.wsbill.tech');
      expect(
        AppConfig.keycloakIssuer,
        'https://staging.auth.wsbill.tech/realms/water-smart-bill',
      );
      expect(AppConfig.appEnv, 'staging');
      expect(AppConfig.devDemoToken, isEmpty);
      expect(AppConfig.allowInsecureOidc, isFalse);
    });
  });
}
