import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/l10n/remote_l10n_models.dart';
import 'package:sirati/core/l10n/remote_l10n_repository.dart';
import 'package:sirati/core/l10n/remote_localizations_delegate.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/settings/presentation/onboarding_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

const _titles = {
  'en': ['Welcome to Siratie', 'Instant ATS analysis', 'AI CV in minutes'],
  'ar': ['مرحباً بك في سيرتي', 'تحليل ATS فوري', 'سيرة بالذكاء في دقائق'],
};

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

  Widget app(
    String lang, {
    ThemeData? theme,
    VoidCallback? onFinished,
    bool disableAnimations = false,
    double textScale = 1.0,
  }) {
    AppLocale.languageCode.value = lang;
    return MaterialApp(
      theme: theme ?? AppTheme.lightFor(arabic: lang == 'ar'),
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            disableAnimations: disableAnimations,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        );
      },
      home: Scaffold(body: OnboardingScreen(onFinished: onFinished ?? () {})),
    );
  }

  for (final lang in ['en', 'ar']) {
    final rtl = lang == 'ar';

    testWidgets('$lang: swiping toward the reading direction advances',
        (tester) async {
      await tester.pumpWidget(app(lang));
      await tester.pumpAndSettle();
      final titles = _titles[lang]!;
      expect(find.text(titles[0]), findsOneWidget);

      // "Forward" is a leftward swipe in LTR and a rightward swipe in RTL.
      final forward = Offset(rtl ? 500 : -500, 0);
      for (var i = 1; i < titles.length; i++) {
        await tester.fling(find.byType(PageView), forward, 1500);
        await tester.pumpAndSettle();
        expect(find.text(titles[i]), findsOneWidget, reason: 'page $i');
      }
    });

    testWidgets('$lang: the next page enters from the reading-end side',
        (tester) async {
      await tester.pumpWidget(app(lang));
      await tester.pumpAndSettle();
      final pageView = find.byType(PageView);
      final width = tester.getSize(pageView).width;
      // Drag halfway toward "next" and see where page 2 sits.
      await tester.drag(pageView, Offset(rtl ? width / 2 : -width / 2, 0));
      await tester.pump();
      final p0 = tester.getCenter(find.text(_titles[lang]![0])).dx;
      final p1 = tester.getCenter(find.text(_titles[lang]![1])).dx;
      expect(p1 < p0, rtl, reason: 'RTL next page is to the left');
      await tester.pumpAndSettle();
    });
  }

  testWidgets('system Back steps back a page before leaving', (tester) async {
    await tester.pumpWidget(app('en'));
    await tester.pumpAndSettle();
    final titles = _titles['en']!;
    for (var i = 1; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text(titles[i]), findsOneWidget);
    }
    for (var i = 1; i >= 0; i--) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(titles[i]), findsOneWidget, reason: 'back to $i');
    }
    final popScope = tester.widget(find.descendant(
      of: find.byType(OnboardingScreen),
      matching: find.byWidgetPredicate((w) => w is PopScope),
    )) as PopScope;
    expect(popScope.canPop, isTrue, reason: 'on page 1 Back leaves normally');
  });

  testWidgets('Skip has a full-size tap target and finishes', (tester) async {
    var finished = 0;
    await tester.pumpWidget(app('en', onFinished: () => finished++));
    await tester.pumpAndSettle();
    final skip = find.ancestor(
      of: find.text('Skip'),
      matching: find.byType(OutlinedButton),
    );
    final size = tester.getSize(skip);
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
    await tester.tap(skip);
    await tester.pumpAndSettle();
    expect(finished, 1);
  });

  for (final lang in ['en', 'ar']) {
    final nextLabel = lang == 'en' ? 'Next' : 'التالي';
    for (final (mode, themeFor) in [
      ('light', AppTheme.lightFor),
      ('dark', AppTheme.darkFor),
    ]) {
      testWidgets('every page meets text AA and graphic 3:1 ($lang $mode)',
          (tester) async {
        await tester.pumpWidget(
          app(lang, theme: themeFor(arabic: lang == 'ar')),
        );
        await tester.pumpAndSettle();
        final background =
            Theme.of(tester.element(find.byType(OnboardingScreen)))
                .scaffoldBackgroundColor;

        for (var page = 0; page < 3; page++) {
          // Only the current page's text is visible.
          final onScreen = find.byWidgetPredicate(
            (w) => w is Text,
            skipOffstage: true,
          );
          expect(onScreen, findsWidgets);
          expectAllTextAa('onboarding $lang $mode page $page');
          expectAllIconsAa('onboarding $lang $mode page $page');

          // Active pill dot against the page background (WCAG 1.4.11).
          final dots = tester
              .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
              .map((c) => (c.decoration as BoxDecoration?)?.color)
              .whereType<Color>()
              .where((c) => c.a == 1)
              .toList();
          expect(dots, isNotEmpty);
          for (final dot in dots) {
            expect(
                AppContrast.ratio(dot, background), greaterThanOrEqualTo(3.0),
                reason: 'active dot on page $page ($lang $mode)');
          }

          if (page == 2) {
            // Also verify strict contrast after switching role & city chips,
            // including a newly added non-tech sector role.
            for (final roleId in const ['data', 'legal']) {
              final roleChip = find.byKey(ValueKey('onboarding-role-$roleId'));
              await tester.ensureVisible(roleChip);
              await tester.tap(roleChip);
              await tester.pumpAndSettle();
            }
            await tester.ensureVisible(
              find.byKey(const ValueKey('onboarding-city-remote')),
            );
            await tester
                .tap(find.byKey(const ValueKey('onboarding-city-remote')));
            await tester.pumpAndSettle();
            expectAllTextAa('onboarding $lang $mode page 2 after chip select');
            expectAllIconsAa('onboarding $lang $mode page 2 after chip select');
          }

          if (page < 2) {
            await tester.tap(find.text(nextLabel));
            await tester.pumpAndSettle();
          }
        }
      });
    }
  }

  group('interactive Smart Job Alert Preview', () {
    for (final lang in ['en', 'ar']) {
      final isEn = lang == 'en';
      final bundled = lookupAppLocalizations(Locale(lang));
      final nextLabel = bundled.next;
      final getStartedLabel = bundled.getStarted;

      testWidgets(
          '$lang: role & Saudi city chips morph GlassSurface live alert preview',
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

        var finished = 0;
        await tester.pumpWidget(app(lang, onFinished: () => finished++));
        await tester.pumpAndSettle();

        // Advance to page 3 (index 2).
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.text(nextLabel));
          await tester.pumpAndSettle();
        }

        // Verify frosted GlassSurface preview card, MotionMorph, LivelyIcon,
        // MotionReveal, and MotionCurves.expoOut pill dots.
        final previewCard =
            find.byKey(const ValueKey('onboarding-smart-alert-preview'));
        expect(previewCard, findsOneWidget);
        expect(find.byType(GlassSurface), findsOneWidget);
        final previewMorph = find.descendant(
          of: previewCard,
          matching: find.byType(MotionMorph),
        );
        expect(previewMorph, findsOneWidget);
        expect(find.byType(LivelyIcon), findsAtLeastNWidgets(2));
        expect(find.byType(MotionReveal), findsWidgets);
        final pillDot = tester
            .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
            .first;
        expect(pillDot.curve, MotionCurves.expoOut);

        // Verify expanded 10-role horizontal scroll strip with PressScale pills.
        final rolesScrollFinder =
            find.byKey(const ValueKey('onboarding-roles-scroll'));
        expect(rolesScrollFinder, findsOneWidget);
        final rolesScroll =
            tester.widget<SingleChildScrollView>(rolesScrollFinder);
        expect(rolesScroll.scrollDirection, Axis.horizontal);

        final expectedRoles = isEn
            ? const [
                ('software', 'Software Engineer'),
                ('product', 'Product Manager'),
                ('data', 'Data Analyst'),
                ('finance', 'Financial Accountant'),
                ('hr', 'HR Specialist'),
                ('civil', 'Civil Engineer'),
                ('pharmacist', 'Pharmacist'),
                ('legal', 'Legal Counsel'),
                ('procurement', 'Procurement Specialist'),
                ('marketing', 'Digital Marketer'),
              ]
            : const [
                ('software', 'مهندس برمجيات'),
                ('product', 'مدير منتج'),
                ('data', 'محلل بيانات'),
                ('finance', 'محاسب مالي'),
                ('hr', 'أخصائي موارد بشرية'),
                ('civil', 'مهندس مدني'),
                ('pharmacist', 'صيدلي'),
                ('legal', 'مستشار قانوني'),
                ('procurement', 'أخصائي مشتريات'),
                ('marketing', 'أخصائي تسويق رقمي'),
              ];
        expect(expectedRoles.length, 10);
        for (final (roleId, roleLabel) in expectedRoles) {
          final chip = find.descendant(
            of: rolesScrollFinder,
            matching: find.byKey(ValueKey('onboarding-role-$roleId')),
          );
          expect(chip, findsOneWidget, reason: 'role chip $roleId');
          expect(
            find.descendant(of: chip, matching: find.text(roleLabel)),
            findsOneWidget,
            reason: 'role label $roleLabel',
          );
          expect(
            find.descendant(of: chip, matching: find.byType(PressScale)),
            findsOneWidget,
            reason: 'PressScale on $roleId',
          );
        }

        // All 4 Saudi city chips are present.
        for (final cityLabel in isEn
            ? const ['Riyadh', 'Jeddah', 'Dammam', 'Remote']
            : const ['الرياض', 'جدة', 'الدمام', 'عن بُعد']) {
          expect(find.text(cityLabel), findsOneWidget);
        }

        // Initial default preview: Software Engineer · Riyadh.
        expect(
          find.byKey(const ValueKey('onboarding-alert-headline-software-riyadh')),
          findsOneWidget,
        );

        haptics.clear();

        // Tap role chip (Product Manager) and city chip (Jeddah).
        await tester.ensureVisible(
          find.byKey(const ValueKey('onboarding-role-product')),
        );
        await tester.tap(find.byKey(const ValueKey('onboarding-role-product')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('onboarding-alert-headline-product-riyadh')),
          findsOneWidget,
        );
        expect(haptics, contains('HapticFeedbackType.selectionClick'));

        haptics.clear();
        await tester.ensureVisible(
          find.byKey(const ValueKey('onboarding-city-jeddah')),
        );
        await tester.tap(find.byKey(const ValueKey('onboarding-city-jeddah')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('onboarding-alert-headline-product-jeddah')),
          findsOneWidget,
        );
        expect(haptics, contains('HapticFeedbackType.selectionClick'));

        // Tap Remote city chip and verify live morph key updates.
        await tester.ensureVisible(
          find.byKey(const ValueKey('onboarding-city-remote')),
        );
        await tester.tap(find.byKey(const ValueKey('onboarding-city-remote')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('onboarding-alert-headline-product-remote')),
          findsOneWidget,
        );
        final morph = tester.widget<MotionMorph>(previewMorph);
        expect(morph.morphKey, 'product-remote-$lang');

        // Scroll to and tap newly added non-tech roles (Pharmacist & Legal Counsel)
        // and verify GlassSurface smart-alert preview morphs live.
        for (final (roleId, roleLabel) in isEn
            ? const [
                ('pharmacist', 'Pharmacist'),
                ('legal', 'Legal Counsel'),
              ]
            : const [
                ('pharmacist', 'صيدلي'),
                ('legal', 'مستشار قانوني'),
              ]) {
          haptics.clear();
          final roleChip = find.byKey(ValueKey('onboarding-role-$roleId'));
          await tester.ensureVisible(roleChip);
          await tester.tap(roleChip);
          await tester.pumpAndSettle();
          final expectedHeadline = find.byKey(
            ValueKey('onboarding-alert-headline-$roleId-remote'),
          );
          expect(expectedHeadline, findsOneWidget);
          expect(
            find.descendant(
              of: previewCard,
              matching: find.textContaining(roleLabel),
            ),
            findsWidgets,
          );
          expect(
            tester.widget<MotionMorph>(previewMorph).morphKey,
            '$roleId-remote-$lang',
          );
          expect(haptics, contains('HapticFeedbackType.selectionClick'));
        }

        // Completing onboarding still invokes onFinished once.
        await tester.tap(find.text(getStartedLabel));
        await tester.pump();
        expect(finished, 1);
      });
    }
  });

  testWidgets('reduced motion snaps pill dots, morph, and suppresses haptics',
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

    await tester.pumpWidget(app('en', disableAnimations: true));
    await tester.pumpAndSettle();

    // Pill indicator snaps immediately under reduced motion.
    for (final dot in tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))) {
      expect(dot.duration, Duration.zero);
    }

    // Navigate to page 3 under reduced motion.
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(haptics, isEmpty);

    // LivelyIcons do not animate under reduced motion.
    for (final state in tester.stateList<LivelyIconState>(
      find.byType(LivelyIcon),
    )) {
      expect(state.isMoving, isFalse);
    }

    // MotionMorph swaps directly without AnimatedSwitcher under reduced motion.
    expect(
      find.descendant(
        of: find.byType(MotionMorph),
        matching: find.byType(AnimatedSwitcher),
      ),
      findsNothing,
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('onboarding-city-dammam')),
    );
    await tester.tap(find.byKey(const ValueKey('onboarding-city-dammam')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('onboarding-alert-headline-software-dammam')),
      findsOneWidget,
    );
    expect(haptics, isEmpty);
  });

  for (final lang in ['en', 'ar']) {
    final nextLabel = lang == 'en' ? 'Next' : 'التالي';
    for (final (mode, themeFor) in [
      ('light', AppTheme.lightFor),
      ('dark', AppTheme.darkFor),
    ]) {
      testWidgets(
          '$lang $mode: zero overflow and AA contrast at 320x568 with 2.0x text scale',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          app(lang, theme: themeFor(arabic: lang == 'ar'), textScale: 2.0),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (var page = 0; page < 2; page++) {
          await tester.tap(find.text(nextLabel));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$lang $mode page ${page + 1}',
          );
        }

        // Interact with tech and newly added non-tech role chips + city chip
        // on page 3 at 320x568 + 2.0x text scale.
        for (final roleId in const ['data', 'legal']) {
          final roleChip = find.byKey(ValueKey('onboarding-role-$roleId'));
          await tester.ensureVisible(roleChip);
          await tester.tap(roleChip);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await tester.ensureVisible(
          find.byKey(const ValueKey('onboarding-city-remote')),
        );
        await tester.tap(find.byKey(const ValueKey('onboarding-city-remote')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expectAllTextAa('onboarding 320x568 2.0x $lang $mode page 2');
        expectAllIconsAa('onboarding 320x568 2.0x $lang $mode page 2');
      });
    }
  }

  group('copy comes from the label catalog', () {
    final random = Random(9157);
    // Arbitrary admin text: mixed scripts, digits, spaces and apostrophes,
    // but no ICU braces, so each value is a valid plain message.
    String arbitrary(String tag) {
      const pool = ['a', 'Z', ' ', "'", '7', 'سارة', 'é', '-', '.'];
      final body = List.generate(
        1 + random.nextInt(10),
        (_) => pool[random.nextInt(pool.length)],
      ).join();
      return '$tag:$body';
    }

    for (final lang in ['en', 'ar']) {
      testWidgets('$lang: remote overrides replace the bundled onboarding copy',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final overrides = {
          'settingsOnboardingSkip': arbitrary('skip'),
          'welcomeToSirati': arbitrary('title'),
          'settingsOnboardingWelcomeBody': arbitrary('body'),
          'next': arbitrary('next'),
          'settingsOnboardingPageOf': '${arbitrary('dot')} {count}/{page}',
        };
        final state = RemoteL10nState(
          bundles: {
            lang:
                RemoteStringBundle(code: lang, version: 1, strings: overrides),
          },
        );
        AppLocale.languageCode.value = lang;
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightFor(arabic: lang == 'ar'),
          locale: Locale(lang),
          supportedLocales: appSupportedLocales(state),
          localizationsDelegates: appLocalizationsDelegates(state),
          home: Scaffold(body: OnboardingScreen(onFinished: () {})),
        ));
        await tester.pumpAndSettle();

        final bundled = lookupAppLocalizations(Locale(lang));
        for (final key in [
          'settingsOnboardingSkip',
          'welcomeToSirati',
          'settingsOnboardingWelcomeBody',
          'next',
        ]) {
          expect(find.text(overrides[key]!), findsOneWidget, reason: key);
        }
        expect(find.text(bundled.settingsOnboardingSkip), findsNothing);
        expect(find.text(bundled.next), findsNothing);
        final dot = overrides['settingsOnboardingPageOf']!
            .replaceAll('{count}', '3')
            .replaceAll('{page}', '1');
        expect(find.bySemanticsLabel(dot), findsOneWidget);
        semantics.dispose();
      });
    }
  });
}
