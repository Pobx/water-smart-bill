import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapWithTheme(Widget child, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light(),
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

void main() {
  group('AppTheme & AppColorTokens', () {
    testWidgets('light theme exposes AppColorTokens with water-blue #0369A1',
        (tester) async {
      late AppColorTokens tokens;
      await tester.pumpWidget(
        _wrapWithTheme(
          Builder(
            builder: (context) {
              tokens = Theme.of(context).extension<AppColorTokens>()!;
              return const SizedBox.shrink();
            },
          ),
          theme: AppTheme.light(),
        ),
      );

      expect(tokens.primary, const Color(0xFF0369A1));
      expect(tokens.success, isNotNull);
      expect(tokens.warning, isNotNull);
      expect(tokens.destructive, isNotNull);
      expect(tokens.border, isNotNull);
      expect(tokens.muted, isNotNull);
      expect(tokens.mutedForeground, isNotNull);
    });

    testWidgets('dark theme exposes AppColorTokens with water-blue #38BDF8',
        (tester) async {
      late AppColorTokens tokens;
      await tester.pumpWidget(
        _wrapWithTheme(
          Builder(
            builder: (context) {
              tokens = Theme.of(context).extension<AppColorTokens>()!;
              return const SizedBox.shrink();
            },
          ),
          theme: AppTheme.dark(),
        ),
      );

      expect(tokens.primary, const Color(0xFF38BDF8));
    });
  });

  group('AppButton', () {
    testWidgets('lg button renders with height >= 56dp and triggers onPressed',
        (tester) async {
      var pressedCount = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          AppButton(
            label: 'บันทึกค่ามิเตอร์',
            size: AppButtonSize.lg,
            onPressed: () => pressedCount++,
          ),
        ),
      );

      final buttonFinder = find.byType(AppButton);
      expect(buttonFinder, findsOneWidget);
      expect(find.text('บันทึกค่ามิเตอร์'), findsOneWidget);

      final size = tester.getSize(buttonFinder);
      expect(size.height, greaterThanOrEqualTo(56.0));

      await tester.tap(buttonFinder);
      await tester.pump();
      expect(pressedCount, 1);
    });

    testWidgets('md button renders with height >= 48dp and supports icon',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          AppButton(
            label: 'พิมพ์ใบแจ้งหนี้',
            size: AppButtonSize.md,
            variant: AppButtonVariant.outline,
            icon: Icons.print,
            onPressed: () {},
          ),
        ),
      );

      final size = tester.getSize(find.byType(AppButton));
      expect(size.height, greaterThanOrEqualTo(48.0));
      expect(find.byIcon(Icons.print), findsOneWidget);
      expect(find.text('พิมพ์ใบแจ้งหนี้'), findsOneWidget);
    });

    testWidgets('disables onPressed and shows progress indicator when isLoading',
        (tester) async {
      var pressedCount = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          AppButton(
            label: 'กำลังบันทึก',
            size: AppButtonSize.lg,
            isLoading: true,
            onPressed: () => pressedCount++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.byType(AppButton));
      await tester.pump();
      expect(pressedCount, 0);
    });

    testWidgets('supports fullWidth and all semantic variants', (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppButton(
                  label: 'Primary',
                  variant: AppButtonVariant.primary,
                  fullWidth: true,
                  onPressed: () {},
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: 'Secondary',
                  variant: AppButtonVariant.secondary,
                  onPressed: () {},
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: 'Ghost',
                  variant: AppButtonVariant.ghost,
                  onPressed: () {},
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: 'Destructive',
                  variant: AppButtonVariant.destructive,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Primary'), findsOneWidget);
      expect(find.text('Secondary'), findsOneWidget);
      expect(find.text('Ghost'), findsOneWidget);
      expect(find.text('Destructive'), findsOneWidget);

      final primarySize = tester.getSize(
        find.ancestor(
          of: find.text('Primary'),
          matching: find.byType(AppButton),
        ),
      );
      expect(primarySize.width, greaterThan(300));
    });
  });

  group('AppCard', () {
    testWidgets('renders child with 1px border, radius 12, and zero shadow',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const AppCard(
            child: Text('บ้านเลขที่ 12/3'),
          ),
        ),
      );

      expect(find.text('บ้านเลขที่ 12/3'), findsOneWidget);
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(AppCard),
          matching: find.byType(Container),
        ).first,
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(AppRadius.md));
      expect(decoration.boxShadow, isNull);
      expect(decoration.border, isNotNull);
    });
  });

  group('AppBadge', () {
    testWidgets('always renders icon and text label for all variants',
        (tester) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          const Wrap(
            spacing: 8,
            children: [
              AppBadge(label: 'รอจด', variant: AppBadgeVariant.neutral),
              AppBadge(label: 'จดแล้ว', variant: AppBadgeVariant.success),
              AppBadge(label: 'รอซิงค์', variant: AppBadgeVariant.warning),
              AppBadge(label: 'ผิดปกติ', variant: AppBadgeVariant.destructive),
              AppBadge(label: 'ข้อมูล', variant: AppBadgeVariant.info),
            ],
          ),
        ),
      );

      expect(find.text('รอจด'), findsOneWidget);
      expect(find.text('จดแล้ว'), findsOneWidget);
      expect(find.text('รอซิงค์'), findsOneWidget);
      expect(find.text('ผิดปกติ'), findsOneWidget);
      expect(find.text('ข้อมูล'), findsOneWidget);
      expect(find.byType(Icon), findsNWidgets(5));
    });
  });

  group('NumericKeypad', () {
    testWidgets(
        'fires digit, decimal, and backspace callbacks with >= 48dp targets',
        (tester) async {
      final pressedKeys = <String>[];
      var backspaceCount = 0;

      await tester.pumpWidget(
        _wrapWithTheme(
          SizedBox(
            width: 360,
            child: NumericKeypad(
              onKeyPressed: pressedKeys.add,
              onBackspace: () => backspaceCount++,
            ),
          ),
        ),
      );

      for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0']) {
        final keyFinder = find.byKey(ValueKey('keypad_$digit'));
        expect(keyFinder, findsOneWidget);
        final keySize = tester.getSize(keyFinder);
        expect(keySize.height, greaterThanOrEqualTo(48.0));
        expect(keySize.width, greaterThanOrEqualTo(48.0));
      }

      final decimalFinder = find.byKey(const ValueKey('keypad_.'));
      final backspaceFinder = find.byKey(const ValueKey('keypad_backspace'));
      expect(decimalFinder, findsOneWidget);
      expect(backspaceFinder, findsOneWidget);
      expect(tester.getSize(decimalFinder).height, greaterThanOrEqualTo(48.0));
      expect(
        tester.getSize(backspaceFinder).height,
        greaterThanOrEqualTo(48.0),
      );

      await tester.tap(find.byKey(const ValueKey('keypad_1')));
      await tester.tap(find.byKey(const ValueKey('keypad_0')));
      await tester.tap(decimalFinder);
      await tester.tap(find.byKey(const ValueKey('keypad_5')));
      await tester.tap(backspaceFinder);
      await tester.pump();

      expect(pressedKeys, ['1', '0', '.', '5']);
      expect(backspaceCount, 1);
    });
  });
}
