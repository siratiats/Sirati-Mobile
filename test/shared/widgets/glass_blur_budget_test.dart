import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

int _enabledBackdropCount(WidgetTester tester) => tester
    .widgetList<BackdropFilter>(find.byType(BackdropFilter))
    .where((filter) => filter.enabled)
    .length;

bool _isSurfaceBlurring(WidgetTester tester, Key key) => tester
    .widgetList<BackdropFilter>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(BackdropFilter),
      ),
    )
    .any((filter) => filter.enabled);

Color _surfaceFillColor(WidgetTester tester, Key key) {
  final boxes = tester.widgetList<DecoratedBox>(
    find.descendant(
      of: find.byKey(key),
      matching: find.byType(DecoratedBox),
    ),
  );
  // The BackdropFilter's direct child DecoratedBox paints the surface fill.
  for (final box in boxes) {
    final dec = box.decoration;
    if (dec is BoxDecoration && dec.color != null) {
      return dec.color!;
    }
  }
  throw StateError('No fill DecoratedBox found inside GlassSurface($key)');
}

Widget _host(
  Widget child, {
  bool dark = false,
  bool arabic = false,
  bool reduceMotion = false,
  ScrollBehavior? scrollBehavior,
}) =>
    MaterialApp(
      theme: dark
          ? AppTheme.darkFor(arabic: arabic)
          : AppTheme.lightFor(arabic: arabic),
      locale: Locale(arabic ? 'ar' : 'en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      scrollBehavior: scrollBehavior ?? const SiratiScrollBehavior(),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: inner!,
      ),
      home: Scaffold(body: child),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GlassQuality.reset();
    GlassQuality.debugVisibleBlur = 0;
  });

  tearDown(() {
    GlassQuality.reset();
    GlassQuality.debugVisibleBlur = 0;
  });

  group('GlassQuality blur budget (<= 2 concurrent BackdropFilters)', () {
    test('maxConcurrentBlurs is 2', () {
      expect(GlassQuality.maxConcurrentBlurs, 2);
    });

    for (final count in [1, 2, 3, 5, 7]) {
      testWidgets(
        '$count mounted GlassSurfaces never exceed maxConcurrentBlurs',
        (tester) async {
          await tester.pumpWidget(
            _host(
              Column(
                children: [
                  for (var i = 0; i < count; i++)
                    GlassSurface(
                      key: ValueKey('pane-$i'),
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(width: 80, height: 32, child: Text('$i')),
                    ),
                ],
              ),
            ),
          );
          await tester.pump();

          final expectedActive = count < GlassQuality.maxConcurrentBlurs
              ? count
              : GlassQuality.maxConcurrentBlurs;
          expect(GlassQuality.activeBlurCount, expectedActive);
          expect(_enabledBackdropCount(tester), expectedActive);
          expect(
            _enabledBackdropCount(tester),
            lessThanOrEqualTo(GlassQuality.maxConcurrentBlurs),
          );

          // Even when suspended, surface fill color remains the glass fill
          // (not opaque solid) so visuals never flash opaque.
          for (var i = 0; i < count; i++) {
            expect(
              _surfaceFillColor(tester, ValueKey('pane-$i')),
              SiratiColors.light.glassFill,
            );
          }
        },
      );
    }

    testWidgets(
      'disposing or zeroing an active pane promotes a budget-suspended pane',
      (tester) async {
        var showFirst = true;
        late StateSetter rebuild;

        await tester.pumpWidget(
          _host(
            StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return Column(
                  children: [
                    if (showFirst)
                      GlassSurface(
                        key: const ValueKey('pane-0'),
                        borderRadius: BorderRadius.circular(16),
                        child: const SizedBox(width: 80, height: 32),
                      ),
                    GlassSurface(
                      key: const ValueKey('pane-1'),
                      borderRadius: BorderRadius.circular(16),
                      child: const SizedBox(width: 80, height: 32),
                    ),
                    GlassSurface(
                      key: const ValueKey('pane-2'),
                      borderRadius: BorderRadius.circular(16),
                      child: const SizedBox(width: 80, height: 32),
                    ),
                  ],
                );
              },
            ),
          ),
        );
        await tester.pump();

        expect(_isSurfaceBlurring(tester, const ValueKey('pane-0')), isTrue);
        expect(_isSurfaceBlurring(tester, const ValueKey('pane-1')), isTrue);
        expect(_isSurfaceBlurring(tester, const ValueKey('pane-2')), isFalse);
        expect(GlassQuality.activeBlurCount, 2);

        // Removing pane-0 frees a slot and pane-2 activates cleanly.
        rebuild(() => showFirst = false);
        await tester.pumpAndSettle();

        expect(_isSurfaceBlurring(tester, const ValueKey('pane-1')), isTrue);
        expect(_isSurfaceBlurring(tester, const ValueKey('pane-2')), isTrue);
        expect(GlassQuality.activeBlurCount, 2);
      },
    );

    testWidgets(
      'suspending blur via modalDepth or budget preserves TextField state',
      (tester) async {
        await tester.pumpWidget(
          _host(
            GlassSurface(
              key: const ValueKey('stateful-pane'),
              borderRadius: BorderRadius.circular(20),
              child: const TextField(key: ValueKey('pane-input')),
            ),
          ),
        );
        await tester.enterText(find.byKey(const ValueKey('pane-input')), 'QA');
        await tester.pump();

        final editableBefore =
            tester.state<EditableTextState>(find.byType(EditableText));
        expect(_isSurfaceBlurring(tester, const ValueKey('stateful-pane')),
            isTrue);

        GlassQuality.modalDepth.value = 1;
        await tester.pump();
        expect(_isSurfaceBlurring(tester, const ValueKey('stateful-pane')),
            isFalse);
        expect(
          tester.state<EditableTextState>(find.byType(EditableText)),
          same(editableBefore),
        );
        expect(find.text('QA'), findsOneWidget);

        GlassQuality.modalDepth.value = 0;
        await tester.pump();
        expect(_isSurfaceBlurring(tester, const ValueKey('stateful-pane')),
            isTrue);
        expect(
          tester.state<EditableTextState>(find.byType(EditableText)),
          same(editableBefore),
        );
      },
    );
  });

  group('modalDepth lifecycle & sheet blur budget', () {
    testWidgets(
      'opening a sheet suspends background blurs, keeps sheet blur active, and restores on close',
      (tester) async {
        await tester.pumpWidget(
          _host(
            Column(
              children: [
                GlassSurface(
                  key: const ValueKey('bg-1'),
                  borderRadius: BorderRadius.circular(16),
                  child: const SizedBox(width: 120, height: 48),
                ),
                GlassSurface(
                  key: const ValueKey('bg-2'),
                  borderRadius: BorderRadius.circular(16),
                  child: const SizedBox(width: 120, height: 48),
                ),
                Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showGlassBottomSheet<void>(
                      context: context,
                      builder: (_) => const SizedBox(
                        key: ValueKey('sheet-content'),
                        height: 160,
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        expect(GlassQuality.modalDepth.value, 0);
        expect(GlassQuality.activeBlurCount, 2);

        await tester.tap(find.text('open'));
        await tester.pump();

        // Modal depth increments immediately and background blurs suspend even
        // on the first frame so the modal sheet's GlassSurface gets the slot.
        expect(GlassQuality.modalDepth.value, 1);
        await tester.pumpAndSettle();
        expect(_isSurfaceBlurring(tester, const ValueKey('bg-1')), isFalse);
        expect(_isSurfaceBlurring(tester, const ValueKey('bg-2')), isFalse);

        final sheetGlass = find.ancestor(
          of: find.byKey(const ValueKey('sheet-content')),
          matching: find.byType(GlassSurface),
        );
        expect(sheetGlass, findsOneWidget);
        expect(tester.widget<GlassSurface>(sheetGlass).suspendWhenModalOpen,
            isFalse);
        expect(GlassQuality.activeBlurCount, 1);
        expect(_enabledBackdropCount(tester), 1);

        // Close sheet and confirm modalDepth returns to 0 and background blurs restore.
        await tester.tap(find.byKey(const ValueKey('sheet-close')));
        await tester.pumpAndSettle();
        expect(GlassQuality.modalDepth.value, 0);
        expect(_isSurfaceBlurring(tester, const ValueKey('bg-1')), isTrue);
        expect(_isSurfaceBlurring(tester, const ValueKey('bg-2')), isTrue);
        expect(GlassQuality.activeBlurCount, 2);
      },
    );

    testWidgets(
      'popUntil across stacked sheets never leaks modalDepth',
      (tester) async {
        late NavigatorState navigator;
        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) {
                navigator = Navigator.of(context);
                return TextButton(
                  onPressed: () => showGlassBottomSheet<void>(
                    context: context,
                    builder: (sheetCtx) => TextButton(
                      onPressed: () => showGlassBottomSheet<void>(
                        context: sheetCtx,
                        builder: (_) => const SizedBox(height: 120),
                      ),
                      child: const Text('open-second'),
                    ),
                  ),
                  child: const Text('open-first'),
                );
              },
            ),
          ),
        );

        await tester.tap(find.text('open-first'));
        await tester.pumpAndSettle();
        expect(GlassQuality.modalDepth.value, 1);

        await tester.tap(find.text('open-second'));
        await tester.pumpAndSettle();
        expect(GlassQuality.modalDepth.value, 2);

        navigator.popUntil((route) => route.isFirst);
        await tester.pumpAndSettle();
        expect(GlassQuality.modalDepth.value, 0);
      },
    );
  });

  group('MotionSprings, AppHaptics & SiratiScrollBehavior', () {
    test('MotionSprings expose exact tuned spring descriptions', () {
      expect(MotionSprings.sheet.mass, 1.0);
      expect(MotionSprings.sheet.stiffness, 360.0);
      expect(MotionSprings.sheet.damping, 32.0);

      expect(MotionSprings.route.mass, 1.0);
      expect(MotionSprings.route.stiffness, 380.0);
      expect(MotionSprings.route.damping, 34.0);

      expect(MotionSprings.navPill.mass, 1.0);
      expect(MotionSprings.navPill.stiffness, 420.0);
      expect(MotionSprings.navPill.damping, 32.0);
    });

    test('MotionDurations.homeIntro is tightened to 400ms', () {
      expect(MotionDurations.homeIntro, const Duration(milliseconds: 400));
    });

    testWidgets('AppHaptics emits grammar calls and suppresses under reduce',
        (tester) async {
      final haptics = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      late BuildContext activeCtx;
      await tester.pumpWidget(
        _host(Builder(builder: (c) {
          activeCtx = c;
          return const SizedBox.shrink();
        })),
      );

      AppHaptics.selection(activeCtx);
      AppHaptics.settle(activeCtx);
      AppHaptics.milestone(activeCtx);
      AppHaptics.commit(activeCtx);
      expect(haptics, [
        'HapticFeedbackType.selectionClick',
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.heavyImpact',
      ]);

      haptics.clear();
      late BuildContext reducedCtx;
      await tester.pumpWidget(
        _host(
          Builder(builder: (c) {
            reducedCtx = c;
            return const SizedBox.shrink();
          }),
          reduceMotion: true,
        ),
      );

      AppHaptics.selection(reducedCtx);
      AppHaptics.settle(reducedCtx);
      AppHaptics.milestone(reducedCtx);
      AppHaptics.commit(reducedCtx);
      expect(haptics, isEmpty);
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets(
        'SiratiScrollBehavior supplies BouncingScrollPhysics on ${platform.name}',
        (tester) async {
          late ScrollPhysics physics;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightFor(arabic: false).copyWith(
                platform: platform,
              ),
              scrollBehavior: const SiratiScrollBehavior(),
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    physics = ScrollConfiguration.of(context)
                        .getScrollPhysics(context);
                    return ListView(
                      children: const [SizedBox(height: 100)],
                    );
                  },
                ),
              ),
            ),
          );
          expect(physics, isA<BouncingScrollPhysics>());
          expect(physics.parent, isA<AlwaysScrollableScrollPhysics>());
          expect(find.byType(StretchingOverscrollIndicator), findsNothing);
          expect(find.byType(GlowingOverscrollIndicator), findsNothing);
        },
      );
    }

    testWidgets(
      'capped sheet keeps _NotAlwaysScrollableController strip behavior under SiratiScrollBehavior',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showGlassBottomSheet<void>(
                  context: context,
                  builder: (_) => ListView(
                    shrinkWrap: true,
                    children: [
                      for (var i = 0; i < 12; i++)
                        SizedBox(height: 60, child: Text('Item $i')),
                    ],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final glass = find.byType(GlassSurface).last;
        final sheetScroll = tester
            .state<ScrollableState>(
              find.descendant(of: glass, matching: find.byType(Scrollable)).first,
            )
            .position;
        final innerList = tester
            .state<ScrollableState>(
              find.descendant(of: glass, matching: find.byType(Scrollable)).last,
            )
            .position;

        // Inner shrink-wrapped ListView has AlwaysScrollableScrollPhysics stripped.
        expect(innerList.maxScrollExtent, 0);
        await tester.drag(find.text('Item 1'), const Offset(0, -120));
        await tester.pumpAndSettle();
        expect(sheetScroll.pixels, greaterThan(0));
        expect(innerList.pixels, 0);
      },
    );

    testWidgets(
      'sheet drag release below threshold springs back open and can be dismissed',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _host(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showGlassBottomSheet<void>(
                  context: context,
                  builder: (_) => const SizedBox(
                    key: ValueKey('spring-sheet-body'),
                    height: 300,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final restTop =
            tester.getTopLeft(find.byKey(const ValueKey('spring-sheet-body'))).dy;

        // Drag down ~80px (less than half of ~344px sheet height) and hold still.
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('spring-sheet-body'))),
        );
        await gesture.moveBy(const Offset(0, 20));
        await gesture.moveBy(const Offset(0, 80));
        await tester.pump(const Duration(milliseconds: 400));
        final draggedTop =
            tester.getTopLeft(find.byKey(const ValueKey('spring-sheet-body'))).dy;
        expect(draggedTop, greaterThan(restTop + 50));

        // Release: springs smoothly back to restTop without closing.
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final midSpringTop =
            tester.getTopLeft(find.byKey(const ValueKey('spring-sheet-body'))).dy;
        expect(midSpringTop, lessThan(draggedTop));

        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('spring-sheet-body'))).dy,
          restTop,
        );
        expect(GlassQuality.modalDepth.value, 1);

        await tester.tap(find.byKey(const ValueKey('sheet-close')));
        await tester.pumpAndSettle();
        expect(GlassQuality.modalDepth.value, 0);
      },
    );
  });
}
