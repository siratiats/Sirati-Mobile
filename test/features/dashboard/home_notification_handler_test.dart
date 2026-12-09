import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/home_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_loader_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_target_job.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/services/notification_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const secureStorage =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    AppLocale.languageCode.value = 'en';
    MobileContentService.invalidate();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, (call) async => null);
  });

  tearDown(() {
    NotificationService.instance.onNotificationTap = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, null);
  });

  testWidgets('HomeScreen owns the tap handler only while mounted',
      (tester) async {
    final client = MockClient(
      (_) async => http.Response('{"data":{}}', 200,
          headers: {'content-type': 'application/json'}),
    );
    await http.runWithClient(() async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const HomeScreen(),
        ),
      ));
      await tester.pump();
      expect(NotificationService.instance.onNotificationTap, isNotNull);

      // Logout replaces the shell; later taps must be buffered, not routed
      // through the disposed screen.
      await tester.pumpWidget(const SizedBox());
      expect(NotificationService.instance.onNotificationTap, isNull);
    }, () => client);
  });

  testWidgets('a newer shell keeps its handler when an older one disposes',
      (tester) async {
    final client = MockClient(
      (_) async => http.Response('{"data":{}}', 200,
          headers: {'content-type': 'application/json'}),
    );
    await http.runWithClient(() async {
      void other(Map<String, dynamic> _) {}
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const HomeScreen(),
        ),
      ));
      await tester.pump();
      NotificationService.instance.onNotificationTap = other;

      await tester.pumpWidget(const SizedBox());
      expect(NotificationService.instance.onNotificationTap, other);
    }, () => client);
  });

  testWidgets(
      'tapping a smart job notification opens the exact job and launches Tailor CV in one tap',
      (tester) async {
    final requestedUrls = <String>[];
    final client = MockClient((request) async {
      requestedUrls.add(request.url.path);
      if (request.url.path.endsWith('/mobile/job-news/42')) {
        return http.Response(
          jsonEncode({
            'data': {
              'id': 42,
              'language': 'en',
              'title': 'Senior Flutter Engineer',
              'company': 'Elm',
              'location': 'Riyadh',
              'body': 'Build high-craft Flutter apps for Saudi users.',
              'category': 'tech',
              'apply_method': 'url',
              'apply_url': 'https://careers.elm.sa/jobs/42',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{"data":{"items":[]}}', 200,
          headers: {'content-type': 'application/json'});
    });

    RouteSettings? pushedRoute;
    await http.runWithClient(() async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          onGenerateRoute: (settings) {
            pushedRoute = settings;
            return MaterialPageRoute<void>(builder: (_) => const Scaffold());
          },
          home: const HomeScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      NotificationService.instance.onNotificationTap!({
        'action_type': 'job_news',
        'action_url': 'job-news/42?action=match',
        'match_percent': 92,
      });
      await tester.pumpAndSettle();

      expect(requestedUrls.any((p) => p.endsWith('/mobile/job-news/42')),
          isTrue);
      expect(find.byType(JobNewsDetailScreen), findsOneWidget);
      expect(find.text('Senior Flutter Engineer'), findsOneWidget);
      expect(find.byKey(JobNewsDetailScreen.tailorPrimaryKey), findsOneWidget);

      await tester.tap(find.byKey(JobNewsDetailScreen.tailorPrimaryKey));
      await tester.pumpAndSettle();

      expect(pushedRoute?.name, AppRoutes.createCv);
      final target = pushedRoute!.arguments! as CvTargetJob;
      expect(target.title, 'Senior Flutter Engineer');
      expect(
        target.description,
        'Build high-craft Flutter apps for Saudi users.',
      );
    }, () => client);
  });

  testWidgets(
      'JobNewsLoaderScreen shows error on failed fetch and recovers on retry',
      (tester) async {
    var shouldFail = true;
    final content = _FakeJobDetailContent(
      onFetch: (id) async {
        if (shouldFail) {
          throw const ApiException('Server unavailable', statusCode: 503);
        }
        return {
          'id': id,
          'language': 'en',
          'title': 'Cloud Architect',
          'company': 'STC',
          'location': 'Riyadh',
          'body': 'Lead cloud migrations.',
          'category': 'tech',
          'apply_method': 'none',
        };
      },
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [mobileContentServiceProvider.overrideWithValue(content)],
      child: MaterialApp(
        theme: AppTheme.lightFor(arabic: false),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const JobNewsLoaderScreen(jobId: 88, emphasizeTailorCv: true),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Server unavailable'), findsOneWidget);
    shouldFail = false;

    final l10n = AppLocalizations.of(
        tester.element(find.byType(JobNewsLoaderScreen)));
    await tester.tap(find.text(l10n.retry));
    await tester.pumpAndSettle();

    expect(find.byType(JobNewsDetailScreen), findsOneWidget);
    expect(find.text('Cloud Architect'), findsOneWidget);
    expect(find.byKey(JobNewsDetailScreen.tailorPrimaryKey), findsOneWidget);
  });

  testWidgets(
      'Expanded (>= 840dp) smart job notification syncs Master-Detail selection without pushing',
      (tester) async {
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final now = DateTime.now().toUtc().toIso8601String();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/mobile/job-news/42')) {
        return http.Response(
          jsonEncode({
            'data': {
              'id': 42,
              'language': 'en',
              'title': 'Senior Flutter Engineer',
              'company': 'Elm',
              'location': 'Riyadh',
              'body': 'Notification job unique body.',
              'category': 'tech',
              'apply_method': 'url',
              'apply_url': 'https://careers.elm.sa/jobs/42',
              'published_at': now,
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({
          'data': {
            'title': 'Job News',
            'items': [
              {
                'id': 1,
                'language': 'en',
                'title': 'Staff Backend Engineer',
                'company': 'Sirati',
                'location': 'Riyadh',
                'body': 'First feed job body.',
                'category': 'tech',
                'apply_method': 'url',
                'apply_url': 'https://careers.siratie.com/1',
                'published_at': now,
              },
              {
                'id': 2,
                'language': 'en',
                'title': 'Data Platform Lead',
                'company': 'DataCorp',
                'location': 'Jeddah',
                'body': 'Second feed job body.',
                'category': 'tech',
                'apply_method': 'email',
                'apply_email': 'hiring@datacorp.example',
                'published_at': now,
              },
            ],
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final observer = _NavPushCounter();
    await http.runWithClient(() async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          navigatorObservers: [observer],
          home: const HomeScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      // Tap a smart job notification for an item not in the initial feed (#42).
      NotificationService.instance.onNotificationTap!({
        'action_type': 'job_news',
        'action_url': 'job-news/42?action=match',
      });
      await tester.pumpAndSettle();

      expect(observer.pushCount, 0);
      expect(find.byKey(JobNewsScreen.masterDetailKey), findsOneWidget);
      expect(find.text('Notification job unique body.'), findsOneWidget);
      expect(find.byKey(JobNewsDetailScreen.tailorPrimaryKey), findsOneWidget);

      // Tap a smart job notification for an item already in the feed (#2).
      NotificationService.instance.onNotificationTap!({
        'action_type': 'job_news',
        'action_url': 'job-news/2?action=match',
      });
      await tester.pumpAndSettle();

      expect(observer.pushCount, 0);
      expect(find.text('Second feed job body.'), findsOneWidget);
      expect(find.text('Notification job unique body.'), findsNothing);
      expect(find.byKey(JobNewsDetailScreen.tailorPrimaryKey), findsOneWidget);

      // Tapping a card in the master list clears emphasizeTailorCv and updates detail inline.
      await tester.tap(find.text('Staff Backend Engineer'));
      await tester.pumpAndSettle();

      expect(observer.pushCount, 0);
      expect(find.text('First feed job body.'), findsOneWidget);
      expect(find.byKey(JobNewsDetailScreen.tailorPrimaryKey), findsNothing);
    }, () => client);
  });
}

class _NavPushCounter extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) pushCount++;
    super.didPush(route, previousRoute);
  }
}

class _FakeJobDetailContent extends MobileContentService {
  _FakeJobDetailContent({required this.onFetch});

  final Future<Map<String, dynamic>> Function(int id) onFetch;

  @override
  Future<Map<String, dynamic>> jobNewsItem(int id, bool english) => onFetch(id);
}
