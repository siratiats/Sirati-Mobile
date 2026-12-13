// Home in the iOS 26 style (restyle ticket 03): a white page with a large
// title that collapses into a small pinned title, a floating pill that stays
// put, and grey shadowless cards that darken and spring when pressed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_home_header.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_home_tab.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_jobs_section.dart';
import 'package:sirati/features/dashboard/presentation/home/home_career_cockpit_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_career_readiness_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_glass_header.dart';
import 'package:sirati/features/dashboard/presentation/home/home_job_match_diff_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_large_title.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/features/dashboard/presentation/home/home_premium_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_pressable_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_icon_badge.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';

import '../../support/contrast_probe.dart';
import 'cv_analysis_home_acceptance_test.dart'
    show Content, app, cv, verticalScroll;

void main() {
  setUp(() {
    MobileContentService.invalidate();
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
  });

  double compactTitleOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(find.byKey(DashboardHomeHeader.compactTitleKey))
      .opacity;

  for (final arabic in [false, true]) {
    for (final dark in [false, true]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            'large title collapses into the pinned bar, the pill stays put '
            '(ar=$arabic dark=$dark scale=$scale)', (tester) async {
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final latest = cv(72, id: 71);
          await tester.pumpWidget(app(
            Scaffold(body: DashboardHomeTab(onNavigate: (_) {})),
            arabic: arabic,
            dark: dark,
            scale: scale,
            latest: latest,
          ));
          await tester.pumpAndSettle();
          final c = Theme.of(tester.element(find.byType(DashboardHomeTab)))
              .extension<SiratiColors>()!;

          final pill = find.byKey(DashboardHomeHeader.pillKey);
          // Scrolled under the bar, the title leaves the viewport (offstage).
          final large =
              find.byKey(HomeLargeTitle.titleKey, skipOffstage: false);
          final largeText =
              find.descendant(of: large, matching: find.byType(Text)).first;
          final bar = find.byType(HomeGlassHeader);
          final pillAtRest = tester.getRect(pill);
          final largeAtRest = tester.getRect(large);
          final textAtRest = tester.getRect(largeText);

          // At rest: the large title is below the bar, on the start side;
          // the pill sits on the end side; the small title is hidden.
          expect(largeAtRest.top,
              greaterThanOrEqualTo(tester.getRect(bar).bottom));
          final rtl = arabic;
          if (rtl) {
            expect(pillAtRest.center.dx, lessThan(195));
            expect(textAtRest.right, greaterThan(300));
          } else {
            expect(pillAtRest.center.dx, greaterThan(195));
            expect(textAtRest.left, lessThan(90));
          }
          expect(compactTitleOpacity(tester), 0);
          // The page is the plain white (light) page, not the warm background.
          expect(
              paintedBackgroundsOf(tester.element(large)), [c.pageBackground]);
          expectAllTextAa('home at rest ar=$arabic dark=$dark');

          // A real scroll.
          await tester.drag(verticalScroll(), const Offset(0, -400));
          await tester.pumpAndSettle();
          expect(tester.getRect(pill), pillAtRest, reason: 'pill pinned');
          // The large title went up and under the bar.
          expect(tester.getRect(large).bottom,
              lessThanOrEqualTo(tester.getRect(bar).bottom));
          expect(compactTitleOpacity(tester), 1);
          // The small title is read over the glass, whatever scrolls under.
          final glass =
              tester.widget<GlassSurface>(find.byKey(HomeGlassHeader.glassKey));
          expect(glass.strength, 1);
          final title = tester.widget<Text>(find.descendant(
              of: find.byKey(DashboardHomeHeader.compactTitleKey),
              matching: find.byType(Text)));
          for (final under in const [Color(0xFF000000), Color(0xFFFFFFFF)]) {
            final tint = Color.alphaBlend(c.glassFill, under);
            expect(AppContrast.ratio(title.style!.color!, tint),
                greaterThanOrEqualTo(4.5),
                reason: 'small title on glass over $under');
          }

          // Back to the top: the small title goes away again.
          await tester.drag(verticalScroll(), const Offset(0, 800));
          await tester.pumpAndSettle();
          expect(compactTitleOpacity(tester), 0);
          expect(tester.getRect(pill), pillAtRest);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  group('card press', () {
    Future<void> pumpCard(WidgetTester tester,
        {required bool reduce, required bool dark, Color? color}) async {
      await tester.pumpWidget(MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: false)
            : AppTheme.lightFor(arabic: false),
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: Scaffold(
            body: Center(
              child: HomePressableCard(
                onTap: () {},
                color: color,
                child: const SizedBox(width: 160, height: 90),
              ),
            ),
          ),
        ),
      ));
    }

    BoxDecoration decoration(WidgetTester tester) => tester
        .widget<AnimatedContainer>(find.descendant(
            of: find.byType(HomePressableCard),
            matching: find.byType(AnimatedContainer)))
        .decoration! as BoxDecoration;

    double scale(WidgetTester tester) => tester
        .widget<AnimatedScale>(find.descendant(
            of: find.byType(HomePressableCard),
            matching: find.byType(AnimatedScale)))
        .scale;

    for (final dark in [false, true]) {
      for (final reduce in [false, true]) {
        testWidgets(
            'grey, shadowless, darkens and springs (dark=$dark '
            'reduce=$reduce)', (tester) async {
          await pumpCard(tester, reduce: reduce, dark: dark);
          final c = Theme.of(tester.element(find.byType(HomePressableCard)))
              .extension<SiratiColors>()!;
          var d = decoration(tester);
          expect(d.color, c.cardFill);
          expect(d.boxShadow, anyOf(isNull, isEmpty));
          expect(d.border, isNull);
          expect(d.borderRadius, BorderRadius.circular(AppRadius.card));
          expect(scale(tester), 1);

          final gesture = await tester
              .startGesture(tester.getCenter(find.byType(HomePressableCard)));
          await tester.pump(const Duration(milliseconds: 200));
          d = decoration(tester);
          expect(d.color, c.cardFillPressed);
          expect(d.color, isNot(c.cardFill));
          expect(scale(tester), reduce ? 1 : HomePressableCard.pressedScale);
          expect(HomePressableCard.pressedScale, closeTo(.96, .005));

          await gesture.up();
          await tester.pumpAndSettle();
          expect(decoration(tester).color, c.cardFill);
          expect(scale(tester), 1);
        });
      }
    }

    testWidgets('a custom fill darkens by the same rule', (tester) async {
      await pumpCard(tester,
          reduce: false, dark: false, color: SiratiColors.light.surfaceLow);
      final gesture = await tester
          .startGesture(tester.getCenter(find.byType(HomePressableCard)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(decoration(tester).color,
          SiratiColors.light.pressed(SiratiColors.light.surfaceLow));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('readable on the grey cards', () {
    for (final (mode, c) in [
      ('light', SiratiColors.light),
      ('dark', SiratiColors.dark),
    ]) {
      test(
          'Premium card text keeps AA at the gold shine\'s brightest, '
          'resting and pressed ($mode)', () {
        for (final fill in [c.cardFill, c.cardFillPressed]) {
          final lit = Color.alphaBlend(
            c.amberAccent.withValues(alpha: HomePremiumCard.shineStrength),
            fill,
          );
          for (final ink in [c.textPrimary, c.textSecondary]) {
            expect(AppContrast.ratio(ink, lit), greaterThanOrEqualTo(4.5),
                reason: 'ink $ink on $lit');
          }
        }
      });
    }
  });

  group('Option B2 Home layout & grouped jobs', () {
    for (final arabic in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets(
            'floating glass pill, Career Cockpit hero, Job Match Diff Proof, '
            'equal outer edges, and grouped jobs card (ar=$arabic dark=$dark)',
            (tester) async {
          tester.view.physicalSize = const Size(390, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final jobsContent = _JobsContent();
          await tester.pumpWidget(app(
            Scaffold(body: DashboardHomeTab(onNavigate: (_) {})),
            arabic: arabic,
            dark: dark,
            scale: 1,
            latest: cv(84, id: 71),
            content: jobsContent,
          ));
          await tester.pumpAndSettle();

          // 1. Header pill is a floating GlassSurface capsule.
          final pillGlass = tester
              .widget<GlassSurface>(find.byKey(DashboardHomeHeader.pillKey));
          expect(pillGlass.variant, GlassVariant.floating);
          expect(pillGlass.borderRadius, AppRadius.capsuleAll);
          expect(pillGlass.elevated, isTrue);
          expect(pillGlass.showBorder, isTrue);

          // 2. Old HomeCareerReadinessCard is replaced by HomeCareerCockpitCard.
          expect(find.byType(HomeCareerReadinessCard), findsNothing);
          expect(find.byType(HomeCareerCockpitCard), findsOneWidget);

          // 3. Career Cockpit hero & Job Match Diff Proof share equal outer edges.
          final cockpitRect =
              tester.getRect(find.byKey(HomeCareerCockpitCard.cardKey));
          final diffRect =
              tester.getRect(find.byKey(HomeJobMatchDiffCard.cardKey));
          expect(cockpitRect.left, diffRect.left);
          expect(cockpitRect.right, diffRect.right);
          expect(diffRect.top, greaterThan(cockpitRect.bottom));

          // 4. Docked Create / Scan buttons sit side by side at equal height.
          final createRect =
              tester.getRect(find.byKey(HomeCareerCockpitCard.createButtonKey));
          final atsRect =
              tester.getRect(find.byKey(HomeCareerCockpitCard.atsButtonKey));
          expect(createRect.top, atsRect.top);
          expect(createRect.height, atsRect.height);
          expect(createRect.width, closeTo(atsRect.width, 1.0));

          // 5. Job Match Diff Proof card carries the unified slate squircle badge.
          final matchBadge = tester.widget<AppIconBadge>(find.descendant(
            of: find.byKey(HomeJobMatchDiffCard.cardKey),
            matching: find.byType(AppIconBadge),
          ));
          expect(matchBadge.tone, AppIconBadgeTone.slate);

          // 6. Grouped jobs card sits above Latest CV, with Divider(indent: 68)
          // and apply-method chips.
          await tester.scrollUntilVisible(
            find.byType(HomeLatestCvSection),
            300,
            scrollable: verticalScroll(),
          );
          await tester.pumpAndSettle();

          final jobsTop = tester.getRect(find.byType(DashboardJobsSection)).top;
          final latestTop =
              tester.getRect(find.byType(HomeLatestCvSection)).top;
          expect(jobsTop, lessThan(latestTop));

          expect(find.byKey(DashboardJobsSection.cardKey), findsOneWidget);
          expect(find.byType(HomeJobRow), findsNWidgets(3));
          final dividers = tester
              .widgetList<Divider>(find.descendant(
                of: find.byKey(DashboardJobsSection.cardKey),
                matching: find.byType(Divider),
              ))
              .toList();
          expect(dividers.length, 2);
          expect(dividers.every((d) => d.indent == 66), isTrue);

          final l = AppLocalizations.of(
            tester.element(find.byType(DashboardHomeTab)),
          );
          expect(
            find.descendant(
              of: find.byKey(DashboardJobsSection.cardKey),
              matching: find.text(l.jobsApplyMethodLink),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(DashboardJobsSection.cardKey),
              matching: find.text(l.jobsApplyMethodEmail),
            ),
            findsOneWidget,
          );

          expectAllTextAa('ios26 home ar=$arabic dark=$dark');
          expectAllIconsAa('ios26 home icons ar=$arabic dark=$dark');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}

class _JobsContent extends Content {
  @override
  Future<Map<String, dynamic>> jobNews(
    bool english, {
    String? category,
    String? preset,
    String? city,
    String? region,
    int? jobTitleId,
    bool? isRemote,
    bool? isVerified,
    String? sourceType,
    String? employmentType,
    String? query,
    bool force = false,
  }) async =>
      {
        'items': [
          {
            'id': 601,
            'language': 'en',
            'title': 'Senior Flutter Engineer',
            'company': 'Elm',
            'location': 'Riyadh',
            'apply_method': 'url',
            'apply_url': 'https://careers.elm.sa/jobs/601',
            'published_label': '2h ago',
          },
          {
            'id': 602,
            'language': 'ar',
            'title': 'محلل بيانات Data Analyst',
            'company': 'سدايا SDAIA',
            'location': 'الرياض',
            'apply_method': 'email',
            'apply_email': 'jobs@sdaia.gov.sa',
            'published_label': 'اليوم',
          },
          {
            'id': 603,
            'language': 'en',
            'title': 'Product Manager',
            'company': 'Tamara',
            'location': 'Jeddah',
            'published_label': 'Yesterday',
          },
        ],
      };
}
