import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/application/enhancement_gaps_draft_store.dart';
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

EnhancementGapsPayload _pivotPayload({int analysisId = 202}) =>
    EnhancementGapsPayload.fromJson({
      'analysis_id': analysisId,
      'current_score': 52,
      'estimated_max_score': 82,
      'skip_ceiling_score': 64,
      'career_pivot': {
        'is_pivot': true,
        'source_category': 'ecommerce',
        'target_category': 'pharmacy',
        'source_label_ar': 'التجارة الإلكترونية',
        'source_label_en': 'E-commerce',
        'target_label_ar': 'الصيدلة',
        'target_label_en': 'Pharmacy',
        'transferable_keywords': [
          'Inventory Management',
          'Quality Assurance',
          'Regulatory Compliance',
        ],
      },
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
          'id': 'career_pivot.confirm',
          'type': 'career_pivot_confirm',
          'title_ar': 'أكد مهاراتك القابلة للنقل',
          'title_en': 'Confirm your transferable skills',
          'hint_ar': 'اختر المهارات التي تدعم تحوّلك المهني',
          'hint_en': 'Select skills that bridge your transition',
          'estimated_points': 5,
          'required': false,
          'context': 'E-commerce -> Pharmacy',
          'options': [
            'Inventory Management',
            'Quality Assurance',
            'Regulatory Compliance',
          ],
        },
      ],
    });

CvAnalysis _analysis({int id = 202}) => CvAnalysis.fromJson({
      'id': id,
      'target_job_title': 'Clinical Pharmacist',
      'score_total': 52,
      'grade': 'C',
      'job_match': 48,
      'keyword_source': 'job_description',
      'ai_status': 'completed',
      'strengths': ['Strong operational accuracy'],
      'weaknesses': const [],
      'keywords_found': ['Inventory Management'],
      'keywords_missing': ['GMP', 'Dispensing'],
      'quick_wins': ['Highlight pharmacy degree and transferable skills'],
      'criteria': [
        {'label': 'Keywords', 'score': 9, 'max': 30},
      ],
    });

GeneratedCv _generatedCv() => GeneratedCv.fromJson({
      'id': 808,
      'full_name': 'Faisal Alqahtani',
      'target_job_title': 'Clinical Pharmacist',
      'language': 'en',
      'generated_markdown': '## Summary\nPharmacist bridging operations.',
      'email': 'faisal@example.test',
      'phone': '+966501119999',
      'ai_status': 'completed',
      'score_total': 80,
      'grade': 'A',
    });

class _FakePivotApi extends CvApiService {
  _FakePivotApi(this.payload);

  final EnhancementGapsPayload payload;
  Map<String, dynamic>? lastGapAnswers;

  @override
  Future<EnhancementGapsPayload> fetchEnhancementGaps(int analysisId) async =>
      payload;

  @override
  Future<GeneratedCv> generateCvFromAnalysis({
    required int analysisId,
    required Map<String, dynamic> overrides,
    Map<String, dynamic>? gapAnswers,
    String? idempotencyKey,
  }) async {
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

  group('EnhancementGapsDraftStore', () {
    test('saves, loads, and clears per-analysis drafts cleanly', () async {
      const store = EnhancementGapsDraftStore();

      expect(await store.load(10), isNull);

      const draft = EnhancementGapsDraft(
        inputs: {
          'gap_linkedin': 'https://linkedin.com/in/candidate',
          'gap_dates': '2020 - 2024',
        },
        selectedKeywords: ['Terraform', 'Docker'],
        transferableSkills: ['Inventory Management', 'Quality Assurance'],
      );
      await store.save(10, draft);

      final loaded = await store.load(10);
      expect(loaded, isNotNull);
      expect(loaded!.inputs, draft.inputs);
      expect(loaded.selectedKeywords, draft.selectedKeywords);
      expect(loaded.transferableSkills, draft.transferableSkills);
      expect(await store.load(99), isNull);

      await store.clear(10);
      expect(await store.load(10), isNull);
    });

    test('removes storage key when saving an empty draft', () async {
      const store = EnhancementGapsDraftStore();
      await store.save(
        15,
        const EnhancementGapsDraft(inputs: {'gap_linkedin': 'https://a.test'}),
      );
      expect(await store.load(15), isNotNull);

      await store.save(15, const EnhancementGapsDraft());
      expect(await store.load(15), isNull);
    });
  });

  for (final locale in ['en', 'ar']) {
    final arabic = locale == 'ar';
    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets(
        'renders career-pivot banner and transferable chips with AA contrast ($locale, $mode)',
        (tester) async {
          AppLocale.languageCode.value = locale;
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final payload = _pivotPayload();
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

          final banner = find.byKey(EnhancementGapsSheet.careerPivotBannerKey);
          expect(banner, findsOneWidget);
          expect(
            Directionality.of(tester.element(banner)),
            arabic ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(
            find.byKey(
              EnhancementGapsSheet.transferableSkillChipKey(
                'Inventory Management',
              ),
            ),
            findsOneWidget,
          );

          expectAllTextAa('career pivot sheet $locale $mode');
        },
      );
    }
  }

  testWidgets(
      'restores saved draft on reopen, submits career-pivot answers, and clears draft on success',
      (tester) async {
    AppLocale.languageCode.value = 'en';
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const store = EnhancementGapsDraftStore();
    final api = _FakePivotApi(_pivotPayload(analysisId: 202));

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
          home: AnalysisResultScreen(analysis: _analysis(id: 202)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open sheet, enter partial answers, then dismiss without submitting.
    await tester.tap(find.byType(SubmitButton));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(EnhancementGapsSheet.gapInputKey('gap_linkedin')),
      'https://linkedin.com/in/faisal',
    );
    await tester.tap(
      find.byKey(
        EnhancementGapsSheet.transferableSkillChipKey('Quality Assurance'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('sheet-close')));
    await tester.pumpAndSettle();

    // Draft must be persisted in SharedPreferences.
    final persisted = await store.load(202);
    expect(persisted, isNotNull);
    expect(persisted!.inputs['gap_linkedin'], 'https://linkedin.com/in/faisal');
    expect(persisted.transferableSkills, ['Quality Assurance']);

    // Reopen sheet: saved draft must be restored automatically.
    await tester.tap(find.byType(SubmitButton));
    await tester.pumpAndSettle();

    final restoredField = tester.widget<TextField>(
      find.byKey(EnhancementGapsSheet.gapInputKey('gap_linkedin')),
    );
    expect(restoredField.controller!.text, 'https://linkedin.com/in/faisal');

    final restoredChip = tester.widget<FilterChip>(
      find.byKey(
        EnhancementGapsSheet.transferableSkillChipKey('Quality Assurance'),
      ),
    );
    expect(restoredChip.selected, isTrue);

    // Submit -> verifies career_pivot_confirmed & transferable_skills sent,
    // and draft is cleared once ImprovedCvReady completes.
    await tester.tap(find.byKey(EnhancementGapsSheet.generateButtonKey));
    await tester.pumpAndSettle();

    expect(api.lastGapAnswers, {
      'linkedin': 'https://linkedin.com/in/faisal',
      'transferable_skills': ['Quality Assurance'],
      'career_pivot_confirmed': true,
    });
    expect(await store.load(202), isNull);
  });
}
