import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/app_list_tile.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

Widget _app(
  Widget child, {
  bool reduce = false,
  TextDirection direction = TextDirection.ltr,
}) =>
    MaterialApp(
      theme: AppTheme.lightFor(arabic: direction == TextDirection.rtl),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: Directionality(
          textDirection: direction,
          child: inner!,
        ),
      ),
      home: Scaffold(body: Center(child: child)),
    );

Transform _iconTransform(WidgetTester tester, Key iconKey) =>
    tester.widget<Transform>(
      find.descendant(
        of: find.byKey(iconKey),
        matching: find.byType(Transform),
      ),
    );

void main() {
  setUp(MotionTurns.reset);

  test('SiratiIcon3d.educationAtsGuide follows educationInterview', () {
    const values = SiratiIcon3d.values;
    final interviewIndex = values.indexOf(SiratiIcon3d.educationInterview);
    expect(values[interviewIndex + 1], SiratiIcon3d.educationAtsGuide);
    expect(
      SiratiIcon3d.educationAtsGuide.assetPath,
      'assets/icons_3d/education_ats_guide.webp',
    );
  });

  group('tab visibility and TabVisitScope', () {
    testWidgets(
      'Icon3d inside inactive MotionTabStack tab defers mount float until '
      'active, and replays on TabVisitScope revisit',
      (tester) async {
        const hiddenKey = ValueKey('hidden-icon3d');
        const activeKey = ValueKey('active-icon3d');

        Widget tabs(int index) => _app(
              MotionTabStack(
                currentIndex: index,
                children: const [
                  Icon3d(SiratiIcon3d.createCv, key: activeKey),
                  Icon3d(
                    SiratiIcon3d.educationCourses,
                    key: hiddenKey,
                    delay: Duration(milliseconds: 80),
                  ),
                ],
              ),
            );

        await tester.pumpWidget(tabs(0));
        await tester.pump(const Duration(milliseconds: 16));

        final activeState =
            tester.state<Icon3dState>(find.byKey(activeKey, skipOffstage: false));
        final hiddenState =
            tester.state<Icon3dState>(find.byKey(hiddenKey, skipOffstage: false));

        expect(activeState.isFloating, isTrue);
        expect(hiddenState.isFloating, isFalse);
        expect(hiddenState.isWaiting, isTrue);

        // Even well past the stagger delay and first tab's float, the hidden
        // tab's icon must not start while TickerMode is disabled.
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 100));
          expect(hiddenState.isFloating, isFalse);
        }
        await tester.pumpAndSettle();
        expect(activeState.isFloating, isFalse);
        expect(hiddenState.isFloating, isFalse);

        // Switching to tab 1 enables TickerMode, triggering its stagger + float.
        await tester.pumpWidget(tabs(1));
        await tester.pump(const Duration(milliseconds: 100));
        expect(hiddenState.isFloating, isTrue);

        await tester.pumpAndSettle();
        expect(hiddenState.isFloating, isFalse);

        // Quick switch away and back (before staleAfter) must NOT replay.
        await tester.pumpWidget(tabs(0));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpWidget(tabs(1));
        await tester.pump(const Duration(milliseconds: 100));
        expect(hiddenState.isFloating, isFalse);

        // Leaving for staleAfter and returning increments TabVisitScope -> replays.
        await tester.pumpWidget(tabs(0));
        await tester.pump(MotionTabStack.staleAfter);
        await tester.pumpWidget(tabs(1));
        await tester.pump(const Duration(milliseconds: 100));
        expect(hiddenState.isFloating, isTrue);

        await tester.pumpAndSettle();
        expect(hiddenState.isFloating, isFalse);
      },
    );

    testWidgets(
      'hiding an Icon3d mid-delay cancels its timer and replays when shown',
      (tester) async {
        const iconKey = ValueKey('delayed-icon3d');

        Widget build({required bool visible}) => _app(
              TickerMode(
                enabled: visible,
                child: const Icon3d(
                  SiratiIcon3d.createCv,
                  key: iconKey,
                  delay: Duration(milliseconds: 200),
                ),
              ),
            );

        await tester.pumpWidget(build(visible: true));
        await tester.pump(const Duration(milliseconds: 50));
        final state = tester.state<Icon3dState>(find.byKey(iconKey));
        expect(state.isFloating, isFalse);

        // Hide before the 200ms timer fires.
        await tester.pumpWidget(build(visible: false));
        await tester.pump(const Duration(milliseconds: 400));
        expect(state.isFloating, isFalse);

        // Show again: the deferred float runs once the 200ms delay completes.
        await tester.pumpWidget(build(visible: true));
        await tester.pump(const Duration(milliseconds: 220));
        expect(state.isFloating, isTrue);

        await tester.pumpAndSettle();
        expect(state.isFloating, isFalse);
      },
    );

    testWidgets(
      'TabVisitScope increment replays Icon3d directly',
      (tester) async {
        const iconKey = ValueKey('visit-icon3d');

        Widget build(int visit) => _app(
              TabVisitScope(
                visit: visit,
                child: const Icon3d(SiratiIcon3d.jobMatch, key: iconKey),
              ),
            );

        await tester.pumpWidget(build(0));
        await tester.pump(const Duration(milliseconds: 16));
        final state = tester.state<Icon3dState>(find.byKey(iconKey));
        expect(state.isFloating, isTrue);

        await tester.pumpAndSettle();
        expect(state.isFloating, isFalse);

        await tester.pumpWidget(build(1));
        await tester.pump(const Duration(milliseconds: 16));
        expect(state.isFloating, isTrue);

        await tester.pumpAndSettle();
        expect(state.isFloating, isFalse);
      },
    );
  });

  group('press physics and reduced motion', () {
    testWidgets(
      'Icon3d under IconPressScope applies 3D perspective press transform '
      'and settles cleanly',
      (tester) async {
        const iconKey = ValueKey('press-icon3d');
        final pressed = ValueNotifier<bool>(false);
        addTearDown(pressed.dispose);

        await tester.pumpWidget(
          _app(
            IconPressScope(
              pressed: pressed,
              child: const Icon3d(
                SiratiIcon3d.atsScanner,
                key: iconKey,
                animate: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final restMatrix = _iconTransform(tester, iconKey).transform;
        expect(restMatrix, Matrix4.identity());

        pressed.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));

        final pressedMatrix = _iconTransform(tester, iconKey).transform;
        // Perspective entry (row 3, col 2 -> scaled by cos(0.08)) and rotateX
        // contribution at (row 3, col 1 -> sin(0.08) * 0.0015) are non-zero.
        expect(pressedMatrix.entry(3, 2), greaterThan(0.001));
        expect(pressedMatrix.entry(3, 1), greaterThan(0.0));
        // Scale compression (< 1) and downward press translation (> 0).
        expect(pressedMatrix.entry(0, 0), closeTo(0.90, 0.01));
        expect(pressedMatrix.entry(1, 3), closeTo(2.5, 0.05));

        pressed.value = false;
        await tester.pumpAndSettle();

        final settledMatrix = _iconTransform(tester, iconKey).transform;
        expect(settledMatrix, Matrix4.identity());
        expect(
          tester.state<Icon3dState>(find.byKey(iconKey)).isPressing,
          isFalse,
        );
      },
    );

    testWidgets(
      'reduced motion disables float, revisit replay, and press transform',
      (tester) async {
        const iconKey = ValueKey('reduce-icon3d');
        final pressed = ValueNotifier<bool>(false);
        addTearDown(pressed.dispose);

        Widget build(int visit) => _app(
              TabVisitScope(
                visit: visit,
                child: IconPressScope(
                  pressed: pressed,
                  child: const Icon3d(
                    SiratiIcon3d.proRosette,
                    key: iconKey,
                  ),
                ),
              ),
              reduce: true,
            );

        await tester.pumpWidget(build(0));
        await tester.pump(const Duration(milliseconds: 16));
        final state = tester.state<Icon3dState>(find.byKey(iconKey));
        expect(state.isFloating, isFalse);
        expect(tester.hasRunningAnimations, isFalse);
        expect(_iconTransform(tester, iconKey).transform, Matrix4.identity());

        await tester.pumpWidget(build(1));
        await tester.pump(const Duration(milliseconds: 16));
        expect(state.isFloating, isFalse);

        pressed.value = true;
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 30));
          expect(state.isPressing, isFalse);
          expect(_iconTransform(tester, iconKey).transform, Matrix4.identity());
        }
        pressed.value = false;
        await tester.pumpAndSettle();
      },
    );
  });

  group('MotionTurns coordination', () {
    testWidgets(
      'shares turn budget across LivelyIcon and Icon3d (max 2 concurrent)',
      (tester) async {
        await tester.pumpWidget(
          _app(
            const Row(
              children: [
                LivelyIcon(
                  Icons.star,
                  key: ValueKey('lively-0'),
                  life: IconLife.float,
                  plays: 1,
                ),
                Icon3d(
                  SiratiIcon3d.createCv,
                  key: ValueKey('icon3d-1'),
                ),
                Icon3d(
                  SiratiIcon3d.atsScanner,
                  key: ValueKey('icon3d-2'),
                ),
                LivelyIcon(
                  Icons.bolt,
                  key: ValueKey('lively-3'),
                  life: IconLife.float,
                  plays: 1,
                ),
              ],
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));

        final l0 = tester.state<LivelyIconState>(find.byKey(const ValueKey('lively-0')));
        final i1 = tester.state<Icon3dState>(find.byKey(const ValueKey('icon3d-1')));
        final i2 = tester.state<Icon3dState>(find.byKey(const ValueKey('icon3d-2')));
        final l3 = tester.state<LivelyIconState>(find.byKey(const ValueKey('lively-3')));

        final activeCount = [l0.isMoving, i1.isFloating, i2.isFloating, l3.isMoving]
            .where((x) => x)
            .length;
        expect(activeCount, MotionTurns.max);
        expect(i2.isWaiting, isTrue);
        expect(l3.isWaiting, isTrue);

        await tester.pumpAndSettle();
        expect(l0.isMoving, isFalse);
        expect(i1.isFloating, isFalse);
        expect(i2.isFloating, isFalse);
        expect(l3.isMoving, isFalse);
      },
    );

    testWidgets(
      'staggered Icon3d timers queuing in MotionTurns settle cleanly with '
      'pumpAndSettle',
      (tester) async {
        await tester.pumpWidget(
          _app(
            const Row(
              children: [
                Icon3d(
                  SiratiIcon3d.createCv,
                  key: ValueKey('wave-0'),
                  delay: Duration(milliseconds: 60),
                ),
                Icon3d(
                  SiratiIcon3d.atsScanner,
                  key: ValueKey('wave-1'),
                  delay: Duration(milliseconds: 120),
                ),
                Icon3d(
                  SiratiIcon3d.jobMatch,
                  key: ValueKey('wave-2'),
                  delay: Duration(milliseconds: 180),
                ),
                Icon3d(
                  SiratiIcon3d.myCvsFolder,
                  key: ValueKey('wave-3'),
                  delay: Duration(milliseconds: 240),
                ),
              ],
            ),
          ),
        );

        // Advance past the stagger timers so later icons queue from Timer
        // callbacks between frames, then settle completely.
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (var i = 0; i < 4; i++) {
          final state = tester.state<Icon3dState>(
            find.byKey(ValueKey('wave-$i')),
          );
          expect(state.isFloating, isFalse);
          expect(state.isWaiting, isFalse);
        }
      },
    );
  });

  group('AppListTile IconPressHost', () {
    testWidgets(
      'tappable grouped AppListTile provides IconPressHost while static row '
      'does not',
      (tester) async {
        const tapKey = ValueKey('tappable-tile');
        const staticKey = ValueKey('static-tile');

        await tester.pumpWidget(
          _app(
            AppListSection(
              children: [
                AppListTile(
                  key: tapKey,
                  leadingIcon: Icons.tune,
                  title: 'Tappable row',
                  onTap: () {},
                ),
                const AppListTile(
                  key: staticKey,
                  leadingIcon: Icons.info_outline,
                  title: 'Static row',
                  showChevron: false,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(tapKey),
            matching: find.byType(IconPressHost),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(staticKey),
            matching: find.byType(IconPressHost),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'standalone tappable AppListTile paints surface on Material so InkWell '
      'splash is not occluded',
      (tester) async {
        const tileKey = ValueKey('standalone-tile');
        await tester.pumpWidget(
          _app(
            AppListTile(
              key: tileKey,
              leadingIcon: Icons.tune,
              title: 'Standalone',
              onTap: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final material = tester.widget<Material>(
          find.descendant(
            of: find.byKey(tileKey),
            matching: find.byType(Material),
          ),
        );
        expect(material.color, isNot(Colors.transparent));
        expect(material.clipBehavior, Clip.antiAlias);

        final inkWell = find.descendant(
          of: find.byKey(tileKey),
          matching: find.byType(InkWell),
        );
        expect(inkWell, findsOneWidget);
        final innerContainer = tester.widget<Container>(
          find
              .descendant(
                of: inkWell,
                matching: find.byType(Container),
              )
              .first,
        );
        expect(innerContainer.decoration, isNull);
      },
    );
  });

  group('lifecycle and motion invariants', () {
    test('MotionTurns promotes waiting owner synchronously when scheduler is idle',
        () {
      final a = Object();
      final b = Object();
      final c = Object();
      var startedC = false;

      expect(MotionTurns.request(a, () {}), isTrue);
      expect(MotionTurns.request(b, () {}), isTrue);
      expect(MotionTurns.request(c, () => startedC = true), isFalse);
      expect(MotionTurns.isWaiting(c), isTrue);

      MotionTurns.release(a);
      expect(startedC, isTrue);
      expect(MotionTurns.isWaiting(c), isFalse);

      MotionTurns.release(b);
      MotionTurns.release(c);
    });

    testWidgets(
      'LivelyIcon stops animating and releases MotionTurns when reduced motion '
      'toggles on mid-flight',
      (tester) async {
        const key = ValueKey('lively-reduce-toggle');

        Widget build({required bool reduce}) => _app(
              const LivelyIcon(
                Icons.star,
                key: key,
                life: IconLife.float,
                plays: 2,
              ),
              reduce: reduce,
            );

        await tester.pumpWidget(build(reduce: false));
        await tester.pump(const Duration(milliseconds: 50));
        final state = tester.state<LivelyIconState>(find.byKey(key));
        expect(state.isMoving, isTrue);

        await tester.pumpWidget(build(reduce: true));
        await tester.pump();
        expect(state.isMoving, isFalse);
        expect(state.isWaiting, isFalse);
      },
    );

    testWidgets(
      'Icon3d and LivelyIcon reset press transform when IconPressScope is '
      'removed or TickerMode turns off while pressed',
      (tester) async {
        const icon3dKey = ValueKey('scope-swap-3d');
        const livelyKey = ValueKey('scope-swap-lively');
        final pressed = ValueNotifier<bool>(false);
        addTearDown(pressed.dispose);

        Widget build({required bool withScope, required bool tickersOn}) {
          const content = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon3d(SiratiIcon3d.createCv, key: icon3dKey, animate: false),
              LivelyIcon(
                Icons.bolt,
                key: livelyKey,
                life: IconLife.none,
              ),
            ],
          );
          return _app(
            TickerMode(
              enabled: tickersOn,
              child: withScope
                  ? IconPressScope(pressed: pressed, child: content)
                  : content,
            ),
          );
        }

        await tester.pumpWidget(build(withScope: true, tickersOn: true));
        pressed.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        expect(
          _iconTransform(tester, icon3dKey).transform,
          isNot(Matrix4.identity()),
        );

        // Removing IconPressScope resets press state cleanly.
        await tester.pumpWidget(build(withScope: false, tickersOn: true));
        await tester.pump();
        expect(
          _iconTransform(tester, icon3dKey).transform,
          Matrix4.identity(),
        );

        // Re-attach, press again, then disable TickerMode.
        await tester.pumpWidget(build(withScope: true, tickersOn: true));
        await tester.pump(const Duration(milliseconds: 180));
        await tester.pumpWidget(build(withScope: true, tickersOn: false));
        await tester.pump();
        expect(
          _iconTransform(tester, icon3dKey).transform,
          Matrix4.identity(),
        );
      },
    );

    testWidgets(
      'Icon3d press release rebounds with elastic overshoot (> 1.0 scale) '
      'before settling at identity',
      (tester) async {
        const iconKey = ValueKey('elastic-3d');
        final pressed = ValueNotifier<bool>(false);
        addTearDown(pressed.dispose);

        await tester.pumpWidget(
          _app(
            IconPressScope(
              pressed: pressed,
              child: const Icon3d(
                SiratiIcon3d.atsScanner,
                key: iconKey,
                animate: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        pressed.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        pressed.value = false;
        var maxScale = 0.0;
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final s = _iconTransform(tester, iconKey).transform.entry(0, 0);
          if (s > maxScale) maxScale = s;
        }
        expect(maxScale, greaterThan(1.0));

        await tester.pumpAndSettle();
        expect(_iconTransform(tester, iconKey).transform, Matrix4.identity());
      },
    );

    testWidgets(
      'Icon3d and LivelyIcon report isWaiting == false when hidden with '
      'non-animating configuration',
      (tester) async {
        const icon3dKey = ValueKey('hidden-static-3d');
        const livelyKey = ValueKey('hidden-static-lively');

        await tester.pumpWidget(
          _app(
            const TickerMode(
              enabled: false,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon3d(SiratiIcon3d.createCv, key: icon3dKey, animate: false),
                  LivelyIcon(
                    Icons.star,
                    key: livelyKey,
                    life: IconLife.none,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(
          tester.state<Icon3dState>(find.byKey(icon3dKey)).isWaiting,
          isFalse,
        );
        expect(
          tester.state<LivelyIconState>(find.byKey(livelyKey)).isWaiting,
          isFalse,
        );
      },
    );
  });
}
