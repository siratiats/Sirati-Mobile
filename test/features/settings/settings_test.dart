import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/settings/application/settings_controllers.dart';
import 'package:sirati/features/settings/presentation/settings/settings_widgets.dart';
import 'package:sirati/features/settings/presentation/settings_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/local_session_cleanup.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/theme/app_theme_controller.dart';
import 'package:sirati/shared/widgets/ambient_motion.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/app_list_tile.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/components/premium_gold_rosette.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

class _FakeGateway extends NotificationPrefsGateway {
  _FakeGateway();

  bool? server = true;
  bool local = true;
  Object? readError;
  Object? syncError;
  Object? deviceError;
  Completer<void>? deviceGate;
  final log = <String>[];

  @override
  Future<bool?> fetchServer() async {
    if (readError != null) throw readError!;
    return server;
  }

  @override
  Future<bool> readLocal() async {
    if (readError != null) throw readError!;
    return local;
  }

  @override
  Future<void> saveLocal(bool enabled) async => log.add('local:$enabled');

  @override
  Future<void> syncServer(bool enabled) async {
    log.add('server:$enabled');
    if (syncError != null) throw syncError!;
  }

  Future<void> _device(String what) async {
    log.add(what);
    await deviceGate?.future;
    if (deviceError != null) throw deviceError!;
  }

  @override
  Future<void> enableDevicePush() => _device('device:on');

  @override
  Future<void> disableDevicePush() => _device('device:off');
}

class _FakeAuth extends AuthApiService {
  Object? logoutError;
  int logouts = 0;
  AuthUser user = const AuthUser(id: 1, name: 'Sara', email: 'sara@x.io');

  @override
  Future<AuthUser?> me() async => user;

  @override
  Future<void> logout() async {
    logouts++;
    if (logoutError != null) throw logoutError!;
  }
}

void main() {
  group('NotificationPreferenceController', () {
    late _FakeGateway gateway;
    late ProviderContainer container;

    setUp(() {
      gateway = _FakeGateway();
      container = ProviderContainer(overrides: [
        notificationPrefsGatewayProvider.overrideWithValue(gateway),
      ]);
      container.listen(notificationPreferenceProvider, (_, __) {});
    });
    tearDown(() => container.dispose());

    Future<bool> load() =>
        container.read(notificationPreferenceProvider.future);
    NotificationPreferenceController ctrl() =>
        container.read(notificationPreferenceProvider.notifier);

    test('server value wins; local is the fallback; errors default to on',
        () async {
      for (final (server, local, readError, expected)
          in <(bool?, bool, Object?, bool)>[
        (true, false, null, true),
        (false, true, null, false),
        (null, false, null, false),
        (null, true, null, true),
        (false, false, StateError('keystore'), true),
      ]) {
        gateway
          ..server = server
          ..local = local
          ..readError = readError;
        container.invalidate(notificationPreferenceProvider);
        expect(await load(), expected,
            reason: 'server=$server local=$local error=$readError');
      }
    });

    test('turning off stops device push even when the server step fails',
        () async {
      await load();
      gateway.syncError = StateError('offline');
      expect(await ctrl().setEnabled(false), isFalse);
      expect(gateway.log, ['local:false', 'server:false', 'device:off']);
      expect(container.read(notificationPreferenceProvider).value, isFalse);
    });

    test('rapid toggles apply one at a time and end on the last value',
        () async {
      await load();
      gateway.deviceGate = Completer<void>();
      final first = ctrl().setEnabled(false);
      await Future<void>.delayed(Duration.zero);
      for (final v in [true, false, true, false]) {
        unawaited(ctrl().setEnabled(v));
      }
      gateway.deviceGate!.complete();
      await first;
      await Future<void>.delayed(Duration.zero);

      // First change, then only the final requested value (false == first,
      // so nothing more is applied).
      expect(gateway.log.where((e) => e.startsWith('device')), ['device:off']);
      expect(container.read(notificationPreferenceProvider).value, isFalse);
    });

    test('a change still finishes if the screen closes mid-apply', () async {
      await load();
      gateway.deviceGate = Completer<void>();
      final pending = ctrl().setEnabled(false);
      await Future<void>.delayed(Duration.zero);
      container.dispose();
      gateway.deviceGate!.complete();
      expect(await pending, isTrue);
      expect(gateway.log, contains('device:off'));
      container = ProviderContainer(); // for tearDown
    });
  });

  group('SettingsScreen', () {
    const secureStorage =
        MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

    setUp(() {
      AppLocale.languageCode.value = 'en';
      SessionCache.instance.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(secureStorage, (_) async => null);
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(secureStorage, null);
    });

    Widget app(_FakeAuth auth, {ThemeData? theme, String language = 'en'}) =>
        ProviderScope(
          overrides: [
            authApiServiceProvider.overrideWithValue(auth),
            notificationPrefsGatewayProvider.overrideWithValue(_FakeGateway()),
          ],
          child: MaterialApp(
            theme: theme ?? AppTheme.lightFor(arabic: false),
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const SettingsScreen(),
            onGenerateRoute: (settings) => MaterialPageRoute(
              settings: settings,
              builder: (_) => Scaffold(body: Text('route:${settings.name}')),
            ),
          ),
        );

    Future<void> confirmLogout(WidgetTester tester,
        {String language = 'en'}) async {
      final l10n = await AppLocalizations.delegate.load(Locale(language));
      await tester.scrollUntilVisible(find.text(l10n.logOut), 200);
      await tester.tap(find.text(l10n.logOut));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(Dialog),
        matching: find.text(l10n.logOut),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('change password is offered only to accounts with one',
        (tester) async {
      for (final (hasPassword, providers) in <(bool, List<String>)>[
        (true, []),
        (true, ['google']),
        (false, ['google']),
        (false, ['apple', 'google']),
      ]) {
        final auth = _FakeAuth()
          ..user = AuthUser(
            id: 1,
            name: 'Sara',
            email: 'sara@x.io',
            hasPassword: hasPassword,
            socialProviders: providers,
          );
        await tester.pumpWidget(app(auth));
        await tester.pumpAndSettle();
        expect(find.text('Change password'),
            hasPassword ? findsOneWidget : findsNothing,
            reason: 'hasPassword=$hasPassword $providers');
        await tester.pumpWidget(const SizedBox());
        SessionCache.instance.clear();
      }
    });

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        testWidgets(
            'notification label announces once and toggles by semantics ($language, dark=$dark)',
            (tester) async {
          AppLocale.languageCode.value = language;
          final semantics = tester.ensureSemantics();
          try {
            await tester.pumpWidget(app(_FakeAuth(),
                language: language,
                theme: dark
                    ? AppTheme.darkFor(arabic: language == 'ar')
                    : AppTheme.lightFor(arabic: language == 'ar')));
            await tester.pumpAndSettle();
            final l10n = await AppLocalizations.delegate.load(Locale(language));
            // The notifications switch (Settings has more than one).
            final tile =
                find.widgetWithText(SwitchListTile, l10n.pushNotifications);
            await tester.scrollUntilVisible(tile, 200);
            final control = find.bySemanticsLabel(l10n.pushNotifications);
            expect(control, findsOneWidget);
            final node = tester.getSemantics(control);
            final data = node.getSemanticsData();
            expect(data.label, l10n.pushNotifications);
            expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
            expect(data.flagsCollection.isToggled, ui.Tristate.isTrue);
            final size = tester.getSize(tile);
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
            node.owner!.performAction(node.id, ui.SemanticsAction.tap);
            await tester.pumpAndSettle();
            expect(tester.widget<SwitchListTile>(tile).value, isFalse);
            final off = tester.getSemantics(control).getSemanticsData();
            expect(off.label, l10n.pushNotifications);
            expect(off.flagsCollection.isToggled, ui.Tristate.isFalse);
            expect(control, findsOneWidget);
          } finally {
            semantics.dispose();
          }
        });
      }
    }

    testWidgets('a failed local sign-out keeps the user here and says so',
        (tester) async {
      final auth = _FakeAuth()..logoutError = StateError('keystore locked');
      await tester.pumpWidget(app(auth));
      await tester.pumpAndSettle();
      await confirmLogout(tester);

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text('route:${AppRoutes.login}'), findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(l10n.logOutFailed), findsOneWidget);
      expect(find.text(l10n.signedOutLocally), findsNothing);
    });

    testWidgets('a successful sign-out goes to Login', (tester) async {
      final auth = _FakeAuth();
      await tester.pumpWidget(app(auth));
      await tester.pumpAndSettle();
      await confirmLogout(tester);
      expect(auth.logouts, 1);
      expect(find.text('route:${AppRoutes.login}'), findsOneWidget);
    });

    for (final language in ['en', 'ar']) {
      for (final step in [
        'session',
        'caches',
        'storage',
        'device',
        'analytics'
      ]) {
        testWidgets(
            '$step failure after token removal leaves Settings in $language',
            (tester) async {
          AppLocale.languageCode.value = language;
          // Arabic metrics push the logout row past the default 800x600 view.
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final auth = _FakeAuth()
            ..logoutError = LocalSessionCleanupException([
              (
                step: step,
                error: StateError('cleanup'),
                stackTrace: StackTrace.current,
              ),
            ]);
          await tester.pumpWidget(app(auth, language: language));
          await tester.pumpAndSettle();
          await confirmLogout(tester, language: language);

          expect(auth.logouts, 1);
          expect(find.byType(SettingsScreen), findsNothing);
          final signedOut = find.text('route:${AppRoutes.login}');
          expect(signedOut, findsOneWidget);
          expect(Navigator.of(tester.element(signedOut)).canPop(), isFalse);
          expect(
            find.text(language == 'en'
                ? 'Could not fully sign out on this device.'
                : 'تعذر إكمال تسجيل الخروج على هذا الجهاز.'),
            findsOneWidget,
          );
        });
      }
    }

    testWidgets('a token failure keeps Settings open even if other steps fail',
        (tester) async {
      final auth = _FakeAuth()
        ..logoutError = LocalSessionCleanupException([
          for (final step in ['token', 'device'])
            (
              step: step,
              error: StateError('cleanup'),
              stackTrace: StackTrace.current,
            ),
        ]);
      await tester.pumpWidget(app(auth));
      await tester.pumpAndSettle();
      await confirmLogout(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('route:${AppRoutes.login}'), findsNothing);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      expect(find.text(l10n.logOutFailed), findsOneWidget);
      auth.logoutError = null;
      await confirmLogout(tester);
      expect(find.text('route:${AppRoutes.login}'), findsOneWidget);
    });

    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: false)),
      ('dark', AppTheme.darkFor(arabic: false)),
    ]) {
      testWidgets('every settings text is AA in $mode mode', (tester) async {
        tester.view.physicalSize = const Size(1080, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(_FakeAuth(), theme: theme));
        await tester.pumpAndSettle();
        expectAllTextAa('settings $mode');
      });

      testWidgets(
          'the Decorative motion switch turns ambient motion off and on '
          '($mode)', (tester) async {
        tester.view.physicalSize = const Size(1080, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        AmbientMotion.enabled.value = true;
        addTearDown(() => AmbientMotion.enabled.value = false);
        await tester.pumpWidget(app(_FakeAuth(), theme: theme));
        await tester.pumpAndSettle();
        final control = find.byKey(SettingsScreen.decorativeMotionKey);
        await tester.scrollUntilVisible(control, 200);
        expect(tester.widget<SwitchListTile>(control).value, isTrue);
        await tester.tap(control);
        await tester.pumpAndSettle();
        expect(AmbientMotion.enabled.value, isFalse);
        expect(tester.widget<SwitchListTile>(control).value, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('ambient_motion.enabled'), isFalse);
        await tester.tap(control);
        await tester.pumpAndSettle();
        expect(AmbientMotion.enabled.value, isTrue);
        expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
      });

      testWidgets('an on switch shows its thumb against the track ($mode)',
          (tester) async {
        tester.view.physicalSize = const Size(1080, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(_FakeAuth(), theme: theme));
        await tester.pumpAndSettle();
        expect(find.byType(Switch), findsWidgets);
        final context = tester.element(find.byType(Switch).first);
        final t = Theme.of(context);
        final cs = t.colorScheme;
        const on = {WidgetState.selected};
        for (final s in tester.widgetList<Switch>(find.byType(Switch))) {
          // Effective colours: widget, then theme, then the M3 defaults.
          final thumb = s.thumbColor?.resolve(on) ??
              t.switchTheme.thumbColor?.resolve(on) ??
              cs.onPrimary;
          final track = s.trackColor?.resolve(on) ??
              t.switchTheme.trackColor?.resolve(on) ??
              cs.primary;
          expect(AppContrast.ratio(thumb, track), greaterThanOrEqualTo(3.0),
              reason: 'switch thumb vs track ($mode)');
        }
      });
    }
    // Ticket 05: inset-grouped Settings in AR/EN x light/dark.
    for (final (mode, language) in [
      ('light', 'en'),
      ('light', 'ar'),
      ('dark', 'en'),
      ('dark', 'ar'),
    ]) {
      testWidgets(
          'rows sit in grouped cards and read AA, pressed too '
          '($mode, $language)', (tester) async {
        AppLocale.languageCode.value = language;
        final arabic = language == 'ar';
        final theme = mode == 'light'
            ? AppTheme.lightFor(arabic: arabic)
            : AppTheme.darkFor(arabic: arabic);
        final c = theme.extension<SiratiColors>()!;
        tester.view.physicalSize = const Size(1080, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(
          _FakeAuth()
            ..user =
                const AuthUser(id: 1, name: 'سارة Sara', email: 'sara@x.io'),
          theme: theme,
          language: language,
        ));
        await tester.pumpAndSettle();

        final scaffoldFinder = find.byType(Scaffold).first;
        final scaffold = tester.widget<Scaffold>(scaffoldFinder);
        expect(
          scaffold.backgroundColor ??
              Theme.of(tester.element(scaffoldFinder)).scaffoldBackgroundColor,
          c.groupedBackground,
        );
        final tiles = find.byType(AppListTile);
        expect(tiles, findsWidgets);
        // Every row lives in a section card, none floats on the page.
        expect(
          find.descendant(of: find.byType(AppListSection), matching: tiles),
          findsNWidgets(tiles.evaluate().length),
        );
        expect(
          find.descendant(
            of: find.byType(AppListSection),
            matching: find.byType(SwitchListTile),
          ),
          findsNWidgets(2),
        );

        final pressed = c.pressed(c.groupedCard);
        final rtl = language == 'ar';
        for (final tile in tester.widgetList<AppListTile>(tiles)) {
          final row = find.byWidget(tile);
          // Text of a tappable row stays AA while the row is pressed.
          if (tile.onTap != null) {
            for (final e in find
                .descendant(of: row, matching: find.byType(Text))
                .evaluate()) {
              final text = e.widget as Text;
              final ink = DefaultTextStyle.of(e).style.merge(text.style).color!;
              expect(AppContrast.ratio(ink, pressed), greaterThanOrEqualTo(4.5),
                  reason: '"${text.data}" pressed ($mode, $language)');
            }
          }
          final chevron =
              find.descendant(of: row, matching: find.byType(DirectionalIcon));
          if (chevron.evaluate().isEmpty) continue;
          final title = tester.getRect(
              find.descendant(of: row, matching: find.text(tile.title)));
          final arrow = tester.getRect(chevron);
          // Chevron at the end side: left in Arabic, right in English.
          expect(rtl ? arrow.right <= title.left : arrow.left >= title.right,
              isTrue,
              reason: '${tile.title} chevron ($mode, $language)');
        }
        expectAllTextAa('settings $mode $language');
        expectAllIconsAa('settings $mode $language');

        // The sign-out confirmation keeps AA on the iOS 26 sheet dialog.
        final l10n = await AppLocalizations.delegate.load(Locale(language));
        await tester.tap(find.text(l10n.logOut));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expectAllTextAa('sign-out dialog $mode $language');
        final confirm = tester.widget<FilledButton>(find.ancestor(
          of: find.descendant(
            of: find.byType(Dialog),
            matching: find.text(l10n.logOut),
          ),
          matching: find.byType(FilledButton),
        ));
        final bg = confirm.style!.backgroundColor!.resolve({})!;
        final ink = confirm.style!.foregroundColor!.resolve({})!;
        expect(AppContrast.ratio(ink, bg), greaterThanOrEqualTo(4.5));
        await tester.tap(find.text(l10n.cancel));
        await tester.pumpAndSettle();
        AppLocale.languageCode.value = 'en';
      });
    }

    testWidgets(
        'theme segmented pill switches AppThemeController across all modes',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      AppThemeController.themeMode.value = ThemeMode.system;
      addTearDown(() => AppThemeController.themeMode.value = ThemeMode.system);
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(_FakeAuth()));
      await tester.pumpAndSettle();

      final pill = find.byKey(SettingsScreen.themePillKey);
      expect(pill, findsOneWidget);

      await tester.tap(find.descendant(of: pill, matching: find.text('Light')));
      await tester.pumpAndSettle();
      expect(AppThemeController.themeMode.value, ThemeMode.light);

      await tester.tap(find.descendant(of: pill, matching: find.text('Dark')));
      await tester.pumpAndSettle();
      expect(AppThemeController.themeMode.value, ThemeMode.dark);

      await tester
          .tap(find.descendant(of: pill, matching: find.text('System')));
      await tester.pumpAndSettle();
      expect(AppThemeController.themeMode.value, ThemeMode.system);
    });

    testWidgets(
        'decorative motion live preview responds immediately when toggled',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      AmbientMotion.enabled.value = false;
      LivelyIcon.debugResetTurns();
      addTearDown(() {
        AmbientMotion.enabled.value = false;
        LivelyIcon.debugResetTurns();
      });
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(_FakeAuth()));
      await tester.pumpAndSettle();

      final previewFinder = find.byKey(SettingsScreen.decorativeMotionPreviewKey);
      expect(previewFinder, findsOneWidget);
      expect(tester.widget<LivelyIcon>(previewFinder).life, IconLife.none);
      expect(tester.state<LivelyIconState>(previewFinder).isMoving, isFalse);

      final toggle = find.byKey(SettingsScreen.decorativeMotionKey);
      await tester.tap(toggle);
      await tester.pump();
      expect(AmbientMotion.enabled.value, isTrue);
      expect(tester.widget<LivelyIcon>(previewFinder).life, IconLife.twinkle);
      expect(tester.state<LivelyIconState>(previewFinder).isMoving, isTrue);

      await tester.tap(toggle);
      await tester.pump();
      expect(AmbientMotion.enabled.value, isFalse);
      expect(tester.widget<LivelyIcon>(previewFinder).life, IconLife.none);
      expect(tester.state<LivelyIconState>(previewFinder).isMoving, isFalse);
      await tester.pumpAndSettle();
    });

    testWidgets(
        'shows GlassSurface upgrade highlight for free users and LivelyIcon Pro badge for Pro users',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Free user: frosted GlassSurface highlight around subscription tile, no Pro badge.
      await tester.pumpWidget(app(_FakeAuth()));
      await tester.pumpAndSettle();
      expect(find.byKey(SettingsScreen.upgradeGlassKey), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(SettingsScreen.upgradeGlassKey),
          matching: find.byKey(SettingsScreen.subscriptionKey),
        ),
        findsOneWidget,
      );
      expect(find.byType(GlassSurface), findsWidgets);
      expect(find.byKey(ProfileSummaryCard.proBadgeKey), findsNothing);

      // Pro user: crisp LivelyIcon Pro badge in ProfileSummaryCard, no free upgrade glass.
      await tester.pumpWidget(const SizedBox());
      SessionCache.instance.clear();
      final proAuth = _FakeAuth()
        ..user = const AuthUser(
          id: 2,
          name: 'Sara Pro',
          email: 'pro@x.io',
          subscription: {
            'is_subscribed': true,
            'plan_id': 'com.sirati.pro.annual',
          },
        );
      await tester.pumpWidget(app(proAuth));
      await tester.pumpAndSettle();
      expect(find.byKey(SettingsScreen.upgradeGlassKey), findsNothing);
      final proBadge = find.byKey(ProfileSummaryCard.proBadgeKey);
      expect(proBadge, findsOneWidget);
      expect(
        find.descendant(of: proBadge, matching: find.byType(PremiumGoldRosette)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: proBadge, matching: find.text('Premium')),
        findsOneWidget,
      );
      expect(find.byType(MotionReveal), findsNWidgets(6));
    });

    testWidgets('reduced motion snaps cleanly with zero active tickers',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      AppThemeController.themeMode.value = ThemeMode.system;
      AmbientMotion.enabled.value = true;
      addTearDown(() {
        AppThemeController.themeMode.value = ThemeMode.system;
        AmbientMotion.enabled.value = false;
      });
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authApiServiceProvider.overrideWithValue(_FakeAuth()),
            notificationPrefsGatewayProvider.overrideWithValue(_FakeGateway()),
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
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.tap(find.descendant(
        of: find.byKey(SettingsScreen.themePillKey),
        matching: find.text('Dark'),
      ));
      await tester.pump();
      expect(AppThemeController.themeMode.value, ThemeMode.dark);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    for (final (mode, language) in [
      ('light', 'en'),
      ('light', 'ar'),
      ('dark', 'en'),
      ('dark', 'ar'),
    ]) {
      testWidgets(
          'zero overflow and strict WCAG AA at 320px + 2.0x text scale ($mode, $language)',
          (tester) async {
        AppLocale.languageCode.value = language;
        addTearDown(() => AppLocale.languageCode.value = 'en');
        final arabic = language == 'ar';
        final theme = mode == 'light'
            ? AppTheme.lightFor(arabic: arabic)
            : AppTheme.darkFor(arabic: arabic);
        tester.view.physicalSize = const Size(320, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final overflowErrors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          overflowErrors.add(details);
          prevOnError?.call(details);
        };
        addTearDown(() => FlutterError.onError = prevOnError);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authApiServiceProvider.overrideWithValue(
                _FakeAuth()
                  ..user = const AuthUser(
                    id: 1,
                    name: 'سارة المحمد Sara',
                    email: 'sara.mohammed@example.com',
                    subscription: {
                      'is_subscribed': true,
                      'plan_id': 'com.sirati.pro.annual',
                    },
                  ),
              ),
              notificationPrefsGatewayProvider
                  .overrideWithValue(_FakeGateway()),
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
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(overflowErrors, isEmpty,
            reason: 'layout errors at 320px 2.0x ($mode, $language)');
        expectAllTextAa('320px 2.0x $mode $language');
        expectAllIconsAa('320px 2.0x $mode $language');
      });
    }
  });
}
