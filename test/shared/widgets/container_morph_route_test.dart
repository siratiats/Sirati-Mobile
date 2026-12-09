import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/routing/expand_page_route.dart';
import 'package:sirati/features/app/sirati_route_table.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_news_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_news.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion/container_morph_route.dart';

const _screen = Size(400, 800);
const _baseKey = ValueKey('morph-base-page');
const _destKey = ValueKey('morph-destination-page');

const _origins = <Rect>[
  Rect.fromLTWH(16, 120, 368, 150),
  Rect.fromLTWH(0, 0, 400, 90),
  Rect.fromLTWH(210, 560, 174, 220),
  Rect.fromLTWH(16, 300, 174, 60),
  Rect.fromLTWH(16, 740, 368, 150),
];

Future<NavigatorState> _pumpHost(
  WidgetTester tester, {
  bool reduceMotion = false,
  bool dark = false,
  TextDirection direction = TextDirection.ltr,
  Widget? home,
}) async {
  tester.view.physicalSize = _screen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final arabic = direction == TextDirection.rtl;
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navigator,
    theme: dark
        ? AppTheme.darkFor(arabic: arabic)
        : AppTheme.lightFor(arabic: arabic),
    locale: Locale(arabic ? 'ar' : 'en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Directionality(textDirection: direction, child: child!),
    ),
    home: home ??
        const Scaffold(
          key: _baseKey,
          body: Center(child: Text('list')),
        ),
  ));
  return navigator.currentState!;
}

ContainerMorphRoute<void> _morphRoute(
  Rect origin, {
  double radius = 18,
  Color? surfaceColor,
  Color? destinationColor,
  double verticalVelocity = 0.0,
  Offset tapVelocity = Offset.zero,
  Widget? page,
}) =>
    ContainerMorphRoute<void>(
      origin: ExpandOrigin(rect: origin, radius: radius),
      surfaceColor: surfaceColor,
      destinationColor: destinationColor,
      verticalVelocity: verticalVelocity,
      tapVelocity: tapVelocity,
      builder: (_) =>
          page ?? const Scaffold(key: _destKey, body: Text('destination')),
    );

RRect _reveal(WidgetTester tester) {
  final clip = tester.widget<ClipRRect>(find.byKey(ExpandPageRoute.revealKey));
  if (clip.clipBehavior == Clip.none) {
    return RRect.fromRectAndRadius(Offset.zero & _screen, Radius.zero);
  }
  return clip.clipper!.getClip(_screen);
}

Rect _visible(Rect origin) => origin.intersect(Offset.zero & _screen);

double _endSign(TextDirection d) => d == TextDirection.rtl ? -1 : 1;

Offset _startEdge(TextDirection d) =>
    Offset(d == TextDirection.rtl ? _screen.width - 5 : 5, _screen.height / 2);

Offset _endEdge(TextDirection d) =>
    Offset(d == TextDirection.rtl ? 5 : _screen.width - 5, _screen.height / 2);

Future<TestGesture> _dragToward(
  WidgetTester tester,
  TextDirection d,
  Offset from,
  double distance,
) async {
  final gesture = await tester.startGesture(from);
  const steps = 16;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(_endSign(d) * distance / steps, 0));
    await tester.pump(const Duration(milliseconds: 24));
  }
  return gesture;
}

void main() {
  tearDown(() => AppRouter.registerExpandRouteBuilder(null));

  group('Spring simulation & geometry across arbitrary origins (LTR & RTL)', () {
    test('uses route spring constants (mass 1, stiffness 380, damping 34)', () {
      final route = _morphRoute(_origins.first);
      final sim = route.createSimulation(forward: true);
      expect(sim, isA<SpringSimulation>());
      expect(ContainerMorphRoute.routeSpring.mass, 1.0);
      expect(ContainerMorphRoute.routeSpring.stiffness, 380.0);
      expect(ContainerMorphRoute.routeSpring.damping, 34.0);
    });

    for (final direction in TextDirection.values) {
      for (final origin in _origins) {
        testWidgets(
          '${direction.name} $origin: morphs rect/radius with zero BackdropFilter, '
          'preserves base position, and shrinks back on pop',
          (tester) async {
            final navigator = await _pumpHost(tester, direction: direction);
            const radius = 18.0;
            final route = _morphRoute(origin, radius: radius);
            unawaited(navigator.push(route));
            await tester.pump();
            await tester.pump();

            // Base screen stays stationary beneath the expanding container.
            expect(tester.getTopLeft(find.byKey(_baseKey)).dx, 0);

            // Zero BackdropFilter layers added by ContainerMorphRoute.
            expect(
              find.descendant(
                of: find.byKey(ExpandPageRoute.revealKey),
                matching: find.byType(BackdropFilter),
              ),
              findsNothing,
            );

            final start = _reveal(tester);
            expect(start.outerRect, _visible(origin));
            expect(start.tlRadiusX, closeTo(radius, 1e-4));

            var previous = start;
            for (var i = 0; i < 12; i++) {
              await tester.pump(const Duration(milliseconds: 20));
              final now = _reveal(tester);
              expect(now.outerRect.width, greaterThanOrEqualTo(previous.outerRect.width - 1e-4));
              expect(now.outerRect.height, greaterThanOrEqualTo(previous.outerRect.height - 1e-4));
              expect(now.tlRadiusX, lessThanOrEqualTo(previous.tlRadiusX + 1e-4));
              previous = now;
            }

            await tester.pumpAndSettle();
            final end = _reveal(tester);
            expect(end.outerRect, Offset.zero & _screen);
            expect(end.tlRadiusX, 0);
            expect(tester.getSize(find.byKey(_destKey)), _screen);

            // Pop shrinks smoothly back toward visible origin.
            navigator.pop();
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 90));
            final midPop = _reveal(tester);
            expect(midPop.outerRect, isNot(Offset.zero & _screen));
            expect(midPop.outerRect.width, lessThanOrEqualTo(_screen.width));
            expect(midPop.outerRect.height, lessThanOrEqualTo(_screen.height));
            expect(midPop.outerRect.width, greaterThanOrEqualTo(_visible(origin).width - 1e-4));
            expect(midPop.outerRect.height, greaterThanOrEqualTo(_visible(origin).height - 1e-4));
            expect(midPop.tlRadiusX, greaterThan(0));

            await tester.pumpAndSettle();
            expect(find.byKey(_destKey), findsNothing);
            expect(find.byKey(_baseKey), findsOneWidget);
          },
        );
      }
    }

    testWidgets('interrupting forward morph reverses cleanly from current progress',
        (tester) async {
      final navigator = await _pumpHost(tester);
      final route = _morphRoute(_origins.first);
      unawaited(navigator.push(route));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));

      final midProgress = route.animation!.value;
      expect(midProgress, greaterThan(0.1));
      expect(midProgress, lessThan(0.95));

      navigator.pop();
      await tester.pump();
      // Interrupting mid-flight starts from midProgress rather than jumping to 1.0 or 0.0.
      expect(route.animation!.value, closeTo(midProgress, 0.05));

      await tester.pumpAndSettle();
      expect(find.byKey(_destKey), findsNothing);
      expect(find.byKey(_baseKey), findsOneWidget);
    });

    testWidgets('keeps destination widget state across morph completion',
        (tester) async {
      final navigator = await _pumpHost(tester);
      var inits = 0;
      unawaited(navigator.push(_morphRoute(
        _origins.first,
        page: _StateCounter(onInit: () => inits++),
      )));
      await tester.pumpAndSettle();
      expect(inits, 1);
    });
  });

  group('Surface color interpolation', () {
    for (final (name, colors) in [
      ('light', SiratiColors.light),
      ('dark', SiratiColors.dark),
    ]) {
      testWidgets('$name: morphs surfaceColor smoothly to destinationColor',
          (tester) async {
        final navigator = await _pumpHost(tester, dark: name == 'dark');
        final startColor = colors.cardFill;
        final endColor = colors.groupedBackground;
        final route = _morphRoute(
          _origins.first,
          surfaceColor: startColor,
          destinationColor: endColor,
        );
        unawaited(navigator.push(route));
        await tester.pump();
        await tester.pump();

        Color currentColor() =>
            tester.widget<ColoredBox>(find.byKey(ContainerMorphRoute.surfaceKey)).color;

        expect(currentColor(), startColor);

        await tester.pump(const Duration(milliseconds: 90));
        final t = route.animation!.value.clamp(0.0, 1.0);
        final expected = Color.lerp(startColor, endColor, t)!;
        expect(currentColor().r, closeTo(expected.r, 0.02));
        expect(currentColor().g, closeTo(expected.g, 0.02));
        expect(currentColor().b, closeTo(expected.b, 0.02));

        await tester.pumpAndSettle();
        expect(currentColor(), endColor);
      });
    }
  });

  group('MotionVelocity handoff & MotionVelocitySettle', () {
    for (final velocity in [-3600.0, -900.0, 0.0, 1200.0, 4200.0]) {
      testWidgets('delivers verticalVelocity=$velocity to pushed destination',
          (tester) async {
        final navigator = await _pumpHost(tester);
        MotionVelocity? seen;
        double? normalized;
        unawaited(navigator.push(_morphRoute(
          _origins.first,
          verticalVelocity: velocity,
          tapVelocity: const Offset(0, -120),
          page: Builder(builder: (context) {
            seen = MotionVelocity.maybeOf(context);
            normalized = MotionVelocity.normalizedVerticalOf(context);
            return const Scaffold(key: _destKey, body: Text('ok'));
          }),
        )));
        await tester.pumpAndSettle();

        expect(seen, isNotNull);
        expect(seen!.verticalVelocity, velocity);
        expect(seen!.tapVelocity, const Offset(0, -120));
        expect(normalized, inInclusiveRange(-1.0, 1.0));
        expect(normalized, (velocity / 2400.0).clamp(-1.0, 1.0));
      });
    }

    testWidgets('MotionVelocitySettle translates header from momentum and settles to zero',
        (tester) async {
      final navigator = await _pumpHost(tester);
      const headerKey = ValueKey('settled-header');
      unawaited(navigator.push(_morphRoute(
        _origins.first,
        verticalVelocity: 2400.0,
        page: const Scaffold(
          key: _destKey,
          body: MotionVelocitySettle(
            maxOffset: 12.0,
            child: SizedBox(key: headerKey, width: 100, height: 40),
          ),
        ),
      )));
      await tester.pump();
      await tester.pump();

      double settleTranslateY() => tester
          .widget<Transform>(find.descendant(
            of: find.byType(MotionVelocitySettle),
            matching: find.byType(Transform),
          ))
          .transform
          .getTranslation()
          .y;

      expect(settleTranslateY(), closeTo(12.0, 0.5));

      await tester.pumpAndSettle();
      expect(find.descendant(
        of: find.byType(MotionVelocitySettle),
        matching: find.byType(Transform),
      ), findsOneWidget);
      expect(settleTranslateY(), closeTo(0.0, 0.1));
    });

    testWidgets('MotionVelocitySettle runs zero animations when reduce=true',
        (tester) async {
      final navigator = await _pumpHost(tester, reduceMotion: true);
      const headerKey = ValueKey('reduced-header');
      double? normalized;
      unawaited(navigator.push(_morphRoute(
        _origins.first,
        verticalVelocity: 2400.0,
        page: Builder(builder: (context) {
          normalized = MotionVelocity.normalizedVerticalOf(context);
          return const Scaffold(
            key: _destKey,
            body: MotionVelocitySettle(
              maxOffset: 12.0,
              child: SizedBox(key: headerKey, width: 100, height: 40),
            ),
          );
        }),
      )));
      await tester.pumpAndSettle();

      expect(normalized, 0.0);
      expect(tester.getTopLeft(find.byKey(headerKey)).dy, 0.0);
    });

    testWidgets('ScrollVelocityTracker captures vertical scroll speed and decays',
        (tester) async {
      final tracker = ScrollVelocityTracker();
      addTearDown(tracker.dispose);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NotificationListener<ScrollNotification>(
            onNotification: tracker.onNotification,
            child: ListView.builder(
              itemCount: 40,
              itemExtent: 80,
              itemBuilder: (_, i) => Text('Row $i'),
            ),
          ),
        ),
      ));

      await tester.fling(find.byType(ListView), const Offset(0, -400), 1800);
      await tester.pump(const Duration(milliseconds: 16));
      expect(tracker.currentVelocity.abs(), greaterThan(0));

      // Decays cleanly once idle well past the decay window.
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tracker.currentVelocity, 0.0);
    });
  });

  group('EdgeBackSwipe integration (LTR & RTL)', () {
    for (final direction in TextDirection.values) {
      testWidgets('${direction.name}: long drag shrinks back onto origin and pops',
          (tester) async {
        final navigator = await _pumpHost(tester, direction: direction);
        final route = _morphRoute(_origins.first);
        unawaited(navigator.push(route));
        await tester.pumpAndSettle();

        final gesture = await _dragToward(
          tester,
          direction,
          _startEdge(direction),
          _screen.width * 0.35,
        );
        final mid = _reveal(tester);
        expect(mid.outerRect.width, lessThan(_screen.width));
        expect(mid.outerRect.width, greaterThan(_origins.first.width));
        expect(navigator.userGestureInProgress, isTrue);

        for (var i = 0; i < 6; i++) {
          await gesture.moveBy(Offset(_endSign(direction) * 24, 0));
          await tester.pump(const Duration(milliseconds: 24));
        }
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.byKey(_destKey), findsNothing);
        expect(find.byKey(_baseKey), findsOneWidget);
        expect(navigator.userGestureInProgress, isFalse);
      });

      testWidgets('${direction.name}: early release springs back to full screen',
          (tester) async {
        final navigator = await _pumpHost(tester, direction: direction);
        final route = _morphRoute(_origins.first);
        unawaited(navigator.push(route));
        await tester.pumpAndSettle();

        final gesture = await _dragToward(
          tester,
          direction,
          _startEdge(direction),
          _screen.width * 0.2,
        );
        expect(route.animation!.value, lessThan(0.9));
        await tester.pump(const Duration(milliseconds: 300));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.byKey(_destKey), findsOneWidget);
        expect(route.isCurrent, isTrue);
        expect(route.animation!.value, 1.0);
        expect(navigator.userGestureInProgress, isFalse);
      });

      testWidgets('${direction.name}: drag from end edge does nothing',
          (tester) async {
        final navigator = await _pumpHost(tester, direction: direction);
        final route = _morphRoute(_origins.first);
        unawaited(navigator.push(route));
        await tester.pumpAndSettle();

        await tester.timedDragFrom(
          _endEdge(direction),
          Offset(-_endSign(direction) * _screen.width * 0.7, 0),
          const Duration(milliseconds: 300),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(_destKey), findsOneWidget);
        expect(route.animation!.value, 1.0);
      });
    }
  });

  group('Reduced motion crossfade fallback', () {
    for (final direction in TextDirection.values) {
      for (final origin in _origins.take(3)) {
        testWidgets(
            '${direction.name} $origin: disableAnimations uses crisp crossfade with no zoom/rect morph',
            (tester) async {
          final navigator = await _pumpHost(
            tester,
            direction: direction,
            reduceMotion: true,
          );
          unawaited(navigator.push(_morphRoute(origin)));
          await tester.pump();
          await tester.pump();

          expect(find.byKey(ExpandPageRoute.revealKey), findsNothing);
          expect(find.byKey(ExpandPageRoute.zoomKey), findsNothing);
          expect(find.byKey(ContainerMorphRoute.surfaceKey), findsNothing);
          expect(
            find.ancestor(
              of: find.byKey(_destKey),
              matching: find.byType(FadeTransition),
            ),
            findsWidgets,
          );
          expect(tester.getSize(find.byKey(_destKey)), _screen);

          await tester.pumpAndSettle();
          // EdgeBackSwipe still works under reduced motion.
          await tester.timedDragFrom(
            _startEdge(direction),
            Offset(_endSign(direction) * _screen.width * 0.75, 0),
            const Duration(milliseconds: 300),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(_destKey), findsNothing);
        });
      }
    }
  });

  group('Zero Hero tag collisions', () {
    testWidgets(
        'offstage Home JobNewsCard keeps enableHero=false while Jobs card flies Hero cleanly',
        (tester) async {
      final job = JobNews.fromJson({
        'id': 77,
        'language': 'en',
        'title': 'Staff Mobile Engineer',
        'body': 'Lead Flutter motion architecture.',
        'company': 'Sirati',
        'location': 'Riyadh',
        'apply_method': 'url',
        'apply_url': 'https://sirati.example/jobs/77',
      });

      final navigator = GlobalKey<NavigatorState>();
      tester.view.physicalSize = _screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        theme: AppTheme.lightFor(arabic: false),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: IndexedStack(
            index: 1,
            children: [
              // Offstage Home card: default enableHero MUST be false.
              JobNewsCard(
                item: job,
                english: true,
                compact: true,
                onTap: () {},
              ),
              // Active Jobs card: enableHero=true.
              Builder(
                builder: (cardContext) => JobNewsCard(
                  item: job,
                  english: true,
                  enableHero: true,
                  onTap: () {
                    final origin = ExpandOrigin.of(cardContext, radius: 18)!;
                    unawaited(navigator.currentState!.push(
                      ContainerMorphRoute<void>(
                        origin: origin,
                        verticalVelocity: 900,
                        builder: (_) => JobNewsDetailScreen(item: job),
                      ),
                    ));
                  },
                ),
              ),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // Default enableHero is false.
      expect(
        JobNewsCard(item: job, english: true, onTap: () {}).enableHero,
        isFalse,
      );

      await tester.tap(find.text('Staff Mobile Engineer').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(JobNewsDetailScreen), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('AppRouter ContainerMorphFrom integration', () {
    setUpAll(registerSiratiRouteWidgets);

    testWidgets('ContainerMorphFrom produces ContainerMorphRoute for /cv/:id',
        (tester) async {
      registerContainerMorphRouteBuilder();
      for (final origin in _origins) {
        final route = AppRouter.onGenerateRoute(RouteSettings(
          name: AppRoutes.cv(42),
          arguments: ContainerMorphFrom(
            ExpandOrigin(rect: origin, radius: AppRadius.card),
            surfaceColor: SiratiColors.light.cardFill,
            destinationColor: SiratiColors.light.pageBackground,
            verticalVelocity: 1500,
          ),
        ));
        expect(route, isA<ContainerMorphRoute<dynamic>>());
        expect(route, isA<ExpandPageRoute<dynamic>>());
        final morph = route as ContainerMorphRoute<dynamic>;
        expect(morph.origin.rect, origin);
        expect(morph.surfaceColor, SiratiColors.light.cardFill);
        expect(morph.destinationColor, SiratiColors.light.pageBackground);
        expect(morph.verticalVelocity, 1500);
        expect(morph.settings.name, AppRoutes.cv(42));
      }
    });
  });
}

class _StateCounter extends StatefulWidget {
  const _StateCounter({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_StateCounter> createState() => _StateCounterState();
}

class _StateCounterState extends State<_StateCounter> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(key: _destKey, body: Text('state-kept'));
}
