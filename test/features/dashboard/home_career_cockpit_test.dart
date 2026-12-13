import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/domain/dashboard_summary.dart';
import 'package:sirati/features/dashboard/presentation/home/home_career_cockpit_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_job_match_diff_card.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';

import '../../support/contrast_probe.dart';

class _FakeContent extends MobileContentService {
  _FakeContent({this.cvRows = const []});

  final List<Map<String, dynamic>> cvRows;

  @override
  Future<Map<String, dynamic>> myCvs(
    bool english, {
    bool force = false,
  }) async =>
      {'title': 'My CVs', 'items': cvRows};
}

GeneratedCv _makeCv({
  int id = 88,
  String title = 'Senior Backend Engineer مهندس خلفية',
  Object? score = 84,
}) =>
    GeneratedCv.fromJson({
      'id': id,
      'target_job_title': title,
      'generated_markdown': 'Backend architecture & APIs',
      'score_total': score,
      'ai_status': 'completed',
      'created_at': '2026-12-01T08:00:00Z',
    });

DashboardSummary _summary({int? cvCount = 3}) => DashboardSummary(
      name: 'Khalid خالد',
      status: 'active',
      cvCount: cvCount,
      analysisCount: 5,
      unreadNotifications: 2,
      latestNewsTitle: '',
      latestNewsSubtitle: '',
      offline: false,
    );

Future<void> _pumpCockpitAndDiff(
  WidgetTester tester, {
  required bool arabic,
  required bool dark,
  double width = 390,
  double textScale = 1.0,
  bool reduceMotion = false,
  GeneratedCv? latestCv,
  DashboardSummary? summary,
  VoidCallback? onCreateCv,
  VoidCallback? onScanPdf,
  ValueChanged<int?>? onOpenScore,
  VoidCallback? onJobMatch,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  AppLocale.languageCode.value = arabic ? 'ar' : 'en';
  final rows = [
    if (latestCv != null)
      {
        'id': latestCv.id,
        'title': latestCv.targetJobTitle,
        'score_total': latestCv.hasScore ? latestCv.scoreTotal : null,
      },
  ];

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        mobileContentServiceProvider.overrideWithValue(
          _FakeContent(cvRows: rows),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HomeCareerCockpitCard(
                  summary: summary ?? _summary(),
                  onCreateCv: onCreateCv ?? () {},
                  onScanPdf: onScanPdf ?? () {},
                  onOpenScore: onOpenScore ?? (_) {},
                ),
                const SizedBox(height: 12),
                HomeJobMatchDiffCard(onTap: onJobMatch ?? () {}),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    MobileContentService.invalidate();
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
  });

  group('Option B2 Career Cockpit + Diff Proof matrix (AR/EN x light/dark)', () {
    for (final arabic in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets(
            'renders with strict AA contrast and equal outer edges '
            '(ar=$arabic dark=$dark)', (tester) async {
          await _pumpCockpitAndDiff(
            tester,
            arabic: arabic,
            dark: dark,
            latestCv: _makeCv(score: 86),
          );

          final cockpitRect =
              tester.getRect(find.byKey(HomeCareerCockpitCard.cardKey));
          final diffRect =
              tester.getRect(find.byKey(HomeJobMatchDiffCard.cardKey));
          expect(cockpitRect.left, diffRect.left);
          expect(cockpitRect.right, diffRect.right);

          expect(find.byType(AnimatedScoreRing), findsOneWidget);
          expect(find.text('86%'), findsOneWidget);
          expect(
            find.text('Senior Backend Engineer مهندس خلفية'),
            findsOneWidget,
          );

          expectAllTextAa('cockpit+diff text ar=$arabic dark=$dark');
          expectAllIconsAa('cockpit+diff icons ar=$arabic dark=$dark');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Option B2 responsive 320px + 2.0x text scale + reduced motion', () {
    for (final arabic in [false, true]) {
      testWidgets('no overflow on 320px at 2.0x scale (ar=$arabic)',
          (tester) async {
        await _pumpCockpitAndDiff(
          tester,
          arabic: arabic,
          dark: true,
          width: 320,
          textScale: 2.0,
          reduceMotion: true,
          latestCv: _makeCv(score: 74),
        );

        expect(find.byKey(HomeCareerCockpitCard.cardKey), findsOneWidget);
        expect(find.byKey(HomeJobMatchDiffCard.cardKey), findsOneWidget);
        expectAllTextAa('cockpit+diff 320px 2x ar=$arabic');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Option B2 interactions & unscored invariant', () {
    testWidgets('unscored CV never fabricates 0% and all actions fire',
        (tester) async {
      var created = 0;
      var scanned = 0;
      int? openedScoreCvId = -1;
      var matched = 0;

      await _pumpCockpitAndDiff(
        tester,
        arabic: true,
        dark: false,
        latestCv: _makeCv(id: 55, score: null),
        onCreateCv: () => created++,
        onScanPdf: () => scanned++,
        onOpenScore: (id) => openedScoreCvId = id,
        onJobMatch: () => matched++,
      );

      expect(find.text('0%'), findsNothing);

      await tester.tap(find.byKey(HomeCareerCockpitCard.scoreAreaKey));
      await tester.pumpAndSettle();
      expect(openedScoreCvId, 55);

      await tester.tap(find.byKey(HomeCareerCockpitCard.createButtonKey));
      await tester.pumpAndSettle();
      expect(created, 1);

      await tester.tap(find.byKey(HomeCareerCockpitCard.atsButtonKey));
      await tester.pumpAndSettle();
      expect(scanned, 1);

      await tester.tap(find.byKey(HomeJobMatchDiffCard.actionKey));
      await tester.pumpAndSettle();
      expect(matched, 1);
    });
  });
}
