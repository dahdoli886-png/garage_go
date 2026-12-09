import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/main.dart';
import 'package:garage_go/screens/change_password_screen.dart';
import 'package:garage_go/screens/role_selection_screen.dart';
import 'package:garage_go/screens/splash_screen.dart';
import 'package:garage_go/theme/garage_theme.dart';
import 'support/localized_test_app.dart';

void main() {
  test('Arabic and English catalogs contain the same keys', () {
    final ar =
        jsonDecode(File('assets/translations/ar.json').readAsStringSync())
            as Map;
    final en =
        jsonDecode(File('assets/translations/en.json').readAsStringSync())
            as Map;
    expect(ar.keys.toSet(), en.keys.toSet());
    expect(
      [
        ...ar.values,
        ...en.values,
      ].every((value) => value is String && value.trim().isNotEmpty),
      isTrue,
    );
  });

  testWidgets(
    'language selection flips direction and survives localization startup',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/shared_preferences');
      final saved = <String, Object>{};
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method.startsWith('getAll')) return saved;
        if (call.method == 'setString') {
          final args = call.arguments as Map;
          saved[args['key'] as String] = args['value'] as String;
          return true;
        }
        if (call.method == 'remove') {
          saved.remove((call.arguments as Map)['key']);
          return true;
        }
        throw MissingPluginException(call.method);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      tester.view.physicalSize = const Size(320, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> launch() async {
        await EasyLocalization.ensureInitialized();
        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [Locale('ar'), Locale('en')],
            startLocale: const Locale('ar'),
            fallbackLocale: const Locale('ar'),
            path: 'assets/translations',
            assetLoader: const TestTranslations(),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                theme: GarageTheme.dark,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: child!,
                ),
                home: const RoleSelectionScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await launch();
      final roles = find.byType(RoleSelectionScreen);
      expect(Directionality.of(tester.element(roles)), TextDirection.rtl);
      await tester.tap(find.byTooltip('لغة التطبيق'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(saved['flutter.locale'], 'en');
      expect(Directionality.of(tester.element(roles)), TextDirection.ltr);
      expect(find.text('Continue as a customer'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await launch();
      expect(find.text('Continue as a customer'), findsOneWidget);
      expect(Directionality.of(tester.element(roles)), TextDirection.ltr);
      final workshopEntry = find.text('Continue as a workshop or driver');
      await tester.ensureVisible(workshopEntry);
      await tester.tap(workshopEntry);
      await tester.pumpAndSettle();
      final register = find.text('Register your workshop');
      await tester.ensureVisible(register);
      expect(register.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(register)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('App language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();
      expect(saved['flutter.locale'], 'ar');
      expect(Directionality.of(tester.element(roles)), TextDirection.rtl);
      expect(tester.takeException(), isNull);
      await tester.element(roles).deleteSaveLocale();
    },
  );

  testWidgets('password validation remains reachable with the keyboard open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 540);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      localizedTestApp(
        home: const ChangePasswordScreen(),
        theme: GarageTheme.dark,
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.ensureVisible(fields.first);
    await tester.enterText(fields.first, 'Password123');
    await tester.ensureVisible(fields.last);
    await tester.enterText(fields.last, 'Different123');
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    final submit = find.widgetWithText(ElevatedButton, 'Update password');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(submit.hitTestable(), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets('application starts in the themed shell for $locale', (
      tester,
    ) async {
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('en'), Locale('ar')],
          startLocale: locale,
          fallbackLocale: const Locale('en'),
          saveLocale: false,
          path: 'assets/translations',
          assetLoader: const TestTranslations(),
          child: const GarageGoApp(),
        ),
      );
      await tester.pump();
      final splash = find.byType(SplashScreen);
      expect(splash, findsOneWidget);
      final context = tester.element(splash);
      expect(Localizations.localeOf(context), locale);
      expect(
        Directionality.of(context),
        locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      expect(
        Theme.of(context).scaffoldBackgroundColor,
        GarageColors.background,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
