import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/cities_provider.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/city_picker_field.dart';
import 'package:sirati/shared/widgets/form_fields.dart';

Widget _wrap(Widget child, {Locale locale = const Locale('ar')}) {
  return ProviderScope(
    overrides: [
      citiesProvider.overrideWith((ref) async => City.bundledSaudiCities),
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: AppTheme.light,
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    SessionCache.instance.user.value = null;
  });

  tearDown(() {
    SessionCache.instance.user.value = null;
  });

  testWidgets(
      'create mode pre-fills registered city in CityPickerField without marking form dirty',
      (tester) async {
    SessionCache.instance.user.value = AuthUser.fromJson({
      'id': 10,
      'name': 'خالد العتيبي',
      'email': 'khaled@siratie.com',
      'city_code': 'jeddah',
      'location': 'جدة',
    });

    await tester.pumpWidget(_wrap(const CvGeneratorScreen()));
    await tester.pumpAndSettle();

    final picker = tester.widget<CityPickerField>(
      find.byKey(const Key('personal-location-field')),
    );
    expect(picker.value?.code, 'jeddah');
    expect(find.text('جدة'), findsOneWidget);
    // Manual "other" input stays hidden for canonical cities.
    expect(find.byKey(const Key('personal-location-other-field')), findsNothing);

    // PopScope should still allow popping immediately (not dirty on prefill).
    final popScope = tester.widget<PopScope<dynamic>>(
      find.byWidgetPredicate((w) => w is PopScope),
    );
    expect(popScope.canPop, isTrue);
  });

  testWidgets('user can search and pick a different city from the sheet',
      (tester) async {
    tester.view.physicalSize = const Size(390, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SessionCache.instance.user.value = AuthUser.fromJson({
      'id': 11,
      'name': 'سارة الحربي',
      'email': 'sara@siratie.com',
      'city_code': 'jeddah',
      'location': 'جدة',
    });

    await tester.pumpWidget(_wrap(const CvGeneratorScreen()));
    await tester.pumpAndSettle();

    final fieldFinder = find.byKey(const Key('personal-location-field'));
    await tester.scrollUntilVisible(
      fieldFinder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(fieldFinder);
    await tester.pumpAndSettle();

    // Search for Abha inside the Select2-style city sheet.
    final searchField = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    expect(searchField, findsOneWidget);
    await tester.enterText(searchField, 'أبها');
    await tester.pumpAndSettle();

    await tester.tap(find.text('أبها').last);
    await tester.pumpAndSettle();

    final picker = tester.widget<CityPickerField>(fieldFinder);
    expect(picker.value?.code, 'abha');
  });

  testWidgets(
      'create mode with custom outside-KSA registration city selects other and reveals manual field',
      (tester) async {
    SessionCache.instance.user.value = AuthUser.fromJson({
      'id': 12,
      'name': 'عمر السالم',
      'email': 'omar@siratie.com',
      'city_code': 'other',
      'location': 'Dubai, UAE',
    });

    await tester.pumpWidget(_wrap(const CvGeneratorScreen()));
    await tester.pumpAndSettle();

    final picker = tester.widget<CityPickerField>(
      find.byKey(const Key('personal-location-field')),
    );
    expect(picker.value?.isOther, isTrue);

    final manualFinder = find.byKey(const Key('personal-location-other-field'));
    expect(manualFinder, findsOneWidget);
    final manualField = tester.widget<AppTextFormField>(manualFinder);
    expect(manualField.controller?.text, 'Dubai, UAE');
  });

  testWidgets(
      'edit mode preserves saved CV city and does not overwrite with user profile city',
      (tester) async {
    SessionCache.instance.user.value = AuthUser.fromJson({
      'id': 13,
      'name': 'نورة القحطاني',
      'email': 'noura@siratie.com',
      'city_code': 'jeddah',
      'location': 'جدة',
    });

    final savedCv = GeneratedCv.fromJson({
      'id': 99,
      'full_name': 'نورة القحطاني',
      'email': 'noura@siratie.com',
      'phone': '+966500000000',
      'location': 'الدمام',
      'target_job_title': 'محللة أعمال',
      'language': 'ar',
      'skills_input': 'SQL, Power BI',
      'experience_input':
          'خبرة أربع سنوات في تحليل البيانات وبناء التقارير التنفيذية.',
      'education_input': 'بكالوريوس نظم معلومات إدارية',
      'generated_content': '# نورة القحطاني',
    });

    await tester.pumpWidget(_wrap(CvGeneratorScreen(initialCv: savedCv)));
    await tester.pumpAndSettle();

    final picker = tester.widget<CityPickerField>(
      find.byKey(const Key('personal-location-field')),
    );
    expect(picker.value?.code, 'dammam');
  });
}
