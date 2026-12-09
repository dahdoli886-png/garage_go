import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/main.dart';
import 'package:garage_go/screens/settings_screen.dart';
import 'package:garage_go/theme/garage_theme.dart';
import 'package:garage_go/theme/garage_theme_preference.dart';
import 'package:garage_go/widgets/garage_theme_toggle.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/localized_test_app.dart';

double _contrast(Color lighter, Color darker) =>
    (lighter.computeLuminance() + 0.05) / (darker.computeLuminance() + 0.05);

void main() {
  test('theme preserves the analytics palette and readable text states', () {
    final theme = GarageTheme.dark;
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF060E1B));
    expect(theme.colorScheme.surface, const Color(0xFF071C2A));
    expect(theme.colorScheme.primary, const Color(0xFFFF9B33));
    expect(
      _contrast(GarageColors.textPrimary, GarageColors.surface),
      greaterThan(4.5),
    );
    expect(
      _contrast(GarageColors.textSecondary, GarageColors.surfaceRaised),
      greaterThan(4.5),
    );
    expect(
      _contrast(GarageColors.accent, GarageColors.onAccent),
      greaterThan(4.5),
    );
    expect(
      _contrast(GarageColors.textDisabled, GarageColors.surfaceRaised),
      greaterThan(4.5),
    );
    expect(
      _contrast(GarageColors.error, GarageColors.errorSurface),
      greaterThan(4.5),
    );
    expect(
      _contrast(GarageColors.outline, GarageColors.surfaceRaised),
      greaterThan(3),
    );
    const disabled = {WidgetState.disabled};
    expect(
      theme.elevatedButtonTheme.style!.foregroundColor!.resolve(disabled),
      GarageColors.textDisabled,
    );
    expect(
      theme.bottomNavigationBarTheme.selectedItemColor,
      GarageColors.accent,
    );
    expect(
      theme.bottomNavigationBarTheme.unselectedItemColor,
      GarageColors.textSecondary,
    );
  });

  test('light theme adapts neutral colors and keeps dark component styles', () {
    final theme = GarageTheme.light;
    final darkTheme = GarageTheme.dark;
    const light = GaragePalette.light;
    const dark = GaragePalette.dark;
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, Colors.white);
    expect(theme.colorScheme.surface, const Color(0xFFF5F7FA));
    expect(theme.inputDecorationTheme.fillColor, const Color(0xFFF5F7FA));
    expect(theme.colorScheme.onSurface, const Color(0xFF0F172A));
    expect(theme.colorScheme.onSurfaceVariant, const Color(0xFF64748B));
    expect(theme.colorScheme.primary, const Color(0xFFFF9B33));
    expect(light.iconSurface, dark.iconSurface);
    expect(light.accent, dark.accent);
    expect(light.accentLight, dark.accentLight);
    expect(light.success, dark.success);
    expect(light.error, dark.error);
    expect(theme.cardTheme.shape, darkTheme.cardTheme.shape);
    expect(theme.cardTheme.shadowColor, darkTheme.cardTheme.shadowColor);
    expect(
      theme.bottomNavigationBarTheme.selectedItemColor,
      darkTheme.bottomNavigationBarTheme.selectedItemColor,
    );
    expect(
      theme.bottomNavigationBarTheme.selectedLabelStyle,
      darkTheme.bottomNavigationBarTheme.selectedLabelStyle,
    );
    final lightButton = theme.filledButtonTheme.style!;
    final darkButton = darkTheme.filledButtonTheme.style!;
    expect(
      lightButton.backgroundColor!.resolve({}),
      darkButton.backgroundColor!.resolve({}),
    );
    expect(
      lightButton.foregroundColor!.resolve({}),
      darkButton.foregroundColor!.resolve({}),
    );
    expect(lightButton.textStyle, darkButton.textStyle);
    expect(_contrast(Colors.white, light.textSecondary), greaterThan(4.5));
  });

  testWidgets('dashboard control switches the app and saves both choices', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    Future<GarageThemePreference> launch(Locale locale) async {
      final preference = await GarageThemePreference.load();
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ar'), Locale('en')],
          startLocale: locale,
          saveLocale: false,
          path: 'assets/translations',
          assetLoader: const TestTranslations(),
          child: ChangeNotifierProvider.value(
            value: preference,
            child: const GarageGoApp(),
          ),
        ),
      );
      await tester.pump();
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push<void>(
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(actions: const [GarageThemeToggle()]),
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) =>
                          const AlertDialog(title: Text('Test dialog')),
                    ),
                    child: const Text('Open dialog'),
                  ),
                ),
              ),
            ),
          );
      await tester.pumpAndSettle();
      return preference;
    }

    Brightness toolbarBrightness() =>
        Theme.of(tester.element(find.byType(GarageThemeToggle))).brightness;

    final first = await launch(const Locale('en'));
    expect(first.mode, ThemeMode.dark);
    expect(toolbarBrightness(), Brightness.dark);
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);
    await tester.tap(find.byTooltip('Switch to Light Mode'));
    await tester.pumpAndSettle();
    expect(toolbarBrightness(), Brightness.light);
    expect(preferences.getBool('garagego_light_mode'), isTrue);
    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    final dialog = tester.element(find.byType(AlertDialog));
    expect(
      Theme.of(dialog).dialogTheme.backgroundColor,
      const Color(0xFFF5F7FA),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    await preferences.reload();
    final second = await launch(const Locale('ar'));
    expect(second.mode, ThemeMode.light);
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    await tester.tap(find.byTooltip('التبديل إلى الوضع الداكن'));
    await tester.pumpAndSettle();
    expect(toolbarBrightness(), Brightness.dark);
    expect(preferences.getBool('garagego_light_mode'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    second.dispose();
    await preferences.reload();
    final restored = await GarageThemePreference.load();
    expect(restored.mode, ThemeMode.dark);
    restored.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('themed inputs, navigation and dialog fit a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final form = GlobalKey<FormState>();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: GarageTheme.dark,
        home: Scaffold(
          appBar: AppBar(title: const Text('GarageGo')),
          drawer: const Drawer(child: Text('Menu')),
          body: Builder(
            builder: (context) => Form(
              key: form,
              child: Column(
                children: [
                  TextFormField(
                    focusNode: focus,
                    decoration: const InputDecoration(labelText: 'Vehicle'),
                    validator: (value) =>
                        value!.isEmpty ? 'Enter vehicle' : null,
                  ),
                  ElevatedButton(
                    onPressed: () => form.currentState!.validate(),
                    child: const Text('Save'),
                  ),
                  FilledButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const AlertDialog(title: Text('Details')),
                    ),
                    child: const Text('Open dialog'),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: BottomNavigationBar(
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
              BottomNavigationBarItem(
                icon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    final decorator = tester.widget<InputDecorator>(
      find.byType(InputDecorator),
    );
    expect(decorator.decoration.fillColor, GarageColors.surfaceRaised);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter vehicle'), findsOneWidget);
    await tester.tap(find.text('Open dialog'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    expect(
      Theme.of(tester.element(dialog)).dialogTheme.backgroundColor,
      GarageColors.surface,
    );
    Navigator.of(tester.element(dialog)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Menu').hitTestable(), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(Drawer))).drawerTheme.backgroundColor,
      GarageColors.surface,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings offers a notification inbox entry instead of a local toggle',
    (tester) async {
      await tester.pumpWidget(
        localizedTestApp(
          theme: GarageTheme.dark,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final inbox = find.widgetWithText(ListTile, 'Notifications');
      expect(inbox, findsOneWidget);
      expect(tester.widget<ListTile>(inbox).onTap, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );
}
