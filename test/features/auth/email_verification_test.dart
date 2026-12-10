import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/latin_digits.dart';
import 'package:sirati/features/auth/presentation/email_verification_screen.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/local_session_cleanup.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

import '../../support/contrast_probe.dart';

class _FakeAuth extends AuthApiService {
  final codes = <String>[];
  Completer<void>? gate;
  Completer<void>? resendGate;
  Object? verifyError = const ApiException('wrong code');
  Object? logoutError;
  int logouts = 0;
  int resends = 0;

  @override
  Future<AuthUser> verifyEmail({required String code}) async {
    codes.add(code);
    await gate?.future;
    if (verifyError != null) throw verifyError!;
    return const AuthUser(
      id: 1,
      name: 'S',
      email: 'sara@x.io',
      emailVerified: true,
    );
  }

  @override
  Future<void> resendVerification() async {
    resends++;
    await resendGate?.future;
  }

  @override
  Future<void> logout() async {
    logouts++;
    if (logoutError != null) throw logoutError!;
  }
}

Widget _app(
  _FakeAuth auth, {
  String lang = 'en',
  ThemeData? theme,
  bool disableAnimations = false,
  double textScale = 1.0,
}) {
  AppLocale.languageCode.value = lang;
  return ProviderScope(
    overrides: [authApiServiceProvider.overrideWithValue(auth)],
    child: MaterialApp(
      theme: theme ?? AppTheme.lightFor(arabic: lang == 'ar'),
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, body) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: body!,
      ),
      home: const EmailVerificationScreen(email: 'sara@x.io'),
    ),
  );
}

Finder _codeField() => find.byWidgetPredicate((w) =>
    w is TextField &&
    (w.inputFormatters ?? const []).any((f) => f is LatinDigitsInputFormatter));

void main() {
  testWidgets('an Arabic-keyboard code auto-submits once, as ASCII',
      (tester) async {
    final auth = _FakeAuth();
    await tester.pumpWidget(_app(auth, lang: 'ar'));
    await tester.pump();
    await tester.enterText(_codeField(), '٤٨٢٩١٥٧');
    await tester.pumpAndSettle();
    expect(auth.codes, ['482915']);
  });

  testWidgets('auto-submit, Done and the button send one request in flight',
      (tester) async {
    final auth = _FakeAuth()..gate = Completer<void>();
    await tester.pumpWidget(_app(auth));
    await tester.pump();
    await tester.enterText(_codeField(), '123456');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.byType(SubmitButton));
    await tester.pump();
    expect(auth.codes, ['123456']);
    auth.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('system Back signs out and returns to Login', (tester) async {
    final auth = _FakeAuth();
    await tester.pumpWidget(_app(auth));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(auth.logouts, 1);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('a failed sign-out keeps the user here and says so',
      (tester) async {
    final auth = _FakeAuth()..logoutError = StateError('keystore');
    await tester.pumpWidget(_app(auth));
    await tester.pump();
    await tester.tap(find.byTooltip('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(EmailVerificationScreen), findsOneWidget);
    expect(find.textContaining("Couldn't sign out"), findsOneWidget);

    // Retrying is possible after a failure.
    auth.logoutError = null;
    await tester.tap(find.byTooltip('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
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
          '$step failure after token removal leaves verification in $language',
          (tester) async {
        final auth = _FakeAuth()
          ..logoutError = LocalSessionCleanupException([
            (
              step: step,
              error: StateError('cleanup'),
              stackTrace: StackTrace.current,
            ),
          ]);
        await tester.pumpWidget(_app(auth, lang: language));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(auth.logouts, 1);
        expect(find.byType(EmailVerificationScreen), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(
          Navigator.of(tester.element(find.byType(LoginScreen))).canPop(),
          isFalse,
        );
        expect(
          find.text(language == 'en'
              ? 'Could not fully sign out on this device.'
              : 'تعذر إكمال تسجيل الخروج على هذا الجهاز.'),
          findsOneWidget,
        );
      });
    }
  }

  testWidgets(
      'a token failure keeps verification open even if other steps fail',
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
    await tester.pumpWidget(_app(auth));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(EmailVerificationScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.textContaining("Couldn't sign out"), findsOneWidget);
    auth.logoutError = null;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  for (final (mode, theme) in [
    ('light', AppTheme.lightFor(arabic: false)),
    ('dark', AppTheme.darkFor(arabic: false)),
  ]) {
    testWidgets('all text is AA in $mode', (tester) async {
      await tester.pumpWidget(_app(_FakeAuth(), theme: theme));
      await tester.pump();
      expectAllTextAa('verify email $mode');
    });
  }

  testWidgets(
      'OTP digit entry uses AnimatedScale pop and selectionClick haptic (skipped under reduced motion)',
      (tester) async {
    final haptics = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(_app(_FakeAuth()));
    await tester.pumpAndSettle();

    final boxesRow = find.byKey(EmailVerificationScreen.otpBoxesKey);
    expect(boxesRow, findsOneWidget);
    final scales = tester
        .widgetList<AnimatedScale>(
          find.descendant(of: boxesRow, matching: find.byType(AnimatedScale)),
        )
        .toList();
    expect(scales, hasLength(6));
    expect(scales.every((s) => s.curve == MotionCurves.pop), isTrue);

    await tester.enterText(_codeField(), '1');
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    await tester.enterText(_codeField(), '12');
    await tester.pump();
    expect(haptics, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
    ]);

    // Deleting a digit does not fire another entry click.
    await tester.enterText(_codeField(), '1');
    await tester.pump();
    expect(haptics, hasLength(2));

    // Reduced motion: no entry haptic and boxes snap at scale 1.0.
    haptics.clear();
    await tester.pumpWidget(_app(_FakeAuth(), disableAnimations: true));
    await tester.pump();
    final reducedScales = tester
        .widgetList<AnimatedScale>(
          find.descendant(of: boxesRow, matching: find.byType(AnimatedScale)),
        )
        .toList();
    expect(reducedScales.every((s) => s.duration == Duration.zero), isTrue);
    expect(reducedScales.every((s) => s.scale == 1.0), isTrue);

    await tester.enterText(_codeField(), '45');
    await tester.pump();
    expect(haptics, isEmpty);
  });

  testWidgets(
      '6-box OTP input renders digits LTR with autofill hint, focus ring, and AppFieldError validation',
      (tester) async {
    for (final lang in ['en', 'ar']) {
      await tester.pumpWidget(_app(_FakeAuth(), lang: lang));
      await tester.pumpAndSettle();

      final boxesRow = find.byKey(EmailVerificationScreen.otpBoxesKey);
      expect(boxesRow, findsOneWidget);

      // Always LTR even in Arabic RTL locale.
      final dir = tester.widget<Directionality>(
        find.ancestor(of: boxesRow, matching: find.byType(Directionality)).first,
      );
      expect(dir.textDirection, TextDirection.ltr);

      // Backing TextFormField carries oneTimeCode autofill hint.
      final textField = tester.widget<TextField>(_codeField());
      expect(textField.autofillHints, contains(AutofillHints.oneTimeCode));
      expect(textField.keyboardType, TextInputType.number);

      // 6 equal-width boxes of height 56.
      final widths = <double>[];
      for (var i = 0; i < 6; i++) {
        final size = tester.getSize(
          find.byKey(EmailVerificationScreen.otpBoxKey(i)),
        );
        expect(size.height, 56);
        widths.add(size.width);
      }
      for (final w in widths) {
        expect(w, closeTo(widths.first, 0.5));
      }

      // Arabic-Indic + mixed digits normalize into the visual boxes and move focus ring.
      await tester.enterText(_codeField(), '٤٨٢');
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(
          find.descendant(
            of: find.byKey(EmailVerificationScreen.otpBoxKey(i)),
            matching: find.text(['4', '8', '2'][i]),
          ),
          findsOneWidget,
        );
      }
      // Active empty box (index 3) shows the primaryInk focus ring + caret.
      final c = Theme.of(tester.element(boxesRow)).extension<SiratiColors>()!;
      final box3Decoration = tester
          .widget<AnimatedContainer>(
            find.descendant(
              of: find.byKey(EmailVerificationScreen.otpBoxKey(3)),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .decoration! as BoxDecoration;
      expect((box3Decoration.border! as Border).top.color, c.primaryInk);

      // Incomplete Form.validate() renders AppFieldError below the 6 boxes and error ring.
      final formState = tester.state<FormState>(find.byType(Form));
      expect(formState.validate(), isFalse);
      await tester.pumpAndSettle();

      final errorFinder = find.byType(AppFieldError);
      expect(errorFinder, findsOneWidget);
      expect(
        tester.getTopLeft(errorFinder).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(boxesRow).dy),
      );
      final box0Decoration = tester
          .widget<AnimatedContainer>(
            find.descendant(
              of: find.byKey(EmailVerificationScreen.otpBoxKey(0)),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .decoration! as BoxDecoration;
      expect((box0Decoration.border! as Border).top.color, c.error);

      // Completing 6 digits clears Form validation error.
      await tester.enterText(_codeField(), '482915');
      await tester.pumpAndSettle();
      expect(formState.validate(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(AppFieldError), findsNothing);

      // Unmount cleanly so cooldown timer stops before next locale iteration.
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
      'invalid OTP triggers horizontal shake and snaps cleanly under reduced motion',
      (tester) async {
    await tester.pumpWidget(_app(_FakeAuth()));
    await tester.pumpAndSettle();

    // Validation error shake (empty code).
    await tester.tap(find.byType(SubmitButton));
    await tester.pump();
    final shake1 = find.byKey(EmailVerificationScreen.errorShakeKey(1));
    expect(shake1, findsOneWidget);
    expect(
      tester.widget<TweenAnimationBuilder<double>>(shake1).duration,
      MotionDurations.shake,
    );
    await tester.pumpAndSettle();

    // Server error shake (invalid 6-digit code).
    await tester.enterText(_codeField(), '123456');
    await tester.pump();
    expect(
      find.byKey(EmailVerificationScreen.errorShakeKey(2)),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    // Reduced motion: no shake TweenAnimationBuilder mounted.
    await tester.pumpWidget(_app(_FakeAuth(), disableAnimations: true));
    await tester.pump();
    await tester.tap(find.byType(SubmitButton));
    await tester.pump();
    expect(
      find.byKey(EmailVerificationScreen.errorShakeKey(1)),
      findsNothing,
    );
  });

  testWidgets(
      'resend button uses MotionMorph across cooldown, ready, and sending states',
      (tester) async {
    final auth = _FakeAuth()..resendGate = Completer<void>();
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();

    MotionMorph morph() => tester.widget<MotionMorph>(
          find.byKey(EmailVerificationScreen.resendMorphKey),
        );

    expect(morph().morphKey, 'cooldown');

    // Cooldown expires -> morphs to ready.
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();
    expect(morph().morphKey, 'ready');

    // Tap resend -> morphs to sending, then back to cooldown on completion.
    final l10n = AppLocalizations.of(
      tester.element(find.byType(EmailVerificationScreen)),
    );
    await tester.tap(find.text(l10n.authResendCode));
    await tester.pump();
    expect(auth.resends, 1);
    expect(morph().morphKey, 'sending');

    auth.resendGate!.complete();
    await tester.pumpAndSettle();
    expect(morph().morphKey, 'cooldown');
  });

  for (final (lang, arabic) in [('en', false), ('ar', true)]) {
    for (final (mode, theme) in [
      ('light', AppTheme.lightFor(arabic: arabic)),
      ('dark', AppTheme.darkFor(arabic: arabic)),
    ]) {
      testWidgets(
          '320px + 2.0x text scale has zero overflow and AA contrast ($lang $mode)',
          (tester) async {
        tester.view.physicalSize = const Size(320, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _app(_FakeAuth(), lang: lang, theme: theme, textScale: 2.0),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expectAllTextAa('email verification 320px 2x $lang $mode');
        expectAllIconsAa('email verification 320px 2x $lang $mode');
      });
    }
  }
}
