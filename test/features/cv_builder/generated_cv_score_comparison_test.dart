import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/app/sirati_route_table.dart';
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

Map<String, dynamic> _sampleComparison({
  int before = 55,
  int after = 84,
  required bool arabic,
}) =>
    {
      'before_score': before,
      'after_score': after,
      'delta': after - before,
      'before_grade': 'C',
      'after_grade': 'A',
      'scorer_version': '2.2',
      'criteria_deltas': [
        {
          'key': 'keywords',
          'label': arabic ? 'الكلمات المفتاحية' : 'Keywords',
          'before': 12,
          'after': 24,
          'delta': 12,
          'max': 30,
        },
        {
          'key': 'experience',
          'label': arabic ? 'الخبرات والإنجازات' : 'Experience & Impact',
          'before': 10,
          'after': 21,
          'delta': 11,
          'max': 25,
        },
        {
          'key': 'format',
          'label': arabic ? 'التنسيق' : 'Format',
          'before': 15,
          'after': 15,
          'delta': 0,
          'max': 15,
        },
      ],
    };

GeneratedCv _cv({
  required String language,
  Map<String, dynamic>? scoreComparison,
}) =>
    GeneratedCv.fromJson({
      'id': 314,
      'full_name': language == 'ar' ? 'ريم الشهري' : 'Reem Alshehri',
      'target_job_title':
          language == 'ar' ? 'أخصائية بيانات' : 'Data Specialist',
      'language': language,
      'generated_markdown': '## Summary\nData specialist with SQL experience.',
      'email': 'reem@example.test',
      'phone': '+966501234567',
      'ai_status': 'completed',
      'score_total': 84,
      'grade': 'A',
      'scorer_version': '2.2',
      'source_analysis_id': 91,
      if (scoreComparison != null) 'score_comparison': scoreComparison,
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

  group('GeneratedCv.scoreComparison parsing', () {
    test('parses scorerVersion, sourceAnalysisId, and ScoreComparison', () {
      final cv = _cv(
        language: 'en',
        scoreComparison: _sampleComparison(arabic: false),
      );
      expect(cv.scorerVersion, '2.2');
      expect(cv.sourceAnalysisId, 91);
      expect(cv.scoreComparison, isNotNull);
      expect(cv.scoreComparison!.beforeScore, 55);
      expect(cv.scoreComparison!.afterScore, 84);
      expect(cv.scoreComparison!.delta, 29);
      expect(cv.scoreComparison!.scorerVersion, '2.2');
      expect(cv.scoreComparison!.criteriaDeltas, hasLength(3));
    });

    test('keeps scoreComparison null when absent or malformed', () {
      expect(_cv(language: 'en', scoreComparison: null).scoreComparison, isNull);
      expect(ScoreComparison.fromJson('not-a-map'), isNull);
      expect(ScoreComparison.fromJson({'before_score': 50}), isNull);
    });
  });

  for (final locale in ['en', 'ar']) {
    final arabic = locale == 'ar';

    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets(
        'renders Before/After score card with WCAG AA contrast ($locale, $mode)',
        (tester) async {
          await _pumpScreen(
            tester,
            cv: _cv(
              language: locale,
              scoreComparison: _sampleComparison(arabic: arabic),
            ),
            localeCode: locale,
            dark: dark,
          );

          final card = find.byKey(GeneratedCvScreen.beforeAfterScoreKey);
          expect(card, findsOneWidget);
          expect(
            Directionality.of(tester.element(card)),
            arabic ? TextDirection.rtl : TextDirection.ltr,
          );

          final l = AppLocalizations.of(tester.element(card));
          expect(find.text(l.cvHubBeforeAfterTitle), findsOneWidget);
          expect(find.text(l.cvHubBeforeAfterDeltaPositive(29)), findsOneWidget);
          expect(find.text('55'), findsOneWidget);
          expect(find.text('84'), findsOneWidget);
          expect(
            find.text(l.atsCriterionKeywords),
            findsOneWidget,
          );
          expect(find.text('+12'), findsOneWidget);
          expect(find.text('+11'), findsOneWidget);

          expectAllTextAa('before after score card $locale $mode');
        },
      );
    }
  }

  testWidgets('hides Before/After score card when scoreComparison is null',
      (tester) async {
    await _pumpScreen(
      tester,
      cv: _cv(language: 'en', scoreComparison: null),
      localeCode: 'en',
    );
    expect(find.byKey(GeneratedCvScreen.beforeAfterScoreKey), findsNothing);
  });
}
