import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/routing/entitlement_store.dart';
import 'package:sirati/features/app/sirati_route_table.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis_loader_screen.dart';
import 'package:sirati/features/dashboard/application/premium_gate_controller.dart';
import 'package:sirati/features/dashboard/data/subscription_plans_repository.dart';
import 'package:sirati/features/dashboard/domain/subscription_offer.dart';
import 'package:sirati/features/dashboard/presentation/not_found_screen.dart';
import 'package:sirati/features/dashboard/presentation/premium_gate_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_loader_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/routing/app_router.dart';
import 'package:sirati/shared/theme/app_theme.dart';

void main() {
  setUpAll(registerSiratiRouteWidgets);

  tearDown(() {
    AppRouter.pendingLocation = null;
    EntitlementStore.hasPremium = false;
  });

  group('AppRouter.parse', () {
    test('named routes', () {
      expect(AppRouter.parse('/home').name, AppRoutes.home);
      expect(AppRouter.parse('/login').unknown, isFalse);
      expect(AppRouter.parse('/create-cv').name, AppRoutes.createCv);
      expect(AppRouter.parse('/mycvs').name, AppRoutes.myCvs);
    });

    test('strips trailing slash', () {
      expect(AppRouter.parse('/home/').name, AppRoutes.home);
    });

    test('parses CV and analysis ids', () {
      final cv = AppRouter.parse('/cv/42');
      expect(cv.id, 42);
      expect(cv.name, AppRoutes.cv(42));
      expect(cv.unknown, isFalse);

      final analysis = AppRouter.parse('/analysis/7');
      expect(analysis.id, 7);
      expect(analysis.name, AppRoutes.analysis(7));
    });

    test('sirati://app deep links', () {
      expect(AppRouter.parse('sirati://app').name, AppRoutes.splash);
      expect(AppRouter.parse('sirati://app/home').name, AppRoutes.home);
      expect(AppRouter.parse('sirati://app/cv/9').id, 9);
      expect(AppRouter.parse('sirati://app/cv/9').name, AppRoutes.cv(9));
    });

    test('unknown routes are flagged, never crash', () {
      final parsed = AppRouter.parse('/does-not-exist');
      expect(parsed.unknown, isTrue);
    });

    test('premium is entitlement-gated', () {
      final parsed = AppRouter.parse('/premium');
      expect(parsed.requiresEntitlement, isTrue);
      expect(parsed.unknown, isFalse);
    });

    test('parses /job-news/:id and /jobs/:id preserving ?action=match', () {
      for (final raw in [
        '/job-news/42',
        '/jobs/42',
        'sirati://app/job-news/42',
        'sirati://job-news/42',
        'sirati://jobs/42',
        'https://siratie.com/job-news/42',
      ]) {
        final parsed = AppRouter.parse(raw);
        expect(parsed.unknown, isFalse, reason: raw);
        expect(parsed.ignored, isFalse, reason: raw);
        expect(parsed.id, 42, reason: raw);
        expect(parsed.name, AppRoutes.jobNewsItem(42), reason: raw);
        expect(parsed.queryParameters['action'], isNull, reason: raw);
      }

      for (final raw in [
        '/job-news/99?action=match',
        '/jobs/99?action=match',
        'sirati://app/job-news/99?action=match',
        'sirati://jobs/99?action=match',
        'https://siratie.com/job-news/99?action=match',
      ]) {
        final parsed = AppRouter.parse(raw);
        expect(parsed.unknown, isFalse, reason: raw);
        expect(parsed.ignored, isFalse, reason: raw);
        expect(parsed.id, 99, reason: raw);
        expect(parsed.name, AppRoutes.jobNewsItem(99, match: true), reason: raw);
        expect(parsed.queryParameters['action'], 'match', reason: raw);
      }

      for (final invalid in ['/job-news/0', '/job-news/-3', '/jobs/abc']) {
        final parsed = AppRouter.parse(invalid);
        expect(parsed.unknown, isTrue, reason: invalid);
      }
    });

    test('parses slugged /jobs/:id-:slug and /job-news/:id-:slug routes and /jobs index', () {
      final indexParsed = AppRouter.parse('/jobs');
      expect(indexParsed.unknown, isFalse);
      expect(indexParsed.name, AppRoutes.jobNews);

      for (final raw in [
        '/jobs/482-software-engineer-qiddiya',
        '/job-news/482-software-engineer-qiddiya',
        'https://siratie.com/jobs/482-software-engineer-qiddiya',
        'sirati://app/jobs/482-software-engineer-qiddiya',
      ]) {
        final parsed = AppRouter.parse(raw);
        expect(parsed.unknown, isFalse, reason: raw);
        expect(parsed.id, 482, reason: raw);
        expect(parsed.name, AppRoutes.jobNewsItem(482), reason: raw);
      }

      final matchParsed = AppRouter.parse(
        'https://siratie.com/jobs/482-senior-backend?ref=abc&action=match',
      );
      expect(matchParsed.unknown, isFalse);
      expect(matchParsed.id, 482);
      expect(matchParsed.name, AppRoutes.jobNewsItem(482, match: true));
      expect(matchParsed.queryParameters['ref'], 'abc');

      for (final invalid in [
        '/jobs/0-slug',
        '/jobs/-5-slug',
        '/jobs/42/go/apply',
        '/jobs/city/riyadh',
      ]) {
        final parsed = AppRouter.parse(invalid);
        expect(parsed.unknown, isTrue, reason: invalid);
      }
    });

    test('ignores external non-app URL schemes (OAuth callbacks)', () {
      for (final oauthUri in [
        'com.googleusercontent.apps.123456-abc:/oauth2redirect?code=xyz',
        'com.googleusercontent.apps.987654-def://oauth2redirect',
        'signinwithapple://callback?state=abc',
        'fb123456789://authorize',
      ]) {
        final parsed = AppRouter.parse(oauthUri);
        expect(parsed.ignored, isTrue, reason: oauthUri);
        expect(parsed.unknown, isFalse, reason: oauthUri);
        expect(AppRouter.handleIncoming(oauthUri), isFalse, reason: oauthUri);
        expect(AppRouter.pendingLocation, isNull, reason: oauthUri);

        AppRouter.onGenerateInitialRoutes(oauthUri);
        expect(AppRouter.pendingLocation, isNull, reason: oauthUri);
      }
    });
  });

  group('AppRouter.onGenerateRoute', () {
    testWidgets('unknown path builds NotFoundScreen', (tester) async {
      late Route<dynamic> generated;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en', 'US'),
          supportedLocales: const [Locale('en', 'US'), Locale('ar', 'SA')],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light,
          onGenerateRoute: (settings) {
            generated = AppRouter.onGenerateRoute(settings);
            return generated;
          },
          home: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => Navigator.of(context).pushNamed('/nope'),
                child: const Text('go'),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.byType(NotFoundScreen), findsOneWidget);
      expect(find.text('Page not found'), findsOneWidget);
    });

    testWidgets('gated route without entitlement shows premium gate',
        (tester) async {
      EntitlementStore.hasPremium = false;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            subscriptionPlansRepositoryProvider
                .overrideWithValue(_NoPlansRepository()),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light,
            onGenerateRoute: AppRouter.onGenerateRoute,
            home: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () => Navigator.of(context).pushNamed('/premium'),
                  child: const Text('go'),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.byType(PremiumGateScreen), findsOneWidget);
      final l = AppLocalizations.of(
        tester.element(find.byType(PremiumGateScreen)),
      );
      expect(find.text(l.premiumGateAppBar), findsOneWidget);
    });

    testWidgets('analysis deep link routes to CvAnalysisLoaderScreen with id',
        (tester) async {
      late Widget built;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            final route = AppRouter.onGenerateRoute(
              const RouteSettings(name: '/analysis/42'),
            ) as MaterialPageRoute;
            built = route.builder(context);
            return const SizedBox();
          },
        ),
      );
      expect(built, isA<CvAnalysisLoaderScreen>());
      expect((built as CvAnalysisLoaderScreen).analysisId, 42);
    });

    testWidgets('job-news deep link routes to JobNewsLoaderScreen with match flag',
        (tester) async {
      late Widget plainBuilt;
      late Widget matchBuilt;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            final plainRoute = AppRouter.onGenerateRoute(
              const RouteSettings(name: '/jobs/17'),
            ) as MaterialPageRoute;
            plainBuilt = plainRoute.builder(context);

            final matchRoute = AppRouter.onGenerateRoute(
              const RouteSettings(name: '/job-news/17?action=match'),
            ) as MaterialPageRoute;
            matchBuilt = matchRoute.builder(context);
            return const SizedBox();
          },
        ),
      );

      expect(plainBuilt, isA<JobNewsLoaderScreen>());
      expect((plainBuilt as JobNewsLoaderScreen).jobId, 17);
      expect((plainBuilt as JobNewsLoaderScreen).emphasizeTailorCv, isFalse);

      expect(matchBuilt, isA<JobNewsLoaderScreen>());
      expect((matchBuilt as JobNewsLoaderScreen).jobId, 17);
      expect((matchBuilt as JobNewsLoaderScreen).emphasizeTailorCv, isTrue);
    });
  });
}

class _NoPlansRepository extends SubscriptionPlansRepository {
  @override
  Future<SubscriptionOffer> load() async => const SubscriptionOffer(plans: []);
}
