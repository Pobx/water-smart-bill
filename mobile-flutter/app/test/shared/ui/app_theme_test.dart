import 'package:app/shared/ui/app_theme.dart';
import 'package:app/shared/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppTheme Kanit typography', () {
    test('uses Kanit for both body and display font families', () {
      expect(AppTypography.bodyFontFamily, 'Kanit');
      expect(AppTypography.displayFontFamily, 'Kanit');
    });

    test('applies Kanit across light and dark text themes', () {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Kanit');
        expect(theme.textTheme.bodyLarge?.fontFamily, 'Kanit');
        expect(theme.textTheme.titleMedium?.fontFamily, 'Kanit');
        expect(theme.textTheme.titleLarge?.fontFamily, 'Kanit');
        expect(theme.textTheme.headlineLarge?.fontFamily, 'Kanit');
        expect(theme.textTheme.labelLarge?.fontFamily, 'Kanit');
      }
    });
  });
}
