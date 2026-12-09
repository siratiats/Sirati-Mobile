import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/skill_chips_selector.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/contrast_probe.dart';

Widget _wrap(
  Widget child, {
  bool english = true,
  bool dark = false,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    theme: dark
        ? AppTheme.darkFor(arabic: !english)
        : AppTheme.lightFor(arabic: !english),
    locale: Locale(english ? 'en' : 'ar'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: disableAnimations,
      ),
      child: inner!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(child: child),
    ),
  );
}

void main() {
  testWidgets(
      'SkillChipsSelector parses initial comma-separated skills and renders chips',
      (tester) async {
    final controller = TextEditingController(text: 'Flutter, Dart, Firebase');
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrap(
      SkillChipsSelector(
        controller: controller,
        targetJobTitle: 'Mobile Developer',
        english: true,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Flutter'), findsWidgets);
    expect(find.text('Dart'), findsWidgets);
    expect(find.text('Firebase'), findsWidgets);
    expect(find.text('Selected Skills (3)'), findsOneWidget);
  });

  testWidgets('tapping delete icon on chip removes it and updates controller',
      (tester) async {
    final controller = TextEditingController(text: 'Flutter, Dart, Firebase');
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrap(
      SkillChipsSelector(
        controller: controller,
        targetJobTitle: 'Mobile Developer',
        english: true,
      ),
    ));
    await tester.pumpAndSettle();

    // Tap delete on Flutter (first chip)
    final closeIcon = find.descendant(
      of: find.byKey(const ValueKey('selected_skill_0')),
      matching: find.byIcon(Icons.close_rounded),
    );
    await tester.tap(closeIcon);
    await tester.pumpAndSettle();

    expect(controller.text, 'Dart, Firebase');
    expect(find.text('Selected Skills (2)'), findsOneWidget);
  });

  testWidgets('adding custom skill updates chips and controller',
      (tester) async {
    final controller = TextEditingController(text: 'Flutter');
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrap(
      SkillChipsSelector(
        controller: controller,
        targetJobTitle: 'Mobile Developer',
        english: true,
      ),
    ));
    await tester.pumpAndSettle();

    final inputField = find.byType(TextField);
    await tester.enterText(inputField, 'Docker');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(controller.text, 'Flutter, Docker');
    expect(find.text('Selected Skills (2)'), findsOneWidget);
    expect(find.text('Docker'), findsWidgets);
  });

  testWidgets('tapping suggested skill chip adds it to selected skills',
      (tester) async {
    final controller = TextEditingController(text: 'Flutter');
    addTearDown(controller.dispose);

    const jobTitle = JobTitle(
      id: 1,
      slug: 'flutter-developer',
      nameAr: 'مطور فلاتر',
      nameEn: 'Flutter Developer',
      category: 'software',
      keywords: ['Dart', 'Bloc', 'REST APIs'],
      sortOrder: 1,
    );

    await tester.pumpWidget(_wrap(
      SkillChipsSelector(
        controller: controller,
        targetJobTitle: 'Flutter Developer',
        english: true,
        allJobTitles: const [jobTitle],
      ),
    ));
    await tester.pumpAndSettle();

    // The suggested chip for Bloc should exist
    final suggestedBloc = find.byKey(const ValueKey('suggested_skill_Bloc'));
    expect(suggestedBloc, findsOneWidget);

    await tester.tap(suggestedBloc);
    await tester.pumpAndSettle();

    expect(controller.text, 'Flutter, Bloc');
    expect(find.text('Selected Skills (2)'), findsOneWidget);
  });

  testWidgets('external controller update reflects in chips (two-way sync)',
      (tester) async {
    final controller = TextEditingController(text: 'Initial');
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrap(
      SkillChipsSelector(
        controller: controller,
        targetJobTitle: 'Developer',
        english: true,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Initial'), findsOneWidget);

    // Simulate AI enhancement or external text modification
    controller.text = 'Enhanced A, Enhanced B';
    await tester.pumpAndSettle();

    expect(find.text('Enhanced A'), findsOneWidget);
    expect(find.text('Enhanced B'), findsOneWidget);
    expect(find.text('Selected Skills (2)'), findsOneWidget);
  });

  group('suggestions come only from the server job-title taxonomy', () {
    Future<List<String>> suggestionsFor(
      WidgetTester tester,
      String title,
      List<JobTitle> titles, {
      String selected = '',
    }) async {
      final controller = TextEditingController(text: selected);
      addTearDown(controller.dispose);
      await tester.pumpWidget(_wrap(SkillChipsSelector(
        controller: controller,
        targetJobTitle: title,
        english: true,
        allJobTitles: titles,
      )));
      await tester.pumpAndSettle();
      return tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .where((c) =>
              c.key is ValueKey<String> &&
              (c.key! as ValueKey<String>).value.startsWith('suggested_skill_'))
          .map((c) => (c.key! as ValueKey<String>)
              .value
              .replaceFirst('suggested_skill_', ''))
          .toList();
    }

    JobTitle title(int id, String ar, String en, List<String> keywords) =>
        JobTitle(
          id: id,
          slug: 'title-$id',
          nameAr: ar,
          nameEn: en,
          category: 'any',
          keywords: keywords,
          sortOrder: id,
        );

    final random = Random(7);
    String word() => String.fromCharCodes(
        List.generate(3 + random.nextInt(6), (_) => 97 + random.nextInt(26)));

    testWidgets('a matching title suggests exactly its server keywords',
        (tester) async {
      for (var i = 0; i < 12; i++) {
        final keywords =
            {for (var k = 0; k < 1 + random.nextInt(6); k++) word()}.toList();
        final en = '${word()} ${word()}';
        final got = await suggestionsFor(
            tester, en, [title(1, 'مسمى ${word()}', en, keywords)]);
        expect(got, keywords, reason: en);
      }
    });

    for (final query in [
      'Senior Flutter Developer',
      'Laravel Backend Developer',
      'مطور فلاتر',
      'مدير مشاريع',
      'Customer Support Agent',
    ]) {
      testWidgets('no server match means no suggestions: $query',
          (tester) async {
        final got = await suggestionsFor(tester, query, [
          title(1, 'محاسب', 'Accountant', ['IFRS'])
        ]);
        expect(got, isEmpty);
      });
    }

    testWidgets('keywords of every matching title are merged, case-insensitive',
        (tester) async {
      final got = await suggestionsFor(tester, 'Data Analyst', [
        title(1, 'محلل بيانات', 'Data Analyst', ['SQL', 'Python']),
        title(2, 'محلل', 'Analyst', ['sql', 'Excel']),
        title(3, 'مصمم', 'Designer', ['Figma']),
      ]);
      expect(got, ['SQL', 'Python', 'Excel']);
    });

    testWidgets('selected skills are never suggested again', (tester) async {
      final got = await suggestionsFor(
        tester,
        'Flutter Developer',
        [
          title(
              1, 'مطور فلاتر', 'Flutter Developer', ['Flutter', 'Dart', 'Bloc'])
        ],
        selected: 'Flutter, dart',
      );
      expect(got, ['Bloc']);
    });
  });

  testWidgets('onChanged fires for every user edit', (tester) async {
    final controller = TextEditingController(text: 'Flutter, Dart');
    addTearDown(controller.dispose);
    var calls = 0;
    await tester.pumpWidget(_wrap(SkillChipsSelector(
      controller: controller,
      targetJobTitle: 'Flutter Developer',
      english: true,
      allJobTitles: const [
        JobTitle(
          id: 1,
          slug: 'flutter-developer',
          nameAr: 'مطور فلاتر',
          nameEn: 'Flutter Developer',
          category: 'software',
          keywords: ['Firebase'],
          sortOrder: 1,
        ),
      ],
      onChanged: () => calls++,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('suggested_skill_Firebase')));
    await tester.pump();
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('selected_skill_0')),
      matching: find.byIcon(Icons.close_rounded),
    ));
    await tester.pump();
    await tester.tap(find.text('Clear all'));
    await tester.pump();
    expect(calls, 3);
    expect(controller.text, isEmpty);
  });

  group('tactile living skill chips (Upgrade #5)', () {
    const sampleTitle = JobTitle(
      id: 10,
      slug: 'flutter-engineer',
      nameAr: 'مهندس فلاتر',
      nameEn: 'Flutter Engineer',
      category: 'software',
      keywords: ['Dart', 'Bloc', 'GraphQL', 'CI/CD Pipelines'],
      sortOrder: 1,
    );

    testWidgets(
        'selected and suggested pills use PressScale + AnimatedContainer (expoOut, fast, zero shadow) and MotionMorph add <-> check',
        (tester) async {
      final controller = TextEditingController(text: 'Flutter');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_wrap(
        SkillChipsSelector(
          controller: controller,
          targetJobTitle: 'Flutter Engineer',
          english: true,
          allJobTitles: const [sampleTitle],
        ),
      ));
      await tester.pumpAndSettle();

      // Existing selected chip: PressScale -> AnimatedContainer + MotionMorph(check)
      final selectedFinder = find.byKey(const ValueKey('selected_skill_0'));
      expect(
        find.ancestor(of: selectedFinder, matching: find.byType(PressScale)),
        findsOneWidget,
      );
      final selectedContainer =
          tester.widget<AnimatedContainer>(selectedFinder);
      expect(selectedContainer.curve, MotionCurves.expoOut);
      expect(selectedContainer.duration, MotionDurations.fast);
      final selectedDecoration = selectedContainer.decoration! as BoxDecoration;
      expect(selectedDecoration.border, isNull);
      expect(selectedDecoration.boxShadow, isNull);
      expect(selectedDecoration.borderRadius, AppRadius.capsuleAll);
      expect(
        find.descendant(
          of: selectedFinder,
          matching: find.byType(MotionMorph),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: selectedFinder,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );

      // Suggested chip: PressScale -> AnimatedContainer + MotionMorph(add)
      final suggestedFinder = find.byKey(const ValueKey('suggested_skill_Bloc'));
      expect(
        find.ancestor(of: suggestedFinder, matching: find.byType(PressScale)),
        findsOneWidget,
      );
      final suggestedContainer =
          tester.widget<AnimatedContainer>(suggestedFinder);
      expect(suggestedContainer.curve, MotionCurves.expoOut);
      expect(suggestedContainer.duration, MotionDurations.fast);
      final suggestedDecoration =
          suggestedContainer.decoration! as BoxDecoration;
      expect(suggestedDecoration.border, isNull);
      expect(suggestedDecoration.boxShadow, isNull);
      expect(suggestedDecoration.borderRadius, AppRadius.capsuleAll);
      expect(
        find.descendant(
          of: suggestedFinder,
          matching: find.byType(MotionMorph),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: suggestedFinder,
          matching: find.byIcon(Icons.add_rounded),
        ),
        findsOneWidget,
      );

      // Selecting a suggested chip triggers pop + MotionMorph add -> check.
      await tester.tap(suggestedFinder);
      await tester.pump();
      final addedFinder = find.byKey(const ValueKey('selected_skill_1'));
      expect(addedFinder, findsOneWidget);
      expect(
        find.byKey(const ValueKey('skill-pop-bloc')),
        findsOneWidget,
      );
      // First frame before post-frame morph starts from Icons.add_rounded.
      expect(
        find.descendant(
          of: addedFinder,
          matching: find.byIcon(Icons.add_rounded),
        ),
        findsOneWidget,
      );
      // Settle morph -> Icons.check_rounded.
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: addedFinder,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: addedFinder,
          matching: find.byIcon(Icons.add_rounded),
        ),
        findsNothing,
      );

      // Deselecting returns Bloc to suggested chips with Icons.add_rounded.
      await tester.tap(find.descendant(
        of: addedFinder,
        matching: find.byIcon(Icons.close_rounded),
      ));
      await tester.pumpAndSettle();
      final restoredSuggested =
          find.byKey(const ValueKey('suggested_skill_Bloc'));
      expect(restoredSuggested, findsOneWidget);
      expect(
        find.descendant(
          of: restoredSuggested,
          matching: find.byIcon(Icons.add_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'fires HapticFeedback.selectionClick on add, custom add, remove, and clear (and never when disabled)',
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

      final controller = TextEditingController(text: 'Flutter');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_wrap(
        SkillChipsSelector(
          controller: controller,
          targetJobTitle: 'Flutter Engineer',
          english: true,
          allJobTitles: const [sampleTitle],
        ),
      ));
      await tester.pumpAndSettle();

      // 1. Tap suggested skill
      await tester.tap(find.byKey(const ValueKey('suggested_skill_Dart')));
      await tester.pumpAndSettle();
      expect(haptics, ['HapticFeedbackType.selectionClick']);

      // 2. Custom add skill
      await tester.enterText(find.byType(TextField), 'Riverpod');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(haptics.length, 2);
      expect(haptics.last, 'HapticFeedbackType.selectionClick');

      // 3. Remove skill
      await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('selected_skill_0')),
        matching: find.byIcon(Icons.close_rounded),
      ));
      await tester.pumpAndSettle();
      expect(haptics.length, 3);
      expect(haptics.last, 'HapticFeedbackType.selectionClick');

      // 4. Clear all
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(haptics.length, 4);
      expect(haptics.last, 'HapticFeedbackType.selectionClick');

      // Disabled selector emits zero haptics on tap.
      haptics.clear();
      controller.text = 'Flutter';
      await tester.pumpWidget(_wrap(
        SkillChipsSelector(
          controller: controller,
          targetJobTitle: 'Flutter Engineer',
          english: true,
          allJobTitles: const [sampleTitle],
          enabled: false,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('suggested_skill_Dart')),
        warnIfMissed: false,
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('selected_skill_0')),
          matching: find.byIcon(Icons.close_rounded),
        ),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);
    });

    testWidgets(
        'respects MotionSettings.reduce: Duration.zero, instant icon swap, no pop, no press scale',
        (tester) async {
      final controller = TextEditingController(text: 'Flutter');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_wrap(
        SkillChipsSelector(
          controller: controller,
          targetJobTitle: 'Flutter Engineer',
          english: true,
          allJobTitles: const [sampleTitle],
        ),
        disableAnimations: true,
      ));
      await tester.pumpAndSettle();

      final selectedContainer = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('selected_skill_0')),
      );
      final suggestedContainer = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('suggested_skill_Bloc')),
      );
      expect(selectedContainer.duration, Duration.zero);
      expect(suggestedContainer.duration, Duration.zero);

      // MotionMorph does not mount AnimatedSwitcher under reduced motion.
      expect(
        find.descendant(
          of: find.byType(MotionMorph),
          matching: find.byType(AnimatedSwitcher),
        ),
        findsNothing,
      );

      // PressScale stays at 1.0 and uses Duration.zero while pressed.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('suggested_skill_Bloc'))),
      );
      await tester.pump();
      final pressScale = find.ancestor(
        of: find.byKey(const ValueKey('suggested_skill_Bloc')),
        matching: find.byType(PressScale),
      );
      final animatedScale = tester.widget<AnimatedScale>(
        find.descendant(of: pressScale, matching: find.byType(AnimatedScale)),
      );
      expect(animatedScale.duration, Duration.zero);
      expect(animatedScale.scale, 1.0);
      await gesture.up();
      await tester.pump();

      // Newly selected chip snaps directly to Icons.check_rounded with no pop.
      final addedFinder = find.byKey(const ValueKey('selected_skill_1'));
      expect(addedFinder, findsOneWidget);
      expect(find.byKey(const ValueKey('skill-pop-bloc')), findsNothing);
      expect(
        find.descendant(
          of: addedFinder,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
    });

    for (final english in [true, false]) {
      for (final dark in [false, true]) {
        final tag = '${english ? 'en' : 'ar'} ${dark ? 'dark' : 'light'} '
            '320px 2.0x';
        testWidgets(
            'zero overflow and strict WCAG AA (>= 4.5:1) at $tag with long selected and suggested skills',
            (tester) async {
          AppLocale.languageCode.value = english ? 'en' : 'ar';
          tester.view.physicalSize = const Size(320, 1600);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          final controller = TextEditingController(
            text: english
                ? 'Flutter, Distributed Cloud Architecture & Microservices'
                : 'فلاتر, تصميم وتشغيل الأنظمة السحابية الموزعة',
          );
          addTearDown(controller.dispose);

          const longSuggestions = JobTitle(
            id: 99,
            slug: 'architect',
            nameAr: 'مهندس معماري',
            nameEn: 'Cloud Architect',
            category: 'software',
            keywords: [
              'Kubernetes Cluster Orchestration',
              'تحليل البيانات المتقدم والذكاء الاصطناعي',
              'Go',
            ],
            sortOrder: 1,
          );

          await tester.pumpWidget(_wrap(
            Padding(
              padding: const EdgeInsets.all(16),
              child: SkillChipsSelector(
                controller: controller,
                targetJobTitle: 'Cloud Architect',
                english: english,
                allJobTitles: const [longSuggestions],
              ),
            ),
            english: english,
            dark: dark,
          ));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull, reason: tag);
          expectAllTextAa(tag);

          // Also strictly check leading icon contrast >= 4.5:1 on both chip fills.
          final ctx = tester.element(find.byType(SkillChipsSelector));
          final c = ctx.sirati;
          expect(
            AppContrast.ratio(c.primaryInk, c.primaryLight),
            greaterThanOrEqualTo(4.5),
            reason: '$tag selected chip ink/icon contrast',
          );
          expect(
            AppContrast.ratio(c.textPrimary, PageSurface.fillOf(ctx)),
            greaterThanOrEqualTo(4.5),
            reason: '$tag suggested chip label contrast',
          );
          expect(
            AppContrast.ratio(c.primaryInk, PageSurface.fillOf(ctx)),
            greaterThanOrEqualTo(4.5),
            reason: '$tag suggested chip icon contrast',
          );
        });
      }
    }
  });
}
