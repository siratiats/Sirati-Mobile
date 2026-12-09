import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/shared/services/local_session_cleanup.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/motion/ai_specular_pass.dart';

Widget _host({
  required Widget child,
  bool disableAnimations = false,
  TextDirection direction = TextDirection.ltr,
  bool dark = false,
}) {
  return MaterialApp(
    theme: dark
        ? AppTheme.darkFor(arabic: direction == TextDirection.rtl)
        : AppTheme.lightFor(arabic: direction == TextDirection.rtl),
    builder: (context, inner) => Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
        ),
        child: inner!,
      ),
    ),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  late bool prevAmbientEnabled;

  setUp(() {
    prevAmbientEnabled = AmbientMotion.enabled.value;
    AmbientMotion.enabled.value = true;
    OneShotSpecularPass.resetSessionCacheForTesting();
  });

  tearDown(() {
    AmbientMotion.enabled.value = prevAmbientEnabled;
    OneShotSpecularPass.resetSessionCacheForTesting();
  });

  group('OneShotSpecularPass', () {
    testWidgets('plays once on mount, settles after 650ms, and never loops',
        (tester) async {
      await tester.pumpWidget(
        _host(
          child: OneShotSpecularPass(
            borderRadius: AppRadius.cardAll,
            child: const SizedBox(
              width: 240,
              height: 120,
              child: Text('AI Card'),
            ),
          ),
        ),
      );

      final state = tester.state<OneShotSpecularPassState>(
        find.byType(OneShotSpecularPass),
      );
      expect(state.passCount, 1);
      expect(state.isAnimating, isTrue);

      // Mid-flight: specular CustomPaint overlay is actively painting.
      await tester.pump(const Duration(milliseconds: 220));
      expect(state.isAnimating, isTrue);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsOneWidget);

      // After full duration (650ms): completes cleanly and removes overlay.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(state.isAnimating, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsNothing);
      expect(find.text('AI Card'), findsOneWidget);

      // Zero infinite loops: advancing several seconds stays idle.
      await tester.pump(const Duration(seconds: 10));
      expect(state.passCount, 1);
      expect(state.isAnimating, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('re-triggers only when passKey changes', (tester) async {
      Widget buildWithKey(Object keyVal) => _host(
            child: OneShotSpecularPass(
              passKey: keyVal,
              borderRadius: AppRadius.cardAll,
              child: const SizedBox(width: 240, height: 120),
            ),
          );

      await tester.pumpWidget(buildWithKey('before'));
      final state = tester.state<OneShotSpecularPassState>(
        find.byType(OneShotSpecularPass),
      );
      expect(state.passCount, 1);
      await tester.pumpAndSettle();
      expect(state.isAnimating, isFalse);

      // Rebuilding with the same passKey must NOT re-trigger.
      await tester.pumpWidget(buildWithKey('before'));
      expect(state.passCount, 1);
      expect(state.isAnimating, isFalse);

      // Changing passKey triggers a fresh single pass.
      await tester.pumpWidget(buildWithKey('after'));
      expect(state.passCount, 2);
      expect(state.isAnimating, isTrue);
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsOneWidget);

      await tester.pumpAndSettle();
      expect(state.isAnimating, isFalse);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsNothing);
      expect(state.passCount, 2);
    });

    testWidgets('skips completely when MotionSettings.reduce is true',
        (tester) async {
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: const OneShotSpecularPass(
            passKey: 'v1',
            child: SizedBox(width: 200, height: 100, child: Text('Reduced')),
          ),
        ),
      );

      final state = tester.state<OneShotSpecularPassState>(
        find.byType(OneShotSpecularPass),
      );
      expect(state.passCount, 0);
      expect(state.isAnimating, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsNothing);

      // Changing passKey while reduced motion is enabled also skips.
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: const OneShotSpecularPass(
            passKey: 'v2',
            child: SizedBox(width: 200, height: 100, child: Text('Reduced')),
          ),
        ),
      );
      expect(state.passCount, 0);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsNothing);
    });

    testWidgets('skips when AmbientMotion.enabled is false and stops mid-flight',
        (tester) async {
      AmbientMotion.enabled.value = false;

      await tester.pumpWidget(
        _host(
          child: const OneShotSpecularPass(
            passKey: 'k1',
            child: SizedBox(width: 200, height: 100),
          ),
        ),
      );

      final state = tester.state<OneShotSpecularPassState>(
        find.byType(OneShotSpecularPass),
      );
      expect(state.passCount, 0);
      expect(tester.hasRunningAnimations, isFalse);

      // Enable decorative motion and change passKey to start a pass.
      AmbientMotion.enabled.value = true;
      await tester.pumpWidget(
        _host(
          child: const OneShotSpecularPass(
            passKey: 'k2',
            child: SizedBox(width: 200, height: 100),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(state.isAnimating, isTrue);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsOneWidget);

      // Disabling decorative motion mid-flight stops immediately.
      AmbientMotion.enabled.value = false;
      await tester.pump();
      expect(state.isAnimating, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byKey(OneShotSpecularPass.sheenKey), findsNothing);
    });

    testWidgets('disposes cleanly mid-flight with zero leaked tickers',
        (tester) async {
      await tester.pumpWidget(
        _host(
          child: const OneShotSpecularPass(
            child: SizedBox(width: 240, height: 120),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester
            .state<OneShotSpecularPassState>(find.byType(OneShotSpecularPass))
            .isAnimating,
        isTrue,
      );

      // Unmount while the animation controller is actively ticking.
      await tester.pumpWidget(_host(child: const SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sweeps leading-to-trailing in both LTR and RTL',
        (tester) async {
      Future<(double earlyX, double lateX, TextDirection paintedDir)> sample(
        TextDirection direction,
      ) async {
        await tester.pumpWidget(
          _host(
            direction: direction,
            child: OneShotSpecularPass(
              borderRadius: AppRadius.cardAll,
              child: const SizedBox(width: 300, height: 120),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 80));
        final earlyPainter = tester
            .widget<CustomPaint>(find.byKey(OneShotSpecularPass.sheenKey))
            .painter! as OneShotSpecularPainter;
        final earlyX = earlyPainter.bandCenterX(300);

        await tester.pump(const Duration(milliseconds: 240));
        final latePainter = tester
            .widget<CustomPaint>(find.byKey(OneShotSpecularPass.sheenKey))
            .painter! as OneShotSpecularPainter;
        final lateX = latePainter.bandCenterX(300);

        await tester.pumpAndSettle();
        return (earlyX, lateX, latePainter.textDirection);
      }

      final (ltrEarly, ltrLate, ltrDir) = await sample(TextDirection.ltr);
      expect(ltrDir, TextDirection.ltr);
      expect(ltrLate, greaterThan(ltrEarly));

      // Unmount between samples so mount pass triggers freshly for RTL.
      await tester.pumpWidget(_host(child: const SizedBox.shrink()));

      final (rtlEarly, rtlLate, rtlDir) = await sample(TextDirection.rtl);
      expect(rtlDir, TextDirection.rtl);
      expect(rtlLate, lessThan(rtlEarly));

      // Mirror symmetry invariant across arbitrary widths and progress points.
      for (final width in [120.0, 320.0, 640.0]) {
        for (final p in [0.1, 0.35, 0.7, 0.95]) {
          final ltr = OneShotSpecularPainter(
            progress: p,
            textDirection: TextDirection.ltr,
            borderRadius: BorderRadius.zero,
            color: Colors.white,
            maxOpacity: 0.2,
          ).bandCenterX(width);
          final rtl = OneShotSpecularPainter(
            progress: p,
            textDirection: TextDirection.rtl,
            borderRadius: BorderRadius.zero,
            color: Colors.white,
            maxOpacity: 0.2,
          ).bandCenterX(width);
          expect(ltr + rtl, closeTo(width, 1e-6));
        }
      }
    });

    testWidgets(
      'sessionKey gates specular sheen to once per session across remounts and '
      'passKey updates, and resets cleanly for testing',
      (tester) async {
        Widget buildSessionCard({
          required String sessionKey,
          Object? passKey,
          bool disableAnimations = false,
        }) =>
            _host(
              disableAnimations: disableAnimations,
              child: OneShotSpecularPass(
                sessionKey: sessionKey,
                passKey: passKey,
                borderRadius: AppRadius.cardAll,
                child: const SizedBox(width: 240, height: 120),
              ),
            );

        // When motion is disabled on first mount, sessionKey is NOT consumed.
        await tester.pumpWidget(
          buildSessionCard(
            sessionKey: 'ai-cv-42',
            passKey: 'v1',
            disableAnimations: true,
          ),
        );
        expect(
          tester
              .state<OneShotSpecularPassState>(find.byType(OneShotSpecularPass))
              .passCount,
          0,
        );

        // Unmount and remount with motion enabled -> plays once.
        await tester.pumpWidget(_host(child: const SizedBox.shrink()));
        await tester.pumpWidget(
          buildSessionCard(sessionKey: 'ai-cv-42', passKey: 'v1'),
        );
        final firstState = tester.state<OneShotSpecularPassState>(
          find.byType(OneShotSpecularPass),
        );
        expect(firstState.passCount, 1);
        expect(firstState.isAnimating, isTrue);
        await tester.pumpAndSettle();

        // Changing passKey while sessionKey stays the same must NOT replay.
        await tester.pumpWidget(
          buildSessionCard(sessionKey: 'ai-cv-42', passKey: 'v2'),
        );
        expect(firstState.passCount, 1);
        expect(firstState.isAnimating, isFalse);

        // Unmount and remount with same sessionKey -> still gated.
        await tester.pumpWidget(_host(child: const SizedBox.shrink()));
        await tester.pumpWidget(
          buildSessionCard(sessionKey: 'ai-cv-42', passKey: 'v3'),
        );
        final remountState = tester.state<OneShotSpecularPassState>(
          find.byType(OneShotSpecularPass),
        );
        expect(remountState.passCount, 0);
        expect(remountState.isAnimating, isFalse);

        // A new sessionKey plays once.
        await tester.pumpWidget(
          buildSessionCard(sessionKey: 'ai-cv-99', passKey: 'v1'),
        );
        expect(remountState.passCount, 1);
        await tester.pumpAndSettle();

        // Flipping back to an already-claimed sessionKey (A -> B -> A) must NOT replay.
        await tester.pumpWidget(
          buildSessionCard(sessionKey: 'ai-cv-42', passKey: 'v4'),
        );
        expect(remountState.passCount, 1);

        // LocalSessionCleanup clears MotionSessionCache so a second account
        // receives fresh intro & specular passes after logout.
        MotionSessionCache.homeIntroPlayed = true;
        await LocalSessionCleanup(
          clearToken: () {},
          clearSession: () {},
          clearCaches: () {},
          wipeStorage: () {},
          forgetDevice: () {},
          clearAnalytics: () {},
        ).run();
        expect(MotionSessionCache.homeIntroPlayed, isFalse);
        await tester.pumpWidget(_host(child: const SizedBox.shrink()));
        await tester.pumpWidget(
          buildSessionCard(sessionKey: 'ai-cv-42', passKey: 'v1'),
        );
        expect(
          tester
              .state<OneShotSpecularPassState>(find.byType(OneShotSpecularPass))
              .passCount,
          1,
        );
        await tester.pumpAndSettle();
      },
    );
  });
}
