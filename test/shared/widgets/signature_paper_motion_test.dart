import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/score_tab.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion/signature_paper_motion.dart';

import '../../support/contrast_probe.dart';

Widget _harness(
  Widget child, {
  bool english = true,
  bool dark = false,
  bool reduceMotion = false,
  double textScale = 1.0,
}) {
  AppLocale.languageCode.value = english ? 'en' : 'ar';
  final theme = dark
      ? AppTheme.darkFor(arabic: !english)
      : AppTheme.lightFor(arabic: !english);
  return MaterialApp(
    theme: theme,
    locale: Locale(english ? 'en' : 'ar'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: reduceMotion,
        textScaler: TextScaler.linear(textScale),
      ),
      child: Directionality(
        textDirection: english ? TextDirection.ltr : TextDirection.rtl,
        child: inner!,
      ),
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

CvAnalysis _analysisWithScore(int score) => CvAnalysis.fromJson({
      'id': 11,
      'target_job_title': 'Senior Product Engineer',
      'score_total': score,
      'grade': score >= 80 ? 'A' : 'B',
      'job_match': score,
      'ai_status': 'completed',
      'keywords_found': ['Flutter', 'Dart'],
      'keywords_missing': ['CI/CD'],
      'criteria': [
        {'key': 'keywords', 'label': 'Keywords', 'score': 8, 'max': 10},
      ],
    });

void main() {
  final haptics = <String>[];

  setUp(() {
    haptics.clear();
    AppLocale.languageCode.value = 'en';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments?.toString() ?? '');
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('PaperUnfoldTransition', () {
    testWidgets('unfolds on mount and replays on unfoldKey change',
        (tester) async {
      await tester.pumpWidget(_harness(
        const PaperUnfoldTransition(
          unfoldKey: 'classic',
          child: SizedBox(width: 240, height: 120, child: Text('CV Sheet')),
        ),
      ));

      expect(
        find.ancestor(
          of: find.text('CV Sheet'),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
      expect(tester.hasRunningAnimations, isTrue);

      // Mid-unfold has 2D scale (no 3D perspective/rotateX) and partial opacity.
      await tester.pump(const Duration(milliseconds: 100));
      final transform = tester.widget<Transform>(
        find
            .descendant(
              of: find.byType(PaperUnfoldTransition),
              matching: find.byType(Transform),
            )
            .first,
      );
      expect(transform.transform.entry(3, 2), 0.0);
      expect(transform.transform.entry(1, 2), 0.0);
      expect(transform.transform.entry(2, 1), 0.0);
      expect(
        transform.transform.entry(0, 0),
        inExclusiveRange(PaperUnfoldTransition.initialScale, 1.0),
      );
      final midOpacity = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byType(PaperUnfoldTransition),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(midOpacity.opacity, inExclusiveRange(0.0, 1.0));

      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);

      // Rebuilding with a new unfoldKey replays the unfold.
      await tester.pumpWidget(_harness(
        const PaperUnfoldTransition(
          unfoldKey: 'executive',
          child: SizedBox(width: 240, height: 120, child: Text('CV Sheet')),
        ),
      ));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('snaps immediately under reduced motion', (tester) async {
      await tester.pumpWidget(_harness(
        const PaperUnfoldTransition(
          unfoldKey: 'classic',
          child: Text('CV Sheet'),
        ),
        reduceMotion: true,
      ));
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.text('CV Sheet'), findsOneWidget);

      await tester.pumpWidget(_harness(
        const PaperUnfoldTransition(
          unfoldKey: 'modern',
          child: Text('CV Sheet'),
        ),
        reduceMotion: true,
      ));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('disposes cleanly mid-animation with zero pending timers',
        (tester) async {
      await tester.pumpWidget(_harness(
        const PaperUnfoldTransition(
          unfoldKey: 'classic',
          child: Text('CV Sheet'),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });
  });

  group('ExecutiveSealStamp', () {
    testWidgets('drops in once with ink-stamp physics and mediumImpact haptic',
        (tester) async {
      await tester.pumpWidget(_harness(const ExecutiveSealStamp()));

      expect(find.byKey(ExecutiveSealStamp.stampKey), findsOneWidget);
      expect(find.text('ATS Ready'), findsOneWidget);
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(
        haptics.where((h) => h.contains('mediumImpact')).length,
        1,
      );

      // Zero colored glow shadows on the stamp surface.
      final box = tester.widget<DecoratedBox>(
        find.byKey(ExecutiveSealStamp.stampKey),
      );
      final decoration = box.decoration as BoxDecoration;
      expect(decoration.boxShadow, isNull);
    });

    testWidgets('snaps under reduced motion without running animations or haptic',
        (tester) async {
      await tester.pumpWidget(_harness(
        const ExecutiveSealStamp(),
        reduceMotion: true,
      ));
      expect(find.byKey(ExecutiveSealStamp.stampKey), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      expect(haptics, isEmpty);
    });

    testWidgets('disposes cleanly mid-animation with zero pending timers',
        (tester) async {
      await tester.pumpWidget(_harness(const ExecutiveSealStamp()));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    for (final english in [true, false]) {
      for (final dark in [false, true]) {
        final label = '${english ? 'en' : 'ar'}/${dark ? 'dark' : 'light'}';
        testWidgets(
            '$label: strict WCAG AA >= 4.5:1 contrast and zero overflow at 320px + 2.0x text scale',
            (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(_harness(
            const ExecutiveSealStamp(),
            english: english,
            dark: dark,
            textScale: 2.0,
          ));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            find.text(english ? 'ATS Ready' : 'جاهزة لـ ATS'),
            findsOneWidget,
          );

          final colors = dark ? SiratiColors.dark : SiratiColors.light;
          final ratio = AppContrast.ratio(
            colors.onSuccessContainer,
            colors.successLight,
          );
          expect(ratio, greaterThanOrEqualTo(4.5));

          expectAllTextAa('ExecutiveSealStamp $label');
          expectAllIconsAa('ExecutiveSealStamp $label');
        });
      }
    }

    testWidgets(
        'ScoreTab renders ExecutiveSealStamp at >= 80 and omits at < 80, overflow-safe at 320px + 2.0x',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Boundary below threshold: 79 -> omitted.
      await tester.pumpWidget(_harness(
        ScoreTab(analysis: _analysisWithScore(79), english: true),
        english: true,
        textScale: 2.0,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(ExecutiveSealStamp.stampKey), findsNothing);

      // Boundary at threshold: 80 -> rendered in EN and AR without overflow.
      for (final english in [true, false]) {
        await tester.pumpWidget(_harness(
          ScoreTab(analysis: _analysisWithScore(80), english: english),
          english: english,
          textScale: 2.0,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(ExecutiveSealStamp.stampKey), findsOneWidget);
        expect(
          find.text(english ? 'ATS Ready' : 'جاهزة لـ ATS'),
          findsOneWidget,
        );
      }
    });
  });

  group('GeometricSparkBurst', () {
    testWidgets('is a complete no-op when trigger == 0', (tester) async {
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 240,
          height: 240,
          child: GeometricSparkBurst(trigger: 0),
        ),
      ));

      expect(tester.hasRunningAnimations, isFalse);
      expect(
        find.descendant(
          of: find.byType(GeometricSparkBurst),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    });

    testWidgets('fires 900ms burst when trigger increments and settles cleanly',
        (tester) async {
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 280,
          height: 280,
          child: GeometricSparkBurst(trigger: 0),
        ),
      ));
      expect(tester.hasRunningAnimations, isFalse);

      // Increment trigger 0 -> 1.
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 280,
          height: 280,
          child: GeometricSparkBurst(trigger: 1),
        ),
      ));
      expect(tester.hasRunningAnimations, isTrue);

      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.descendant(
          of: find.byType(GeometricSparkBurst),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );

      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);

      // Increment trigger 1 -> 2 replays.
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 280,
          height: 280,
          child: GeometricSparkBurst(trigger: 2),
        ),
      ));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('is a complete no-op under reduced motion even when triggered',
        (tester) async {
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 240,
          height: 240,
          child: GeometricSparkBurst(trigger: 0),
        ),
        reduceMotion: true,
      ));
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 240,
          height: 240,
          child: GeometricSparkBurst(trigger: 1),
        ),
        reduceMotion: true,
      ));

      expect(tester.hasRunningAnimations, isFalse);
      expect(
        find.descendant(
          of: find.byType(GeometricSparkBurst),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    });

    testWidgets('disposes cleanly mid-burst with zero pending timers',
        (tester) async {
      await tester.pumpWidget(_harness(
        const SizedBox(
          width: 240,
          height: 240,
          child: GeometricSparkBurst(trigger: 1),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });
  });
}
