import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/settings/domain/notification_groups.dart';
import 'package:sirati/features/settings/domain/notification_item.dart';
import 'package:sirati/features/settings/presentation/notifications_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/notification_target.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/services/notification_service.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

NotificationItem _item(
  int id, {
  String type = '',
  String actionType = 'screen',
  String url = '',
  bool read = false,
  DateTime? at,
  String? title,
  int? matchPercent,
  int? jobId,
}) =>
    NotificationItem.fromJson({
      'id': id,
      'type': type,
      'title': title ?? 'Note $id',
      'body': 'Body $id',
      'is_read': read,
      'created_at': at?.toIso8601String(),
      'action_type': actionType,
      'action_url': url,
      if (matchPercent != null) 'match_percent': matchPercent,
      if (jobId != null) 'job_id': jobId,
    });

/// Every server type the backend sends today, with the url it sends.
const _known = <String, (NotificationCategory, String)>{
  'cv_ready': (NotificationCategory.cv, 'my-cvs/4'),
  'cv_failed': (NotificationCategory.cv, 'my-cvs/4'),
  'cv': (NotificationCategory.cv, 'create-cv'),
  'job_match': (NotificationCategory.jobs, 'job-news/9'),
  'job': (NotificationCategory.jobs, 'job-news/9'),
  'analysis': (NotificationCategory.analysis, 'analysis/3'),
  'education': (NotificationCategory.learning, 'education/2'),
  'tip': (NotificationCategory.learning, 'cv-analysis'),
};

/// Any url the admin campaign form accepts, and what it is about.
const _urls = <String, NotificationCategory>{
  'my-cvs': NotificationCategory.cv,
  'my-cvs/12': NotificationCategory.cv,
  '/mobile/cv/3': NotificationCategory.cv,
  'create-cv': NotificationCategory.cv,
  'job-news/5': NotificationCategory.jobs,
  'jobs?ref=push': NotificationCategory.jobs,
  'analysis/7': NotificationCategory.analysis,
  'cv-analysis': NotificationCategory.analysis,
  'education': NotificationCategory.learning,
  'education/8': NotificationCategory.learning,
  'home': NotificationCategory.general,
  'settings': NotificationCategory.general,
  'notifications': NotificationCategory.general,
  'nowhere/1': NotificationCategory.general,
};

void main() {
  // Tests below switch the app language; put it back after each one so no
  // later test inherits it.
  final startLanguage = AppLocale.languageCode.value;
  tearDown(() => AppLocale.languageCode.value = startLanguage);

  group('NotificationItem.category', () {
    test('known server types win over whatever url they carry', () {
      for (final MapEntry(key: type, value: (expected, _)) in _known.entries) {
        for (final url in ['', ..._urls.keys, 'https://x.io']) {
          for (final variant in [type, type.toUpperCase()]) {
            expect(_item(1, type: variant, url: url).category, expected,
                reason: '$variant + "$url"');
          }
        }
      }
    });

    test('unknown or missing types fall back to where the row opens', () {
      for (final type in ['', 'info', 'promo', 'campaign_42']) {
        for (final MapEntry(key: url, value: expected) in _urls.entries) {
          expect(_item(1, type: type, url: url).category, expected,
              reason: '"$type" + $url');
        }
        expect(_item(1, type: type).category, NotificationCategory.general,
            reason: '"$type" without a url');
        expect(
            _item(1, type: type, actionType: 'url', url: 'https://x.io')
                .category,
            NotificationCategory.general);
      }
    });

    test('type survives asRead; only cv_failed is a failure', () {
      for (final type in [..._known.keys, 'info', '']) {
        final item = _item(1, type: type, url: 'home');
        expect(item.asRead().type, type);
        expect(item.asRead().category, item.category);
        expect(item.isFailure, type == 'cv_failed');
      }
    });
  });

  group('notificationPeriodOf', () {
    final nows = [
      DateTime(2026, 10, 28, 0, 0, 30),
      DateTime(2026, 10, 28, 12),
      DateTime(2026, 10, 28, 23, 59, 59),
      DateTime(2026, 3, 1, 0, 5), // month and leap-day boundary
      DateTime(2027, 1, 1, 0, 1), // year boundary
    ];

    test('calendar-day boundaries, not 24 h spans', () {
      for (final now in nows) {
        final midnight = DateTime(now.year, now.month, now.day);
        DateTime dayStart(int back) =>
            DateTime(midnight.year, midnight.month, midnight.day - back);
        DateTime dayEnd(int back) =>
            dayStart(back - 1).subtract(const Duration(seconds: 1));

        expect(notificationPeriodOf(midnight, now), NotificationPeriod.today);
        expect(
            notificationPeriodOf(dayEnd(1), now), NotificationPeriod.yesterday);
        expect(notificationPeriodOf(dayStart(1), now),
            NotificationPeriod.yesterday);
        expect(
            notificationPeriodOf(dayEnd(2), now), NotificationPeriod.thisWeek);
        expect(notificationPeriodOf(dayStart(6), now),
            NotificationPeriod.thisWeek);
        expect(
            notificationPeriodOf(dayEnd(7), now), NotificationPeriod.earlier);
        expect(notificationPeriodOf(dayStart(400), now),
            NotificationPeriod.earlier);
      }
    });

    test('future dates count as today, missing dates as earlier', () {
      for (final now in nows) {
        expect(notificationPeriodOf(now.add(const Duration(days: 3)), now),
            NotificationPeriod.today);
        expect(notificationPeriodOf(null, now), NotificationPeriod.earlier);
      }
    });

    test('UTC timestamps are bucketed by the local day', () {
      for (final now in nows) {
        final local = DateTime(now.year, now.month, now.day - 1, 23, 30);
        expect(notificationPeriodOf(local.toUtc(), now),
            notificationPeriodOf(local, now));
      }
    });

    test('older rows never land in a newer section', () {
      for (final now in nows) {
        var last = 0;
        for (var hours = -5; hours < 24 * 30; hours++) {
          final index =
              notificationPeriodOf(now.subtract(Duration(hours: hours)), now)
                  .index;
          expect(index, greaterThanOrEqualTo(last), reason: '$hours h ago');
          last = index;
        }
      }
    });
  });

  group('groupNotifications', () {
    test('keeps every row once, sections in order, rows in server order', () {
      final now = DateTime(2026, 10, 28, 15);
      final items = [
        for (var i = 0; i < 40; i++)
          _item(i,
              read: i % 3 == 0,
              at: i % 11 == 0 ? null : now.subtract(Duration(hours: i * 7))),
      ];
      final groups = groupNotifications(items, now);

      expect([for (final g in groups) ...g.items.map((i) => i.id)]..sort(),
          [for (final i in items) i.id]);
      expect(groups.map((g) => g.period.index).toList(),
          (groups.map((g) => g.period.index).toList()..sort()));
      expect(groups.map((g) => g.period).toSet(), hasLength(groups.length));
      for (final g in groups) {
        expect(g.items, isNotEmpty);
        final ids = g.items.map((i) => i.id!).toList();
        expect(ids, [...ids]..sort(), reason: 'server order kept');
        expect(g.unreadCount, g.items.where((i) => !i.isRead).length);
        for (final i in g.items) {
          expect(notificationPeriodOf(i.createdAt, now), g.period);
        }
      }
      expect(groupNotifications(const [], now), isEmpty);
    });
  });

  final now = DateTime(2026, 10, 28, 15);
  List<NotificationItem> mixed() => [
        _item(1,
            type: 'cv_ready',
            url: 'my-cvs/4',
            at: now.subtract(const Duration(minutes: 5)),
            title: 'سيرتك الذاتية جاهزة'),
        _item(2,
            type: 'job_match',
            url: 'job-news/9',
            at: now.subtract(const Duration(hours: 2)),
            title: 'Platform Engineer في الرياض'),
        _item(3,
            type: 'analysis',
            url: 'analysis/3',
            read: true,
            at: now.subtract(const Duration(days: 1)),
            title: 'ATS result'),
        _item(4,
            type: 'cv_failed',
            url: 'my-cvs/5',
            at: now.subtract(const Duration(days: 3)),
            title: 'تعذر إكمال توليد السيرة'),
        _item(5,
            type: 'tip',
            url: 'cv-analysis',
            read: true,
            at: now.subtract(const Duration(days: 20)),
            title: 'Tip'),
        _item(6, type: 'info', read: true, title: 'Campaign'),
      ];

  Widget inbox(
    List<NotificationItem> items, {
    String language = 'en',
    bool dark = false,
    List<NotificationItem>? opened,
    List<NotificationItem>? markedRead,
    bool disableAnimations = false,
    double textScale = 1.0,
  }) =>
      MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: language == 'ar')
            : AppTheme.lightFor(arabic: language == 'ar'),
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: disableAnimations,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        // The grey grouped page, as NotificationsScreen paints it.
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: context.sirati.groupedBackground,
            body: NotificationInbox(
              items: items,
              now: now,
              onRefresh: () async {},
              onOpen: (item) => opened?.add(item),
              onMarkRead:
                  markedRead == null ? null : (item) => markedRead.add(item),
            ),
          ),
        ),
      );

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final language in ['en', 'ar']) {
    testWidgets('each filter pill shows exactly its rows ($language)',
        (tester) async {
      tallView(tester);
      AppLocale.languageCode.value = language;
      final items = mixed();
      await tester.pumpWidget(inbox(items, language: language));
      await tester.pumpAndSettle();
      final l10n =
          AppLocalizations.of(tester.element(find.byType(NotificationInbox)));

      expect(find.byKey(NotificationsScreen.filterStripKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(NotificationsScreen.filterStripKey),
          matching: find.byType(PressScale),
        ),
        findsNWidgets(4),
      );

      Future<void> expectShown(
          String chip, bool Function(NotificationItem) keep) async {
        await tester.tap(find.widgetWithText(NotificationFilterChip, chip));
        await tester.pumpAndSettle();
        for (final item in items) {
          expect(
              find.text(item.title), keep(item) ? findsOneWidget : findsNothing,
              reason: '${item.title} under "$chip"');
        }
      }

      final smartJobsLabel = language == 'en' ? 'Smart Jobs' : 'وظائف ذكية';
      final cvsAtsLabel = language == 'en' ? 'CVs & ATS' : 'سيري و ATS';

      await expectShown(
        smartJobsLabel,
        (i) => i.category == NotificationCategory.jobs || i.matchPercent != null,
      );
      await expectShown(
        cvsAtsLabel,
        (i) =>
            i.category == NotificationCategory.cv ||
            i.category == NotificationCategory.analysis,
      );
      await expectShown(l10n.settingsNotificationsUnread, (i) => !i.isRead);
      await expectShown(l10n.settingsNotificationsFilterAll, (_) => true);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('filter that empties after refresh shows a message, then All',
      (tester) async {
    tallView(tester);
    AppLocale.languageCode.value = 'en';
    final all = mixed();
    await tester.pumpWidget(inbox(all));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NotificationFilterChip, 'Unread'));
    await tester.pumpAndSettle();

    final read = [for (final i in all) i.asRead()];
    await tester.pumpWidget(inbox(read));
    await tester.pumpAndSettle();
    expect(find.text('Nothing in this section yet.'), findsOneWidget);

    await tester
        .tap(find.widgetWithText(NotificationFilterChip, 'Smart Jobs'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(inbox([
      for (final i in read)
        if (i.category != NotificationCategory.jobs) i
    ]));
    await tester.pumpAndSettle();
    expect(find.text('Nothing in this section yet.'), findsOneWidget);

    await tester.tap(find.widgetWithText(NotificationFilterChip, 'All'));
    await tester.pumpAndSettle();
    for (final i
        in read.where((i) => i.category != NotificationCategory.jobs)) {
      expect(find.text(i.title), findsOneWidget);
    }
  });

  testWidgets('section headers count unread rows, else all rows',
      (tester) async {
    tallView(tester);
    AppLocale.languageCode.value = 'en';
    await tester.pumpWidget(inbox(mixed()));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('2 new'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('1 notification'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('1 new'), findsOneWidget);
    expect(find.text('Earlier'), findsOneWidget);
    expect(find.text('2 notifications'), findsOneWidget);
    // "All" chip badge: unread rows across sections.
    expect(
        find.descendant(
            of: find.byType(NotificationFilterChip), matching: find.text('3')),
        findsOneWidget);
  });

  testWidgets('View CV only on unread cv_ready rows, and it opens the row',
      (tester) async {
    tallView(tester);
    AppLocale.languageCode.value = 'en';
    final items = [
      for (final MapEntry(key: type, value: (_, url)) in _known.entries) ...[
        _item(type.hashCode, type: type, url: url, title: '$type unread'),
        _item(type.hashCode + 1,
            type: type, url: url, read: true, title: '$type read'),
      ],
      _item(1, type: 'cv_ready', title: 'cv_ready without url'),
    ];
    final opened = <NotificationItem>[];
    await tester.pumpWidget(inbox(items, opened: opened));
    await tester.pumpAndSettle();
    expect(find.text('View CV'), findsOneWidget);
    expect(
        find.descendant(
            of: find.widgetWithText(NotificationCard, 'cv_ready unread'),
            matching: find.text('View CV')),
        findsOneWidget);
    await tester.tap(find.text('View CV'));
    expect(opened.single.title, 'cv_ready unread');
  });

  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      final mode = '$language ${dark ? 'dark' : 'light'}';
      testWidgets('every category, read and unread, is AA ($mode)',
          (tester) async {
        tallView(tester);
        AppLocale.languageCode.value = language;
        final items = [
          for (final MapEntry(key: type, value: (_, url)) in _known.entries)
            for (final read in [false, true])
              _item(type.hashCode + (read ? 1 : 0),
                  type: type, url: url, read: read, at: now),
          _item(1, type: 'info', at: now),
          _item(2, type: 'info', read: true, at: now),
        ];
        await tester.pumpWidget(inbox(items, language: language, dark: dark));
        await tester.pumpAndSettle();
        expectAllTextAa('inbox $mode');
        expectAllIconsAa('inbox $mode');

        await tester.tap(find.byType(NotificationFilterChip).at(1));
        await tester.pumpAndSettle();
        expectAllTextAa('inbox selected chip $mode');
        expect(tester.takeException(), isNull);
      });
    }
  }

  test(
      'unread dot is a visible graphic on the row, resting and pressed '
      '(>= 3:1)', () {
    for (final c in [SiratiColors.light, SiratiColors.dark]) {
      for (final row in [c.groupedCard, c.pressed(c.groupedCard)]) {
        expect(AppContrast.ratio(c.primaryInk, row), greaterThanOrEqualTo(3));
      }
    }
  });

  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      final mode = '$language ${dark ? 'dark' : 'light'}';
      testWidgets(
          'each date is a header over one white card of its rows, with '
          'separators and no shadows, under every filter ($mode)',
          (tester) async {
        tallView(tester);
        AppLocale.languageCode.value = language;
        final items = mixed();
        await tester.pumpWidget(inbox(items, language: language, dark: dark));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(NotificationInbox));
        final c = context.sirati;
        final l10n = AppLocalizations.of(context);

        void expectGrouped(List<NotificationItem> shown) {
          final groups = groupNotifications(shown, now);
          final sections = find.byType(AppListSection);
          expect(sections, findsNWidgets(groups.length));
          for (final (i, group) in groups.indexed) {
            final section = sections.at(i);
            final card = find.descendant(
                of: section, matching: find.byKey(AppListSection.cardKey));
            expect(tester.widget<Material>(card).color, c.groupedCard);
            // Rows in the server's order, each one inside this card.
            final rows = find.descendant(
                of: card, matching: find.byType(NotificationCard));
            expect(
                tester.widgetList<NotificationCard>(rows).map((r) => r.item.id),
                group.items.map((i) => i.id));
            // A hairline between rows, none before the first.
            expect(find.descendant(of: card, matching: find.byType(Divider)),
                findsNWidgets(group.items.length - 1));
            // The date header sits right above its card.
            final header = find.byType(NotificationGroupHeader).at(i);
            expect(tester.widget<NotificationGroupHeader>(header).group.period,
                group.period);
            final headerRect = tester.getRect(header);
            final cardRect = tester.getRect(card);
            expect(headerRect.bottom, lessThanOrEqualTo(cardRect.top));
            expect(cardRect.top - headerRect.bottom, lessThan(16));
            // Flat rows: nothing inside the card paints a shadow.
            for (final box in tester.widgetList<DecoratedBox>(find.descendant(
                of: card, matching: find.byType(DecoratedBox)))) {
              final d = box.decoration;
              if (d is BoxDecoration) {
                expect(d.boxShadow, anyOf(isNull, isEmpty));
              }
            }
          }
        }

        expectGrouped(items);
        await tester.tap(find.widgetWithText(
            NotificationFilterChip, l10n.settingsNotificationsUnread));
        await tester.pumpAndSettle();
        expectGrouped(items.where((i) => !i.isRead).toList());
        expectAllTextAa('grouped unread $mode');
        await tester.tap(find.widgetWithText(
            NotificationFilterChip, l10n.settingsNotificationsFilterAll));
        await tester.pumpAndSettle();
        expectGrouped(items);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a pressed row keeps every ink readable on the pressed fill',
      (tester) async {
    tallView(tester);
    AppLocale.languageCode.value = 'en';
    for (final dark in [false, true]) {
      await tester.pumpWidget(inbox(mixed(), dark: dark));
      await tester.pumpAndSettle();
      final c = tester.element(find.byType(NotificationInbox)).sirati;
      final row = find.byType(NotificationCard).first;
      final ink = tester.widget<InkWell>(
          find.descendant(of: row, matching: find.byType(InkWell)).first);
      final pressed = ink.overlayColor!.resolve({WidgetState.pressed})!;
      expect(pressed, c.pressed(c.groupedCard));
      for (final text in tester.widgetList<Text>(
          find.descendant(of: row, matching: find.byType(Text)))) {
        final color = text.style?.color ?? c.textPrimary;
        expect(AppContrast.ratio(color, pressed), greaterThanOrEqualTo(4.5),
            reason: '"${text.data}" pressed (dark=$dark)');
      }
    }
  });

  group('empty inbox', () {
    tearDown(() => NotificationService.instance.onNotificationTap = null);

    Widget app({String language = 'en', bool dark = false}) => ProviderScope(
          overrides: [
            mobileContentServiceProvider.overrideWithValue(_EmptyContent()),
          ],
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
        );

    Future<AppLocalizations> open(WidgetTester tester,
        {String language = 'en', bool dark = false}) async {
      tallView(tester);
      AppLocale.languageCode.value = language;
      SessionCache.instance.clear();
      await tester.pumpWidget(app(language: language, dark: dark));
      unawaited(tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed('/inbox'));
      await tester.pumpAndSettle();
      return AppLocalizations.of(
          tester.element(find.byType(NotificationsEmptyState)));
    }

    for (final (label, target) in [
      ('scan', const OpenScreen(NotificationScreen.cvAnalysis)),
      ('create', const OpenScreen(NotificationScreen.cvGenerator)),
    ]) {
      testWidgets('$label CTA leaves the inbox and routes like a push',
          (tester) async {
        final routed = <Map<String, dynamic>>[];
        NotificationService.instance.onNotificationTap = routed.add;
        final l10n = await open(tester);
        await tester.tap(find.text(label == 'scan'
            ? l10n.settingsNotificationsScanCta
            : l10n.settingsNotificationsCreateCvCta));
        await tester.pumpAndSettle();
        expect(routed, hasLength(1));
        expect(resolveNotificationTarget(routed.single), target,
            reason: 'the payload resolves through the real push router');
        expect(find.byType(NotificationsScreen), findsNothing);
      });
    }

    testWidgets('preview rows use the inbox tiles; no router, no buttons',
        (tester) async {
      NotificationService.instance.onNotificationTap = null;
      final l10n = await open(tester);
      final c = tester.element(find.byType(NotificationsEmptyState)).sirati;
      expect(find.text(l10n.settingsNotificationsEmptyTitle), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsPreviewTitle), findsOneWidget);
      for (final category in [
        NotificationCategory.cv,
        NotificationCategory.jobs,
        NotificationCategory.analysis,
      ]) {
        final tile = notificationCategoryTile(category, c);
        expect(
            find.byWidgetPredicate(
                (w) => w is Icon && w.icon == tile.icon && w.color == tile.fg),
            findsOneWidget,
            reason: '$category preview matches its inbox tile');
      }
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final mode = '$language ${dark ? 'dark' : 'light'}';
        testWidgets('empty state is AA ($mode)', (tester) async {
          NotificationService.instance.onNotificationTap = (_) {};
          await open(tester, language: language, dark: dark);
          expect(find.byKey(NotificationsScreen.emptyCalloutKey),
              findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(NotificationsScreen.emptyCalloutKey),
              matching: find.byType(GlassSurface),
            ),
            findsNothing,
            reason: 'emptyCalloutKey is the GlassSurface itself',
          );
          expect(
            tester.widget<GlassSurface>(
                find.byKey(NotificationsScreen.emptyCalloutKey)),
            isA<GlassSurface>(),
          );
          expect(
            find.descendant(
              of: find.byKey(NotificationsScreen.emptyCalloutKey),
              matching: find.byType(LivelyIcon),
            ),
            findsOneWidget,
          );
          expectAllTextAa('empty inbox $mode');
          expectAllIconsAa('empty inbox $mode');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('smart job card, swipe-to-read, and 320px/2.0x invariants', () {
    for (final language in ['en', 'ar']) {
      testWidgets(
          'smart job card shows 3dp start accent, match pill, and Tailor CV action ($language)',
          (tester) async {
        tallView(tester);
        AppLocale.languageCode.value = language;
        final opened = <NotificationItem>[];
        final smart = _item(
          41,
          type: 'smart_job_alert',
          actionType: 'job_news',
          url: 'job-news/41?action=match',
          at: now,
          title: 'Senior Flutter Engineer in Riyadh',
          matchPercent: 89,
          jobId: 41,
        );
        final regular = _item(
          42,
          type: 'cv_ready',
          url: 'my-cvs/42',
          at: now,
          title: 'CV Ready',
        );

        await tester.pumpWidget(
          inbox([smart, regular], language: language, opened: opened),
        );
        await tester.pumpAndSettle();

        final accentFinder =
            find.byKey(const ValueKey('notification-smart-accent-41'));
        expect(accentFinder, findsOneWidget);
        expect(find.byKey(const ValueKey('notification-smart-accent-42')),
            findsNothing);

        final decorated = tester.widget<DecoratedBox>(accentFinder);
        final decoration = decorated.decoration as BoxDecoration;
        final border = decoration.border as BorderDirectional;
        expect(border.start.width, 3);
        expect(decoration.boxShadow, anyOf(isNull, isEmpty));

        final tailorFinder = find.byKey(const ValueKey('notification-tailor-41'));
        expect(tailorFinder, findsOneWidget);
        expect(find.byKey(const ValueKey('notification-tailor-42')),
            findsNothing);
        expect(
          find.descendant(of: tailorFinder, matching: find.byType(PressScale)),
          findsOneWidget,
        );
        expect(
          find.text(language == 'en' ? 'Tailor CV' : 'فصّل سيرتي'),
          findsOneWidget,
        );

        await tester.tap(tailorFinder);
        await tester.pumpAndSettle();
        expect(opened.map((e) => e.id), [41]);
      });
    }

    testWidgets(
        'swiping an unread card marks it read without deleting; read cards are not dismissible',
        (tester) async {
      tallView(tester);
      AppLocale.languageCode.value = 'en';
      final marked = <NotificationItem>[];
      final items = [
        _item(10, type: 'job_match', url: 'job-news/10', at: now, read: false),
        _item(11, type: 'job_match', url: 'job-news/11', at: now, read: true),
      ];

      await tester.pumpWidget(inbox(items, markedRead: marked));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('notification-swipe-10')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('notification-swipe-11')), findsNothing);
      expect(find.byType(AnimatedScale), findsWidgets);
      expect(find.byType(AnimatedOpacity), findsWidgets);

      await tester.drag(
        find.byKey(const ValueKey('notification-swipe-10')),
        const Offset(500, 0),
      );
      await tester.pumpAndSettle();

      expect(marked.map((e) => e.id), [10]);
      expect(find.byKey(const ValueKey('notification-card-10')),
          findsOneWidget,
          reason: 'confirmDismiss returns false so row is not deleted');
    });

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        testWidgets(
            'zero overflow and strict WCAG AA at 320px + 2.0x text scale ($language, dark=$dark)',
            (tester) async {
          tester.view.physicalSize = const Size(320, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          AppLocale.languageCode.value = language;

          final items = [
            _item(
              90,
              type: 'smart_job_alert',
              actionType: 'job_news',
              url: 'job-news/90?action=match',
              at: now,
              title: language == 'en'
                  ? 'Principal Staff Mobile Architect in Riyadh'
                  : 'مهندس تطبيقات أول في الرياض',
              matchPercent: 92,
              jobId: 90,
            ),
            ...mixed(),
          ];

          await tester.pumpWidget(
            inbox(
              items,
              language: language,
              dark: dark,
              markedRead: [],
              disableAnimations: true,
              textScale: 2.0,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expectAllTextAa('320px 2x inbox $language dark=$dark');
          expectAllIconsAa('320px 2x inbox $language dark=$dark');
        });
      }
    }
  });
}

class _EmptyContent extends MobileContentService {
  @override
  Future<Map<String, dynamic>> notifications({bool force = false}) async =>
      {'items': <Object>[]};
}
