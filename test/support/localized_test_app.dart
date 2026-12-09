import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class TestTranslations extends AssetLoader {
  const TestTranslations();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}

Widget localizedTestApp({
  required Widget home,
  GlobalKey<NavigatorState>? navigatorKey,
  ThemeData? theme,
}) => EasyLocalization(
  supportedLocales: const [Locale('en'), Locale('ar')],
  startLocale: const Locale('en'),
  saveLocale: false,
  path: 'assets/translations',
  assetLoader: const TestTranslations(),
  child: Builder(
    builder: (context) => MaterialApp(
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      navigatorKey: navigatorKey,
      theme: theme,
      home: home,
    ),
  ),
);
