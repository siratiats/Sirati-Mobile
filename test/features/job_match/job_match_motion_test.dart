import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/features/job_match/presentation/job_match_result_screen.dart';
import 'package:sirati/features/job_match/presentation/job_match_screen.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/non_text_contrast.dart';
import 'job_match_test_support.dart';

Widget _reducedHost(Widget child, {String language = 'en'}) {
  return MaterialApp(
    theme: AppTheme.lightFor(arabic: language == 'ar'),
    locale: Locale(language),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: widget!,
    ),
    home: child,
  );
}

void main() {
  setUp(ErrorShake.reset);

  group('JobMatchScoreRing motion & contrast invariants', () {
    for (final reduce in [false, true]) {
      testWidgets('reduce=$reduce: settles cleanly and keeps score text intact',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (_, child) => MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: RepaintBoundary(key: phonePaintKey, child: child!),
            ),
            home: Scaffold(
              body: Center(
                child: ColoredBox(
                  color: SiratiColors.light.surface,
                  child: const Padding(
                    padding: EdgeInsets.all(20),
                    child: JobMatchScoreRing(score: 72),
                  ),
                ),
              ),
            ),
          ),
        );

        // Deterministic score text is immediately visible (required by 200ms checks).
        expect(find.text('72'), findsOneWidget);
        if (reduce) {
          expect(tester.hasRunningAnimations, isFalse);
        } else {
          await tester.pump(const Duration(milliseconds: 150));
          final painter = tester
              .widget<CustomPaint>(find.byKey(AnimatedScoreRing.ringKey))
              .painter! as AnimatedScoreRingPainter;
          expect(painter.progress, greaterThan(0));
          expect(painter.progress, lessThan(0.72));
          await tester.pumpAndSettle();
        }

        final settled = tester
            .widget<CustomPaint>(find.byKey(AnimatedScoreRing.ringKey))
            .painter! as AnimatedScoreRingPainter;
        expect(settled.progress, closeTo(0.72, 1e-6));
        expect(settled.strokeCap, StrokeCap.butt);
        expect(
          await expectRenderedControlsAa(tester, 'score ring reduce=$reduce'),
          1,
        );
      });
    }
  });

  group('JobMatch form & result motion', () {
    for (final language in ['en', 'ar']) {
      testWidgets(
          '$language: invalid submit shakes once and expands inline notice',
          (tester) async {
        useTallView(tester);
        final api = FakeJobMatchApi()
          ..cvs = [savedCv(1), savedCv(2, title: 'Analyst')];
        await pumpJobMatch(
          tester,
          api: api,
          auth: FakeAuth(subscription()),
          language: language,
        );

        await tapVisible(tester, find.byKey(JobMatchScreen.submitKey));
        await tester.pump(const Duration(milliseconds: 50));

        final shaking = tester
            .stateList<ErrorShakeState>(find.byType(ErrorShake))
            .where((s) => s.shaking)
            .toList();
        expect(shaking, hasLength(1));

        await settle(tester);
        expect(find.byKey(const ValueKey('jm-input-error')), findsOneWidget);

        // Now fix description and trigger CV pick error.
        await enterJob(tester);
        await tapVisible(tester, find.byKey(JobMatchScreen.submitKey));
        await settle(tester);
        expect(find.byKey(const ValueKey('jm-pick-error')), findsOneWidget);
      });
    }

    final completionCases = <({
      String name,
      Map<String, dynamic> response,
      bool expectEmptyRegion,
      bool expectMotionReveal,
    })>[
      (
        name: 'empty suggestions',
        response: matchJson(suggestions: []),
        expectEmptyRegion: false,
        expectMotionReveal: true,
      ),
      (
        name: 'single short suggestion',
        response: matchJson(suggestions: [suggestionJson('s1')]),
        expectEmptyRegion: false,
        expectMotionReveal: true,
      ),
      (
        name: 'three suggestions',
        response: matchJson(),
        expectEmptyRegion: false,
        expectMotionReveal: true,
      ),
      (
        name: 'ai failed',
        response: matchJson(aiStatus: 'failed'),
        expectEmptyRegion: false,
        expectMotionReveal: false,
      ),
      (
        name: 'ai not configured',
        response: matchJson(aiStatus: 'not_configured'),
        expectEmptyRegion: false,
        expectMotionReveal: false,
      ),
      (
        name: 'completed without feedback',
        response: {...matchJson(suggestions: []), 'ai_feedback': null},
        expectEmptyRegion: true,
        expectMotionReveal: false,
      ),
    ];

    for (final c in completionCases) {
      testWidgets(
        'pending skeleton transitions cleanly without dead space (${c.name})',
        (tester) async {
          useTallView(tester);
          final api = FakeJobMatchApi()
            ..createResponses.add(matchJson(aiStatus: 'queued'))
            ..fetchResponses.add(c.response);
          await pumpJobMatch(
            tester,
            api: api,
            auth: FakeAuth(subscription()),
            schedule: const [Duration(seconds: 1)],
          );
          await enterJob(tester);
          await tapVisible(tester, find.byKey(JobMatchScreen.submitKey));
          await settle(tester);

          expect(find.byType(JobMatchResultScreen), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('jm-suggestions-skeleton')),
              matching: find.byType(AppSkeleton),
            ),
            findsNWidgets(5),
          );
          final keywordsBefore = tester.getRect(
            find.byKey(const ValueKey('jm-keywords-card')),
          );
          final regionTopBefore = tester
              .getRect(find.byKey(const ValueKey('jm-suggestions-region')))
              .top;

          // Poll completes: skeleton unmounts; anchors above stay fixed on every frame.
          await tester.pump(const Duration(seconds: 1));
          expect(
            find.byKey(const ValueKey('jm-suggestions-skeleton')),
            findsNothing,
          );
          final keywordsAfterPoll = tester.getRect(
            find.byKey(const ValueKey('jm-keywords-card')),
          );
          final regionTopAfterPoll = tester
              .getRect(find.byKey(const ValueKey('jm-suggestions-region')))
              .top;
          // When no Before/After toggle is added to the hero card above,
          // the poll completion itself must not shift anything above the region.
          final hasPreviewSuggestions = c.name == 'single short suggestion' ||
              c.name == 'three suggestions';
          if (!hasPreviewSuggestions) {
            expect(keywordsAfterPoll, keywordsBefore, reason: c.name);
            expect(regionTopAfterPoll, regionTopBefore, reason: c.name);
          }
          for (var i = 0; i < 24; i++) {
            expect(
              tester.getRect(find.byKey(const ValueKey('jm-keywords-card'))),
              keywordsAfterPoll,
              reason: '${c.name} frame $i shifted keywords above region',
            );
            expect(
              tester
                  .getRect(find.byKey(const ValueKey('jm-suggestions-region')))
                  .top,
              regionTopAfterPoll,
              reason: '${c.name} frame $i shifted region top',
            );
            await tester.pump(const Duration(milliseconds: 16));
          }

          if (c.expectMotionReveal) {
            expect(find.byType(MotionReveal), findsWidgets);
          }

          final region = tester.getRect(
            find.byKey(const ValueKey('jm-suggestions-region')),
          );
          final nextInsight =
              find.byKey(const ValueKey('jm-insights-summary')).evaluate().isNotEmpty
                  ? find.byKey(const ValueKey('jm-insights-summary'))
                  : find.byKey(const ValueKey('jm-insights-strengths'));
          final nextRect = tester.getRect(nextInsight);

          // No dead space: next section starts directly at region bottom.
          expect(nextRect.top, closeTo(region.bottom, 0.5), reason: c.name);

          if (c.expectEmptyRegion) {
            expect(region.height, closeTo(0.0, 0.5), reason: c.name);
            final keywordsCard = tester.getRect(
              find.byKey(const ValueKey('jm-keywords-card')),
            );
            expect(
              nextRect.top,
              closeTo(keywordsCard.bottom + AppSpacing.md, 0.5),
              reason: c.name,
            );
          } else {
            // Content-fit: region hugs its last visible child + AppSpacing.md.
            final regionFinder =
                find.byKey(const ValueKey('jm-suggestions-region'));
            final cards = find.descendant(
              of: regionFinder,
              matching: find.byType(JobMatchSection),
            );
            final notices = find.descendant(
              of: regionFinder,
              matching: find.byType(JobMatchNotice),
            );
            final lastBottom = [
              for (final el in cards.evaluate())
                (el.renderObject! as RenderBox)
                    .localToGlobal(Offset(0, (el.renderObject! as RenderBox).size.height))
                    .dy,
              for (final el in notices.evaluate())
                (el.renderObject! as RenderBox)
                    .localToGlobal(Offset(0, (el.renderObject! as RenderBox).size.height))
                    .dy,
            ].reduce((a, b) => a > b ? a : b);
            expect(
              region.bottom - lastBottom,
              closeTo(AppSpacing.md, 0.5),
              reason: '${c.name} must not leave dead space below last child',
            );
          }
        },
      );
    }

    testWidgets(
      'reduced motion collapses jm-suggestions-region in a single pump',
      (tester) async {
        useTallView(tester);
        final api = FakeJobMatchApi()
          ..createResponses.add(matchJson(aiStatus: 'queued'))
          ..fetchResponses.add(matchJson(suggestions: []));
        await pumpJobMatch(
          tester,
          api: api,
          auth: FakeAuth(subscription()),
          disableAnimations: true,
          schedule: const [Duration(seconds: 1)],
        );
        await enterJob(tester);
        await tapVisible(tester, find.byKey(JobMatchScreen.submitKey));
        await settle(tester);

        await tester.pump(const Duration(seconds: 1));
        final region = tester.getRect(
          find.byKey(const ValueKey('jm-suggestions-region')),
        );
        final header = tester.getRect(
          find.byKey(const ValueKey('jm-suggestions-header')),
        );
        final summary = tester.getRect(
          find.byKey(const ValueKey('jm-insights-summary')),
        );
        expect(region.bottom - header.bottom, closeTo(AppSpacing.md, 0.5));
        expect(summary.top, closeTo(region.bottom, 0.5));
      },
    );

    testWidgets('JobMatchSection reduced motion snaps without running tickers',
        (tester) async {
      await tester.pumpWidget(
        _reducedHost(
          const Scaffold(
            body: JobMatchSection(
              highlighted: true,
              child: Text('Highlighted'),
            ),
          ),
        ),
      );
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('Highlighted'), findsOneWidget);
    });
  });
}
