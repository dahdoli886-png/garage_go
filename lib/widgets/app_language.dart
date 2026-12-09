import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../theme/garage_theme.dart';

String appLanguageName(Locale locale) =>
    locale.languageCode == 'ar' ? 'العربية' : 'English';

Future<void> chooseAppLanguage(BuildContext context) async {
  final current = context.locale;
  final selected = await showDialog<Locale>(
    context: context,
    builder: (context) => SimpleDialog(
      backgroundColor: context.garageColors.surface,
      title: Text(context.tr('app_language')),
      children: [
        for (final locale in context.supportedLocales)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, locale),
            child: Row(
              children: [
                Expanded(child: Text(appLanguageName(locale))),
                if (locale == current)
                  Icon(Icons.check_rounded, color: context.garageColors.accent),
              ],
            ),
          ),
      ],
    ),
  );
  if (context.mounted && selected != null && selected != current) {
    await context.setLocale(selected);
  }
}

class AppLanguageButton extends StatelessWidget {
  const AppLanguageButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.tr('app_language'),
    icon: Icon(Icons.language_rounded, color: context.garageColors.accent),
    onPressed: () => chooseAppLanguage(context),
  );
}
