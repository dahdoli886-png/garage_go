import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garage_go/models/workshop_directory.dart';
import 'package:garage_go/theme/garage_theme.dart';
import 'package:garage_go/widgets/workshop_specialization_picker.dart';

class _Translations extends AssetLoader {
  const _Translations();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async =>
      jsonDecode(File('$path/${locale.languageCode}.json').readAsStringSync())
          as Map<String, dynamic>;
}

const _public = {
  'workshopId': 'workshop',
  'displayName': 'Workshop',
  'approved': true,
  'specializationIds': ['tires', 'brakes', 'legacy', 'brakes'],
  'averageRating': 4.5,
  'reviewCount': 4,
};

void main() {
  test('directory preselection requires a published matching workshop ID', () {
    final eligible = WorkshopDirectoryEntry.fromMap('workshop', _public)!;
    expect(
      WorkshopDirectoryEntry.selection([eligible], 'workshop'),
      same(eligible),
    );
    expect(WorkshopDirectoryEntry.selection([eligible], 'unpublished'), isNull);
    expect(WorkshopDirectoryEntry.selection([], 'workshop'), isNull);
    expect(WorkshopDirectoryEntry.fromMap('other', _public), isNull);
    expect(
      WorkshopDirectoryEntry.fromMap('workshop', {
        ..._public,
        'approved': false,
      }),
      isNull,
    );
    expect(
      WorkshopDirectoryEntry.fromMap('workshop', {'role': 'workshop'}),
      isNull,
    );
  });

  test(
    'sanitized projection reads only stable specializations and valid summaries',
    () {
      final entry = WorkshopDirectoryEntry.fromMap('workshop', {
        ..._public,
        'imageUrl': 'file:///license.jpg',
        'licenseImageUrl': 'https://example.test/license.jpg',
      })!;
      expect(entry.imageUrl, isNull);
      expect(entry.specializations, [
        WorkshopSpecialization.tires,
        WorkshopSpecialization.brakes,
      ]);
      expect(entry.averageRating, 4.5);
      expect(entry.reviewCount, 4);
      final invalid = WorkshopDirectoryEntry.fromMap('workshop', {
        ..._public,
        'averageRating': 6,
      })!;
      expect(invalid.reviewCount, isNull);
      expect(invalid.averageRating, isNull);
      expect(WorkshopSpecialization.read(null), isEmpty);
    },
  );

  for (final locale in [const Locale('en'), const Locale('ar')]) {
    testWidgets(
      'specialization picker selects and clears stable IDs in $locale',
      (tester) async {
        var selected = <WorkshopSpecialization>{};
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [Locale('en'), Locale('ar')],
            startLocale: locale,
            saveLocale: false,
            path: 'assets/translations',
            assetLoader: const _Translations(),
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                theme: GarageTheme.dark,
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: StatefulBuilder(
                      builder: (context, setState) =>
                          WorkshopSpecializationPicker(
                            selected: selected,
                            onChanged: (next) =>
                                setState(() => selected = next),
                          ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final tires = find.byKey(const ValueKey('tires'));
        final brakes = find.byKey(const ValueKey('brakes'));
        expect(
          Directionality.of(tester.element(tires)),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(
          find.text(locale.languageCode == 'ar' ? 'الإطارات' : 'Tires'),
          findsOneWidget,
        );
        await tester.ensureVisible(tires);
        await tester.tap(tires);
        await tester.pumpAndSettle();
        await tester.ensureVisible(brakes);
        await tester.tap(brakes);
        await tester.pumpAndSettle();
        expect(WorkshopSpecialization.ids(selected), ['tires', 'brakes']);
        await tester.ensureVisible(tires);
        await tester.tap(tires);
        await tester.pumpAndSettle();
        expect(WorkshopSpecialization.ids(selected), ['brakes']);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
