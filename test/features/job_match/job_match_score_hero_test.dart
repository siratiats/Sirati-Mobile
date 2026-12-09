import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/job_match/domain/job_match.dart';
import 'package:sirati/features/job_match/presentation/job_match_result_screen.dart';
import 'package:sirati/features/job_match/presentation/job_match_screen.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_score_hero.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_suggestion_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';

import '../../support/contrast_probe.dart';
import '../../support/non_text_contrast.dart';
import 'job_match_test_support.dart';

final _easternDigits = RegExp('[٠-٩۰-۹]');

void _expectLatinDigits(WidgetTester tester, String label) {
  for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
    final s = p.text.toPlainText();
    expect(_easternDigits.hasMatch(s), isFalse, reason: '"$s" ($label)');
  }
}

void main() {
  tearDown(() => AppLocale.languageCode.value = 'en');

  group('JobMatchScoreProjection invariants', () {
    test('monotonic, bounded in [baseScore, 100], and respects applied edits',
        () {
      final rng = Random(2026);
      for (var i = 0; i < 40; i++) {
        final score = rng.nextInt(101);
        final missingCount = rng.nextInt(5);
        final missing = [for (var m = 0; m < missingCount; m++) 'Skill$m'];
        final suggestionCount = rng.nextInt(5);
        final suggestions = [
          for (var s = 0; s < suggestionCount; s++)
            suggestionJson(
              'k$s',
              after: 'Experience with Skill$s and analytics',
              jdTerms: ['Skill$s'],
            ),
        ];
        final match = JobMatch.fromJson(
          matchJson(
            score: score,
            missing: missing,
            suggestions: suggestions,
          ),
        );

        final allProj = JobMatchScoreProjection.compute(match);
        expect(allProj.baseScore, score);
        expect(allProj.projectedScore, inInclusiveRange(score, 100));
        expect(allProj.hasPreview, suggestionCount > 0);
        if (suggestionCount == 0 || score == 100) {
          expect(allProj.delta, 0);
        } else {
          expect(allProj.delta, greaterThanOrEqualTo(1));
        }

        // Partition invariant: every missing keyword is either added or remains.
        final missingLower = {for (final m in missing) m.toLowerCase()};
        final remainingLower = {
          for (final r in allProj.remainingMissingKeywords) r.toLowerCase(),
        };
        final addedLower = {
          for (final a in allProj.addedKeywords) a.toLowerCase(),
        };
        expect(remainingLower.intersection(addedLower), isEmpty);
        expect(
          missingLower.difference(remainingLower).difference(addedLower),
          isEmpty,
        );

        // Selecting a subset yields a bounded projection.
        if (match.suggestions.isNotEmpty) {
          final subset = [match.suggestions.first];
          final subProj =
              JobMatchScoreProjection.compute(match, selected: subset);
          expect(subProj.usingSelectedOnly, isTrue);
          expect(subProj.projectedScore, inInclusiveRange(score, 100));
          expect(
            subProj.projectedScore,
            lessThanOrEqualTo(allProj.projectedScore),
          );
        }

        // Already-applied suggestions produce no preview.
        final allApplied = JobMatch.fromJson(
          matchJson(
            score: score,
            missing: missing,
            suggestions: suggestions,
            applied: [for (var s = 0; s < suggestionCount; s++) 'k$s'],
          ),
        );
        final appliedProj = JobMatchScoreProjection.compute(allApplied);
        expect(appliedProj.hasPreview, isFalse);
        expect(appliedProj.delta, 0);
      }
    });
  });

  group('Score Jump Hero, Before/After toggle & GlassSurface dock', () {
    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final label = '$language/${dark ? 'dark' : 'light'}';

        testWidgets(
            '$label: interactive Before/After toggle, GlassSurface dock & AA contrast at 320px 2.0x',
            (tester) async {
          tester.view.physicalSize = const Size(320, 720);
          tester.view.devicePixelRatio = 1.0;
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          final api = FakeJobMatchApi()
            ..createResponses.add(
              matchJson(
                score: 68,
                found: const ['SQL', 'Excel'],
                missing: const ['Power BI', 'Python'],
                suggestions: [
                  suggestionJson(
                    's1',
                    before: 'Excel reports',
                    after: 'Excel, Power BI dashboards',
                    jdTerms: const ['Power BI'],
                  ),
                  suggestionJson(
                    's2',
                    section: 'summary',
                    before: 'Data analyst',
                    after: 'Data analyst skilled in Python and Power BI',
                    jdTerms: const ['Python'],
                  ),
                ],
              ),
            );

          await pumpJobMatch(
            tester,
            api: api,
            auth: FakeAuth(subscription()),
            language: language,
            theme: dark
                ? AppTheme.darkFor(arabic: language == 'ar')
                : AppTheme.lightFor(arabic: language == 'ar'),
          );
          await enterJob(tester);
          await tapVisible(tester, find.byKey(JobMatchScreen.submitKey));
          await settle(tester);

          expect(find.byType(JobMatchResultScreen), findsOneWidget);
          expect(find.byType(JobMatchScoreHero), findsOneWidget);
          expect(find.byKey(JobMatchScoreHero.deltaBadgeKey), findsOneWidget);
          expect(
            find.byKey(JobMatchScoreHero.previewToggleKey),
            findsOneWidget,
          );
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is GlassSurface && w.key == JobMatchResultScreen.applyBarKey,
            ),
            findsOneWidget,
          );

          // Before mode: original score 68, no added keywords section yet.
          final ringBefore = tester
              .widget<CustomPaint>(find.byKey(AnimatedScoreRing.ringKey))
              .painter! as AnimatedScoreRingPainter;
          expect(ringBefore.progress, closeTo(0.68, 1e-6));
          expect(find.byKey(JobMatchResultScreen.addedKeywordsKey), findsNothing);
          expectAllTextAa('$label before');
          expectAllIconsNonTextAa('$label before');
          _expectLatinDigits(tester, '$label before');

          // Toggle to After mode -> ring jumps, added keywords highlight via MotionMorph.
          await tapVisible(tester, find.byKey(JobMatchScoreHero.previewAfterKey));
          await settle(tester);

          final ringAfter = tester
              .widget<CustomPaint>(find.byKey(AnimatedScoreRing.ringKey))
              .painter! as AnimatedScoreRingPainter;
          expect(ringAfter.progress, greaterThan(0.68));
          await revealPhoneWidget(
            tester,
            find.byKey(JobMatchResultScreen.addedKeywordsKey),
          );
          expect(
            find.byKey(JobMatchResultScreen.addedKeywordsKey),
            findsOneWidget,
          );
          expectAllTextAa('$label after');
          expectAllIconsNonTextAa('$label after');
          _expectLatinDigits(tester, '$label after');

          // Select a suggestion -> GlassSurface dock shows projected jump pill & enables CTA.
          await tapVisible(
            tester,
            find.byKey(JobMatchSuggestionCard.checkboxKey('s1')),
          );
          await settle(tester);
          expect(
            tester
                .widget<ElevatedButton>(find.byKey(const ValueKey('jm-apply')))
                .enabled,
            isTrue,
          );
          expectAllTextAa('$label selected');
          expectAllIconsNonTextAa('$label selected');
          _expectLatinDigits(tester, '$label selected');

          // Strict contrast on delta badge tokens in both themes.
          final c = tester.element(find.byType(JobMatchResultScreen)).sirati;
          expect(
            AppContrast.ratio(c.onSuccessContainer, c.successLight),
            greaterThanOrEqualTo(4.5),
            reason: '$label delta badge AA',
          );
          expect(
            AppContrast.ratio(c.onBrandSurface, c.brandSurface),
            greaterThanOrEqualTo(4.5),
            reason: '$label active toggle pill AA',
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('reduced motion snaps Before -> After immediately with no tickers',
        (tester) async {
      useTallView(tester);
      final match = JobMatch.fromJson(
        matchJson(
          score: 70,
          missing: const ['Power BI'],
          suggestions: [
            suggestionJson('s1', jdTerms: const ['Power BI']),
          ],
        ),
      );
      final projection = JobMatchScoreProjection.compute(match);
      var mode = JobMatchPreviewMode.before;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: JobMatchScoreHero(
                match: match,
                projection: projection,
                mode: mode,
                onModeChanged: (next) => setState(() => mode = next),
              ),
            ),
          ),
        ),
      );

      expect(tester.hasRunningAnimations, isFalse);
      await tester.tap(find.byKey(JobMatchScoreHero.previewAfterKey));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);

      final settled = tester
          .widget<CustomPaint>(find.byKey(AnimatedScoreRing.ringKey))
          .painter! as AnimatedScoreRingPainter;
      expect(
        settled.progress,
        closeTo(projection.projectedScore / 100, 1e-6),
      );
      expect(
        find.text('${projection.projectedScore}'),
        findsOneWidget,
      );
    });
  });
}
