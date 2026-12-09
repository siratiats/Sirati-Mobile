import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/education_detail_screen.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_navigation_bar.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';

Future<void> _pumpNavHost(
  WidgetTester tester, {
  required Locale locale,
  bool dark = false,
  bool disableAnimations = false,
  DashboardTab initial = DashboardTab.home,
}) async {
  tester.view.physicalSize = const Size(412, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final arabic = locale.languageCode == 'ar';
  var current = initial;
  await tester.pumpWidget(
    MaterialApp(
      theme: dark
          ? AppTheme.darkFor(arabic: arabic)
          : AppTheme.lightFor(arabic: arabic),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          extendBody: true,
          bottomNavigationBar: DashboardNavigationBar(
            current: current,
            onChanged: (tab) => setState(() => current = tab),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _pill => find.byKey(DashboardNavigationBar.pillKey);
Finder get _icons => find.descendant(
      of: find.byType(DashboardNavigationBar),
      matching: find.byType(LivelyIcon),
    );

void main() {
  group('Pillar #3: Spring-Physics Liquid Pill (DashboardNavigationBar)', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets(
        '$locale: pill glides smoothly via SpringSimulation with bounded '
        'velocity stretch (1.0 .. <= 1.08) and settles onto target tab',
        (tester) async {
          await _pumpNavHost(tester, locale: locale);
          final isRtl = locale.languageCode == 'ar';
          final startRect = tester.getRect(_pill);
          final baseWidth = startRect.width;

          // Jump across all 3 intervals (tab 0 -> tab 3) to observe flight.
          final targetIndex = DashboardNavigationBar.order.length - 1;
          await tester.tap(_icons.at(targetIndex));
          await tester.pump();

          final targetIconCenter = tester.getCenter(_icons.at(targetIndex)).dx;
          var sawInFlight = false;
          var sawStretch = false;
          var maxStretchRatio = 1.0;

          for (var frame = 0; frame < 30; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            final rect = tester.getRect(_pill);
            final stretchRatio = rect.width / baseWidth;
            if (stretchRatio > maxStretchRatio) {
              maxStretchRatio = stretchRatio;
            }
            if (stretchRatio > 1.005) {
              sawStretch = true;
            }
            final between = isRtl
                ? (rect.center.dx < startRect.center.dx - 2.0 &&
                    rect.center.dx > targetIconCenter + 2.0)
                : (rect.center.dx > startRect.center.dx + 2.0 &&
                    rect.center.dx < targetIconCenter - 2.0);
            if (between) {
              sawInFlight = true;
            }
          }

          await tester.pumpAndSettle();
          final settledRect = tester.getRect(_pill);

          expect(sawInFlight, isTrue,
              reason: 'pill should glide across intermediate positions');
          expect(sawStretch, isTrue,
              reason: 'pill should exhibit subtle horizontal stretch in flight');
          expect(maxStretchRatio, lessThanOrEqualTo(1.0801),
              reason: 'horizontal stretch must stay <= 1.08');
          expect(
            (settledRect.center.dx - targetIconCenter).abs(),
            lessThan(0.5),
            reason: 'pill must settle centred on target tab',
          );
          expect(
            (settledRect.width - baseWidth).abs(),
            lessThan(0.5),
            reason: 'pill width must return to 1.0x at rest',
          );
        },
      );

      testWidgets('$locale: reduced motion snaps pill instantly in one frame',
          (tester) async {
        await _pumpNavHost(tester, locale: locale, disableAnimations: true);
        final targetIndex = DashboardNavigationBar.order.length - 1;
        final targetIconCenter = tester.getCenter(_icons.at(targetIndex)).dx;
        final baseWidth = tester.getRect(_pill).width;

        await tester.tap(_icons.at(targetIndex));
        await tester.pump();

        final firstFrameRect = tester.getRect(_pill);
        expect(
          (firstFrameRect.center.dx - targetIconCenter).abs(),
          lessThan(0.5),
        );
        expect((firstFrameRect.width - baseWidth).abs(), lessThan(0.5));
      });
    }

    testWidgets('clean dispose mid-flight throws zero exceptions',
        (tester) async {
      await _pumpNavHost(tester, locale: const Locale('en'));
      await tester.tap(_icons.at(3));
      await tester.pump(const Duration(milliseconds: 32));
      // Unmount while the spring simulation is actively ticking.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Pillar #4: Scroll-Coupled GlassAppBar', () {
    testWidgets(
      'couples GlassSurface.strength 1:1 (0.0 -> 0.5 -> 1.0) to scrollController '
      'with zero parent rebuilds',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        var hostBuilds = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                hostBuilds++;
                return Scaffold(
                  extendBodyBehindAppBar: true,
                  appBar: GlassAppBar(
                    scrollController: controller,
                    scrollRevealExtent: 28.0,
                    title: const Text('Scroll Glass'),
                  ),
                  body: ListView.builder(
                    controller: controller,
                    itemCount: 40,
                    itemBuilder: (_, i) =>
                        SizedBox(height: 60, child: Text('Row $i')),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final buildsAfterMount = hostBuilds;
        double readStrength() => tester
            .widget<GlassSurface>(find.byKey(GlassAppBar.glassKey))
            .strength;

        expect(readStrength(), closeTo(0.0, 0.001));

        // 14dp / 28dp == 0.5
        controller.jumpTo(14.0);
        await tester.pump();
        expect(readStrength(), closeTo(0.5, 0.001));

        // 28dp / 28dp == 1.0
        controller.jumpTo(28.0);
        await tester.pump();
        expect(readStrength(), closeTo(1.0, 0.001));

        // Beyond extent clamps to 1.0
        controller.jumpTo(120.0);
        await tester.pump();
        expect(readStrength(), closeTo(1.0, 0.001));

        // Back to top returns to 0.0
        controller.jumpTo(0.0);
        await tester.pump();
        expect(readStrength(), closeTo(0.0, 0.001));

        // Parent never rebuilt during scroll updates.
        expect(hostBuilds, equals(buildsAfterMount));
      },
    );

    testWidgets(
      'EducationDetailScreen wires scrollController into GlassAppBar and ramps '
      'glass strength on scroll',
      (tester) async {
        tester.view.physicalSize = const Size(390, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        AppLocale.languageCode.value = 'en';

        final longBody = List.generate(
          30,
          (i) => 'Paragraph ${i + 1}: Tailor measurable resume achievements '
              'for Saudi ATS recruiters with clear impact metrics.',
        ).join('\n\n');

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: EducationDetailScreen(
                fallback: {
                  'title': 'ATS Guide',
                  'body': longBody,
                  'badge': 'Guide',
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final appBar = tester.widget<GlassAppBar>(find.byType(GlassAppBar));
        expect(appBar.scrollController, isNotNull);

        double readStrength() => tester
            .widget<GlassSurface>(find.byKey(GlassAppBar.glassKey))
            .strength;

        expect(readStrength(), closeTo(0.0, 0.001));

        appBar.scrollController!.jumpTo(14.0);
        await tester.pump();
        expect(readStrength(), closeTo(0.5, 0.001));

        appBar.scrollController!.jumpTo(28.0);
        await tester.pump();
        expect(readStrength(), closeTo(1.0, 0.001));

        appBar.scrollController!.jumpTo(0.0);
        await tester.pump();
        expect(readStrength(), closeTo(0.0, 0.001));
      },
    );
  });
}
