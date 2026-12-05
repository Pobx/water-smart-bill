import 'package:app/shared/ui/shared_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      );

  group('Skeleton, Error Retry, and Submit Overlay UI', () {
    testWidgets('AppListSkeleton and AppFormSkeleton render placeholders',
        (tester) async {
      await tester.pumpWidget(wrap(const AppListSkeleton(itemCount: 3)));
      expect(find.byKey(const Key('app_list_skeleton')), findsOneWidget);
      expect(find.byType(AppSkeletonBox), findsWidgets);

      await tester.pumpWidget(wrap(const AppFormSkeleton()));
      expect(find.byKey(const Key('app_form_skeleton')), findsOneWidget);
      expect(find.byType(AppSkeletonBox), findsWidgets);
    });

    testWidgets(
        'AppErrorRetryView shows centered ลองใหม่อีกครั้ง button and triggers retry',
        (tester) async {
      var retryCount = 0;
      await tester.pumpWidget(
        wrap(
          AppErrorRetryView(
            message: 'เชื่อมต่อเซิร์ฟเวอร์ไม่ได้',
            onRetry: () => retryCount++,
          ),
        ),
      );

      expect(find.byKey(const Key('app_error_retry_view')), findsOneWidget);
      expect(find.text('ลองใหม่อีกครั้ง'), findsOneWidget);
      expect(find.text('เชื่อมต่อเซิร์ฟเวอร์ไม่ได้'), findsOneWidget);

      await tester.tap(find.byKey(const Key('retry_button')));
      await tester.pump();
      expect(retryCount, 1);
    });

    testWidgets(
        'AppLoadingOverlay blocks submit taps while loading and re-enables after response',
        (tester) async {
      var submitCount = 0;
      var isSubmitting = false;

      late StateSetter setLocalState;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: StatefulBuilder(
            builder: (context, setState) {
              setLocalState = setState;
              return AppLoadingOverlay(
                isLoading: isSubmitting,
                message: 'กำลังส่งข้อมูล...',
                child: Scaffold(
                  body: Center(
                    child: AppButton(
                      key: const Key('submit_btn'),
                      label: 'บันทึก',
                      isLoading: isSubmitting,
                      onPressed: () {
                        submitCount++;
                        setState(() => isSubmitting = true);
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );

      // 1st tap triggers submit -> overlay appears & button is blocked
      await tester.tap(find.byKey(const Key('submit_btn')));
      await tester.pump();
      expect(submitCount, 1);
      expect(find.byKey(const Key('app_loading_overlay')), findsOneWidget);
      expect(find.text('กำลังส่งข้อมูล...'), findsOneWidget);

      // 2nd tap while loading MUST be blocked (no duplicate submit)
      await tester.tap(find.byKey(const Key('submit_btn')), warnIfMissed: false);
      await tester.pump();
      expect(submitCount, 1);

      // API responds -> overlay dismissed & button re-enabled
      setLocalState(() => isSubmitting = false);
      await tester.pump();
      expect(find.byKey(const Key('app_loading_overlay')), findsNothing);

      // Next tap succeeds again
      await tester.tap(find.byKey(const Key('submit_btn')));
      await tester.pump();
      expect(submitCount, 2);
    });
  });
}
