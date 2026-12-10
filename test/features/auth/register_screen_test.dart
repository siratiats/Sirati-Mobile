import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/auth/data/apple_credential_source.dart';
import 'package:sirati/features/auth/data/google_id_token_source.dart';
import 'package:sirati/features/auth/domain/social_sign_in.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/features/auth/presentation/register_screen.dart';
import 'package:sirati/features/auth/presentation/social_sign_in_section.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/job_titles_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

import '../../support/contrast_probe.dart';

class _GatedAuth extends AuthApiService {
  int calls = 0;
  int socialCalls = 0;
  final gate = Completer<void>();

  @override
  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? location,
    String? cityCode,
    int? jobTitleId,
    String? jobTitleOther,
  }) async {
    calls++;
    await gate.future;
    throw StateError('stop here');
  }

  @override
  Future<AuthSession> socialSignIn({
    required String provider,
    required String idToken,
    String? nonce,
    String? authorizationCode,
    String? name,
  }) async {
    socialCalls++;
    await gate.future;
    throw StateError('stop here');
  }
}

class _GatedGoogleSource implements GoogleIdTokenSource {
  int calls = 0;
  final gate = Completer<String?>();

  @override
  Future<String?> idToken() {
    calls++;
    return gate.future;
  }
}

class _GatedAppleSource implements AppleCredentialSource {
  int calls = 0;
  final gate = Completer<AppleSignInResult?>();

  @override
  Future<AppleSignInResult?> signIn() {
    calls++;
    return gate.future;
  }
}

Widget _subject(
  ThemeData theme, {
  AuthApiService? auth,
  GoogleIdTokenSource? googleSource,
  AppleCredentialSource? appleSource,
  SocialSignInOptions? socialOptions,
  Locale locale = const Locale('en'),
}) =>
    ProviderScope(
      overrides: [
        jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
        if (auth != null) authApiServiceProvider.overrideWithValue(auth),
        if (googleSource != null)
          googleIdTokenSourceProvider.overrideWithValue(googleSource),
        if (appleSource != null)
          appleCredentialSourceProvider.overrideWithValue(appleSource),
        if (socialOptions != null)
          socialSignInOptionsProvider.overrideWithValue(socialOptions),
      ],
      child: MaterialApp(
        theme: theme,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const RegisterScreen(),
      ),
    );

void main() {
  setUp(() => AppLocale.languageCode.value = 'en');

  for (final (lang, arabic) in [('en', false), ('ar', true)]) {
    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: arabic)),
      ('dark', AppTheme.darkFor(arabic: arabic)),
    ]) {
      testWidgets(
          'register text is AA and social sign-in sits above full name in $lang $mode',
          (tester) async {
        AppLocale.languageCode.value = lang;
        tester.view.physicalSize = const Size(1080, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _subject(theme, locale: Locale(lang)),
        );
        await tester.pumpAndSettle();
        expectAllTextAa('register $lang $mode');

        final l10n = AppLocalizations.of(
          tester.element(find.byType(RegisterScreen)),
        );
        final socialRect = tester.getRect(find.byType(SocialSignInSection));
        final googleRect = tester.getRect(find.text(l10n.authSocialGoogle));
        final appleRect = tester.getRect(find.text(l10n.authSocialApple));
        final dividerRect = tester.getRect(find.text(l10n.authOrContinueWith));
        final fullNameRect = tester.getRect(find.text(l10n.authFullNameLabel));

        // Buttons sit above the divider, and the entire section sits above
        // the full-name field so users see one-tap registration immediately.
        expect(googleRect.bottom, lessThan(dividerRect.top),
            reason: '$lang $mode: Google button should be above divider');
        expect(appleRect.bottom, lessThan(dividerRect.top),
            reason: '$lang $mode: Apple button should be above divider');
        expect(dividerRect.bottom, lessThan(fullNameRect.top),
            reason: '$lang $mode: divider should be above full-name label');
        expect(socialRect.bottom, lessThanOrEqualTo(fullNameRect.top),
            reason: '$lang $mode: SocialSignInSection above full-name label');
      });
    }
  }

  for (final (lang, arabic) in [('en', false), ('ar', true)]) {
    testWidgets(
        'register screen renders promoted social buttons without overflow on compact phone ($lang)',
        (tester) async {
      AppLocale.languageCode.value = lang;
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _subject(AppTheme.lightFor(arabic: arabic), locale: Locale(lang)),
      );
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(RegisterScreen)),
      );
      expect(find.text(l10n.authSocialGoogle), findsOneWidget);
      expect(find.text(l10n.authSocialApple), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('keyboard Done and the button submit only once in flight',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = _GatedAuth();
    await tester.pumpWidget(
      _subject(AppTheme.lightFor(arabic: false), auth: auth),
    );
    await tester.pumpAndSettle();

    Finder field(String hint) => find.ancestor(
          of: find.text(hint),
          matching: find.byType(TextField),
        );
    const values = {
      'Enter your full name': 'Sara',
      'name@example.com': 'sara@x.io',
      '05XXXXXXXX': '0501234567',
      '••••••••': 'secret123',
    };
    for (final MapEntry(key: hint, :value) in values.entries) {
      await tester.enterText(field(hint), value);
    }
    await tester.tap(find.byKey(const ValueKey('register-city-picker')));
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
    final password = find.byType(TextField).last;
    await tester
        .tap(find.text('I agree to Terms & Conditions', findRichText: true));
    await tester.pump();

    // Button, then keyboard Done twice while the first request is open.
    await tester.tap(find.text('Create Account'));
    await tester.pump();
    await tester.showKeyboard(password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(auth.calls, 1);
    auth.gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('third-party sign-in follows the flag, Apple always with Google',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final screen in const [RegisterScreen(), LoginScreen()]) {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: screen,
        ),
      ));
      await tester.pumpAndSettle();
      final name = screen.runtimeType;
      // Both screens offer them, and only while the flag is on.
      final options = SocialSignInOptions.fromBuild();
      Matcher shown(bool on) => on ? findsOneWidget : findsNothing;
      expect(find.text('Or continue with'), shown(options.any),
          reason: '$name');
      expect(find.text('Google'), shown(options.google), reason: '$name');
      expect(find.text('Apple'), shown(options.apple), reason: '$name');
      expect(find.byIcon(Icons.apple), shown(options.apple), reason: '$name');
    }
  });

  testWidgets(
      'email registration in flight locks Google and Apple social sign-in',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = _GatedAuth();
    final google = _GatedGoogleSource();
    final apple = _GatedAppleSource();
    await tester.pumpWidget(
      _subject(
        AppTheme.lightFor(arabic: false),
        auth: auth,
        googleSource: google,
        appleSource: apple,
        socialOptions: const SocialSignInOptions(google: true, apple: true),
      ),
    );
    await tester.pumpAndSettle();

    Finder field(String hint) => find.ancestor(
          of: find.text(hint),
          matching: find.byType(TextField),
        );
    const values = {
      'Enter your full name': 'Sara',
      'name@example.com': 'sara@x.io',
      '05XXXXXXXX': '0501234567',
      '••••••••': 'secret123',
    };
    for (final MapEntry(key: hint, :value) in values.entries) {
      await tester.enterText(field(hint), value);
    }
    await tester.tap(find.byKey(const ValueKey('register-city-picker')));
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
    await tester
        .tap(find.text('I agree to Terms & Conditions', findRichText: true));
    await tester.pump();

    await tester.tap(find.text('Create Account'));
    await tester.pump();
    expect(auth.calls, 1);

    // Tapping Google or Apple while registration is in flight must be ignored.
    await tester.tap(find.text('Google'), warnIfMissed: false);
    await tester.tap(find.text('Apple'), warnIfMissed: false);
    await tester.pump();

    expect(google.calls, 0);
    expect(apple.calls, 0);
    expect(auth.socialCalls, 0);

    auth.gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'social sign-in in flight disables Create Account button and blocks Done',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = _GatedAuth();
    final google = _GatedGoogleSource();
    final apple = _GatedAppleSource();
    await tester.pumpWidget(
      _subject(
        AppTheme.lightFor(arabic: false),
        auth: auth,
        googleSource: google,
        appleSource: apple,
        socialOptions: const SocialSignInOptions(google: true, apple: true),
      ),
    );
    await tester.pumpAndSettle();

    Finder field(String hint) => find.ancestor(
          of: find.text(hint),
          matching: find.byType(TextField),
        );
    const values = {
      'Enter your full name': 'Sara',
      'name@example.com': 'sara@x.io',
      '05XXXXXXXX': '0501234567',
      '••••••••': 'secret123',
    };
    for (final MapEntry(key: hint, :value) in values.entries) {
      await tester.enterText(field(hint), value);
    }
    await tester.tap(find.byKey(const ValueKey('register-city-picker')));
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
    await tester
        .tap(find.text('I agree to Terms & Conditions', findRichText: true));
    await tester.pump();

    // Start Google sign-in; picker stays open via Completer.
    await tester.tap(find.text('Google'));
    await tester.pump();
    expect(google.calls, 1);

    // SubmitButton must be disabled while social sign-in is active.
    final submit = tester.widget<SubmitButton>(find.byType(SubmitButton));
    expect(submit.onPressed, isNull);
    expect(submit.isLoading, isFalse);

    // Neither tapping Create Account nor keyboard Done may start registration.
    await tester.tap(find.text('Create Account'), warnIfMissed: false);
    await tester.showKeyboard(find.byType(TextField).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(auth.calls, 0);

    // Cancel picker -> controls re-enable cleanly.
    google.gate.complete(null);
    await tester.pumpAndSettle();
    expect(tester.widget<SubmitButton>(find.byType(SubmitButton)).onPressed,
        isNotNull);
  });

  for (final (lang, arabic) in [('en', false), ('ar', true)]) {
    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: arabic)),
      ('dark', AppTheme.darkFor(arabic: arabic)),
    ]) {
      testWidgets(
          'register screen has zero overflow and AA contrast at 320px + 2.0x text scale ($lang $mode)',
          (tester) async {
        AppLocale.languageCode.value = lang;
        tester.view.physicalSize = const Size(320, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              jobTitlesProvider
                  .overrideWith((ref) async => const <JobTitle>[]),
              socialSignInOptionsProvider.overrideWithValue(
                const SocialSignInOptions(google: true, apple: true),
              ),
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
              home: const RegisterScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(RegisterScreen.progressRailKey), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectAllTextAa('register 320px 2x $lang $mode');
      });
    }
  }

  testWidgets('switching from Saudi city to Other clears stale city label',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final auth = _GatedAuth();
    await tester.pumpWidget(
      _subject(AppTheme.lightFor(arabic: false), auth: auth),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('register-city-picker')));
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

    await tester.tap(find.byKey(const ValueKey('register-city-picker')));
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

    final otherField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const ValueKey('register-city-other')),
        matching: find.byType(TextField),
      ),
    );
    expect(otherField.controller!.text, isEmpty);
  });
}
