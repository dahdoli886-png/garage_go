import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/screens/settings_screen.dart';
import 'package:garage_go/screens/support_screen.dart';
import 'package:garage_go/widgets/async_edit_sheet.dart';
import 'support/localized_test_app.dart';

Future<void> _openSheet(
  WidgetTester tester,
  Future<void> Function(List<String>) onSave,
  GlobalKey<NavigatorState> navigator,
) async {
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => AsyncEditSheet(
                initialValues: const ['Initial'],
                onSave: onSave,
                successMessage: 'Saved',
                failureMessage: 'Try again',
                builder: (context, controllers, submit, saving) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(controller: controllers.single),
                    TextButton(
                      onPressed: saving ? null : submit,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ),
            ),
            child: const Text('Open editor'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open editor'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Settings opens one deletion request prompt and routes to support',
    (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        localizedTestApp(navigatorKey: navigator, home: const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      final delete = find.widgetWithText(ListTile, 'Request account deletion');
      await tester.ensureVisible(delete);
      final open = tester.widget<ListTile>(delete).onTap!;
      open();
      open();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Contact support'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SupportScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final fails in [false, true]) {
    testWidgets('dismissed sheet can finish safely (failure: $fails)', (
      tester,
    ) async {
      final navigator = GlobalKey<NavigatorState>();
      final request = Completer<void>();
      final submissions = <List<String>>[];
      await _openSheet(tester, (values) {
        submissions.add(values);
        return request.future;
      }, navigator);
      await tester.enterText(find.byType(TextField), '  Updated  ');
      final save = find.widgetWithText(TextButton, 'Save');
      final callback = tester.widget<TextButton>(save).onPressed!;
      callback();
      callback();
      await tester.pump();
      expect(submissions, [
        ['Updated'],
      ]);
      expect(tester.widget<TextButton>(save).onPressed, isNull);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Another page')),
        ),
      );
      await tester.pumpAndSettle();
      if (fails) {
        request.completeError(StateError('private backend details'));
      } else {
        request.complete();
      }
      await tester.pumpAndSettle();
      expect(find.text('Another page'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a failed save can be retried without losing the form', (
    tester,
  ) async {
    var calls = 0;
    await _openSheet(tester, (_) async {
      if (++calls == 1) throw StateError('private backend details');
    }, GlobalKey<NavigatorState>());
    await tester.enterText(find.byType(TextField), 'Edited');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Edited'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(calls, 2);
  });
}
