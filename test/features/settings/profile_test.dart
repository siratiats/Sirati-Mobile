import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/settings/application/settings_controllers.dart';
import 'package:sirati/features/settings/domain/profile_update.dart';
import 'package:sirati/features/settings/presentation/profile_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/city.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cities_provider.dart';
import 'package:sirati/shared/services/job_titles_provider.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

class _Call {
  _Call(this.name, this.jobTitleId, this.jobTitleOther, this.clear,
      this.location, this.cityCode, this.clearCity);
  final String name;
  final int? jobTitleId;
  final String? jobTitleOther;
  final bool clear;
  final String? location;
  final String? cityCode;
  final bool clearCity;

  /// Whether the request body mentions the job title at all — mirrors
  /// AuthApiService.updateProfile's body construction.
  bool get touchesJobTitle =>
      clear || jobTitleId != null || jobTitleOther != null;
}

class _FakeAuth extends AuthApiService {
  _FakeAuth({required this.user});

  AuthUser user;
  Completer<void>? meGate;
  Completer<void>? saveGate;
  final calls = <_Call>[];

  @override
  Future<AuthUser?> me() async {
    await meGate?.future;
    return user;
  }

  @override
  Future<AuthUser> updateProfile({
    required String name,
    int? jobTitleId,
    String? jobTitleOther,
    bool clearJobTitle = false,
    String? location,
    String? cityCode,
    bool clearCity = false,
  }) async {
    calls.add(_Call(name, jobTitleId, jobTitleOther, clearJobTitle, location,
        cityCode, clearCity));
    await saveGate?.future;
    return user;
  }
}

JobTitle _title(int id, String slug) => JobTitle.fromJson(
    {'id': id, 'slug': slug, 'name_en': slug, 'name_ar': slug});

const _user = AuthUser(
  id: 1,
  name: 'Sara',
  email: 'sara@x.io',
  jobTitleId: 5,
);

void main() {
  group('ProfileRules', () {
    test('name and other title: required, trimmed, bounded', () {
      for (final (rule, max) in <(ProfileFieldError? Function(String?), int)>[
        (ProfileRules.name, 255),
        ((v) => ProfileRules.jobTitleOther(v, isOther: true), 120),
      ]) {
        for (final blank in [null, '', '   ']) {
          expect(rule(blank), ProfileFieldError.required);
        }
        expect(rule('  ${'a' * max}  '), isNull);
        expect(rule('a' * (max + 1)), ProfileFieldError.tooLong);
      }
      expect(ProfileRules.jobTitleOther('', isOther: false), isNull);
    });

    test('location: optional, trimmed, bounded', () {
      for (final blank in [null, '', '   ']) {
        expect(ProfileRules.location(blank), isNull);
      }
      const max = ProfileRules.locationMax;
      expect(ProfileRules.location('  ${'a' * max}  '), isNull);
      expect(ProfileRules.location('a' * (max + 1)), ProfileFieldError.tooLong);
      expect(ProfileRules.location('', isOther: true), ProfileFieldError.required);
      expect(ProfileRules.location('Dubai, UAE', isOther: true), isNull);
    });
  });

  group('ProfileSaveController', () {
    late _FakeAuth auth;
    late ProviderContainer container;
    setUp(() {
      auth = _FakeAuth(user: _user);
      container = ProviderContainer(
        overrides: [authApiServiceProvider.overrideWithValue(auth)],
      );
      container.listen(profileSaveProvider, (_, __) {});
    });
    tearDown(() => container.dispose());

    Future<ProfileSaveOutcome> save(JobTitleChange change) => container
        .read(profileSaveProvider.notifier)
        .save(ProfileUpdate(name: '  Sara  ', jobTitle: change));

    test('each job-title change maps to exactly its request shape', () async {
      await save(const JobTitleUnchanged());
      await save(const JobTitleCleared());
      await save(const JobTitleSelected(3));
      await save(const JobTitleSelected(9, otherText: ' Chef '));

      expect(auth.calls.map((c) => c.name).toSet(), {'Sara'});
      expect(auth.calls[0].touchesJobTitle, isFalse,
          reason: 'unchanged must not mention the job title');
      expect(auth.calls[1].clear, isTrue);
      expect(auth.calls[2].jobTitleId, 3);
      expect(auth.calls[2].jobTitleOther, isNull);
      expect(auth.calls[3].jobTitleId, 9);
      expect(auth.calls[3].jobTitleOther, 'Chef');
    });

    test('location reaches the request for every job-title change', () async {
      const changes = <JobTitleChange>[
        JobTitleUnchanged(),
        JobTitleCleared(),
        JobTitleSelected(3),
        JobTitleSelected(9, otherText: 'Chef'),
      ];
      for (final location in [null, '', '  Jeddah  ', 'الخبر، السعودية']) {
        auth.calls.clear();
        for (final change in changes) {
          await container.read(profileSaveProvider.notifier).save(
              ProfileUpdate(name: 'Sara', jobTitle: change, location: location));
        }
        expect(auth.calls.map((c) => c.location).toSet(), {location?.trim()},
            reason: 'location "$location" must pass through unchanged');
      }
    });

    test('a second save while one is running is ignored', () async {
      auth.saveGate = Completer<void>();
      final first = save(const JobTitleUnchanged());
      expect(await save(const JobTitleUnchanged()), isA<ProfileSaveIgnored>());
      auth.saveGate!.complete();
      expect(await first, isA<ProfileSaved>());
      expect(auth.calls, hasLength(1));
      expect(container.read(profileSaveProvider), isFalse);
    });
  });

  group('ProfileScreen', () {
    setUp(() {
      AppLocale.languageCode.value = 'en';
      SessionCache.instance.clear();
    });

    Future<void> pump(
      WidgetTester tester,
      _FakeAuth auth, {
      required Future<List<JobTitle>> Function() titles,
      String language = 'en',
      bool dark = false,
    }) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authApiServiceProvider.overrideWithValue(auth),
          jobTitlesProvider.overrideWith((ref) => titles()),
        ],
        child: MaterialApp(
          theme: dark ? AppTheme.darkFor(arabic: language == 'ar')
              : AppTheme.lightFor(arabic: language == 'ar'),
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const ProfileScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    for (final (label, titles) in <(String, Future<List<JobTitle>> Function())>[
      ('catalogue failed to load', () async => throw StateError('offline')),
      ('title was retired', () async => [_title(1, 'dev'), _title(2, 'other')]),
      ('title is listed', () async => [_title(5, 'pm'), _title(2, 'other')]),
    ]) {
      testWidgets('saving a name change keeps the job title ($label)',
          (tester) async {
        final auth = _FakeAuth(user: _user);
        await pump(tester, auth, titles: titles);

        await tester.enterText(find.byType(TextField).first, 'Sara Ahmed');
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();

        expect(auth.calls, hasLength(1));
        expect(auth.calls.single.name, 'Sara Ahmed');
        expect(auth.calls.single.touchesJobTitle, isFalse,
            reason: 'the saved job title must survive ($label)');
      });
    }

    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        testWidgets('title catalogue retry is actionable ($language, dark=$dark)', (tester) async {
          AppLocale.languageCode.value = language;
          var requests = 0;
          await pump(tester, _FakeAuth(user: _user), language: language, dark: dark,
              titles: () async {
                requests++;
                if (requests == 1) throw StateError('offline');
                return [_title(5, 'Platform engineer')];
              });
          final retry = find.widgetWithText(TextButton,
              language == 'en' ? 'Retry' : 'إعادة المحاولة');
          expect(retry, findsOneWidget);
          final size = tester.getSize(retry);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(requests, 2);
          expect(retry, findsNothing);
          expect(tester.takeException(), isNull);
        });
      }
    }

    String fieldText(WidgetTester tester, String id) => tester
        .widget<TextField>(find.descendant(
          of: find.byKey(ValueKey('profile-$id')),
          matching: find.byType(TextField),
        ))
        .controller!
        .text;

    // Rows appear and disappear above the contact fields (the "Other" title
    // row shows once the catalogue loads; phone only when set). Whatever the
    // order of arrival, each field must show its own value.
    for (final cached in [false, true]) {
      for (final other in [false, true]) {
        for (final phone in [null, '+966 55 123 4567']) {
          for (final location in [null, 'Dammam', 'الدمام']) {
            testWidgets(
                'contact fields keep their own values '
                '(cached=$cached, other=$other, phone=$phone, '
                'location=$location)', (tester) async {
              final user = AuthUser(
                id: 1,
                name: 'Salem',
                email: 'salem@x.io',
                phone: phone,
                location: location,
                jobTitleId: other ? 2 : 5,
                jobTitleOther: other ? 'E-Commerce specialist' : null,
              );
              if (cached) SessionCache.instance.setUser(user);
              final catalogue = Completer<List<JobTitle>>();
              final auth = _FakeAuth(user: user);
              tester.view.physicalSize = const Size(1080, 3000);
              tester.view.devicePixelRatio = 1;
              addTearDown(tester.view.reset);
              await tester.pumpWidget(ProviderScope(
                overrides: [
                  authApiServiceProvider.overrideWithValue(auth),
                  jobTitlesProvider.overrideWith((ref) => catalogue.future),
                ],
                child: MaterialApp(
                  theme: AppTheme.lightFor(arabic: false),
                  locale: const Locale('en'),
                  supportedLocales: AppLocalizations.supportedLocales,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  home: const ProfileScreen(),
                ),
              ));
              await tester.pump();
              catalogue.complete([_title(5, 'pm'), _title(2, 'other')]);
              await tester.pumpAndSettle();

              expect(fieldText(tester, 'email'), 'salem@x.io');
              if (phone == null) {
                expect(find.byKey(const ValueKey('profile-phone')),
                    findsNothing);
              } else {
                expect(fieldText(tester, 'phone'), phone);
              }
              final cityFinder = find.byKey(const ValueKey('profile-location'));
              expect(cityFinder, findsOneWidget);
              if (location == null) {
                expect(
                  find.descendant(
                      of: cityFinder, matching: find.textContaining('Dammam')),
                  findsNothing,
                );
              } else {
                expect(
                  find.descendant(
                      of: cityFinder, matching: find.textContaining('Dammam')),
                  findsOneWidget,
                );
              }
            });
          }
        }
      }
    }

    for (final pickedCity in [null, 'Riyadh', 'clear']) {
      testWidgets('location is sent only when edited (action=$pickedCity)',
          (tester) async {
        final auth = _FakeAuth(
          user: const AuthUser(
              id: 1, name: 'Sara', email: 'sara@x.io', location: 'Dammam'),
        );
        await pump(tester, auth, titles: () async => [_title(5, 'pm')]);

        if (pickedCity == 'Riyadh') {
          await tester.tap(find.byKey(const ValueKey('profile-location')));
          await tester.pumpAndSettle();
          await tester.tap(
            find
                .ancestor(
                  of: find.textContaining('Riyadh'),
                  matching: find.byType(ListTile),
                )
                .first,
          );
          await tester.pumpAndSettle();
        } else if (pickedCity == 'clear') {
          await tester.tap(find.byKey(const ValueKey('profile-location')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Clear'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        if (pickedCity == null) {
          expect(auth.calls.single.location, isNull);
          expect(auth.calls.single.cityCode, isNull);
          expect(auth.calls.single.clearCity, isFalse);
        } else if (pickedCity == 'Riyadh') {
          expect(auth.calls.single.cityCode, 'riyadh');
          expect(auth.calls.single.location, 'الرياض');
          expect(auth.calls.single.clearCity, isFalse);
        } else {
          expect(auth.calls.single.clearCity, isTrue);
          expect(auth.calls.single.location, '');
        }
      });
    }

    testWidgets(
        'unknown server city_code never downgrades to Other even before catalogue arrives',
        (tester) async {
      const user = AuthUser(
        id: 1,
        name: 'Amina',
        email: 'amina@x.io',
        cityCode: 'future_governorate',
        location: 'محافظة جديدة',
      );
      final auth = _FakeAuth(user: user);
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          authApiServiceProvider.overrideWithValue(auth),
          jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
          citiesProvider.overrideWith((ref) async => [City.bundledSaudiCities.first]),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: true),
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const ProfileScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      // Must NOT show the free-text "Other" field and must keep showing the stored label.
      expect(find.byKey(const ValueKey('profile-location-other')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('profile-location')),
          matching: find.text('محافظة جديدة'),
        ),
        findsOneWidget,
      );

      // Saving a name change leaves city_code untouched.
      await tester.enterText(find.byType(TextField).first, 'أمينة');
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pumpAndSettle();
      expect(auth.calls.single.cityCode, isNull);
      expect(auth.calls.single.location, isNull);
      expect(auth.calls.single.clearCity, isFalse);
    });

    testWidgets(
        'selecting Other without manual text fails validation before calling server',
        (tester) async {
      final auth = _FakeAuth(user: _user);
      await pump(tester, auth, titles: () async => [_title(5, 'pm')]);

      await tester.tap(find.byKey(const ValueKey('profile-location')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'outside');
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .ancestor(
              of: find.textContaining('Other / Outside Saudi Arabia'),
              matching: find.byType(ListTile),
            )
            .first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(auth.calls, isEmpty);
      expect(find.byKey(const ValueKey('profile-location-other')), findsOneWidget);
    });

    testWidgets('a late profile response does not overwrite typed edits',
        (tester) async {
      SessionCache.instance.setUser(_user);
      final auth = _FakeAuth(user: _user)..meGate = Completer<void>();
      await pump(tester, auth, titles: () async => [_title(5, 'pm')]);

      await tester.enterText(find.byType(TextField).first, 'Typed Name');
      auth.user = const AuthUser(id: 1, name: 'Server Name', email: 'a@b.c');
      auth.meGate!.complete();
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.controller!.text, 'Typed Name');
    });

    testWidgets(
        'completion ring updates live as profile fields are filled and uses Latin digits',
        (tester) async {
      const emptyUser = AuthUser(
        id: 1,
        name: '',
        email: 'sara@x.io',
      );
      final auth = _FakeAuth(user: emptyUser);
      await pump(
        tester,
        auth,
        language: 'ar',
        titles: () async => [_title(5, 'pm'), _title(2, 'other')],
      );

      final ring = find.byKey(ProfileScreen.completionRingKey);
      expect(ring, findsOneWidget);
      expect(
        find.descendant(of: ring, matching: find.byType(PressScale)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: ring, matching: find.byType(GlassSurface)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: ring, matching: find.text('0%')),
        findsOneWidget,
      );

      // 1/5: Name -> 20%
      await tester.enterText(find.byType(TextField).first, 'سارة');
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: ring, matching: find.text('20%')),
        findsOneWidget,
      );

      // 2/5: Location -> 40%
      await tester.tap(find.byKey(const ValueKey('profile-location')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'الرياض').first);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: ring, matching: find.text('40%')),
        findsOneWidget,
      );

      // 3/5: Job title -> 60%
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ProfileScreen)),
      );
      await tester.tap(find.text(l10n.sharedJobTitleSelectHint));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'pm').last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: ring, matching: find.text('60%')),
        findsOneWidget,
      );

      // 5/5: Phone + Avatar via SessionCache -> 100%
      SessionCache.instance.setUser(
        const AuthUser(
          id: 1,
          name: 'سارة',
          email: 'sara@x.io',
          phone: '+966501234567',
          location: 'الرياض',
          jobTitleId: 5,
          avatarUrl: 'https://x.test/avatar.png',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: ring, matching: find.text('100%')),
        findsOneWidget,
      );

      // Clearing location drops back to 80%.
      await tester.tap(find.byKey(const ValueKey('profile-location')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.sharedClear));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: ring, matching: find.text('80%')),
        findsOneWidget,
      );
    });

    testWidgets('completion ring snaps immediately under reduced motion',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final auth = _FakeAuth(
        user: const AuthUser(id: 1, name: '', email: 'sara@x.io'),
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authApiServiceProvider.overrideWithValue(auth),
          jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, body) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: body!,
          ),
          home: const ProfileScreen(),
        ),
      ));
      await tester.pumpAndSettle();

      final ring = find.byKey(ProfileScreen.completionRingKey);
      final tween = tester.widget<TweenAnimationBuilder<double>>(
        find.descendant(
          of: ring,
          matching: find.byType(TweenAnimationBuilder<double>),
        ),
      );
      expect(tween.duration, Duration.zero);

      await tester.enterText(find.byType(TextField).first, 'Sara');
      await tester.pump();
      expect(
        find.descendant(of: ring, matching: find.text('20%')),
        findsOneWidget,
      );
    });

    for (final (lang, arabic) in [('en', false), ('ar', true)]) {
      for (final (mode, theme) in [
        ('light', AppTheme.lightFor(arabic: arabic)),
        ('dark', AppTheme.darkFor(arabic: arabic)),
      ]) {
        testWidgets(
            '320px + 2.0x text scale has zero overflow and AA contrast ($lang $mode)',
            (tester) async {
          AppLocale.languageCode.value = lang;
          tester.view.physicalSize = const Size(320, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          final auth = _FakeAuth(
            user: const AuthUser(
              id: 1,
              name: 'Sara Al-Qahtani',
              email: 'sara@x.io',
              phone: '+966 55 123 4567',
              location: 'Riyadh',
              jobTitleId: 5,
            ),
          );
          await tester.pumpWidget(ProviderScope(
            overrides: [
              authApiServiceProvider.overrideWithValue(auth),
              jobTitlesProvider.overrideWith((ref) async => [_title(5, 'pm')]),
            ],
            child: MaterialApp(
              theme: theme,
              locale: Locale(lang),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, body) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2.0)),
                child: body!,
              ),
              home: const ProfileScreen(),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expectAllTextAa('profile 320px 2x $lang $mode');
          expectAllIconsAa('profile 320px 2x $lang $mode');
        });
      }
    }
  });
}
