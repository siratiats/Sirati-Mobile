import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sirati/core/network/api_config.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/auth/presentation/sign_in_required_screen.dart';
import 'package:sirati/features/dashboard/application/education_interest_controller.dart';
import 'package:sirati/features/dashboard/presentation/education_detail_screen.dart';
import 'package:sirati/features/dashboard/presentation/education_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/screen_header.dart';

import '../../support/card_chrome.dart';
import '../../support/contrast_probe.dart';
import '../../support/non_text_contrast.dart';

/// Device storage that outlives a single ProviderContainer (an app restart).
class _Store extends EducationInterestStore {
  bool saved = false;
  bool failRead = false;
  bool failSave = false;
  int saves = 0;

  @override
  Future<bool> read() async {
    if (failRead) throw StateError('keystore');
    return saved;
  }

  @override
  Future<void> save() async {
    saves++;
    if (failSave) throw StateError('disk');
    saved = true;
  }
}

class _Remote extends EducationInterestRemote {
  bool registered = false;
  int registerCalls = 0;
  String? lastPlatform;
  Object? registerError;

  @override
  Future<bool> fetchStatus() async => registered;

  @override
  Future<bool> register({required String platform}) async {
    registerCalls++;
    lastPlatform = platform;
    final error = registerError;
    if (error != null) throw error;
    registered = true;
    return true;
  }
}

const _signedInUser = AuthUser(
  id: 42,
  name: 'Sara',
  email: 'sara@example.com',
  phone: '+966501234567',
  location: 'Riyadh',
  emailVerified: true,
);

void main() {
  group('EducationInterestController', () {
    setUp(() => SessionCache.instance.setUser(_signedInUser));
    tearDown(SessionCache.instance.clear);

    ProviderContainer boot(_Store store, _Remote remote) {
      final c = ProviderContainer(
        overrides: [
          educationInterestStoreProvider.overrideWithValue(store),
          educationInterestRemoteProvider.overrideWithValue(remote),
        ],
      );
      c.listen(educationInterestProvider, (_, __) {});
      addTearDown(c.dispose);
      return c;
    }

    test('interest survives a restart via server status', () async {
      final store = _Store();
      final remote = _Remote();
      final first = boot(store, remote);
      expect(await first.read(educationInterestProvider.future), isFalse);
      await first.read(educationInterestProvider.notifier).register();
      expect(first.read(educationInterestProvider).value, isTrue);
      expect(remote.registerCalls, 1);

      final afterRestart = boot(store, remote);
      expect(await afterRestart.read(educationInterestProvider.future), isTrue);
    });

    test('registering twice writes once', () async {
      final store = _Store();
      final remote = _Remote();
      final c = boot(store, remote);
      await c.read(educationInterestProvider.future);
      for (var i = 0; i < 3; i++) {
        await c.read(educationInterestProvider.notifier).register();
      }
      expect(store.saves, 1);
      expect(remote.registerCalls, 1);
    });

    test('storage failures never throw into the UI', () async {
      final store = _Store()
        ..failRead = true
        ..failSave = true;
      final remote = _Remote();
      final c = boot(store, remote);
      expect(await c.read(educationInterestProvider.future), isFalse);
      await c.read(educationInterestProvider.notifier).register();
      expect(c.read(educationInterestProvider).value, isTrue);
    });
  });

  group('EducationScreen', () {
    setUp(() {
      AppLocale.languageCode.value = 'en';
      SessionCache.instance.setUser(_signedInUser);
    });
    tearDown(SessionCache.instance.clear);

    Widget app(_Store store, _Remote remote, ThemeData theme) => ProviderScope(
          overrides: [
            educationInterestStoreProvider.overrideWithValue(store),
            educationInterestRemoteProvider.overrideWithValue(remote),
          ],
          child: MaterialApp(
            theme: theme,
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(body: EducationScreen()),
          ),
        );

    testWidgets(
        'Signed-in user tapping Register interest submits to server and locks button',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _Store();
      final remote = _Remote();
      await tester.pumpWidget(app(store, remote, AppTheme.lightFor(arabic: false)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Register interest'));
      await tester.pumpAndSettle();

      expect(store.saved, isTrue);
      expect(remote.registerCalls, 1);
      expect(find.text('Interest Registered'), findsOneWidget);
    });

    testWidgets(
        'Guest tapping Register interest is sent to SignInRequiredScreen',
        (tester) async {
      SessionCache.instance.clear();
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _Store();
      final remote = _Remote();
      await tester.pumpWidget(app(store, remote, AppTheme.lightFor(arabic: false)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Register interest'));
      await tester.pumpAndSettle();

      expect(remote.registerCalls, 0);
      expect(find.byType(SignInRequiredScreen), findsOneWidget);
    });

    for (final (label, error, expectedText, mustNotShowNetworkError) in [
      (
        '401 auth',
        const ApiException(
          'Session expired, please sign in again.',
          statusCode: 401,
          type: ApiErrorType.auth,
        ),
        'Session expired, please sign in again.',
        true,
      ),
      (
        '429 rate limited',
        const ApiException(
          'Too many attempts. Try again in a minute.',
          statusCode: 429,
          type: ApiErrorType.rateLimited,
        ),
        'Too many attempts. Try again in a minute.',
        true,
      ),
      (
        '500 server',
        const ApiException(
          'Waitlist service temporarily unavailable.',
          statusCode: 500,
          type: ApiErrorType.server,
        ),
        'Waitlist service temporarily unavailable.',
        true,
      ),
      (
        'network exception',
        const ApiException.network('No internet connection detected.'),
        'No internet connection detected.',
        true,
      ),
    ]) {
      testWidgets(
          'Tapping Register interest surfaces $label ApiException message',
          (tester) async {
        tester.view.physicalSize = const Size(1080, 3200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final store = _Store();
        final remote = _Remote()..registerError = error;
        await tester.pumpWidget(
            app(store, remote, AppTheme.lightFor(arabic: false)));
        await tester.pumpAndSettle();

        final l10n = AppLocalizations.of(
            tester.element(find.byType(EducationScreen)));

        await tester.tap(find.text('Register interest'));
        await tester.pumpAndSettle();

        expect(store.saved, isFalse);
        expect(find.text(expectedText), findsOneWidget);
        if (mustNotShowNetworkError) {
          expect(find.text(l10n.sharedErrorNetworkSubtitle), findsNothing);
        }
      });
    }

    testWidgets(
        'Tapping Register interest shows unexpected error for non-ApiException',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final store = _Store();
      final remote = _Remote()..registerError = StateError('boom');
      await tester.pumpWidget(
          app(store, remote, AppTheme.lightFor(arabic: false)));
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
          tester.element(find.byType(EducationScreen)));

      await tester.tap(find.text('Register interest'));
      await tester.pumpAndSettle();

      expect(store.saved, isFalse);
      expect(find.text(l10n.coreApiErrorUnexpected), findsOneWidget);
      expect(find.text(l10n.sharedErrorNetworkSubtitle), findsNothing);
    });

    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: false)),
      ('dark', AppTheme.darkFor(arabic: false)),
    ]) {
      for (final registered in [false, true]) {
        testWidgets('all text is AA in $mode (registered: $registered)',
            (tester) async {
          tester.view.physicalSize = const Size(1080, 3200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(app(
            _Store()..saved = registered,
            _Remote()..registered = registered,
            theme,
          ));
          await tester.pumpAndSettle();
          expectAllTextAa('education $mode registered=$registered');
        });
      }
    }
    testWidgets(
        'hero and upcoming rows render distinct, proportionally sized 3D icons with staggered motion',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
          app(_Store(), _Remote(), AppTheme.lightFor(arabic: false)));
      await tester.pumpAndSettle();

      final icons = tester.widgetList<Icon3d>(find.byType(Icon3d)).toList();
      expect(icons, hasLength(4));
      final assets = icons.map((w) => w.icon).toList();
      expect(assets.toSet(), hasLength(4),
          reason: 'hero and all 3 upcoming rows must use distinct 3D icons');
      expect(assets, [
        SiratiIcon3d.educationCap,
        SiratiIcon3d.educationCourses,
        SiratiIcon3d.educationInterview,
        SiratiIcon3d.educationAtsGuide,
      ]);
      // Hero icon is prominent with ambientGlow; list row icons match Home 46x48 proportions (40dp) without ambientGlow.
      expect(icons.first.size, greaterThanOrEqualTo(72));
      expect(icons.first.ambientGlow, isNotNull);
      for (var i = 1; i < icons.length; i++) {
        expect(icons[i].size, 40);
        expect(icons[i].ambientGlow, isNull);
        expect(icons[i].delay, greaterThan(icons[i - 1].delay));
        expect(icons[i].motionTrigger, isFalse);
      }

      // Registering interest coordinates motionTrigger across hero and all 3 rows.
      await tester.tap(find.text('Register interest'));
      await tester.pumpAndSettle();
      final updatedIcons =
          tester.widgetList<Icon3d>(find.byType(Icon3d)).toList();
      for (final icon in updatedIcons) {
        expect(icon.motionTrigger, isTrue);
      }
    });
  });

  group('Education on the grouped page (iOS 26)', () {
    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final arabic = language == 'ar';
        final theme = dark
            ? AppTheme.darkFor(arabic: arabic)
            : AppTheme.lightFor(arabic: arabic);
        final label = '$language/${dark ? 'dark' : 'light'}';

        Widget host(Widget home) => ProviderScope(
              overrides: [
                educationInterestStoreProvider.overrideWithValue(_Store()),
              ],
              child: MaterialApp(
                theme: theme,
                locale: Locale(language),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: home,
              ),
            );

        for (final registered in [false, true]) {
          testWidgets(
              '$label (registered: $registered): one white section of '
              'upcoming features, borderless cards, capsule CTAs',
              (tester) async {
            tester.view.physicalSize = const Size(1080, 3200);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            AppLocale.languageCode.value = language;
            final store = _Store()..saved = registered;
            final remote = _Remote()..registered = registered;
            SessionCache.instance.setUser(_signedInUser);
            addTearDown(SessionCache.instance.clear);
            await tester.pumpWidget(ProviderScope(
              overrides: [
                educationInterestStoreProvider.overrideWithValue(store),
                educationInterestRemoteProvider.overrideWithValue(remote),
              ],
              child: MaterialApp(
                theme: theme,
                locale: Locale(language),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: const Scaffold(body: EducationScreen()),
              ),
            ));
            await tester.pumpAndSettle();
            final context = tester.element(find.byType(EducationScreen));
            final c = context.sirati;
            final l10n = AppLocalizations.of(context);
            expect(Directionality.of(context),
                arabic ? TextDirection.rtl : TextDirection.ltr);

            // The whole tab is the grey grouped page, not the white shell.
            expect(
                tester
                    .widget<ColoredBox>(find.byKey(EducationScreen.pageKey))
                    .color,
                c.groupedBackground);
            expect(
                PageSurface.of(tester
                    .element(find.text(l10n.dashboardEducationHeroTitle))),
                PageSurfaceKind.grouped);

            // "What's coming" is one section: header, one white card, the
            // three features in order with a separator between each pair.
            final section = find.byKey(EducationScreen.upcomingKey);
            expect(tester.widget<AppListSection>(section).header,
                l10n.dashboardEducationWhatsComing);
            final card = find.descendant(
                of: section, matching: find.byKey(AppListSection.cardKey));
            expect(tester.widget<Material>(card).color, c.groupedCard);
            final titles = [
              l10n.dashboardEducationCoursesTitle,
              l10n.dashboardEducationInterviewTitle,
              l10n.dashboardEducationAtsGuidesTitle,
            ];
            final tops = [
              for (final title in titles)
                tester
                    .getTopLeft(
                        find.descendant(of: card, matching: find.text(title)))
                    .dy,
            ];
            expect(tops, orderedEquals([...tops]..sort()));
            expect(find.descendant(of: card, matching: find.byType(Divider)),
                findsNWidgets(titles.length - 1));
            // Descriptions are the only copy: never cut off.
            for (final body in [
              l10n.dashboardEducationCoursesBody,
              l10n.dashboardEducationInterviewBody,
              l10n.dashboardEducationAtsGuidesBody,
            ]) {
              final text = tester.widget<Text>(
                  find.descendant(of: card, matching: find.text(body)));
              expect(text.maxLines, isNull);
            }

            // Hero and CTA are white fills on the grey page.
            for (final text in [
              l10n.dashboardEducationHeroTitle,
              l10n.dashboardEducationCtaTitle,
            ]) {
              expect(paintedBackgroundsOf(tester.element(find.text(text))),
                  [c.groupedCard],
                  reason: '$label $text');
            }
            expectNoCardChrome(find.byType(EducationScreen), label,
                exclude: [find.byType(ScreenHeader)]);

            // Both CTAs are the theme's capsule.
            for (final button in find
                .descendant(
                    of: find.byType(EducationScreen),
                    matching:
                        find.byWidgetPredicate((w) => w is ButtonStyleButton))
                .evaluate()) {
              final shape = (button.widget as ButtonStyleButton)
                      .style
                      ?.shape
                      ?.resolve(const {}) ??
                  Theme.of(button)
                      .elevatedButtonTheme
                      .style
                      ?.shape
                      ?.resolve(const {});
              expect(shape, isA<StadiumBorder>(), reason: '$label CTA');
            }

            expectAllTextAa('education $label');
            expectAllIconsNonTextAa('education $label');
            expect(tester.takeException(), isNull);
          });
        }

        testWidgets('$label: detail is a white borderless card on grey',
            (tester) async {
          AppLocale.languageCode.value = language;
          await tester.pumpWidget(host(const EducationDetailScreen(
            fallback: {
              'title': 'Interview basics',
              'body': 'Prepare short stories about your work.',
              'duration': '10 min',
              'target_role': 'Designer',
              'badge': 'New',
            },
          )));
          await tester.pumpAndSettle();
          final context = tester.element(find.byType(EducationDetailScreen));
          final c = context.sirati;
          expect(
              Theme.of(tester.element(find.byType(Scaffold)))
                  .scaffoldBackgroundColor,
              c.groupedBackground);
          expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
              isNull,
              reason: 'the grouped theme owns the page colour');
          final body = find.byKey(EducationDetailScreen.bodyCardKey);
          final decoration =
              tester.widget<Container>(body).decoration! as BoxDecoration;
          expect(decoration.color, c.groupedCard);
          expect(decoration.borderRadius, AppRadius.cardAll);
          expectNoCardChrome(find.byType(EducationDetailScreen), label);
          expectAllTextAa('education detail $label');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Education reading-time estimator invariants', () {
    test('blank content returns null and non-blank scales deterministically',
        () {
      expect(EducationDetailScreen.estimateReadingMinutes(''), isNull);
      expect(EducationDetailScreen.estimateReadingMinutes('   \n\t  '), isNull);

      for (final wordCount in [1, 42, 199, 200, 201, 400, 601, 1000]) {
        final content = List.filled(wordCount, 'career').join(' ');
        final expected = (wordCount / 200).ceil();
        expect(
          EducationDetailScreen.estimateReadingMinutes(content),
          expected,
          reason: 'wordCount=$wordCount',
        );
      }
    });

    test('formatReadingTime uses Latin digits in both EN and AR', () {
      final easternArabicDigits = RegExp(r'[\u0660-\u0669]');
      for (final minutes in [1, 2, 3, 7, 12]) {
        final en =
            EducationDetailScreen.formatReadingTime(minutes, english: true);
        final ar =
            EducationDetailScreen.formatReadingTime(minutes, english: false);
        expect(en, '~$minutes min');
        expect(ar, contains('$minutes'));
        expect(easternArabicDigits.hasMatch(en), isFalse);
        expect(easternArabicDigits.hasMatch(ar), isFalse);
        if (minutes >= 2) {
          expect(ar, '$minutes دقائق');
        }
      }
    });
  });

  group('EducationDetailScreen GlassAppBar & live reading progress bar', () {
    final longBody = List.generate(
      45,
      (i) =>
          'Paragraph ${i + 1}: Craft measurable ATS resume bullet points that '
          'highlight scope, impact, and technical leadership across projects.',
    ).join('\n\n');

    Widget buildDetailHost({
      required String language,
      required bool dark,
      required Map<String, dynamic> fallback,
      bool disableAnimations = false,
      double textScale = 1.0,
    }) {
      final arabic = language == 'ar';
      final theme = dark
          ? AppTheme.darkFor(arabic: arabic)
          : AppTheme.lightFor(arabic: arabic);
      return ProviderScope(
        child: MaterialApp(
          theme: theme,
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
          home: EducationDetailScreen(fallback: fallback),
        ),
      );
    }

    for (final reduceMotion in [false, true]) {
      testWidgets(
          'progress bar fills smoothly on scroll and uses GlassAppBar '
          '(reduceMotion: $reduceMotion)', (tester) async {
        tester.view.physicalSize = const Size(390, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        AppLocale.languageCode.value = 'en';

        await tester.pumpWidget(buildDetailHost(
          language: 'en',
          dark: false,
          disableAnimations: reduceMotion,
          fallback: {
            'title': 'ATS Resume Guide',
            'body': longBody,
            'target_role': 'Product Manager',
            'badge': 'Guide',
          },
        ));
        await tester.pumpAndSettle();

        expect(find.byType(GlassAppBar), findsOneWidget);

        final context = tester.element(find.byType(EducationDetailScreen));
        final c = context.sirati;
        LinearProgressIndicator readBar() =>
            tester.widget<LinearProgressIndicator>(
              find.byKey(EducationDetailScreen.readingProgressKey),
            );

        expect(readBar().minHeight, 3);
        expect(readBar().backgroundColor, c.separator);
        expect(
          (readBar().valueColor as AlwaysStoppedAnimation<Color>).value,
          c.primary,
        );
        expect(readBar().value, closeTo(0.0, 0.01));

        // Reading-time pill reflects computed word count.
        final expectedMinutes =
            EducationDetailScreen.estimateReadingMinutes(longBody)!;
        expect(
          find.descendant(
            of: find.byKey(EducationDetailScreen.readingTimeKey),
            matching: find.text('~$expectedMinutes min'),
          ),
          findsOneWidget,
        );

        // Scroll partway down and verify progress matches scroll ratio.
        await tester.drag(find.byType(ListView), const Offset(0, -1800));
        await tester.pump();
        if (!reduceMotion) {
          await tester.pumpAndSettle();
        }
        final scrollState = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          ),
        );
        final expectedMid = (scrollState.position.pixels /
                scrollState.position.maxScrollExtent)
            .clamp(0.0, 1.0);
        final mid = readBar().value!;
        expect(mid, greaterThan(0.0));
        expect(mid, lessThan(1.0));
        expect(mid, closeTo(expectedMid, 0.01));

        // Scroll to the very bottom.
        scrollState.position.jumpTo(scrollState.position.maxScrollExtent);
        await tester.pump();
        if (!reduceMotion) {
          await tester.pumpAndSettle();
        }
        expect(readBar().value, closeTo(1.0, 0.01));

        // Scroll back to the top.
        scrollState.position.jumpTo(0.0);
        await tester.pump();
        if (!reduceMotion) {
          await tester.pumpAndSettle();
        }
        expect(readBar().value, closeTo(0.0, 0.01));
      });
    }

    testWidgets('omits reading-time pill when body is blank', (tester) async {
      AppLocale.languageCode.value = 'en';
      await tester.pumpWidget(buildDetailHost(
        language: 'en',
        dark: false,
        fallback: const {'title': 'Empty Draft', 'body': '   '},
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(EducationDetailScreen.readingTimeKey), findsNothing);
    });
  });

  group('Education motion, reading-time pills & 320px/2.0x AA resilience', () {
    final longBody = List.generate(
      25,
      (i) =>
          'Section ${i + 1}: Prepare structured STAR stories and align your '
          'keywords with Saudi market ATS expectations.',
    ).join('\n\n');

    testWidgets(
        'EducationScreen has staggered MotionReveal, PressScale on buttons only, '
        'and snaps under reduced motion', (tester) async {
      tester.view.physicalSize = const Size(412, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AppLocale.languageCode.value = 'en';

      await tester.pumpWidget(ProviderScope(
        overrides: [
          educationInterestStoreProvider.overrideWithValue(_Store()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(body: EducationScreen()),
        ),
      ));
      await tester.pump();

      final reveals = tester
          .widgetList<MotionReveal>(find.byType(MotionReveal))
          .map((r) => r.order)
          .toList();
      expect(reveals, orderedEquals([0, 1, 2, 3, 4]));
      expect(find.byType(PressScale), findsNWidgets(3));
      expect(
        find.descendant(
          of: find.byKey(EducationScreen.upcomingKey),
          matching: find.byType(PressScale),
        ),
        findsNothing,
        reason: 'non-tappable upcoming feature rows must not wrap PressScale',
      );
      for (var i = 0; i < 3; i++) {
        expect(find.byKey(EducationScreen.readingTimeKeyFor(i)), findsNothing);
      }
      // Reduced motion: MotionReveal skips FadeTransition/SlideTransition.
      expect(
        find.descendant(
          of: find.byKey(EducationScreen.upcomingKey),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
    });

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final arabic = language == 'ar';
        final theme = dark
            ? AppTheme.darkFor(arabic: arabic)
            : AppTheme.lightFor(arabic: arabic);
        final label = '$language/${dark ? 'dark' : 'light'}';

        testWidgets(
            'EducationScreen at 320px + 2.0x text scale ($label): zero '
            'overflow and strict WCAG AA', (tester) async {
          tester.view.physicalSize = const Size(320, 1800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          AppLocale.languageCode.value = language;

          await tester.pumpWidget(ProviderScope(
            overrides: [
              educationInterestStoreProvider.overrideWithValue(_Store()),
            ],
            child: MaterialApp(
              theme: theme,
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(2.0),
                ),
                child: child!,
              ),
              home: const Scaffold(body: EducationScreen()),
            ),
          ));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expectNoCardChrome(find.byType(EducationScreen), label,
              exclude: [find.byType(ScreenHeader)]);
          expectAllTextAa('education 320px 2x $label');
          expectAllIconsNonTextAa('education 320px 2x $label');
        });

        testWidgets(
            'EducationDetailScreen at 320px + 2.0x text scale ($label): zero '
            'overflow and strict WCAG AA', (tester) async {
          tester.view.physicalSize = const Size(320, 1200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          AppLocale.languageCode.value = language;

          await tester.pumpWidget(ProviderScope(
            child: MaterialApp(
              theme: theme,
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(2.0),
                ),
                child: child!,
              ),
              home: EducationDetailScreen(
                fallback: {
                  'title': arabic ? 'دليل السيرة الذاتية' : 'ATS Resume Guide',
                  'body': longBody,
                  'duration': arabic ? '10 دقائق' : '10 min',
                  'target_role': arabic ? 'مهندس برمجيات' : 'Software Engineer',
                  'badge': arabic ? 'جديد' : 'New',
                },
              ),
            ),
          ));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(GlassAppBar), findsOneWidget);
          expect(find.byKey(EducationDetailScreen.readingProgressKey),
              findsOneWidget);
          expect(find.byKey(EducationDetailScreen.readingTimeKey),
              findsOneWidget);
          expectNoCardChrome(find.byType(EducationDetailScreen), label);
          expectAllTextAa('education detail 320px 2x $label');
          expectAllIconsNonTextAa('education detail 320px 2x $label');
        });
      }
    }
  });

  group('EducationInterestRemote', () {
    test('default provider wires a token provider into ApiClient', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final remote = container.read(educationInterestRemoteProvider);
      expect(remote.apiClient.hasTokenProvider, isTrue);
    });

    test('sends Bearer authorization header on status and register requests',
        () async {
      const secretToken = 'tok-secret-123';
      final recorded = <({
        String method,
        String path,
        String? authHeader,
        Map<String, dynamic>? body,
      })>[];

      final remote = EducationInterestRemote(
        tokenStore: MemoryAuthTokenStore(secretToken),
        httpClient: MockClient((request) async {
          recorded.add((
            method: request.method,
            path: request.url.path,
            authHeader: request.headers['Authorization'],
            body: request.body.isEmpty
                ? null
                : jsonDecode(request.body) as Map<String, dynamic>,
          ));
          return http.Response(jsonEncode({'registered': true}), 200);
        }),
      );

      expect(await remote.fetchStatus(), isTrue);
      for (final platform in ['ios', 'android', 'web']) {
        expect(await remote.register(platform: platform), isTrue);
      }

      expect(recorded, hasLength(4));
      expect(recorded[0].method, 'GET');
      expect(recorded[0].path, '/api/mobile/education-interest/status');
      expect(recorded[0].authHeader, 'Bearer $secretToken');

      for (var i = 0; i < 3; i++) {
        final expectedPlatform = ['ios', 'android', 'web'][i];
        final req = recorded[i + 1];
        expect(req.method, 'POST');
        expect(req.path, '/api/mobile/education-interest');
        expect(req.authHeader, 'Bearer $secretToken');
        expect(req.body, {
          'platform': expectedPlatform,
          'app_version': ApiConfig.appVersion,
        });
      }
    });
  });
}
