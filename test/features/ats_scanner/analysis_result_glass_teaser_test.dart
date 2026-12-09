import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/recommendations_tab.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/score_tab.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/premium/premium_ui.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_segmented_control.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

final _easternDigits = RegExp('[٠-٩۰-۹]');

CvAnalysis _lockedAnalysis({
  int hiddenKeywords = 7,
  int hiddenWeaknesses = 4,
  int hiddenStrengths = 3,
  int hiddenQuickWins = 5,
  int hiddenAiFeedback = 2,
}) =>
    CvAnalysis.fromJson({
      'id': 42,
      'target_job_title': 'Senior Flutter & Backend Engineer',
      'score_total': 76,
      'grade': 'B',
      'job_match': 68,
      'keyword_source': 'job_description',
      'ai_status': 'completed',
      'strengths': ['Strong Dart & Flutter architecture'],
      'weaknesses': [
        {
          'priority': 'high',
          'issue': 'Missing quantified delivery metrics',
          'fix': 'Add measurable latency and adoption outcomes.',
        },
      ],
      'keywords_found': ['Flutter', 'Dart', 'REST API'],
      'keywords_missing': ['Kubernetes', 'GraphQL'],
      'quick_wins': ['Highlight CI/CD automation impact'],
      'criteria': [
        {'key': 'keywords', 'label': 'Keywords', 'score': 7, 'max': 10},
        {'key': 'structure', 'label': 'Structure', 'score': 8, 'max': 10},
      ],
      'access': {
        'is_locked': true,
        'hidden_total': hiddenKeywords +
            hiddenWeaknesses +
            hiddenStrengths +
            hiddenQuickWins +
            hiddenAiFeedback,
        'hidden': {
          'keywords_missing': hiddenKeywords,
          'weaknesses': hiddenWeaknesses,
          'strengths': hiddenStrengths,
          'quick_wins': hiddenQuickWins,
          'ai_feedback': hiddenAiFeedback,
        },
      },
    });

Widget _app(
  Widget home, {
  required bool arabic,
  required bool dark,
  bool reduceMotion = false,
  double textScale = 1.0,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: dark
          ? AppTheme.darkFor(arabic: arabic)
          : AppTheme.lightFor(arabic: arabic),
      locale: Locale(arabic ? 'ar' : 'en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduceMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  tearDown(() => AppLocale.languageCode.value = 'en');

  group('Liquid Glass locked teaser on AnalysisResultScreen', () {
    for (final arabic in [false, true]) {
      for (final dark in [false, true]) {
        final mode = '${arabic ? 'ar' : 'en'} ${dark ? 'dark' : 'light'}';

        testWidgets('$mode: GlassSurface teaser meets strict AA contrast',
            (tester) async {
          AppLocale.languageCode.value = arabic ? 'ar' : 'en';
          tester.view.physicalSize = const Size(1080, 4200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final analysis = _lockedAnalysis();
          await tester.pumpWidget(_app(
            AnalysisResultScreen(analysis: analysis),
            arabic: arabic,
            dark: dark,
          ));
          await tester.pumpAndSettle();

          // ScoreTab locked missing-keywords teaser uses GlassSurface.
          final scoreTeaser = find.byType(HiddenItemsNote);
          expect(scoreTeaser, findsOneWidget);
          final scoreGlass = tester.widget<GlassSurface>(find.descendant(
            of: scoreTeaser,
            matching: find.byKey(HiddenItemsNote.glassKey),
          ));
          expect(scoreGlass.borderRadius, AppRadius.cardAll);
          expect(scoreGlass.elevated, isTrue);
          expect(scoreGlass.showBorder, isTrue);
          expect(find.byKey(HiddenItemsNote.unlockKey), findsOneWidget);
          expect(
            find.descendant(
              of: scoreTeaser,
              matching: find.byKey(PremiumChip.chipKey),
            ),
            findsOneWidget,
          );

          expectAllTextAa('$mode score tab glass teaser');
          expectAllIconsAa('$mode score tab glass teaser');

          // RecommendationsTab locked teasers (weaknesses, strengths,
          // quick wins, and AI feedback).
          final l = AppLocalizations.of(tester.element(find.byType(ScoreTab)));
          await tester.tap(find.descendant(
            of: find.byType(AppSegmentedTabBar),
            matching: find.text(l.atsTabRecommendations),
          ));
          await tester.pumpAndSettle();

          expect(find.byType(RecommendationsTab).hitTestable(), findsOneWidget);
          final recTeasers = find.descendant(
            of: find.byType(RecommendationsTab),
            matching: find.byType(HiddenItemsNote),
          );
          expect(recTeasers, findsNWidgets(4));
          for (final element in find
              .descendant(
                of: recTeasers,
                matching: find.byType(GlassSurface),
              )
              .evaluate()) {
            final glass = element.widget as GlassSurface;
            expect(glass.borderRadius, AppRadius.cardAll);
            expect(glass.elevated, isTrue);
            expect(glass.showBorder, isTrue);
          }

          expectAllTextAa('$mode recommendations tab glass teasers');
          expectAllIconsAa('$mode recommendations tab glass teasers');

          // Digits stay Latin across all painted text.
          for (final paragraph
              in tester.allRenderObjects.whereType<RenderParagraph>()) {
            final text = paragraph.text.toPlainText();
            expect(
              _easternDigits.hasMatch(text),
              isFalse,
              reason: '"$text" ($mode)',
            );
          }
        });

        testWidgets('$mode: zero overflow at 320px width and 2.0x text scale',
            (tester) async {
          AppLocale.languageCode.value = arabic ? 'ar' : 'en';
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final errors = <FlutterErrorDetails>[];
          final previousHandler = FlutterError.onError;
          FlutterError.onError = errors.add;
          addTearDown(() => FlutterError.onError = previousHandler);

          await tester.pumpWidget(_app(
            AnalysisResultScreen(analysis: _lockedAnalysis()),
            arabic: arabic,
            dark: dark,
            textScale: 2.0,
          ));
          await tester.pumpAndSettle();

          // Scroll through ScoreTab to materialize the locked teaser.
          await tester.drag(
            find.byKey(const ValueKey('analysis-score-tab-list')),
            const Offset(0, -1200),
          );
          await tester.pumpAndSettle();
          expect(errors, isEmpty, reason: '$mode score tab overflow');

          // Switch to RecommendationsTab and scroll through all locked cards.
          final l = AppLocalizations.of(
              tester.element(find.byType(AnalysisResultScreen)));
          await tester.tap(find.descendant(
            of: find.byType(AppSegmentedTabBar),
            matching: find.text(l.atsTabRecommendations),
          ));
          await tester.pumpAndSettle();

          await tester.drag(
            find.descendant(
              of: find.byType(RecommendationsTab),
              matching: find.byType(ListView),
            ),
            const Offset(0, -1200),
          );
          await tester.pumpAndSettle();
          expect(errors, isEmpty, reason: '$mode recommendations overflow');
        });
      }
    }

    testWidgets('reduced motion snaps score header and locked teasers at once',
        (tester) async {
      AppLocale.languageCode.value = 'en';
      tester.view.physicalSize = const Size(1080, 4200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(
        AnalysisResultScreen(
          analysis: _lockedAnalysis(),
          justScanned: true,
          previousScore: 60,
        ),
        arabic: false,
        dark: false,
        reduceMotion: true,
      ));
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(ScoreTab.heroKey), findsOneWidget);
      expect(find.byKey(HiddenItemsNote.glassKey), findsOneWidget);
      expect(find.byType(MotionReveal), findsWidgets);
      expect(find.byType(MotionMorph), findsWidgets);
    });
  });
}
