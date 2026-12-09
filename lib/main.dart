import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'screens/splash_screen.dart';
import 'firebase_options.dart';
import 'theme/garage_theme.dart';
import 'theme/garage_theme_preference.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await EasyLocalization.ensureInitialized();
  final themePreference = await GarageThemePreference.load();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') {
      rethrow;
    }
  }

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('ar'), Locale('en')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ar'),
      startLocale: const Locale('ar'),
      saveLocale: true,
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider.value(value: themePreference),
        ],
        child: const GarageGoApp(),
      ),
    ),
  );
}

class GarageGoApp extends StatelessWidget {
  const GarageGoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      theme: GarageTheme.light,
      darkTheme: GarageTheme.dark,
      themeMode:
          context.watch<GarageThemePreference?>()?.mode ?? ThemeMode.dark,
      themeAnimationDuration: Duration.zero,
      debugShowCheckedModeBanner: false,
      title: 'GarageGo',
      // التطبيق بيبدأ من هنا
      home: const SplashScreen(),
    );
  }
}
