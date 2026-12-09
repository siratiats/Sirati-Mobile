import 'dart:async';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_screen.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_pressable_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';

class _FakeJobsContent extends MobileContentService {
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
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    return {
      'title': 'Job News',
      'items': [
        {
          'id': 1,
          'language': english ? 'en' : 'ar',
          'title': english ? 'Staff Mobile Architect' : 'مهندس معماري للجوال',
          'body': english
              ? 'First job unique description text.'
              : 'وصف فريد للوظيفة الأولى.',
          'company': 'Sirati',
          'location': english ? 'Riyadh' : 'الرياض',
          'category': 'tech',
          'apply_method': 'url',
          'apply_url': 'https://careers.siratie.com/1',
          'published_at': now,
        },
        {
          'id': 2,
          'language': english ? 'en' : 'ar',
          'title': english ? 'Platform Data Engineer' : 'مهندس بيانات ومنصات',
          'body': english
              ? 'Second job unique description text.'
              : 'وصف فريد للوظيفة الثانية.',
          'company': 'DataCorp',
          'location': english ? 'Jeddah' : 'جدة',
          'category': 'tech',
          'apply_method': 'email',
          'apply_email': 'hiring@datacorp.example',
          'published_at': now,
        },
      ],
    };
  }
}

class _PushRecorder extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) pushCount++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  tearDown(() => AppLocale.languageCode.value = 'ar');

  Future<_PushRecorder> pumpJobs(
    WidgetTester tester, {
    required Size size,
    String language = 'en',
    bool disableAnimations = true,
    List<DisplayFeature> displayFeatures = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AppLocale.languageCode.value = language;
    final observer = _PushRecorder();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobileContentServiceProvider.overrideWithValue(_FakeJobsContent()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: language == 'ar'),
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          navigatorObservers: [observer],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              displayFeatures: displayFeatures,
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          home: const Scaffold(body: JobNewsScreen()),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    return observer;
  }

  for (final language in const ['en', 'ar']) {
    testWidgets(
      'Expanded (1180x820) auto-selects first job and updates inline without pushing [$language]',
      (tester) async {
        final observer = await pumpJobs(
          tester,
          size: const Size(1180, 820),
          language: language,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(JobNewsScreen.masterDetailKey), findsOneWidget);
        expect(find.byType(JobNewsDetailScreen), findsOneWidget);

        final firstBody = language == 'en'
            ? 'First job unique description text.'
            : 'وصف فريد للوظيفة الأولى.';
        final secondTitle =
            language == 'en' ? 'Platform Data Engineer' : 'مهندس بيانات ومنصات';
        final secondBody = language == 'en'
            ? 'Second job unique description text.'
            : 'وصف فريد للوظيفة الثانية.';

        // First job is auto-selected in the detail pane.
        expect(find.text(firstBody), findsOneWidget);
        expect(find.text(secondBody), findsNothing);

        // Verify start/end geometry respects LTR vs RTL.
        final detailRect = tester.getRect(find.byType(JobNewsDetailScreen));
        final listCardRect = tester.getRect(find.text(secondTitle));
        if (language == 'en') {
          expect(listCardRect.right, lessThanOrEqualTo(detailRect.left + 1));
        } else {
          expect(detailRect.right, lessThanOrEqualTo(listCardRect.left + 1));
        }

        // Tapping the second job updates the detail pane inline (no push).
        await tester.tap(find.text(secondTitle));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(tester.takeException(), isNull);
        expect(observer.pushCount, 0);
        expect(find.text(secondBody), findsOneWidget);
        expect(find.text(firstBody), findsNothing);
      },
    );

    testWidgets(
      'Expanded foldable with vertical hinge avoids hinge overlap [$language]',
      (tester) async {
        const hingeBounds = Rect.fromLTWH(440, 0, 20, 840);
        await pumpJobs(
          tester,
          size: const Size(900, 840),
          language: language,
          displayFeatures: const [
            DisplayFeature(
              bounds: hingeBounds,
              type: DisplayFeatureType.hinge,
              state: DisplayFeatureState.postureFlat,
            ),
          ],
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(JobNewsScreen.masterDetailKey), findsOneWidget);

        final detailRect = tester.getRect(find.byType(JobNewsDetailScreen));
        if (language == 'en') {
          expect(detailRect.left, greaterThanOrEqualTo(hingeBounds.right));
        } else {
          expect(detailRect.right, lessThanOrEqualTo(hingeBounds.left));
        }
      },
    );

    testWidgets(
      'Expanded foldable with leading NavigationRail aligns Master-Detail to physical hinge [$language]',
      (tester) async {
        const windowSize = Size(1100, 840);
        const railWidth = 80.0;
        const hingeBounds = Rect.fromLTWH(540, 0, 20, 840);

        tester.view.physicalSize = windowSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        AppLocale.languageCode.value = language;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mobileContentServiceProvider
                  .overrideWithValue(_FakeJobsContent()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: language == 'ar'),
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  displayFeatures: const [
                    DisplayFeature(
                      bounds: hingeBounds,
                      type: DisplayFeatureType.hinge,
                      state: DisplayFeatureState.postureFlat,
                    ),
                  ],
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: const Scaffold(
                body: Row(
                  children: [
                    SizedBox(width: railWidth),
                    Expanded(child: JobNewsScreen()),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));

        expect(tester.takeException(), isNull);
        expect(find.byKey(JobNewsScreen.masterDetailKey), findsOneWidget);

        final secondTitle =
            language == 'en' ? 'Platform Data Engineer' : 'مهندس بيانات ومنصات';
        final listCardRect = tester.getRect(find.text(secondTitle));
        final detailRect = tester.getRect(find.byType(JobNewsDetailScreen));

        if (language == 'en') {
          expect(listCardRect.right, lessThanOrEqualTo(hingeBounds.left + 0.5));
          expect(detailRect.left, closeTo(hingeBounds.right, 0.5));
        } else {
          expect(
            listCardRect.left,
            greaterThanOrEqualTo(hingeBounds.right - 0.5),
          );
          expect(detailRect.right, closeTo(hingeBounds.left, 0.5));
        }
      },
    );
  }

  testWidgets('Compact (390x844) pushes detail screen instead of master-detail',
      (tester) async {
    final observer = await pumpJobs(
      tester,
      size: const Size(390, 844),
      language: 'en',
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(JobNewsScreen.masterDetailKey), findsNothing);
    expect(find.byType(JobNewsDetailScreen), findsNothing);

    await tester.tap(find.text('Platform Data Engineer'));
    await tester.pumpAndSettle();

    expect(observer.pushCount, 1);
    expect(find.byType(JobNewsDetailScreen), findsOneWidget);
    expect(find.text('Second job unique description text.'), findsOneWidget);
  });

  testWidgets(
    'Expanded Master-Detail with live animations disables HeroMode so pushing a route never throws duplicate Hero tags',
    (tester) async {
      await pumpJobs(
        tester,
        size: const Size(1180, 820),
        language: 'en',
        disableAnimations: false,
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(JobNewsScreen.masterDetailKey), findsOneWidget);
      expect(find.byType(JobNewsDetailScreen), findsOneWidget);

      // Every HeroMode inside Master-Detail must be disabled so the list title
      // and embedded detail title never collide on job-news-title-<id>.
      final heroModes = tester.widgetList<HeroMode>(find.byType(HeroMode));
      expect(heroModes, isNotEmpty);
      for (final mode in heroModes) {
        expect(mode.enabled, isFalse);
      }

      // Pushing a new route triggers HeroController._allHeroesFor on the
      // Master-Detail subtree; duplicate enabled tags would crash here.
      final nav = Navigator.of(tester.element(find.byType(JobNewsScreen)));
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Next route')),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Next route'), findsOneWidget);

      nav.pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Compact (390x844) with live animations flies spatial title Hero cleanly to detail and back',
    (tester) async {
      final observer = await pumpJobs(
        tester,
        size: const Size(390, 844),
        language: 'en',
        disableAnimations: false,
      );

      expect(tester.takeException(), isNull);
      final cardHero = tester
          .widgetList<Hero>(find.byType(Hero))
          .where((h) => h.tag == JobTitleHero.tagFor(2));
      expect(cardHero, hasLength(1));

      await tester.tap(find.text('Platform Data Engineer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      expect(tester.takeException(), isNull);

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(observer.pushCount, 1);
      expect(find.byType(JobNewsDetailScreen), findsOneWidget);

      // Pop back and verify reverse flight completes cleanly.
      Navigator.of(tester.element(find.byType(JobNewsDetailScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
