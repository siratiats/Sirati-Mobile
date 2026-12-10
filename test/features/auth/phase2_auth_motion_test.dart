import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/auth/domain/social_sign_in.dart';
import 'package:sirati/features/auth/presentation/email_verification_screen.dart';
import 'package:sirati/features/auth/presentation/forgot_password_screen.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/features/auth/presentation/register_screen.dart';
import 'package:sirati/features/auth/presentation/social_sign_in_section.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/job_titles_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/password_strength_meter.dart';

import '../../support/contrast_probe.dart';

class _FakeForgotAuth extends AuthApiService {
  @override
  Future<void> forgotPassword({required String email}) async {}
}

Widget _app(
  Widget child, {
  Locale locale = const Locale('en'),
  bool disableAnimations = false,
  List<dynamic> overrides = const [],
}) {
  AppLocale.languageCode.value = locale.languageCode;
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.lightFor(arabic: locale.languageCode == 'ar'),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, body) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(disableAnimations: disableAnimations),
        child: body!,
      ),
      home: child,
    ),
  );
}

void main() {
  const secureStorage =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, null);
  });

  group('ForgotPasswordScreen bidirectional MotionStepSwitcher', () {
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final rtl = locale.languageCode == 'ar';
      testWidgets(
          'slides forward from reading-end and reverses on back ($locale)',
          (tester) async {
        tester.view.physicalSize = const Size(800, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(
            const ForgotPasswordScreen(),
            locale: locale,
            overrides: [
              authApiServiceProvider.overrideWithValue(_FakeForgotAuth()),
            ],
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'sara@x.io');
        final l10n = AppLocalizations.of(
          tester.element(find.byType(ForgotPasswordScreen)),
        );
        await tester.tap(find.text(l10n.authForgotSendCode));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));

        // Step body moved to code step (direction +1).
        final stepField = find.text(l10n.authVerificationCodeLabel);
        expect(stepField, findsOneWidget);
        final midDx = tester.getTopLeft(stepField).dx;
        await tester.pumpAndSettle();
        final settledDx = tester.getTopLeft(stepField).dx;
        if (rtl) {
          expect(midDx, lessThan(settledDx));
        } else {
          expect(midDx, greaterThan(settledDx));
        }

        // Go back to email step (direction -1).
        final backBtn = find.text(l10n.authForgotUseDifferentEmail);
        await tester.ensureVisible(backBtn);
        await tester.pumpAndSettle();
        await tester.tap(backBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        final sendBtn = find.text(l10n.authForgotSendCode);
        expect(sendBtn, findsOneWidget);
        final backMidDx = tester.getTopLeft(sendBtn).dx;
        await tester.pumpAndSettle();
        final backSettledDx = tester.getTopLeft(sendBtn).dx;
        if (rtl) {
          expect(backMidDx, greaterThan(backSettledDx));
        } else {
          expect(backMidDx, lessThan(backSettledDx));
        }
      });
    }

    testWidgets('snaps immediately under disableAnimations', (tester) async {
      await tester.pumpWidget(
        _app(
          const ForgotPasswordScreen(),
          disableAnimations: true,
          overrides: [
            authApiServiceProvider.overrideWithValue(_FakeForgotAuth()),
          ],
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'sara@x.io');
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ForgotPasswordScreen)),
      );
      await tester.tap(find.text(l10n.authForgotSendCode));
      await tester.pump();
      final intro = find.text(l10n.authForgotCodeIntro);
      expect(intro, findsOneWidget);
      final immediateDx = tester.getTopLeft(intro).dx;
      await tester.pumpAndSettle();
      expect(immediateDx, tester.getTopLeft(intro).dx);
    });
  });

  group('EmailVerificationScreen 6-box OTP input', () {
    testWidgets('updates 6 boxes and active focus ring as digits are typed',
        (tester) async {
      await tester.pumpWidget(
        _app(
          const EmailVerificationScreen(email: 'sara@x.io'),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      final boxesRow = find.byKey(EmailVerificationScreen.otpBoxesKey);
      expect(boxesRow, findsOneWidget);
      expect(
        find.descendant(of: boxesRow, matching: find.byType(AnimatedContainer)),
        findsNWidgets(6),
      );

      await tester.enterText(find.byType(TextFormField).first, '123');
      await tester.pump();

      for (var i = 0; i < 3; i++) {
        expect(
          find.descendant(
            of: find.byKey(EmailVerificationScreen.otpBoxKey(i)),
            matching: find.text('${i + 1}'),
          ),
          findsOneWidget,
        );
      }

      // 4th box (index 3) is active and carries the 2.0px primaryInk ring.
      final box3 = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(EmailVerificationScreen.otpBoxKey(3)),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final decoration = box3.decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(16));
      final border = decoration.border! as Border;
      expect(border.top.width, 2.0);
      expect(border.top.color, SiratiColors.light.primaryInk);
    });
  });

  group('SocialSignInSection Apple button HIG contrast', () {
    for (final (mode, theme, expectedBg, expectedFg) in [
      (
        'light',
        AppTheme.lightFor(arabic: false),
        const Color(0xFF000000),
        const Color(0xFFFFFFFF),
      ),
      (
        'dark',
        AppTheme.darkFor(arabic: false),
        const Color(0xFFFFFFFF),
        const Color(0xFF000000),
      ),
    ]) {
      testWidgets('Apple pill uses strict HIG black/white contrast in $mode',
          (tester) async {
        AppLocale.languageCode.value = 'en';
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              socialSignInOptionsProvider.overrideWithValue(
                const SocialSignInOptions(google: true, apple: true),
              ),
            ],
            child: MaterialApp(
              theme: theme,
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const Scaffold(body: SocialSignInSection()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final appleBtn = find.byKey(SocialSignInSection.appleButtonKey);
        expect(appleBtn, findsOneWidget);
        expect(tester.getSize(appleBtn).height, greaterThanOrEqualTo(52));

        final material = tester.widget<Material>(
          find
              .descendant(of: appleBtn, matching: find.byType(Material))
              .first,
        );
        expect(material.color, expectedBg);
        expect(material.shape, isA<StadiumBorder>());

        final icon = tester.widget<Icon>(
          find.descendant(of: appleBtn, matching: find.byIcon(Icons.apple)),
        );
        expect(icon.color, expectedFg);

        final label = tester.widget<Text>(
          find.descendant(of: appleBtn, matching: find.text('Apple')),
        );
        expect(label.style?.color, expectedFg);
        expect(
          AppContrast.ratio(expectedFg, expectedBg),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  });

  group('RegisterScreen MotionExpandSlot', () {
    testWidgets('expands Other job title field smoothly when Other is chosen',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(
          const RegisterScreen(),
          overrides: [
            jobTitlesProvider.overrideWith(
              (ref) async => const [
                JobTitle(
                  id: 1,
                  slug: 'engineer',
                  nameEn: 'Engineer',
                  nameAr: 'مهندس',
                  category: 'tech',
                  keywords: ['engineer'],
                  sortOrder: 1,
                ),
                JobTitle(
                  id: 99,
                  slug: 'other',
                  nameEn: 'Other',
                  nameAr: 'أخرى',
                  category: 'other',
                  keywords: ['other'],
                  sortOrder: 99,
                ),
              ],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('register-job-title-other')),
          findsNothing);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(RegisterScreen)),
      );
      await tester.tap(find.text(l10n.sharedJobTitleSelectHint));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أخرى').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('register-job-title-other')),
          findsOneWidget);
      expect(find.byType(MotionExpandSlot), findsNWidgets(3));
    });
  });

  group('RegisterScreen living progress rail', () {
    testWidgets('advances as required fields are filled and reaches 1.0',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(
          const RegisterScreen(),
          overrides: [
            jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
            socialSignInOptionsProvider.overrideWithValue(
              const SocialSignInOptions(google: true, apple: true),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      double railProgress() {
        final rail = find.byKey(RegisterScreen.progressRailKey);
        expect(rail, findsOneWidget);
        final box = tester.widget<FractionallySizedBox>(
          find.descendant(
            of: rail,
            matching: find.byType(FractionallySizedBox),
          ),
        );
        return box.widthFactor ?? -1;
      }

      Finder field(String hint) => find.ancestor(
            of: find.text(hint),
            matching: find.byType(TextField),
          );

      expect(railProgress(), closeTo(0.0, 0.001));

      // Invalid email does not advance progress.
      await tester.enterText(field('name@example.com'), 'not-an-email');
      await tester.pumpAndSettle();
      expect(railProgress(), closeTo(0.0, 0.001));

      final steps = <(String, String)>[
        ('Enter your full name', 'Sara Al-Qahtani'),
        ('name@example.com', 'sara@example.com'),
        ('05XXXXXXXX', '0501234567'),
      ];

      for (var i = 0; i < steps.length; i++) {
        final (hint, value) = steps[i];
        await tester.enterText(field(hint), value);
        await tester.pumpAndSettle();
        expect(
          railProgress(),
          closeTo((i + 1) / 6.0, 0.001),
          reason: 'step ${i + 1} ($hint)',
        );
      }

      // Picking a canonical city completes step 4/6.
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
      expect(railProgress(), closeTo(4 / 6.0, 0.001), reason: 'step 4 (city)');

      await tester.enterText(field('••••••••'), 'StrongP@ss1');
      await tester.pumpAndSettle();
      expect(railProgress(), closeTo(5 / 6.0, 0.001), reason: 'step 5 (password)');

      // Agreeing to terms brings progress to 1.0.
      await tester
          .tap(find.text('I agree to Terms & Conditions', findRichText: true));
      await tester.pumpAndSettle();
      expect(railProgress(), closeTo(1.0, 0.001));

      // Clearing a required field drops progress back below 1.0.
      await tester.enterText(field('05XXXXXXXX'), '');
      await tester.pumpAndSettle();
      expect(railProgress(), closeTo(5 / 6.0, 0.001));
    });
  });

  group('SocialSignInSection one-shot specular sweep', () {
    testWidgets('sweeps once and disposes cleanly mid-flight', (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(body: SocialSignInSection()),
          overrides: [
            socialSignInOptionsProvider.overrideWithValue(
              const SocialSignInOptions(google: true, apple: true),
            ),
          ],
        ),
      );
      expect(
        find.byKey(const ValueKey('social-specular-sweep')),
        findsNWidgets(2),
      );

      // Unmount during initial 600ms delay: zero pending timers/tickers.
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Mount again, advance into the active sweep, then unmount mid-sweep.
      await tester.pumpWidget(
        _app(
          const Scaffold(body: SocialSignInSection()),
          overrides: [
            socialSignInOptionsProvider.overrideWithValue(
              const SocialSignInOptions(google: true, apple: true),
            ),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Mount again and verify one-shot completion via pumpAndSettle.
      await tester.pumpWidget(
        _app(
          const Scaffold(body: SocialSignInSection()),
          overrides: [
            socialSignInOptionsProvider.overrideWithValue(
              const SocialSignInOptions(google: true, apple: true),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('skips specular sweep under reduced motion', (tester) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(body: SocialSignInSection()),
          disableAnimations: true,
          overrides: [
            socialSignInOptionsProvider.overrideWithValue(
              const SocialSignInOptions(google: true, apple: true),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('social-specular-sweep')),
        findsNothing,
      );
    });
  });

  group('Error banner gentle shake', () {
    testWidgets('shakes LoginScreen banner on validation failure and snaps under reduced motion',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(const LoginScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('login-banner-shake-1')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('login-form-error')), findsOneWidget);

      // Reduced motion: no shake TweenAnimationBuilder wrapper.
      await tester.pumpWidget(
        _app(const LoginScreen(), disableAnimations: true),
      );
      await tester.pump();
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      expect(find.byKey(const ValueKey('login-form-error')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('login-banner-shake-1')),
        findsNothing,
      );
    });

    testWidgets('shakes RegisterScreen banner on validation failure',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(
          const RegisterScreen(),
          overrides: [
            jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create Account'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('register-banner-shake-1')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('register-form-error')),
        findsOneWidget,
      );
    });
  });

  group('PasswordStrengthMeter living feedback', () {
    testWidgets(
        'morphs label and fires lightImpact once on strong band transition (skipped under reduced motion)',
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

      final password = ValueNotifier<String>('');
      addTearDown(password.dispose);

      Widget harness({required bool reduce}) => _app(
            Scaffold(
              body: ValueListenableBuilder<String>(
                valueListenable: password,
                builder: (_, value, __) => PasswordStrengthMeter(
                  password: value,
                  english: true,
                ),
              ),
            ),
            disableAnimations: reduce,
          );

      await tester.pumpWidget(harness(reduce: false));
      await tester.pumpAndSettle();
      expect(find.byType(MotionMorph), findsOneWidget);
      expect(haptics, isEmpty);

      password.value = 'abc'; // weak
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);

      password.value = 'abcdef12'; // medium
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);

      password.value = 'Abcdef12!'; // strong -> fires once
      await tester.pumpAndSettle();
      expect(haptics, ['HapticFeedbackType.lightImpact']);

      password.value = 'Abcdef12!@#'; // still strong -> does not repeat
      await tester.pumpAndSettle();
      expect(haptics, ['HapticFeedbackType.lightImpact']);

      // Under reduced motion, transitioning into strong does not fire haptic.
      haptics.clear();
      password.value = '';
      await tester.pumpWidget(harness(reduce: true));
      await tester.pump();
      password.value = 'Abcdef12!';
      await tester.pump();
      expect(haptics, isEmpty);
    });
  });

  group('LoginScreen 320px + 2.0x text scale WCAG AA & zero overflow', () {
    for (final (lang, arabic) in [('en', false), ('ar', true)]) {
      for (final (mode, theme) in [
        ('light', AppTheme.lightFor(arabic: arabic)),
        ('dark', AppTheme.darkFor(arabic: arabic)),
      ]) {
        testWidgets('no overflow and AA contrast in $lang $mode',
            (tester) async {
          AppLocale.languageCode.value = lang;
          tester.view.physicalSize = const Size(320, 1200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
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
                home: const LoginScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expectAllTextAa('login 320px 2x $lang $mode');
        });
      }
    }
  });
}
