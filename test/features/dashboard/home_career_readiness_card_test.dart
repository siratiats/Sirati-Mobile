import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis_screen.dart';
import 'package:sirati/features/dashboard/domain/dashboard_summary.dart';
import 'package:sirati/features/dashboard/presentation/home/home_career_readiness_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';

import '../../support/contrast_probe.dart';

class _FakeContent extends MobileContentService {
  _FakeContent({
    this.cvRows = const [],
    this.jobs = const [],
  });

  final List<Map<String, dynamic>> cvRows;
  final List<Map<String, dynamic>> jobs;

  @override
  Future<Map<String, dynamic>> myCvs(
    bool english, {
    bool force = false,
  }) async =>
      {'title': 'My CVs', 'items': cvRows};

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
      {'items': jobs};
}

GeneratedCv _makeCv({int id = 42, Object? score = 82}) => GeneratedCv.fromJson({
      'id': id,
      'target_job_title': 'Senior Product Designer مصمم منتجات',
      'generated_markdown': 'Product design & UX systems',
      'score_total': score,
      'ai_status': 'completed',
      'created_at': '2026-11-01T10:00:00Z',
    });

Map<String, dynamic> _saudiJob({
  int id = 101,
  String title = 'Senior Flutter Engineer مهندس فلاتر',
  String company = 'Elm علم',
  String city = 'Riyadh',
  bool verified = true,
}) =>
    {
      'id': id,
      'language': 'en',
      'title': title,
      'company': company,
      'location': city,
      'city': city,
      'is_remote': false,
      'body': 'Build high-craft mobile apps in Saudi Arabia.',
      'category': 'tech',
      'apply_method': 'url',
      'apply_url': 'https://careers.elm.sa/jobs/101',
      'published_at': DateTime.now()
          .subtract(const Duration(hours: 6))
          .toUtc()
          .toIso8601String(),
      'is_verified': verified,
    };

DashboardSummary _summary({int? cvCount = 4, int? analysisCount = 6}) =>
    DashboardSummary(
      name: 'Noura نورة',
      status: 'active',
      cvCount: cvCount,
      analysisCount: analysisCount,
      unreadNotifications: 0,
      latestNewsTitle: '',
      latestNewsSubtitle: '',
      offline: false,
    );

Future<void> _pumpCard(
  WidgetTester tester, {
  required bool arabic,
  required bool dark,
  double width = 390,
  double textScale = 1.0,
  bool reduceMotion = false,
  DashboardSummary? summary,
  GeneratedCv? latestCv,
  List<Map<String, dynamic>>? cvRows,
  List<Map<String, dynamic>>? jobs,
  ValueChanged<DashboardTab>? onNavigate,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  AppLocale.languageCode.value = arabic ? 'ar' : 'en';
  final resolvedSummary = summary ?? _summary();
  final resolvedRows = cvRows ??
      [
        if (latestCv != null)
          {
            'id': latestCv.id,
            'title': latestCv.targetJobTitle,
            'score_total': latestCv.hasScore ? latestCv.scoreTotal : null,
          },
      ];
  final resolvedJobs = jobs ?? [_saudiJob(), _saudiJob(id: 102, title: 'Data Lead')];

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        mobileContentServiceProvider.overrideWithValue(
          _FakeContent(cvRows: resolvedRows, jobs: resolvedJobs),
        ),
        latestDashboardCvProvider(!arabic)
            .overrideWith((ref) async => latestCv),
      ],
      child: MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: arabic)
            : AppTheme.lightFor(arabic: arabic),
        locale: Locale(arabic ? 'ar' : 'en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: HomeCareerReadinessCard(
              summary: resolvedSummary,
              onNavigate: onNavigate ?? (_) {},
            ),
          ),
        ),
      ),
    ),
  );
  if (reduceMotion) {
    await tester.pump();
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    MobileContentService.invalidate();
    LivelyIcon.debugResetTurns();
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
  });

  group('HomeCareerReadinessCard matrix (EN/AR x light/dark)', () {
    for (final arabic in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets(
          'renders populated Bento Hero with AA contrast and Latin digits '
          '(ar=$arabic dark=$dark)',
          (tester) async {
            await _pumpCard(
              tester,
              arabic: arabic,
              dark: dark,
              latestCv: _makeCv(score: 88),
            );

            expect(
              find.byKey(HomeCareerReadinessCard.cardKey),
              findsOneWidget,
            );
            expect(find.byType(AnimatedScoreRing), findsOneWidget);
            expect(find.byType(GlassSurface), findsOneWidget);
            expect(find.text('88'), findsOneWidget);
            expect(find.text('4'), findsOneWidget);
            expect(find.text('2'), findsOneWidget);
            expect(
              find.text('Senior Flutter Engineer مهندس فلاتر'),
              findsOneWidget,
            );

            // Never Eastern Arabic digits even in Arabic locale.
            final easternDigits = RegExp(r'[٠-٩]');
            for (final widget in tester.widgetList<Text>(find.byType(Text))) {
              final data = widget.data ?? '';
              expect(
                easternDigits.hasMatch(data),
                isFalse,
                reason: 'Expected Latin digits only, found: "$data"',
              );
            }

            expectAllTextAa('readiness bento ar=$arabic dark=$dark');
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('HomeCareerReadinessCard responsive 320px + 2.0x scale', () {
    for (final arabic in [false, true]) {
      testWidgets(
        'zero overflow at 320px width and 2.0x text scale (ar=$arabic)',
        (tester) async {
          await _pumpCard(
            tester,
            arabic: arabic,
            dark: false,
            width: 320,
            textScale: 2.0,
            latestCv: _makeCv(score: 74),
          );

          expect(find.byKey(HomeCareerReadinessCard.cardKey), findsOneWidget);
          expect(find.byType(AnimatedScoreRing), findsOneWidget);
          expect(find.byType(GlassSurface), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('HomeCareerReadinessCard reduced motion', () {
    testWidgets('snaps score ring immediately when disableAnimations is true',
        (tester) async {
      await _pumpCard(
        tester,
        arabic: false,
        dark: false,
        reduceMotion: true,
        latestCv: _makeCv(score: 91),
      );

      final paint = tester.widget<CustomPaint>(
        find.byKey(AnimatedScoreRing.ringKey),
      );
      final painter = paint.painter! as AnimatedScoreRingPainter;
      expect(painter.progress, closeTo(0.91, 0.001));
      expect(find.text('91'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('HomeCareerReadinessCard interactions & unscored state', () {
    testWidgets('tapping Bento tiles routes to CVs, Jobs, ATS, and top job',
        (tester) async {
      final tabs = <DashboardTab>[];
      await _pumpCard(
        tester,
        arabic: false,
        dark: false,
        latestCv: _makeCv(score: 79),
        onNavigate: tabs.add,
      );

      await tester.tap(find.byKey(HomeCareerReadinessCard.cvsTileKey));
      await tester.pumpAndSettle();
      expect(tabs, [DashboardTab.myCvs]);

      await tester.tap(find.byKey(HomeCareerReadinessCard.jobsTileKey));
      await tester.pumpAndSettle();
      expect(tabs, [DashboardTab.myCvs, DashboardTab.jobNews]);

      await tester.tap(find.byKey(HomeCareerReadinessCard.scoreTileKey));
      await tester.pumpAndSettle();
      expect(find.byType(CvAnalysisScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(CvAnalysisScreen))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(HomeCareerReadinessCard.glassStripKey));
      await tester.pumpAndSettle();
      expect(find.byType(JobNewsDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('unscored user shows honest state and quick CTA fallback',
        (tester) async {
      final tabs = <DashboardTab>[];
      await _pumpCard(
        tester,
        arabic: false,
        dark: true,
        summary: _summary(cvCount: 0, analysisCount: 0),
        latestCv: null,
        cvRows: const [],
        jobs: const [],
        onNavigate: tabs.add,
      );

      // Must never fabricate a "0" ATS score.
      expect(find.byType(AnimatedScoreRing), findsOneWidget);
      final ringText = find.descendant(
        of: find.byType(AnimatedScoreRing),
        matching: find.text('0'),
      );
      expect(ringText, findsNothing);

      expectAllTextAa('readiness unscored dark');

      await tester.tap(find.byKey(HomeCareerReadinessCard.glassStripKey));
      await tester.pumpAndSettle();
      expect(tabs, [DashboardTab.jobNews]);
      expect(tester.takeException(), isNull);
    });
  });
}
