import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/app/sirati_route_table.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_target_job.dart';
import 'package:sirati/shared/models/job_news.dart';
import 'package:sirati/shared/theme/app_theme.dart';

import '../../support/contrast_probe.dart';

JobNews _job({
  String body = 'Build APIs with Laravel.',
  String? method = 'url',
  String? applyUrl = 'https://careers.acme.example/jobs/1',
  String? applyEmail,
  String? instructions,
  String? sourceUrl = 'https://t.me/jobmag/123',
}) =>
    JobNews.fromJson({
      'id': 1,
      'title': 'Backend Developer',
      'body': body,
      'category': 'tech',
      'skills_required': ['PHP', 'Laravel'],
      'company': 'Acme',
      'location': 'Riyadh',
      'source_name': '@jobmag',
      if (method != null) 'apply_method': method,
      'apply_url': applyUrl,
      'apply_email': applyEmail,
      'apply_instructions': instructions,
      'source_url': sourceUrl,
      'url': sourceUrl,
    });

/// Every apply shape the screen can receive, including legacy payloads whose
/// "apply" link is the Telegram post.
final _variants = <String, JobNews>{
  'link': _job(),
  'email': _job(method: 'email', applyUrl: null, applyEmail: 'HR@Acme.example'),
  'none':
      _job(method: 'none', applyUrl: null, instructions: 'WhatsApp 0551234567'),
  'legacy telegram': _job(method: null, applyUrl: 'https://t.me/jobmag/123'),
  'denied link sent as url': _job(applyUrl: 'https://www.instagram.com/acme'),
};

void main() {
  group('CvTargetJob', () {
    test('trims and clips to the generator limits', () {
      final job = CvTargetJob(
        title: '  ${'t' * 300}  ',
        description: '  ${'d' * 5000}  ',
      );
      expect(job.title.length, CvTargetJob.titleMax);
      expect(job.description.length, CvTargetJob.descriptionMax);
      final short = CvTargetJob(title: ' Dev ', description: ' JD ');
      expect((short.title, short.description), ('Dev', 'JD'));
    });

    test('never cuts a surrogate pair in half', () {
      // 😀 is two UTF-16 units; place one across the cut point.
      final title = '${'a' * (CvTargetJob.titleMax - 1)}😀tail';
      final clipped = CvTargetJob(title: title, description: '').title;
      expect(clipped.length, lessThanOrEqualTo(CvTargetJob.titleMax));
      final last = clipped.codeUnitAt(clipped.length - 1);
      expect(last >= 0xD800 && last <= 0xDBFF, isFalse);
    });
  });

  group('jobShareUrl', () {
    test('builds canonical siratie.com slug URL for Latin, mixed, Arabic-only, and long titles', () {
      expect(
        jobShareUrl(_job()),
        'https://siratie.com/jobs/1-backend-developer-acme',
      );

      final arabicOnly = JobNews.fromJson({
        'id': 42,
        'title': 'مهندس برمجيات أول في الرياض',
        'body': 'الوصف',
        'company': 'شركة أفق',
      });
      expect(jobShareUrl(arabicOnly), 'https://siratie.com/jobs/42');

      final mixed = JobNews.fromJson({
        'id': 88,
        'title': 'مطور Flutter في جدة',
        'body': 'الوصف',
        'company': 'Qiddiya Digital!',
      });
      expect(
        jobShareUrl(mixed),
        'https://siratie.com/jobs/88-flutter-qiddiya-digital',
      );

      final longTitle = JobNews.fromJson({
        'id': 99,
        'title': List.generate(12, (i) => 'segment$i').join(' '),
        'body': 'Body',
        'company': 'Mega Corporation Holdings',
      });
      final longUrl = jobShareUrl(longTitle);
      expect(longUrl, startsWith('https://siratie.com/jobs/99-'));
      final slug = longUrl.substring('https://siratie.com/jobs/99-'.length);
      expect(slug.length, lessThanOrEqualTo(64));
      expect(slug.startsWith('-'), isFalse);
      expect(slug.endsWith('-'), isFalse);
    });

    test('prefers trusted server share_url and rejects untrusted hosts', () {
      final serverCanonical = JobNews.fromJson({
        'id': 7,
        'title': 'Café Manager',
        'body': 'Body',
        'company': 'AlUla Hospitality',
        'share_url': 'https://siratie.com/jobs/7-cafe-manager-alula-hospitality',
      });
      expect(
        jobShareUrl(serverCanonical),
        'https://siratie.com/jobs/7-cafe-manager-alula-hospitality',
      );

      for (final badUrl in [
        'https://evil.example/jobs/7-phish',
        'http://siratie.com/jobs/7-insecure',
        'https://siratie.com/admin',
        'https://t.me/channel/99',
        'javascript:alert(1)',
      ]) {
        final untrusted = JobNews.fromJson({
          'id': 7,
          'title': 'DevOps Engineer',
          'body': 'Body',
          'company': 'Siratie',
          'share_url': badUrl,
        });
        expect(
          jobShareUrl(untrusted),
          'https://siratie.com/jobs/7-devops-engineer-siratie',
          reason: badUrl,
        );
      }
    });
  });

  group('JobNewsDetailScreen', () {
    setUp(() => AppLocale.languageCode.value = 'en');

    Widget app(JobNews job, ThemeData theme, {RouteFactory? onRoute}) =>
        MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: JobNewsDetailScreen(item: job),
          onGenerateRoute: onRoute,
        );

    AppLocalizations l10n(WidgetTester tester) =>
        AppLocalizations.of(tester.element(find.byType(JobNewsDetailScreen)));

    for (final MapEntry(key: name, value: job) in _variants.entries) {
      testWidgets(
          '$name: the primary action is a real application or tailoring',
          (tester) async {
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(job, AppTheme.lightFor(arabic: false)));
        await tester.pumpAndSettle();
        final l = l10n(tester);

        final expectsLink = name == 'link';
        final expectsEmail = name == 'email';
        expect(find.widgetWithText(FilledButton, l.jobsApplyNow),
            expectsLink ? findsOneWidget : findsNothing);
        expect(find.widgetWithText(FilledButton, l.jobsApplyByEmail),
            expectsEmail ? findsOneWidget : findsNothing);
        expect(find.widgetWithText(FilledButton, l.jobsTailorCv),
            expectsLink || expectsEmail ? findsNothing : findsOneWidget);
        expect(find.text(l.jobsHowToApply), findsNothing);
        expect(find.text(l.jobsNoDirectApply), findsNothing);

        // Telegram/social never appears as an apply destination…
        for (final host in ['t.me', 'instagram.com']) {
          expect(find.text(l.jobsApplyOpensHost(host)), findsNothing);
        }
        // …only as the labelled original post.
        expect(find.text(l.jobsViewSourcePost), findsOneWidget);

        // No match percentage anywhere.
        final texts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '');
        expect(texts.where((t) => RegExp(r'\d+\s*%').hasMatch(t)), isEmpty);
      });
    }

    testWidgets('the description follows the post language in either app',
        (tester) async {
      const bodies = {
        'en': 'Build APIs with Laravel and Flutter.',
        'ar': 'مطلوب مطور تطبيقات Flutter للعمل في الرياض.',
      };
      for (final appLanguage in ['en', 'ar']) {
        for (final MapEntry(key: postLanguage, value: body)
            in bodies.entries) {
          AppLocale.languageCode.value = appLanguage;
          final job = JobNews.fromJson(
              {'id': 3, 'title': 't', 'body': body, 'language': postLanguage});
          await tester.pumpWidget(MaterialApp(
            theme: AppTheme.lightFor(arabic: appLanguage == 'ar'),
            locale: Locale(appLanguage),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: JobNewsDetailScreen(item: job),
          ));
          await tester.pumpAndSettle();
          final finder = find.byWidgetPredicate((w) =>
              w is Text &&
              ((w.data ?? w.textSpan?.toPlainText() ?? '')
                  .contains(body.split(' ').last)));
          expect(finder, findsOneWidget,
              reason: 'app=$appLanguage post=$postLanguage');
          final element = tester.element(finder);
          expect(
              Directionality.of(element),
              postLanguage == 'en' ? TextDirection.ltr : TextDirection.rtl,
              reason: 'app=$appLanguage post=$postLanguage');
          expect(
              paragraphOf(tester.renderObject(finder)).textDirection,
              postLanguage == 'en' ? TextDirection.ltr : TextDirection.rtl,
              reason: 'app=$appLanguage post=$postLanguage');
        }
      }
      AppLocale.languageCode.value = 'en';
    });

    testWidgets('an internal retirement date is never shown as a deadline',
        (tester) async {
      for (final (label, shown) in [
        (null, false),
        ('Apply by 30 Nov 2026', true)
      ]) {
        final job = JobNews.fromJson({
          'id': 9,
          'title': 'Backend Developer',
          'body': 'b',
          'valid_until': '2026-11-30',
          'valid_until_label': label,
        });
        await tester.pumpWidget(app(job, AppTheme.lightFor(arabic: false)));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.event_rounded),
            shown ? findsOneWidget : findsNothing,
            reason: 'label=$label');
      }
    });

    testWidgets(
        'email applications omit How to Apply section and keep Apply by Email dock CTA',
        (tester) async {
      await tester.pumpWidget(
          app(_variants['email']!, AppTheme.lightFor(arabic: false)));
      await tester.pumpAndSettle();
      final l = l10n(tester);
      expect(find.text(l.jobsHowToApply), findsNothing);
      expect(find.text(l.jobsCopyEmail), findsNothing);
      expect(find.text('hr@acme.example'), findsNothing);
      expect(
          find.widgetWithText(FilledButton, l.jobsApplyByEmail), findsOneWidget);
    });

    for (final name in ['link', 'none']) {
      testWidgets('Tailor carries this job into the CV generator ($name)',
          (tester) async {
        RouteSettings? pushed;
        await tester.pumpWidget(app(
          _variants[name]!,
          AppTheme.lightFor(arabic: false),
          onRoute: (settings) {
            pushed = settings;
            return MaterialPageRoute(builder: (_) => const Scaffold());
          },
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n(tester).jobsTailorCv));
        await tester.pumpAndSettle();

        expect(pushed?.name, AppRoutes.createCv);
        final target = pushed!.arguments! as CvTargetJob;
        expect(target.title, 'Backend Developer');
        expect(target.description, 'Build APIs with Laravel.');
      });
    }

    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: false)),
      ('dark', AppTheme.darkFor(arabic: false)),
    ]) {
      for (final name in _variants.keys) {
        testWidgets('all text is AA in $mode ($name)', (tester) async {
          tester.view.physicalSize = const Size(1080, 3600);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(app(_variants[name]!, theme));
          await tester.pumpAndSettle();
          expectAllTextAa('job detail $mode $name');
        });
      }
    }

    for (final name in ['link', 'email', 'none']) {
      testWidgets(
          'emphasizeTailorCv promotes Tailor my CV to primary FilledButton ($name)',
          (tester) async {
        RouteSettings? pushed;
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: JobNewsDetailScreen(
            item: _variants[name]!,
            emphasizeTailorCv: true,
          ),
          onGenerateRoute: (settings) {
            pushed = settings;
            return MaterialPageRoute(builder: (_) => const Scaffold());
          },
        ));
        await tester.pumpAndSettle();
        final l = l10n(tester);

        expect(find.byKey(JobNewsDetailScreen.tailorPrimaryKey), findsOneWidget);
        expect(find.widgetWithText(FilledButton, l.jobsTailorCv), findsOneWidget);
        expect(
          find.widgetWithText(OutlinedButton, l.jobsApplyNow),
          name == 'link' ? findsOneWidget : findsNothing,
        );
        expect(
          find.widgetWithText(OutlinedButton, l.jobsApplyByEmail),
          name == 'email' ? findsOneWidget : findsNothing,
        );

        await tester.tap(find.byKey(JobNewsDetailScreen.tailorPrimaryKey));
        await tester.pumpAndSettle();
        expect(pushed?.name, AppRoutes.createCv);
        final target = pushed!.arguments! as CvTargetJob;
        expect(target.title, 'Backend Developer');
        expect(target.description, 'Build APIs with Laravel.');
      });
    }

    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: false)),
      ('dark', AppTheme.darkFor(arabic: false)),
    ]) {
      testWidgets('emphasizeTailorCv passes strict AA contrast in $mode',
          (tester) async {
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: JobNewsDetailScreen(
            item: _variants['link']!,
            emphasizeTailorCv: true,
          ),
        ));
        await tester.pumpAndSettle();
        expectAllTextAa('job detail emphasized $mode');
      });
    }

    for (final (label, size, locale) in [
      ('iPad LTR', const Size(1024, 768), const Locale('en')),
      ('iPad RTL', const Size(1024, 768), const Locale('ar')),
      ('phone LTR', const Size(390, 844), const Locale('en')),
    ]) {
      testWidgets(
          'share passes non-empty sharePositionOrigin from share button ($label)',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        AppLocale.languageCode.value = locale.languageCode;
        const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
        Map<Object?, Object?>? capturedArgs;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, (call) async {
          if (call.method == 'share') {
            capturedArgs = call.arguments as Map<Object?, Object?>?;
          }
          return 'dev.fluttercommunity.plus/share/unavailable';
        });
        addTearDown(() => TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, null));

        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightFor(arabic: locale.languageCode == 'ar'),
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: JobNewsDetailScreen(item: _variants['link']!),
        ));
        await tester.pumpAndSettle();

        final shareFinder = find.byIcon(Icons.ios_share_rounded);
        expect(shareFinder, findsOneWidget);
        final buttonRect = tester.getRect(
          find.ancestor(of: shareFinder, matching: find.byType(IconButton)),
        );

        await tester.tap(shareFinder);
        await tester.pump();

        expect(capturedArgs, isNotNull);
        final originX = (capturedArgs!['originX'] as num?)?.toDouble();
        final originY = (capturedArgs!['originY'] as num?)?.toDouble();
        final originW = (capturedArgs!['originWidth'] as num?)?.toDouble();
        final originH = (capturedArgs!['originHeight'] as num?)?.toDouble();

        expect(originX, isNotNull);
        expect(originY, isNotNull);
        expect(originW, isNotNull);
        expect(originH, isNotNull);
        expect(originW!, greaterThan(0));
        expect(originH!, greaterThan(0));
        expect(originX!, closeTo(buttonRect.left, 1.0));
        expect(originY!, closeTo(buttonRect.top, 1.0));
        expect(originW, closeTo(buttonRect.width, 1.0));
        expect(originH, closeTo(buttonRect.height, 1.0));

        final sharedText = capturedArgs!['text'] as String?;
        expect(sharedText, isNotNull);
        expect(sharedText, contains(jobShareUrl(_variants['link']!)));
        expect(sharedText, isNot(contains('careers.acme.example')));
        expect(sharedText, isNot(contains('t.me')));
      });
    }

    for (final entry in _variants.entries) {
      testWidgets(
          'share emits branded Siratie URL without leaking apply destinations (${entry.key})',
          (tester) async {
        const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
        Map<Object?, Object?>? capturedArgs;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, (call) async {
          if (call.method == 'share') {
            capturedArgs = call.arguments as Map<Object?, Object?>?;
          }
          return 'dev.fluttercommunity.plus/share/unavailable';
        });
        addTearDown(() => TestDefaultBinaryMessengerBinding
            .instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, null));

        await tester.pumpWidget(
          app(entry.value, AppTheme.lightFor(arabic: false)),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.ios_share_rounded));
        await tester.pump();

        final sharedText = capturedArgs?['text'] as String?;
        expect(sharedText, isNotNull);
        expect(sharedText, contains(jobShareUrl(entry.value)));
        expect(sharedText, isNot(contains('careers.acme.example')));
        expect(sharedText, isNot(contains('HR@Acme.example')));
        expect(sharedText, isNot(contains('t.me')));
        expect(sharedText, isNot(contains('instagram.com')));
      });
    }

    for (final reduce in const [false, true]) {
      testWidgets(
        'floating dock ${reduce ? 'stays open under reduce motion' : 'merges on scroll down and splits on scroll up'}',
        (tester) async {
          tester.view.physicalSize = const Size(390, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          final longJob = _job(
            body: List.generate(30, (i) => 'Requirement line $i').join('\n\n'),
          );

          await tester.pumpWidget(MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
              child: child!,
            ),
            home: JobNewsDetailScreen(item: longJob),
          ));
          await tester.pumpAndSettle();

          final secondaryBox =
              find.byKey(JobNewsDetailScreen.secondaryActionBoxKey);
          expect(secondaryBox, findsOneWidget);
          final initialHeight = tester.getSize(secondaryBox).height;
          expect(initialHeight, greaterThan(40));

          await tester.drag(find.byType(ListView), const Offset(0, -320));
          await tester.pumpAndSettle();

          final afterDownHeight = tester.getSize(secondaryBox).height;
          if (reduce) {
            expect(afterDownHeight, equals(initialHeight));
          } else {
            expect(afterDownHeight, equals(0));
            await tester.drag(find.byType(ListView), const Offset(0, 120));
            await tester.pumpAndSettle();
            expect(tester.getSize(secondaryBox).height, equals(initialHeight));
          }
        },
      );
    }
  });

  testWidgets('create-cv route pre-fills the generator from the job',
      (tester) async {
    AppLocale.languageCode.value = 'en';
    SharedPreferences.setMockInitialValues({});
    const storage =
        MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storage, (_) async => null);
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storage, null));
    registerSiratiRouteWidgets();

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        navigatorKey: navigatorKey,
        theme: AppTheme.lightFor(arabic: false),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        onGenerateRoute: AppRouter.onGenerateRoute,
        home: const Scaffold(),
      ),
    ));
    unawaited(navigatorKey.currentState!.pushNamed(
      AppRoutes.createCv,
      arguments: CvTargetJob(
        title: 'Data Analyst',
        description: 'SQL, dashboards and stakeholder reporting.',
      ),
    ));
    await tester.pumpAndSettle();

    final titleField = find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == 'Data Analyst');
    expect(titleField, findsOneWidget);
  });
}
