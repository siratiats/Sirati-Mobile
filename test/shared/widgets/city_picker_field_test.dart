import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/city_picker_field.dart';

import '../../support/contrast_probe.dart';

void main() {
  setUp(() => AppLocale.languageCode.value = 'en');

  Widget subject({
    required ThemeData theme,
    required Locale locale,
    required List<City> cities,
    City? value,
    ValueChanged<City?>? onChanged,
    ValueChanged<String>? onManualEntry,
    bool allowClear = true,
  }) =>
      MaterialApp(
        theme: theme,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CityPickerField(
              cities: cities,
              value: value,
              english: locale.languageCode == 'en',
              allowClear: allowClear,
              onChanged: onChanged ?? (_) {},
              onManualEntry: onManualEntry,
            ),
          ),
        ),
      );

  for (final (lang, arabic) in [('en', false), ('ar', true)]) {
    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: arabic)),
      ('dark', AppTheme.darkFor(arabic: arabic)),
    ]) {
      testWidgets(
          'CityPickerField field and sheet meet strict WCAG AA in $lang $mode',
          (tester) async {
        AppLocale.languageCode.value = lang;
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          subject(
            theme: theme,
            locale: Locale(lang),
            cities: City.bundledSaudiCities,
            value: City.bundledSaudiCities.first,
          ),
        );
        await tester.pumpAndSettle();
        expectAllTextAa('city picker closed $lang $mode');

        await tester.tap(find.byType(CityPickerField));
        await tester.pumpAndSettle();
        expectAllTextAa('city picker sheet $lang $mode');
      });
    }
  }

  testWidgets('search normalizes Arabic variants and region chips filter cities',
      (tester) async {
    City? picked;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      subject(
        theme: AppTheme.lightFor(arabic: true),
        locale: const Locale('ar'),
        cities: City.bundledSaudiCities,
        onChanged: (c) => picked = c,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(CityPickerField));
    await tester.pumpAndSettle();

    // Orthography variants without hamza / taa marbuta still match canonical rows.
    final searchField = find.byType(TextField).last;
    await tester.enterText(searchField, 'جده');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'جدة'), findsOneWidget);

    await tester.enterText(searchField, 'الاحساء');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'الأحساء'), findsOneWidget);

    // Clear search and tap Eastern region chip.
    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('الشرقية'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'الدمام'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'الرياض'), findsNothing);

    // Searching across an active region chip auto-widens to all regions when needed.
    await tester.enterText(searchField, 'جدة');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'جدة'), findsOneWidget);

    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'الدمام'));
    await tester.pumpAndSettle();
    expect(picked?.code, 'dammam');
  });

  testWidgets('manual entry from empty search selects other with query',
      (tester) async {
    City? picked;
    String? manual;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      subject(
        theme: AppTheme.lightFor(arabic: false),
        locale: const Locale('en'),
        cities: City.bundledSaudiCities,
        onChanged: (c) => picked = c,
        onManualEntry: (text) => manual = text,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(CityPickerField));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'Dubai, UAE');
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(picked?.isOther, isTrue);
    expect(manual, 'Dubai, UAE');
  });

  test('City.bundledSaudiCities covers all regions and findByCodeOrText guards ambiguous tokens', () {
    const cities = City.bundledSaudiCities;
    expect(cities.length, greaterThanOrEqualTo(120));
    for (final region in ['central', 'western', 'eastern', 'northern', 'southern', 'other']) {
      expect(cities.any((c) => c.region == region), isTrue, reason: region);
    }

    expect(City.findByCodeOrText(cities, cityCode: 'jeddah')?.code, 'jeddah');
    expect(City.findByCodeOrText(cities, cityCode: 'baljurashi')?.code, 'baljurashi');
    expect(City.findByCodeOrText(cities, location: 'جده')?.code, 'jeddah');
    expect(
      City.findByCodeOrText(cities, location: 'الرياض، السعودية')?.code,
      'riyadh',
    );
    expect(City.findByCodeOrText(cities, location: 'متاح للرياض')?.code, 'riyadh');
    expect(
      City.findByCodeOrText(cities, location: 'Al-Ahsa, KSA')?.code,
      'ahsa',
    );

    // Ambiguous short governorate names never match inside unrelated phrases,
    // yet match cleanly when entered standalone.
    expect(City.findByCodeOrText(cities, location: 'جامعة أم القرى'), isNull);
    expect(City.findByCodeOrText(cities, location: 'أحمد بدر'), isNull);
    expect(City.findByCodeOrText(cities, location: 'القرى')?.code, 'qura');
    expect(City.findByCodeOrText(cities, location: 'بدر')?.code, 'badr');
    expect(City.findByCodeOrText(cities, location: 'Paris, France'), isNull);
  });
}
