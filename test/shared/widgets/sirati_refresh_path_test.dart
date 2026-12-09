import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/sirati_refresh_indicator.dart';

double _totalPathLength(Path path) {
  var total = 0.0;
  for (final metric in path.computeMetrics()) {
    total += metric.length;
  }
  return total;
}

Widget _wrap(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.lightFor(arabic: false),
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: inner!,
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  final haptics = <String>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('SiratiRefreshMarkPainter path-drawn progress', () {
    test('extractProgressivePath scales monotonically from 0.0 to 1.0', () {
      const size = Size.square(SiratiRefreshIndicator.size);
      final fullPath = SiratiRefreshMarkPainter.buildEmblemPath(size);
      final fullLength = _totalPathLength(fullPath);
      expect(fullLength, greaterThan(0));

      // Boundary clamping below 0 and above 1.
      expect(
        _totalPathLength(
          SiratiRefreshMarkPainter.extractProgressivePath(fullPath, -0.5),
        ),
        0.0,
      );
      expect(
        _totalPathLength(
          SiratiRefreshMarkPainter.extractProgressivePath(fullPath, 0.0),
        ),
        0.0,
      );
      expect(
        _totalPathLength(
          SiratiRefreshMarkPainter.extractProgressivePath(fullPath, 1.5),
        ),
        closeTo(fullLength, 1e-3),
      );

      var previous = 0.0;
      for (final p in const [0.1, 0.25, 0.5, 0.75, 0.9, 1.0]) {
        final len = _totalPathLength(
          SiratiRefreshMarkPainter.extractProgressivePath(fullPath, p),
        );
        expect(len, greaterThan(previous));
        expect(len, closeTo(fullLength * p, 1e-2));
        previous = len;
      }
    });

    test('paints cleanly across pull, spin, tick, and reduced motion states',
        () {
      const size = Size.square(SiratiRefreshIndicator.size);
      final states = [
        for (final fill in const [0.0, 0.35, 0.7, 1.0])
          SiratiRefreshMarkPainter(
            fill: fill,
            spinning: false,
            turn: 0,
            tick: 0,
            ink: Colors.teal,
            track: Colors.teal.withValues(alpha: 0.2),
            surface: Colors.white,
            shadow: const [BoxShadow(blurRadius: 4, color: Colors.black12)],
          ),
        SiratiRefreshMarkPainter(
          fill: 1,
          spinning: true,
          turn: 0.4,
          tick: 0,
          ink: Colors.teal,
          track: Colors.teal.withValues(alpha: 0.2),
          surface: Colors.white,
          shadow: const [],
        ),
        SiratiRefreshMarkPainter(
          fill: 1,
          spinning: true,
          turn: 0.4,
          tick: 0,
          reduceMotion: true,
          ink: Colors.teal,
          track: Colors.teal.withValues(alpha: 0.2),
          surface: Colors.white,
          shadow: const [],
        ),
        for (final tick in const [0.25, 0.6, 1.0])
          SiratiRefreshMarkPainter(
            fill: 1,
            spinning: false,
            turn: 0,
            tick: tick,
            ink: Colors.teal,
            track: Colors.teal.withValues(alpha: 0.2),
            surface: Colors.white,
            shadow: const [],
          ),
      ];

      for (final painter in states) {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        painter.paint(canvas, size);
        final picture = recorder.endRecording();
        picture.dispose();
      }
    });

    test('shouldRepaint detects visual property changes', () {
      SiratiRefreshMarkPainter make({
        double fill = 0.5,
        bool spinning = false,
        double turn = 0.0,
        double tick = 0.0,
        Color ink = Colors.teal,
        Color track = Colors.grey,
        Color surface = Colors.white,
        bool reduceMotion = false,
      }) =>
          SiratiRefreshMarkPainter(
            fill: fill,
            spinning: spinning,
            turn: turn,
            tick: tick,
            ink: ink,
            track: track,
            surface: surface,
            shadow: const [],
            reduceMotion: reduceMotion,
          );

      final base = make();
      expect(base.shouldRepaint(make()), isFalse);
      expect(base.shouldRepaint(make(fill: 0.8)), isTrue);
      expect(base.shouldRepaint(make(spinning: true)), isTrue);
      expect(base.shouldRepaint(make(turn: 0.2)), isTrue);
      expect(base.shouldRepaint(make(tick: 0.5)), isTrue);
      expect(base.shouldRepaint(make(ink: Colors.blue)), isTrue);
      expect(base.shouldRepaint(make(track: Colors.black12)), isTrue);
      expect(base.shouldRepaint(make(surface: Colors.black)), isTrue);
      expect(base.shouldRepaint(make(reduceMotion: true)), isTrue);
    });
  });

  group('SiratiRefreshIndicator integration', () {
    testWidgets(
      'pulls smoothly from 0..1, fires one armed haptic, and invokes onRefresh',
      (tester) async {
        final completer = Completer<void>();
        var refreshCalls = 0;

        await tester.pumpWidget(
          _wrap(
            SiratiRefreshIndicator(
              onRefresh: () {
                refreshCalls++;
                return completer.future;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        );

        final gesture = await tester.startGesture(const Offset(400, 200));
        var sawIntermediateFill = false;
        for (var i = 0; i < 30; i++) {
          await gesture.moveBy(const Offset(0, 12));
          await tester.pump(const Duration(milliseconds: 16));
          final mark = find.byKey(SiratiRefreshIndicator.markKey);
          if (mark.evaluate().isNotEmpty) {
            final painter =
                tester.widget<CustomPaint>(mark).painter! as SiratiRefreshMarkPainter;
            if (painter.fill > 0 && painter.fill < 1) {
              sawIntermediateFill = true;
            }
          }
        }

        expect(sawIntermediateFill, isTrue);
        expect(
          haptics.where((entry) => entry.contains('selection')),
          hasLength(1),
        );

        await gesture.up();
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(refreshCalls, 1);

        final loadingPainter = tester
            .widget<CustomPaint>(find.byKey(SiratiRefreshIndicator.markKey))
            .painter! as SiratiRefreshMarkPainter;
        expect(loadingPainter.spinning, isTrue);
        expect(loadingPainter.reduceMotion, isFalse);

        completer.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(SiratiRefreshIndicator.markKey), findsNothing);
      },
    );

    testWidgets(
      'respects reduced motion (steady arc, zero spin) while preserving onRefresh',
      (tester) async {
        final completer = Completer<void>();
        var refreshCalls = 0;

        await tester.pumpWidget(
          _wrap(
            SiratiRefreshIndicator(
              onRefresh: () {
                refreshCalls++;
                return completer.future;
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 1200),
                ],
              ),
            ),
            reduceMotion: true,
          ),
        );

        final gesture = await tester.startGesture(const Offset(400, 200));
        for (var i = 0; i < 30; i++) {
          await gesture.moveBy(const Offset(0, 12));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }

        expect(refreshCalls, 1);
        final painter = tester
            .widget<CustomPaint>(find.byKey(SiratiRefreshIndicator.markKey))
            .painter! as SiratiRefreshMarkPainter;
        expect(painter.reduceMotion, isTrue);
        expect(painter.spinning, isTrue);
        expect(painter.turn, 0.0);

        // Advancing time under reduced motion must not spin the arc.
        await tester.pump(const Duration(milliseconds: 400));
        final laterPainter = tester
            .widget<CustomPaint>(find.byKey(SiratiRefreshIndicator.markKey))
            .painter! as SiratiRefreshMarkPainter;
        expect(laterPainter.turn, 0.0);

        completer.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(SiratiRefreshIndicator.markKey), findsNothing);
      },
    );
  });
}
