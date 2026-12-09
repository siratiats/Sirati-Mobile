import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/components/liquid_glass_lens.dart';

Future<void> _pumpGlassScaffold(
  WidgetTester tester, {
  Locale locale = const Locale('ar'),
  bool dark = false,
  bool highContrast = false,
  bool disableAnimations = false,
  Axis scrollAxis = Axis.vertical,
  ScrollController? controller,
}) async {
  final arabic = locale.languageCode == 'ar';
  await tester.pumpWidget(
    MaterialApp(
      theme: dark
          ? AppTheme.darkFor(arabic: arabic)
          : AppTheme.lightFor(arabic: arabic),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          highContrast: highContrast,
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
      home: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: const GlassAppBar(title: Text('Siratie')),
        body: ListView.builder(
          key: const ValueKey('glass-scroll-list'),
          controller: controller,
          scrollDirection: scrollAxis,
          itemCount: 30,
          itemBuilder: (_, i) => SizedBox(
            width: 120,
            height: 72,
            child: Text('Item $i'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

bool _isBlurring(WidgetTester tester, Finder of) => tester
    .widgetList<BackdropFilter>(
      find.descendant(of: of, matching: find.byType(BackdropFilter)),
    )
    .any((b) => b.enabled);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GlassQuality.reset();
    GlassQuality.debugVisibleBlur = 1;
  });

  tearDown(() {
    GlassQuality.reset();
    GlassQuality.debugVisibleBlur = 0;
  });

  group('GlassAppBar', () {
    for (final locale in const [Locale('ar'), Locale('en')]) {
      for (final dark in const [false, true]) {
        testWidgets(
          '$locale ${dark ? 'dark' : 'light'}: clear at rest, blurs on scroll, clears again at top',
          (tester) async {
            final controller = ScrollController();
            addTearDown(controller.dispose);
            await _pumpGlassScaffold(
              tester,
              locale: locale,
              dark: dark,
              controller: controller,
            );
            final glass = find.byKey(GlassAppBar.glassKey);
            expect(glass, findsOneWidget);
            expect(tester.widget<GlassSurface>(glass).strength, equals(0.0));
            expect(_isBlurring(tester, glass), isFalse);

            controller.jumpTo(GlassAppBar.scrollRamp * 2);
            await tester.pumpAndSettle();

            expect(tester.widget<GlassSurface>(glass).strength, equals(1.0));
            expect(_isBlurring(tester, glass), isTrue);

            // Scrolling back to top must turn blur off again.
            controller.jumpTo(0);
            await tester.pumpAndSettle();
            expect(tester.widget<GlassSurface>(glass).strength, equals(0.0));
            expect(_isBlurring(tester, glass), isFalse);
          },
        );
      }
    }

    testWidgets('ignores horizontal scroll notifications', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _pumpGlassScaffold(
        tester,
        scrollAxis: Axis.horizontal,
        controller: controller,
      );
      controller.jumpTo(120);
      await tester.pumpAndSettle();

      final glass = find.byKey(GlassAppBar.glassKey);
      expect(tester.widget<GlassSurface>(glass).strength, equals(0.0));
      expect(_isBlurring(tester, glass), isFalse);
    });

    testWidgets('ignores nested (depth > 0) vertical scroll notifications',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          home: Scaffold(
            extendBodyBehindAppBar: true,
            appBar: const GlassAppBar(title: Text('Siratie')),
            body: ListView(
              children: [
                SizedBox(
                  height: 180,
                  child: ListView.builder(
                    key: const ValueKey('nested-vertical-list'),
                    itemCount: 20,
                    itemBuilder: (_, i) => SizedBox(
                      height: 48,
                      child: Text('Nested $i'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const ValueKey('nested-vertical-list')),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();

      final glass = find.byKey(GlassAppBar.glassKey);
      expect(tester.widget<GlassSurface>(glass).strength, equals(0.0));
      expect(_isBlurring(tester, glass), isFalse);
    });

    testWidgets('draws solid without blur under highContrast', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _pumpGlassScaffold(
        tester,
        highContrast: true,
        controller: controller,
      );
      controller.jumpTo(120);
      await tester.pumpAndSettle();

      final glass = find.byKey(GlassAppBar.glassKey);
      expect(tester.widget<GlassSurface>(glass).strength, equals(1.0));
      expect(_isBlurring(tester, glass), isFalse);
    });

    testWidgets(
      'mid-ramp (6dp) is partial in normal motion but snaps to 1.0 under reduced motion',
      (tester) async {
        final normalCtrl = ScrollController();
        addTearDown(normalCtrl.dispose);
        await _pumpGlassScaffold(
          tester,
          disableAnimations: false,
          controller: normalCtrl,
        );
        normalCtrl.jumpTo(6);
        await tester.pump();
        final glass = find.byKey(GlassAppBar.glassKey);
        expect(
          tester.widget<GlassSurface>(glass).strength,
          equals(0.25),
        );

        final reducedCtrl = ScrollController();
        addTearDown(reducedCtrl.dispose);
        await _pumpGlassScaffold(
          tester,
          disableAnimations: true,
          controller: reducedCtrl,
        );
        reducedCtrl.jumpTo(6);
        await tester.pump();
        expect(tester.widget<GlassSurface>(glass).strength, equals(1.0));
        expect(_isBlurring(tester, glass), isTrue);
      },
    );
  });

  group('GlassQuality adaptive Android high-refresh tier', () {
    List<Duration> warmUp() => List.filled(
          GlassQuality.warmUpFrames,
          const Duration(milliseconds: 2),
        );

    for (final (rate, moderateUs) in const [(90.0, 8600), (120.0, 6500)]) {
      test(
        '${rate.toInt()}Hz: steps down to lite under moderate load, persists and reloads',
        () async {
          GlassQuality.reset(refreshRate: rate);
          GlassQuality.debugVisibleBlur = 1;

          final moderate = List.filled(
            GlassQuality.window * GlassQuality.liteWindowsToSwitch,
            Duration(microseconds: moderateUs),
          );

          GlassQuality.report([...warmUp(), ...moderate]);

          expect(GlassQuality.lite.value, isTrue);
          expect(GlassQuality.tooSlow, isFalse);
          expect(GlassQuality.solid.value, isFalse);

          // Persisted to SharedPreferences and restored on next launch.
          await Future<void>.delayed(Duration.zero);
          final prefs = await SharedPreferences.getInstance();
          expect(prefs.getBool('glass_quality.lite'), isTrue);

          GlassQuality.reset(refreshRate: rate);
          await GlassQuality.debugLoadSaved();
          expect(GlassQuality.lite.value, isTrue);
          expect(GlassQuality.solid.value, isFalse);
        },
      );
    }

    test('solid takes precedence over lite on launch reload', () async {
      SharedPreferences.setMockInitialValues({
        'glass_quality.lite': true,
        'glass_quality.solid': true,
      });
      GlassQuality.reset(refreshRate: 120);
      await GlassQuality.debugLoadSaved();
      expect(GlassQuality.solid.value, isTrue);
      expect(GlassQuality.lite.value, isFalse);
    });

    test('stays full blur on 60Hz under moderate load', () {
      GlassQuality.reset(refreshRate: 60);
      GlassQuality.debugVisibleBlur = 1;

      final moderate = List.filled(
        GlassQuality.window * GlassQuality.liteWindowsToSwitch,
        const Duration(milliseconds: 13),
      );

      GlassQuality.report([...warmUp(), ...moderate]);

      expect(GlassQuality.lite.value, isFalse);
      expect(GlassQuality.tooSlow, isFalse);
    });

    test('reset clears lite tier back to false', () {
      GlassQuality.lite.value = true;
      GlassQuality.reset();
      expect(GlassQuality.lite.value, isFalse);
    });
  });

  group('Phase 1 Liquid Glass invariants', () {
    testWidgets(
      'GlassVariant.floating uses richer blur (18.0, scaling with lite) and '
      'elevated ambient shadow while regular/bar default to 12.0',
      (tester) async {
        for (final dark in const [false, true]) {
          final colors = dark ? SiratiColors.dark : SiratiColors.light;
          await tester.pumpWidget(
            MaterialApp(
              theme: dark
                  ? AppTheme.darkFor(arabic: false)
                  : AppTheme.lightFor(arabic: false),
              home: Scaffold(
                body: Column(
                  children: [
                    GlassSurface(
                      key: const ValueKey('regular'),
                      borderRadius: BorderRadius.circular(20),
                      child: const SizedBox(width: 100, height: 48),
                    ),
                    GlassSurface(
                      key: const ValueKey('floating'),
                      variant: GlassVariant.floating,
                      borderRadius: BorderRadius.circular(28),
                      child: const SizedBox(width: 100, height: 48),
                    ),
                    const GlassSurface(
                      key: ValueKey('bar'),
                      variant: GlassVariant.bar,
                      elevated: false,
                      showBorder: false,
                      borderRadius: BorderRadius.zero,
                      child: SizedBox(width: 100, height: 48),
                    ),
                  ],
                ),
              ),
            ),
          );

          final regular =
              tester.widget<GlassSurface>(find.byKey(const ValueKey('regular')));
          final floating = tester
              .widget<GlassSurface>(find.byKey(const ValueKey('floating')));
          final bar =
              tester.widget<GlassSurface>(find.byKey(const ValueKey('bar')));

          expect(regular.effectiveBlurSigma, GlassSurface.defaultBlurSigma);
          expect(floating.effectiveBlurSigma, GlassSurface.floatingBlurSigma);
          expect(bar.effectiveBlurSigma, GlassSurface.defaultBlurSigma);

          // Floating uses elevated 2-layer ambient + contact shadow.
          final floatingBox = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('floating')),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final floatingDec = floatingBox.decoration as ShapeDecoration;
          expect(floatingDec.shadows, isNotNull);
          expect(floatingDec.shadows!.length, colors.glassFloatingShadow.length);
          expect(floatingDec.shadows!.first.blurRadius,
              greaterThan(colors.glassShadow.first.blurRadius));

          // Rounded panes use ContinuousRectangleBorder (squircle); full-bleed
          // bar uses fast RoundedRectangleBorder.
          final floatingClip = tester.widget<ClipPath>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('floating')),
                  matching: find.byType(ClipPath),
                )
                .first,
          );
          expect(
            (floatingClip.clipper! as ShapeBorderClipper).shape,
            isA<ContinuousRectangleBorder>(),
          );

          final barClip = tester.widget<ClipPath>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('bar')),
                  matching: find.byType(ClipPath),
                )
                .first,
          );
          expect(
            (barClip.clipper! as ShapeBorderClipper).shape,
            isA<RoundedRectangleBorder>(),
          );
        }
      },
    );

    testWidgets(
      'switching variant, strength, solid, and borderRadius preserves child state',
      (tester) async {
        var variant = GlassVariant.regular;
        var strength = 1.0;
        var radius = BorderRadius.circular(20);
        late StateSetter rebuild;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  rebuild = setState;
                  return GlassSurface(
                    variant: variant,
                    strength: strength,
                    borderRadius: radius,
                    child: const TextField(key: ValueKey('glass-input')),
                  );
                },
              ),
            ),
          ),
        );

        await tester.enterText(find.byKey(const ValueKey('glass-input')), 'CV');
        await tester.pump();
        final stateBefore =
            tester.state<EditableTextState>(find.byType(EditableText));

        for (final step in [
          () {
            variant = GlassVariant.floating;
            strength = 0.5;
          },
          () {
            variant = GlassVariant.bar;
            radius = BorderRadius.zero;
            strength = 0.0;
          },
          () {
            GlassQuality.solid.value = true;
            strength = 1.0;
            radius = BorderRadius.circular(24);
          },
          () {
            GlassQuality.solid.value = false;
            variant = GlassVariant.regular;
          },
        ]) {
          rebuild(step);
          await tester.pump();
          expect(
            tester.state<EditableTextState>(find.byType(EditableText)),
            same(stateBefore),
          );
          expect(find.text('CV'), findsOneWidget);
        }
      },
    );

    for (final dark in const [false, true]) {
      testWidgets(
        'GlassAppBar hairline fades in 1:1 with scroll strength (${dark ? 'dark' : 'light'})',
        (tester) async {
          final colors = dark ? SiratiColors.dark : SiratiColors.light;
          final controller = ScrollController();
          addTearDown(controller.dispose);

          await _pumpGlassScaffold(
            tester,
            locale: const Locale('en'),
            dark: dark,
            controller: controller,
          );

          Color readHairlineColor() => (tester
                  .widget<DecoratedBox>(find.byKey(GlassAppBar.hairlineKey))
                  .decoration as BoxDecoration)
              .color!;

          expect(readHairlineColor().a, closeTo(0.0, 0.001));

          controller.jumpTo(GlassAppBar.scrollRamp * 2);
          await tester.pumpAndSettle();
          expect(
            readHairlineColor().a,
            closeTo(colors.glassBarHairline.a, 0.005),
          );

          controller.jumpTo(0);
          await tester.pumpAndSettle();
          expect(readHairlineColor().a, closeTo(0.0, 0.001));
        },
      );
    }

    testWidgets('GlassAppBar hairline uses solid outline under highContrast',
        (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _pumpGlassScaffold(
        tester,
        locale: const Locale('en'),
        highContrast: true,
        controller: controller,
      );

      controller.jumpTo(GlassAppBar.scrollRamp * 2);
      await tester.pumpAndSettle();

      final color = (tester
              .widget<DecoratedBox>(find.byKey(GlassAppBar.hairlineKey))
              .decoration as BoxDecoration)
          .color!;
      expect(color, equals(SiratiColors.light.outline));
    });

    test('SiratiColors glass specular and hairline tokens hold contrast invariants',
        () {
      for (final c in const [SiratiColors.light, SiratiColors.dark]) {
        expect(c.glassSpecularRimColors.length, 3);
        expect(c.glassSpecularTop.a, greaterThan(c.glassSpecularMid.a));
        expect(c.glassBarHairline.a, greaterThan(0));
        expect(c.glassFloatingShadow.length, 2);
        for (final behind in const [Color(0xFF000000), Color(0xFFFFFFFF)]) {
          final glass = Color.alphaBlend(c.glassFill, behind);
          for (final ink in [c.textPrimary, c.primaryInk]) {
            expect(AppContrast.ratio(ink, glass), greaterThanOrEqualTo(4.5));
          }
        }
      }
    });

    testWidgets(
      'AppRadius.capsuleAll uses StadiumBorder and GlassAppBar hairline aligns to 1/dpr',
      (tester) async {
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            home: Scaffold(
              appBar: const GlassAppBar(title: Text('Siratie')),
              body: Center(
                child: GlassSurface(
                  key: const ValueKey('capsule-glass'),
                  variant: GlassVariant.floating,
                  borderRadius: AppRadius.capsuleAll,
                  child: const SizedBox(width: 140, height: 48),
                ),
              ),
            ),
          ),
        );

        final capsuleClip = tester.widget<ClipPath>(
          find
              .descendant(
                of: find.byKey(const ValueKey('capsule-glass')),
                matching: find.byType(ClipPath),
              )
              .first,
        );
        expect(
          (capsuleClip.clipper! as ShapeBorderClipper).shape,
          isA<StadiumBorder>(),
        );

        final hairlineSize = tester.getSize(find.byKey(GlassAppBar.hairlineKey));
        expect(hairlineSize.height, closeTo(1.0 / 3.0, 0.001));
      },
    );

    testWidgets(
      'LiquidGlassLens renders specular rim, press lift, and solid highContrast fallback',
      (tester) async {
        for (final dark in const [false, true]) {
          for (final highContrast in const [false, true]) {
            final colors = dark ? SiratiColors.dark : SiratiColors.light;
            await tester.pumpWidget(
              MaterialApp(
                theme: dark
                    ? AppTheme.darkFor(arabic: false)
                    : AppTheme.lightFor(arabic: false),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(highContrast: highContrast),
                  child: child!,
                ),
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 120,
                      height: 48,
                      child: LiquidGlassLens(
                        surfaceKey: const ValueKey('test-lens'),
                        fill: colors.cardFill,
                        pressed: true,
                        child: const Text('Lens'),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final box = tester.widget<DecoratedBox>(
              find.byKey(const ValueKey('test-lens')),
            );
            final dec = box.decoration as BoxDecoration;
            expect(dec.color, colors.cardFill);
            if (highContrast) {
              expect(dec.border, Border.all(color: colors.outline, width: 1.0));
            } else {
              expect(dec.border, isNull);
              expect(
                find.descendant(
                  of: find.byKey(const ValueKey('test-lens')),
                  matching: find.byType(CustomPaint),
                ),
                findsOneWidget,
              );
            }
          }
        }
      },
    );
  });
}
