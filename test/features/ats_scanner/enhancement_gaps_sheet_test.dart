import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/enhancement_gaps_sheet.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/models/enhancement_gaps.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

import '../../support/contrast_probe.dart';

EnhancementGapsPayload _samplePayload() => EnhancementGapsPayload.fromJson({
      'analysis_id': 99,
      'current_score': 55,
      'estimated_max_score': 88,
      'skip_ceiling_score': 68,
      'gaps': [
        {
          'id': 'gap_linkedin',
          'type': 'contact_linkedin',
          'title_ar': 'أضف رابط LinkedIn',
          'title_en': 'Add LinkedIn profile',
          'hint_ar': 'https://linkedin.com/in/username',
          'hint_en': 'https://linkedin.com/in/username',
          'estimated_points': 6,
          'required': false,
          'context': null,
          'options': <String>[],
        },
        {
          'id': 'gap_dates',
          'type': 'missing_dates',
          'title_ar': 'أضف تواريخ الخبرة',
          'title_en': 'Add employment dates',
          'hint_ar': 'مثال: 2021 - 2024',
          'hint_en': 'e.g. 2021 - 2024',
          'estimated_points': 7,
          'required': false,
          'context': 'Backend Engineer — Acme Cloud',
          'options': <String>[],
        },
        {
          'id': 'gap_metric_1',
          'type': 'metric_bullet',
          'title_ar': 'أضف رقم قياس أثر لهذا الإنجاز',
          'title_en': 'Quantify this experience bullet',
          'hint_ar': 'مثال: خفّضت زمن الاستجابة بنسبة 40%',
          'hint_en': 'e.g. Reduced p99 latency by 40%',
          'estimated_points': 10,
          'required': false,
          'context': 'Optimized database queries for billing service',
          'options': <String>[],
        },
        {
          'id': 'gap_keywords',
          'type': 'keywords_confirm',
          'title_ar': 'أكد المهارات التي تتقنها',
          'title_en': 'Confirm skills you genuinely have',
          'hint_ar': 'اختر فقط المهارات الحقيقية',
          'hint_en': 'Select only real skills',
          'estimated_points': 10,
          'required': false,
          'context': null,
          'options': ['Terraform', 'Kubernetes', 'GraphQL'],
        },
      ],
    });

CvAnalysis _analysis() => CvAnalysis.fromJson({
      'id': 99,
      'target_job_title': 'Backend Engineer',
      'score_total': 55,
      'grade': 'C',
      'job_match': 60,
      'keyword_source': 'job_description',
      'ai_status': 'completed',
      'strengths': ['Clean structure'],
      'weaknesses': const [],
      'keywords_found': ['PHP'],
      'keywords_missing': ['Terraform', 'Kubernetes'],
      'quick_wins': ['Add metrics'],
      'criteria': [
        {'label': 'Keywords', 'score': 10, 'max': 25},
      ],
    });

GeneratedCv _generatedCv() => GeneratedCv.fromJson({
      'id': 501,
      'full_name': 'Noura Alharbi',
      'target_job_title': 'Backend Engineer',
      'language': 'en',
      'generated_markdown': '## Summary\nBackend Engineer',
      'email': 'noura@example.test',
      'phone': '+966500000000',
      'ai_status': 'completed',
      'score_total': 86,
      'grade': 'A',
    });

class _FakeCvApi extends CvApiService {
  _FakeCvApi({
    this.payload,
    this.throwOnFetch = false,
  });

  final EnhancementGapsPayload? payload;
  final bool throwOnFetch;

  int fetchCalls = 0;
  int generateCalls = 0;
  Map<String, dynamic>? lastGapAnswers;

  @override
  Future<EnhancementGapsPayload> fetchEnhancementGaps(int analysisId) async {
    fetchCalls++;
    if (throwOnFetch) throw Exception('endpoint unavailable');
    return payload ??
        EnhancementGapsPayload(
          analysisId: analysisId,
          currentScore: 55,
          estimatedMaxScore: 55,
          skipCeilingScore: null,
          gaps: const [],
        );
  }

  @override
  Future<GeneratedCv> generateCvFromAnalysis({
    required int analysisId,
    required Map<String, dynamic> overrides,
    Map<String, dynamic>? gapAnswers,
    String? idempotencyKey,
  }) async {
    generateCalls++;
    lastGapAnswers = gapAnswers;
    return _generatedCv();
  }

  @override
  Future<AiPollResult<GeneratedCv>> pollGeneratedCv(
    GeneratedCv initial, {
    bool Function()? isCancelled,
    bool Function()? isPaused,
    void Function(GeneratedCv value)? onProgress,
  }) async {
    return AiPollResult<GeneratedCv>(
      value: initial,
      timedOut: false,
      cancelled: false,
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('EnhancementGapsPayload model', () {
    test('parses all fields and handles missing/malformed values safely', () {
      final parsed = _samplePayload();
      expect(parsed.analysisId, 99);
      expect(parsed.currentScore, 55);
      expect(parsed.estimatedMaxScore, 88);
      expect(parsed.skipCeilingScore, 68);
      expect(parsed.gaps, hasLength(4));
      expect(parsed.gaps.first.titleFor(english: true), 'Add LinkedIn profile');
      expect(parsed.gaps.first.titleFor(english: false), 'أضف رابط LinkedIn');
      expect(parsed.gaps.last.options, ['Terraform', 'Kubernetes', 'GraphQL']);

      final empty = EnhancementGapsPayload.fromJson({
        'analysis_id': '12',
        'current_score': 70.4,
        'estimated_max_score': 82,
        'gaps': [
          {'id': '', 'type': 'contact_linkedin'},
          'malformed',
        ],
      });
      expect(empty.analysisId, 12);
      expect(empty.currentScore, 70);
      expect(empty.skipCeilingScore, isNull);
      expect(empty.gaps, isEmpty);
    });
  });

  for (final locale in ['en', 'ar']) {
    final arabic = locale == 'ar';
    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets(
        'sheet renders all 4 gap types, points badges, and WCAG AA ($locale, $mode)',
        (tester) async {
          AppLocale.languageCode.value = locale;
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final payload = _samplePayload();
          await tester.pumpWidget(
            MaterialApp(
              theme: dark
                  ? AppTheme.darkFor(arabic: arabic)
                  : AppTheme.lightFor(arabic: arabic),
              locale: Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: ElevatedButton(
                      onPressed: () =>
                          EnhancementGapsSheet.show(context, payload: payload),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          expect(find.byKey(EnhancementGapsSheet.sheetKey), findsOneWidget);
          expect(
            Directionality.of(
              tester.element(find.byKey(EnhancementGapsSheet.sheetKey)),
            ),
            arabic ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(
            find.byKey(EnhancementGapsSheet.scoreProjectionKey),
            findsOneWidget,
          );
          expect(find.text('55'), findsOneWidget);
          expect(find.text('88'), findsOneWidget);

          final l = AppLocalizations.of(
            tester.element(find.byKey(EnhancementGapsSheet.sheetKey)),
          );
          expect(find.text(l.atsGapsPointsBadge(6)), findsOneWidget);
          expect(find.text(l.atsGapsPointsBadge(7)), findsOneWidget);
          expect(find.text(l.atsGapsPointsBadge(10)), findsNWidgets(2));
          expect(
            find.text('Optimized database queries for billing service'),
            findsOneWidget,
          );
          expect(
            find.byKey(EnhancementGapsSheet.skipCeilingKey),
            findsOneWidget,
          );
          expect(find.text(l.atsGapsSkipCeiling(68)), findsOneWidget);

          for (final gap in payload.gaps) {
            expect(
              find.byKey(EnhancementGapsSheet.gapCardKey(gap.id)),
              findsOneWidget,
            );
          }

          expectAllTextAa('enhancement gaps sheet $locale $mode');
        },
      );
    }
  }

  testWidgets(
      'AnalysisResultScreen submits collected gap_answers when user fills gaps',
      (tester) async {
    AppLocale.languageCode.value = 'en';
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = _FakeCvApi(payload: _samplePayload());
    String? pushedRoute;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [cvApiServiceProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          onGenerateRoute: (settings) {
            pushedRoute = settings.name;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('Generated CV Page')),
            );
          },
          home: AnalysisResultScreen(analysis: _analysis()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SubmitButton));
    await tester.pumpAndSettle();

    expect(api.fetchCalls, 1);
    expect(find.byKey(EnhancementGapsSheet.sheetKey), findsOneWidget);

    await tester.enterText(
      find.byKey(EnhancementGapsSheet.gapInputKey('gap_linkedin')),
      'https://linkedin.com/in/noura',
    );
    await tester.enterText(
      find.byKey(EnhancementGapsSheet.gapInputKey('gap_dates')),
      '2021 - 2024',
    );
    await tester.enterText(
      find.byKey(EnhancementGapsSheet.gapInputKey('gap_metric_1')),
      'Cut p99 query latency by 42%',
    );
    await tester.tap(
      find.byKey(EnhancementGapsSheet.keywordChipKey('Terraform')),
    );
    await tester.tap(
      find.byKey(EnhancementGapsSheet.keywordChipKey('Kubernetes')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(EnhancementGapsSheet.generateButtonKey));
    await tester.pumpAndSettle();

    expect(api.generateCalls, 1);
    expect(api.lastGapAnswers, {
      'linkedin': 'https://linkedin.com/in/noura',
      'experience_dates': '2021 - 2024',
      'metric_answers': [
        {
          'id': 'gap_metric_1',
          'original_bullet': 'Optimized database queries for billing service',
          'metric': 'Cut p99 query latency by 42%',
        },
      ],
      'confirmed_keywords': ['Terraform', 'Kubernetes'],
    });
    expect(pushedRoute, '/cv/501');
  });

  testWidgets('Skip proceeds with null gapAnswers and dismiss cancels',
      (tester) async {
    AppLocale.languageCode.value = 'en';
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = _FakeCvApi(payload: _samplePayload());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cvApiServiceProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('Generated CV Page')),
          ),
          home: AnalysisResultScreen(analysis: _analysis()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // First tap -> dismiss via close button -> no generation call.
    await tester.tap(find.byType(SubmitButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sheet-close')));
    await tester.pumpAndSettle();
    expect(api.generateCalls, 0);

    // Second tap -> Skip -> generates with null gapAnswers.
    await tester.tap(find.byType(SubmitButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(EnhancementGapsSheet.skipButtonKey));
    await tester.pumpAndSettle();
    expect(api.generateCalls, 1);
    expect(api.lastGapAnswers, isNull);
  });

  testWidgets('falls back seamlessly when fetch fails or returns empty gaps',
      (tester) async {
    AppLocale.languageCode.value = 'en';

    for (final throwOnFetch in [false, true]) {
      final api = _FakeCvApi(payload: null, throwOnFetch: throwOnFetch);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [cvApiServiceProvider.overrideWithValue(api)],
          child: MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('Generated CV Page')),
            ),
            home: AnalysisResultScreen(analysis: _analysis()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(SubmitButton));
      await tester.pumpAndSettle();

      expect(find.byKey(EnhancementGapsSheet.sheetKey), findsNothing);
      expect(api.generateCalls, 1);
      expect(api.lastGapAnswers, isNull);
    }
  });
}
