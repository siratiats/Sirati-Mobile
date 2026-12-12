import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/ai_feedback_section.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/recommendations_tab.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_segmented_control.dart';

import '../../support/contrast_probe.dart';

CvAnalysis _analysis({
  Map<String, dynamic>? aiFeedback,
  int hiddenAiFeedback = 0,
}) =>
    CvAnalysis.fromJson({
      'id': 42,
      'target_job_title': 'Senior Platform Engineer',
      'score_total': 74,
      'grade': 'B',
      'job_match': 78,
      'keyword_source': 'job_description',
      'ai_status': 'completed',
      'strengths': ['Strong distributed systems background'],
      'weaknesses': [
        {
          'priority': 'high',
          'issue': 'Missing quantified latency impact',
          'fix': 'Add p99 latency and throughput improvements',
        },
      ],
      'keywords_found': ['Kubernetes', 'PostgreSQL'],
      'keywords_missing': ['Terraform'],
      'quick_wins': ['Surface cloud architecture metrics in the top third'],
      'criteria': [
        {'label': 'Keywords', 'score': 18, 'max': 25},
      ],
      if (aiFeedback != null) 'ai_feedback': aiFeedback,
      if (hiddenAiFeedback > 0)
        'access': {
          'hidden': {'ai_feedback': hiddenAiFeedback},
        },
    });

Map<String, dynamic> _fullFeedback({required bool arabic}) => arabic
    ? {
        'executive_summary':
            'سيرتك تُظهر خبرة هندسية متينة لكنها تحتاج ربط الإنجازات بأرقام قياس واضحة.',
        'top_priorities': [
          'أضف مؤشرات أداء قابلة للقياس في آخر وظيفتين',
          'أبرز خبرة Terraform و Kubernetes في الملخص',
        ],
        'rewritten_summary':
            'مهندس منصات سحابية بخبرة 6 سنوات في بناء أنظمة عالية التوافر وتقليل زمن الاستجابة بنسبة 35%.',
        'keyword_recommendations': ['Terraform', 'CI/CD', 'Observability'],
        'bullet_improvements': [
          {
            'before': 'إدارة خوادم الإنتاج والتطبيقات',
            'after':
                'أدرت بنية Kubernetes الإنتاجية لـ 18 خدمة مصغّرة مع توفر 99.95%',
            'reason': 'يضيف نطاق العمل ومؤشر الاعتمادية القابل للقياس',
          },
          {
            'before': null,
            'after': 'أتمتت خطوط النشر مما خفّض زمن الإطلاق من ساعتين إلى 12 دقيقة',
            'reason': 'نقطة مقترحة لإبراز أثر الأتمتة المباشر',
          },
        ],
        'warnings': [
          'تجنب الجداول المعقدة لأنها قد تربك قراءة أنظمة ATS',
        ],
      }
    : {
        'executive_summary':
            'Solid systems foundation, but experience bullets lack measurable business outcomes.',
        'top_priorities': [
          'Quantify reliability and latency gains across recent roles',
          'Surface Terraform and Kubernetes in the opening summary',
        ],
        'rewritten_summary':
            'Platform Engineer with 6+ years building fault-tolerant cloud infrastructure and cutting p99 latency by 35%.',
        'keyword_recommendations': ['Terraform', 'CI/CD', 'Observability'],
        'bullet_improvements': [
          {
            'before': 'Managed production servers and deployments',
            'after':
                'Operated Kubernetes production clusters for 18 microservices at 99.95% uptime',
            'reason': 'Adds concrete scale and a verifiable SLA metric',
          },
          {
            'before': null,
            'after':
                'Automated release pipelines, cutting deployment lead time from 2 hours to 12 minutes',
            'reason': 'Suggested bullet highlighting measurable delivery speed',
          },
        ],
        'warnings': [
          'Avoid multi-column tables that can scramble ATS text extraction',
        ],
      };

Future<void> _pumpRecommendations(
  WidgetTester tester, {
  required CvAnalysis analysis,
  required String localeCode,
  bool dark = false,
}) async {
  final arabic = localeCode == 'ar';
  AppLocale.languageCode.value = localeCode;
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: arabic)
            : AppTheme.lightFor(arabic: arabic),
        locale: Locale(localeCode),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AnalysisResultScreen(analysis: analysis),
      ),
    ),
  );
  await tester.pumpAndSettle();

  final l = AppLocalizations.of(
    tester.element(find.byType(AnalysisResultScreen)),
  );
  await tester.tap(
    find.descendant(
      of: find.byType(AppSegmentedTabBar),
      matching: find.text(l.atsTabRecommendations),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  String? copiedClipboardText;

  setUp(() {
    copiedClipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedClipboardText = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  for (final locale in ['en', 'ar']) {
    final arabic = locale == 'ar';

    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';

      testWidgets(
        'renders all aiFeedback sections with WCAG AA contrast ($locale, $mode)',
        (tester) async {
          final feedback = _fullFeedback(arabic: arabic);
          await _pumpRecommendations(
            tester,
            analysis: _analysis(aiFeedback: feedback),
            localeCode: locale,
            dark: dark,
          );

          expect(find.byType(RecommendationsTab).hitTestable(), findsOneWidget);
          expect(
            Directionality.of(tester.element(find.byType(AiFeedbackSection))),
            arabic ? TextDirection.rtl : TextDirection.ltr,
          );

          expect(
            find.byKey(AiFeedbackSection.executiveSummaryKey),
            findsOneWidget,
          );
          expect(
            find.byKey(AiFeedbackSection.topPrioritiesKey),
            findsOneWidget,
          );
          expect(
            find.byKey(AiFeedbackSection.rewrittenSummaryKey),
            findsOneWidget,
          );
          expect(
            find.byKey(AiFeedbackSection.keywordRecommendationsKey),
            findsOneWidget,
          );
          expect(
            find.byKey(AiFeedbackSection.bulletImprovementsKey),
            findsOneWidget,
          );
          expect(find.byKey(AiFeedbackSection.warningsKey), findsOneWidget);

          expect(
            find.text(feedback['executive_summary'] as String),
            findsOneWidget,
          );
          expect(
            find.text(feedback['rewritten_summary'] as String),
            findsOneWidget,
          );
          for (final priority in feedback['top_priorities'] as List<String>) {
            expect(find.text(priority), findsOneWidget);
          }
          for (final kw
              in feedback['keyword_recommendations'] as List<String>) {
            expect(find.text(kw), findsOneWidget);
          }
          for (final warning in feedback['warnings'] as List<String>) {
            expect(find.text(warning), findsOneWidget);
          }

          expectAllTextAa('ai feedback $locale $mode');
        },
      );
    }

    testWidgets(
      'copy rewritten summary copies text and shows confirmation ($locale)',
      (tester) async {
        final feedback = _fullFeedback(arabic: arabic);
        await _pumpRecommendations(
          tester,
          analysis: _analysis(aiFeedback: feedback),
          localeCode: locale,
        );

        final copyButton = find.byKey(AiFeedbackSection.copySummaryButtonKey);
        await tester.ensureVisible(copyButton);
        await tester.tap(copyButton);
        await tester.pumpAndSettle();

        expect(copiedClipboardText, feedback['rewritten_summary']);
        final l = AppLocalizations.of(
          tester.element(find.byType(AiFeedbackSection)),
        );
        expect(find.text(l.atsAiFeedbackSummaryCopied), findsOneWidget);
      },
    );
  }

  testWidgets('hides AI feedback cleanly when aiFeedback is null or empty',
      (tester) async {
    await _pumpRecommendations(
      tester,
      analysis: _analysis(aiFeedback: null),
      localeCode: 'en',
    );
    expect(find.byType(AiFeedbackSection), findsNothing);

    await _pumpRecommendations(
      tester,
      analysis: _analysis(aiFeedback: {
        'executive_summary': '   ',
        'top_priorities': <String>[],
        'rewritten_summary': null,
        'keyword_recommendations': <String>[],
        'bullet_improvements': <Map<String, dynamic>>[],
        'warnings': <String>[],
      }),
      localeCode: 'en',
    );
    expect(find.byKey(AiFeedbackSection.executiveSummaryKey), findsNothing);
    expect(find.byKey(AiFeedbackSection.topPrioritiesKey), findsNothing);
    expect(find.byKey(AiFeedbackSection.rewrittenSummaryKey), findsNothing);
    expect(find.byKey(AiFeedbackSection.bulletImprovementsKey), findsNothing);
    expect(find.byKey(AiFeedbackSection.warningsKey), findsNothing);
  });

  testWidgets('preserves HiddenItemsNote when hidden.aiFeedback > 0',
      (tester) async {
    await _pumpRecommendations(
      tester,
      analysis: _analysis(
        aiFeedback: {'executive_summary': 'Concise preview summary.'},
        hiddenAiFeedback: 3,
      ),
      localeCode: 'en',
    );

    expect(find.byKey(AiFeedbackSection.executiveSummaryKey), findsOneWidget);
    expect(find.byType(HiddenItemsNote), findsOneWidget);
  });
}
