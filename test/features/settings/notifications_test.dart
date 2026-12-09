import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/education_detail_screen.dart';
import 'package:sirati/features/settings/application/settings_controllers.dart';
import 'package:sirati/features/settings/domain/notification_item.dart';
import 'package:sirati/features/settings/presentation/notifications_screen.dart';
import 'package:sirati/features/settings/presentation/privacy_policy_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/services/notification_service.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

Map<String, dynamic> _row(int id,
        {bool read = false, String? type, String? url}) =>
    {
      'id': id,
      'title': 'Note $id',
      'body': 'Body $id',
      'is_read': read,
      'created_at': '2026-09-20T10:00:00Z',
      'action_type': type,
      'action_url': url,
    };

class _FakeContent extends MobileContentService {
  _FakeContent(this.rows);
  List<Map<String, dynamic>> rows;
  Object? markError;
  Future<void>? markGate;
  final marked = <Object>[];
  int fetches = 0;

  @override
  Future<Map<String, dynamic>> notifications({bool force = false}) async {
    fetches++;
    return {'items': rows};
  }

  @override
  Future<Map<String, dynamic>> markNotificationRead(int id) async {
    marked.add(id);
    if (markGate != null) await markGate;
    if (markError != null) throw markError!;
    rows = [
      for (final r in rows)
        if (r['id'] == id) {...r, 'is_read': true} else r,
    ];
    return {};
  }

  @override
  Future<void> markAllNotificationsRead() async {
    marked.add('all');
    if (markError != null) throw markError!;
  }
}

void main() {
  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      testWidgets('empty inbox refresh fetches new notifications ($language, dark=$dark)', (tester) async {
        AppLocale.languageCode.value = language;
        SessionCache.instance.clear();
        final content = _FakeContent([]);
        await tester.pumpWidget(ProviderScope(overrides: [
          mobileContentServiceProvider.overrideWithValue(content),
        ], child: MaterialApp(
          theme: dark ? AppTheme.darkFor(arabic: language == 'ar')
              : AppTheme.lightFor(arabic: language == 'ar'),
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const NotificationsScreen(),
        )));
        await tester.pumpAndSettle();
        expect(content.fetches, 1);
        content.rows = [_row(42)];
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 400));
        await tester.pumpAndSettle();
        expect(content.fetches, 2);
        expect(find.text('Note 42'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  group('NotificationItem', () {
    test('a row opens something exactly when it resolves past the inbox', () {
      for (final (type, url, opens) in <(String?, String?, bool)>[
        ('url', 'https://x.io', true),
        ('screen', 'jobs', true),
        ('screen', 'my-cvs/12', true),
        ('open_cv', '/cv/12', true),
        ('job_news', '/mobile/job-news/4', true),
        ('screen', 'notifications', false),
        ('screen', 'admin', false),
        ('open_cv', '', false),
        ('screen', '', false),
        ('notifications', 'x', false),
        (null, 'jobs', false),
        ('', '', false),
      ]) {
        expect(
          NotificationItem.fromJson(_row(1, type: type, url: url))
              .opensSomething,
          opens,
          reason: '$type $url',
        );
      }
    });

    test('non-object rows are dropped', () {
      expect(
        NotificationItem.listFrom({
          'items': [_row(1), null, 'x', 3, _row(2)],
        }).map((n) => n.id),
        [1, 2],
      );
      expect(NotificationItem.listFrom({'items': 'nope'}), isEmpty);
    });

    test('smart job match_percent and job_id parse across valid bounds', () {
      for (final valid in [1, 75, 100, '84', 89.6]) {
        final item = NotificationItem.fromJson({
          ..._row(10, type: 'job_news', url: 'job-news/55?action=match'),
          'match_percent': valid,
          'job_id': 55,
        });
        expect(item.matchPercent, inInclusiveRange(1, 100), reason: '$valid');
        expect(item.jobId, 55);
        expect(item.category, NotificationCategory.jobs);
        expect(item.asRead().matchPercent, item.matchPercent);
        expect(item.asRead().jobId, 55);
        expect(item.routePayload['job_id'], 55);
      }

      final nested = NotificationItem.fromJson({
        ..._row(11, type: 'job_news', url: 'job-news/61?action=match'),
        'type': 'smart_job_alert',
        'data': {'match_percent': 91, 'job_id': '61'},
      });
      expect(nested.matchPercent, 91);
      expect(nested.jobId, 61);
      expect(nested.category, NotificationCategory.jobs);

      for (final invalid in [null, 0, -10, 101, 'nope', double.nan]) {
        final item = NotificationItem.fromJson({
          ..._row(12, type: 'job_news', url: 'job-news/55'),
          'match_percent': invalid,
        });
        expect(item.matchPercent, isNull, reason: 'match_percent=$invalid');
      }

      for (final invalid in [null, 0, -10, 1.5, 'nope', double.nan]) {
        final item = NotificationItem.fromJson({
          ..._row(13, type: 'job_news', url: 'job-news/55'),
          'job_id': invalid,
        });
        expect(item.jobId, isNull, reason: 'job_id=$invalid');
        expect(item.routePayload.containsKey('job_id'), isFalse);
      }
    });
  });

  group('NotificationsInboxController', () {
    late _FakeContent content;
    late ProviderContainer c;
    setUp(() {
      SessionCache.instance.unreadCount = 0;
      content = _FakeContent([_row(1), _row(2), _row(3, read: true)]);
      c = ProviderContainer(
        overrides: [mobileContentServiceProvider.overrideWithValue(content)],
      );
      c.listen(notificationsInboxProvider, (_, __) {});
    });
    tearDown(() => c.dispose());

    Future<List<NotificationItem>> load() =>
        c.read(notificationsInboxProvider.future);
    NotificationsInboxController ctrl() =>
        c.read(notificationsInboxProvider.notifier);
    int unreadShown() => c
        .read(notificationsInboxProvider)
        .value!
        .where((i) => !i.isRead)
        .length;

    test('mark read updates the row and the badge together', () async {
      final items = await load();
      expect(await ctrl().markRead(items[0]), isTrue);
      expect(unreadShown(), 1);
      expect(SessionCache.instance.unreadCount, 1);
      expect(await ctrl().markAllRead(), isTrue);
      expect(unreadShown(), 0);
      expect(SessionCache.instance.unreadCount, 0);
    });

    test('already-read rows are not sent again', () async {
      final items = await load();
      await ctrl().markRead(items[2]);
      expect(content.marked, isEmpty);
    });

    test('a failed request restores the row and the badge', () async {
      final items = await load();
      content.markError = const ApiException('offline');
      expect(await ctrl().markRead(items[0]), isFalse);
      expect(unreadShown(), 2);
      expect(SessionCache.instance.unreadCount, 2);
      expect(await ctrl().markAllRead(), isFalse);
      expect(unreadShown(), 2);
    });
  });

  group('NotificationsScreen', () {
    setUp(() {
      AppLocale.languageCode.value = 'en';
      NotificationService.instance.onNotificationTap = null;
    });
    tearDown(() => NotificationService.instance.onNotificationTap = null);

    Widget app(_FakeContent content, {ThemeData? theme}) => ProviderScope(
          overrides: [mobileContentServiceProvider.overrideWithValue(content)],
          child: MaterialApp(
            theme: theme ?? AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(body: Center(child: Text('home'))),
            routes: {'/inbox': (_) => const NotificationsScreen()},
          ),
        );

    Future<void> openInbox(WidgetTester tester) async {
      unawaited(tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed('/inbox'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping an actionable item routes like a push',
        (tester) async {
      final routed = <Map<String, dynamic>>[];
      NotificationService.instance.onNotificationTap = routed.add;
      final content = _FakeContent([
        _row(1, type: 'screen', url: 'jobs'),
        _row(2, type: 'url', url: 'https://x.io'),
        _row(3),
      ]);
      await tester.pumpWidget(app(content));
      await openInbox(tester);

      await tester.tap(find.text('Note 2'));
      await tester.pumpAndSettle();
      expect(routed.last, {'action_type': 'url', 'action_url': 'https://x.io'});
      expect(find.byType(NotificationsScreen), findsOneWidget,
          reason: 'url actions keep the inbox open');

      await tester.tap(find.text('Note 3'));
      await tester.pumpAndSettle();
      expect(routed, hasLength(1), reason: 'no action: mark read only');

      await tester.tap(find.text('Note 1'));
      await tester.pumpAndSettle();
      expect(routed.last['action_url'], 'jobs');
      expect(find.byType(NotificationsScreen), findsNothing,
          reason: 'screen actions leave the inbox so the target is visible');
      expect(content.marked, containsAll([1, 2, 3]));
    });

    testWidgets(
        'actionable + markRead fails -> navigation still happens, error snackbar shown, item back to unread',
        (tester) async {
      final routed = <Map<String, dynamic>>[];
      NotificationService.instance.onNotificationTap = routed.add;
      final content = _FakeContent([
        _row(1, type: 'screen', url: 'jobs'),
        _row(2, type: 'url', url: 'https://x.io'),
      ]);
      content.markError = const ApiException('offline');
      await tester.pumpWidget(app(content));
      await openInbox(tester);

      // URL action: stays on screen, item reverts to unread, snackbar shown
      await tester.tap(find.text('Note 2'));
      await tester.pumpAndSettle();
      expect(routed.last, {'action_type': 'url', 'action_url': 'https://x.io'});
      expect(
        find.text('Could not update notifications. Check your connection.'),
        findsOneWidget,
      );
      final card2 = tester.widget<NotificationCard>(
        find.widgetWithText(NotificationCard, 'Note 2'),
      );
      expect(card2.item.isRead, isFalse);

      // Dismiss snackbar before testing screen action
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .clearSnackBars();
      await tester.pumpAndSettle();

      // Screen action: pops inbox, navigation happens, snackbar shown via surviving messenger
      await tester.tap(find.text('Note 1'));
      await tester.pumpAndSettle();
      expect(routed.last['action_url'], 'jobs');
      expect(find.byType(NotificationsScreen), findsNothing);
      expect(
        find.text('Could not update notifications. Check your connection.'),
        findsOneWidget,
      );

      // Re-open inbox: screen action item is still unread
      await openInbox(tester);
      final card1 = tester.widget<NotificationCard>(
        find.widgetWithText(NotificationCard, 'Note 1'),
      );
      expect(card1.item.isRead, isFalse);
    });

    testWidgets('actionable + success -> no snackbar, item read',
        (tester) async {
      final routed = <Map<String, dynamic>>[];
      NotificationService.instance.onNotificationTap = routed.add;
      final content = _FakeContent([
        _row(1, type: 'screen', url: 'jobs'),
        _row(2, type: 'url', url: 'https://x.io'),
      ]);
      await tester.pumpWidget(app(content));
      await openInbox(tester);

      // URL action: marks read and stays open without snackbar
      await tester.tap(find.text('Note 2'));
      await tester.pumpAndSettle();
      expect(routed.last, {'action_type': 'url', 'action_url': 'https://x.io'});
      expect(find.byType(SnackBar), findsNothing);
      final card2 = tester.widget<NotificationCard>(
        find.widgetWithText(NotificationCard, 'Note 2'),
      );
      expect(card2.item.isRead, isTrue);

      // Screen action: marks read and leaves inbox without snackbar
      await tester.tap(find.text('Note 1'));
      await tester.pumpAndSettle();
      expect(routed.last['action_url'], 'jobs');
      expect(find.byType(NotificationsScreen), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      // Re-open inbox: row is read
      await openInbox(tester);
      final card1 = tester.widget<NotificationCard>(
        find.widgetWithText(NotificationCard, 'Note 1'),
      );
      expect(card1.item.isRead, isTrue);
    });

    testWidgets(
        'open actionable notification, log out (clear session) while markRead is pending, then fail it -> unread count stays cleared, no snackbar for the old account',
        (tester) async {
      final routed = <Map<String, dynamic>>[];
      NotificationService.instance.onNotificationTap = routed.add;
      final content = _FakeContent([
        _row(1, type: 'url', url: 'https://x.io'),
      ]);
      final completer = Completer<void>();
      content.markGate = completer.future;
      content.markError = const ApiException('offline');
      SessionCache.instance.unreadCount = 1;

      await tester.pumpWidget(app(content));
      await openInbox(tester);
      expect(SessionCache.instance.unreadCount, 1);

      // Open actionable notification: navigation happens, markRead starts and waits on markGate
      await tester.tap(find.text('Note 1'));
      await tester.pump();
      expect(routed, hasLength(1));
      expect(SessionCache.instance.unreadCount, 0);

      // User logs out / session is cleared while markRead is pending
      SessionCache.instance.clear();
      expect(SessionCache.instance.unreadCount, 0);

      // The pending request now completes with an error
      completer.complete();
      await tester.pumpAndSettle();

      // Guard should prevent rollback into SessionCache and prevent error snackbar
      expect(SessionCache.instance.unreadCount, 0);
      expect(find.byType(SnackBar), findsNothing);
    });

    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: false)),
      ('dark', AppTheme.darkFor(arabic: false)),
    ]) {
      testWidgets('inbox, privacy and learning detail are AA in $mode',
          (tester) async {
        tester.view.physicalSize = const Size(1080, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(app(
          _FakeContent(
              [_row(1), _row(2, read: true, type: 'screen', url: 'jobs')]),
          theme: theme,
        ));
        await openInbox(tester);
        expectAllTextAa('inbox $mode');

        for (final screen in [
          const PrivacyPolicyScreen(),
          const EducationDetailScreen(fallback: {
            'title': 'Interview basics',
            'body': 'Prepare with the STAR method.',
            'badge': 'New',
            'target_role': 'Analyst',
            'duration': '15 min',
          }),
        ]) {
          await tester.pumpWidget(ProviderScope(
            // Fresh scope per screen: overrides differ from the inbox's.
            key: UniqueKey(),
            child: MaterialApp(
              theme: theme,
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: screen,
            ),
          ));
          await tester.pumpAndSettle();
          expectAllTextAa('${screen.runtimeType} $mode');
        }
      });
    }

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        testWidgets(
            'smart job notification shows match badge with AA contrast and routes on tap ($language, dark=$dark)',
            (tester) async {
          AppLocale.languageCode.value = language;
          addTearDown(() => AppLocale.languageCode.value = 'en');
          final routed = <Map<String, dynamic>>[];
          NotificationService.instance.onNotificationTap = routed.add;

          final content = _FakeContent([
            {
              ..._row(7, type: 'job_news', url: 'job-news/77?action=match'),
              'title': 'Product Designer in Riyadh',
              'match_percent': 87,
              'job_id': 77,
            },
            _row(8, type: 'screen', url: 'jobs'),
          ]);

          await tester.pumpWidget(ProviderScope(
            overrides: [mobileContentServiceProvider.overrideWithValue(content)],
            child: MaterialApp(
              theme: dark
                  ? AppTheme.darkFor(arabic: language == 'ar')
                  : AppTheme.lightFor(arabic: language == 'ar'),
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const Scaffold(body: Center(child: Text('home'))),
              routes: {'/inbox': (_) => const NotificationsScreen()},
            ),
          ));
          await openInbox(tester);

          expect(find.byKey(const ValueKey('notification-match-7')),
              findsOneWidget);
          expect(
              find.byKey(const ValueKey('notification-match-8')), findsNothing);
          expectAllTextAa('smart job inbox $language dark=$dark');

          await tester.tap(find.text('Product Designer in Riyadh'));
          await tester.pumpAndSettle();

          expect(routed, hasLength(1));
          expect(routed.single['action_type'], 'job_news');
          expect(routed.single['action_url'], 'job-news/77?action=match');
          expect(routed.single['job_id'], 77);
          expect(find.byType(NotificationsScreen), findsNothing);
        });
      }
    }

    testWidgets(
        'GlassAppBar + MotionMorph unread badge updates on swipe-to-read and read-all',
        (tester) async {
      SessionCache.instance.clear();
      final content = _FakeContent([
        _row(1, type: 'screen', url: 'jobs'),
        _row(2, type: 'url', url: 'https://x.io'),
        _row(3, read: true),
      ]);
      await tester.pumpWidget(app(content));
      await openInbox(tester);

      expect(find.byType(GlassAppBar), findsOneWidget);
      expect(find.byType(MotionMorph), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(NotificationsScreen.unreadBadgeKey),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      // Swipe row 1 start-to-end: marks read without deleting
      await tester.drag(
        find.byKey(const ValueKey('notification-swipe-1')),
        const Offset(500, 0),
      );
      await tester.pumpAndSettle();

      expect(content.marked, [1]);
      expect(find.text('Note 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('notification-swipe-1')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(NotificationsScreen.unreadBadgeKey),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Tap Read all: clears badge and marks all read
      await tester.tap(find.byKey(const ValueKey('notifications-read-all')));
      await tester.pumpAndSettle();

      expect(content.marked, [1, 'all']);
      expect(find.byKey(NotificationsScreen.unreadBadgeKey), findsNothing);
      expect(find.byKey(const ValueKey('notifications-read-all')), findsNothing);
    });

    testWidgets('smart job Tailor CV pill routes and marks read',
        (tester) async {
      final routed = <Map<String, dynamic>>[];
      NotificationService.instance.onNotificationTap = routed.add;
      final content = _FakeContent([
        {
          ..._row(9, type: 'job_news', url: 'job-news/99?action=match'),
          'title': 'Staff Backend Engineer',
          'match_percent': 94,
          'job_id': 99,
        },
      ]);
      await tester.pumpWidget(app(content));
      await openInbox(tester);

      await tester.tap(find.byKey(const ValueKey('notification-tailor-9')));
      await tester.pumpAndSettle();

      expect(routed, hasLength(1));
      expect(routed.single['job_id'], 99);
      expect(content.marked, [9]);
      expect(find.byType(NotificationsScreen), findsNothing);
    });

    testWidgets('reduced motion snaps filter and badge changes immediately',
        (tester) async {
      final content = _FakeContent([
        _row(1, type: 'screen', url: 'jobs'),
        _row(2, type: 'screen', url: 'my-cvs/2', read: true),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [mobileContentServiceProvider.overrideWithValue(content)],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const NotificationsScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('notifications-filter-unread')));
      await tester.pump();
      expect(find.text('Note 1'), findsOneWidget);
      expect(find.text('Note 2'), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);

      await tester.tap(find.byKey(const ValueKey('notifications-read-all')));
      await tester.pumpAndSettle();
      expect(find.byKey(NotificationsScreen.unreadBadgeKey), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
    });

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        testWidgets(
            'NotificationsScreen has zero overflow and AA contrast at 320px + 2.0x scale ($language, dark=$dark)',
            (tester) async {
          tester.view.physicalSize = const Size(320, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          AppLocale.languageCode.value = language;
          addTearDown(() => AppLocale.languageCode.value = 'en');

          final content = _FakeContent([
            {
              ..._row(15, type: 'job_news', url: 'job-news/15?action=match'),
              'title': language == 'en'
                  ? 'Lead Flutter Engineer in Riyadh'
                  : 'مهندس فلاتر رئيسي في الرياض',
              'match_percent': 88,
              'job_id': 15,
            },
            _row(16, type: 'screen', url: 'my-cvs/3', read: true),
          ]);

          await tester.pumpWidget(ProviderScope(
            overrides: [mobileContentServiceProvider.overrideWithValue(content)],
            child: MaterialApp(
              theme: dark
                  ? AppTheme.darkFor(arabic: language == 'ar')
                  : AppTheme.lightFor(arabic: language == 'ar'),
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: const TextScaler.linear(2.0),
                ),
                child: child!,
              ),
              home: const NotificationsScreen(),
            ),
          ));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expectAllTextAa('NotificationsScreen 320px 2x $language dark=$dark');
          expectAllIconsAa('NotificationsScreen 320px 2x $language dark=$dark');

          // Also verify empty state at 320px + 2.0x scale
          await tester.pumpWidget(ProviderScope(
            key: UniqueKey(),
            overrides: [
              mobileContentServiceProvider.overrideWithValue(_FakeContent([])),
            ],
            child: MaterialApp(
              theme: dark
                  ? AppTheme.darkFor(arabic: language == 'ar')
                  : AppTheme.lightFor(arabic: language == 'ar'),
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: true,
                  textScaler: const TextScaler.linear(2.0),
                ),
                child: child!,
              ),
              home: const NotificationsScreen(),
            ),
          ));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expectAllTextAa(
              'NotificationsScreen empty 320px 2x $language dark=$dark');
          expectAllIconsAa(
              'NotificationsScreen empty 320px 2x $language dark=$dark');
        });
      }
    }
  });
}
