import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/app/sirati_route_table.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator_screen.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';

import '../../support/contrast_probe.dart';
import '../job_match/job_match_test_support.dart';

class _StubApi extends FakeJobMatchApi {
  @override
  Future<List<CvTemplate>> listCvTemplates({required String language}) async =>
      const [];
}

GeneratedCv _cv({
  String status = 'completed',
  String language = 'en',
  Map<String, dynamic>? aiOutput,
}) =>
    GeneratedCv.fromJson({
      'id': 77,
      'full_name': language == 'ar' ? 'خالد العتيبي' : 'Khalid Alotaibi',
      'target_job_title':
          language == 'ar' ? 'مدير منتج أول' : 'Senior Product Manager',
      'language': language,
      'generated_markdown': '## Summary\nProduct leader focused on growth.',
      'email': 'khalid@example.test',
      'phone': '+966501112233',
      'ai_status': status,
      'score_total': 79,
      'grade': 'B',
      if (aiOutput != null) 'ai_output': aiOutput,
    });

Future<void> _pumpScreen(
  WidgetTester tester, {
  required GeneratedCv cv,
  required String localeCode,
  bool dark = false,
}) async {
  final arabic = localeCode == 'ar';
  AppLocale.languageCode.value = localeCode;
  registerSiratiRouteWidgets();
  tester.view.physicalSize = const Size(1080, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        cvApiServiceProvider.overrideWithValue(_StubApi()),
        authApiServiceProvider.overrideWithValue(FakeAuth(subscription())),
      ],
      child: MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: arabic)
            : AppTheme.lightFor(arabic: arabic),
        locale: Locale(localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: GeneratedCvScreen(generatedCv: cv),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('GeneratedCv.missingInformation and atsNotes getters', () {
    test('extract trimmed non-empty strings safely from aiOutput', () {
      final cv = _cv(aiOutput: {
        'missing_information': [
          '  LinkedIn profile URL  ',
          '',
          '   ',
          null,
          'Employment dates for 2022 role',
        ],
        'ats_notes': [
          'Single-column layout preserved',
          null,
          '  ',
          'Standard section headings applied',
        ],
      });

      expect(cv.missingInformation, [
        'LinkedIn profile URL',
        'Employment dates for 2022 role',
      ]);
      expect(cv.atsNotes, [
        'Single-column layout preserved',
        'Standard section headings applied',
      ]);
    });

    test('return empty lists when aiOutput is null or malformed', () {
      expect(_cv(aiOutput: null).missingInformation, isEmpty);
      expect(_cv(aiOutput: null).atsNotes, isEmpty);

      final malformed = _cv(aiOutput: {
        'missing_information': 'not a list',
        'ats_notes': 123,
      });
      expect(malformed.missingInformation, isEmpty);
      expect(malformed.atsNotes, isEmpty);
    });
  });

  for (final locale in ['en', 'ar']) {
    final arabic = locale == 'ar';
    final missingItems = arabic
        ? [
            'رابط حساب LinkedIn',
            'تواريخ بداية ونهاية كل خبرة وظيفية',
            'أرقام قياس أثر واضحة للمشاريع',
          ]
        : [
            'LinkedIn profile URL',
            'Start and end dates for each role',
            'Quantified impact metrics for key projects',
          ];
    final notes = arabic
        ? [
            'تم تنسيق العناوين بما يتوافق مع أنظمة الفرز الآلي',
            'تمت مواءمة المهارات مع المسمى الوظيفي المستهدف',
          ]
        : [
            'Standardized section headings for clean ATS parsing',
            'Aligned core skills with the target job title',
          ];

    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets(
        'renders missing info and ATS notes with AA contrast ($locale, $mode)',
        (tester) async {
          await _pumpScreen(
            tester,
            cv: _cv(
              language: locale,
              aiOutput: {
                'missing_information': missingItems,
                'ats_notes': notes,
              },
            ),
            localeCode: locale,
            dark: dark,
          );

          expect(find.byKey(GeneratedCvScreen.missingInfoKey), findsOneWidget);
          expect(
            find.byKey(GeneratedCvScreen.missingInfoEditKey),
            findsOneWidget,
          );
          expect(find.byKey(GeneratedCvScreen.atsNotesKey), findsOneWidget);

          expect(
            Directionality.of(
              tester.element(find.byKey(GeneratedCvScreen.missingInfoKey)),
            ),
            arabic ? TextDirection.rtl : TextDirection.ltr,
          );

          for (final item in missingItems) {
            expect(find.text(item), findsOneWidget);
          }
          for (final note in notes) {
            expect(find.text(note), findsOneWidget);
          }

          expectAllTextAa('generated cv missing info $locale $mode');
        },
      );
    }

    testWidgets(
      'tapping Edit CTA on missing info card opens CvGeneratorScreen ($locale)',
      (tester) async {
        await _pumpScreen(
          tester,
          cv: _cv(
            language: locale,
            aiOutput: {'missing_information': missingItems},
          ),
          localeCode: locale,
        );

        final editBtn = find.byKey(GeneratedCvScreen.missingInfoEditKey);
        await tester.ensureVisible(editBtn);
        await tester.tap(editBtn);
        await tester.pumpAndSettle();

        expect(find.byType(CvGeneratorScreen), findsOneWidget);
      },
    );
  }

  testWidgets('hides missing info and ATS notes when empty or not scored',
      (tester) async {
    await _pumpScreen(
      tester,
      cv: _cv(aiOutput: const {}),
      localeCode: 'en',
    );
    expect(find.byKey(GeneratedCvScreen.missingInfoKey), findsNothing);
    expect(find.byKey(GeneratedCvScreen.atsNotesKey), findsNothing);

    await _pumpScreen(
      tester,
      cv: _cv(
        status: 'pending',
        aiOutput: {
          'missing_information': ['LinkedIn'],
          'ats_notes': ['Clean headings'],
        },
      ),
      localeCode: 'en',
    );
    expect(find.byKey(GeneratedCvScreen.missingInfoKey), findsNothing);
    expect(find.byKey(GeneratedCvScreen.atsNotesKey), findsNothing);
  });
}
