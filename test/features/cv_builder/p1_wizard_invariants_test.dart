import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/ai_error_message.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/cv_form_controllers.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/experience_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/personal_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/steps/skills_step.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/achievement_builder_sheet.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/skill_chips_selector.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';

Widget _wrapApp(Widget child, {ThemeData? theme, Locale locale = const Locale('en')}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('P1 H9 Achievement Builder anti-fabrication', () {
    test('rejects unfilled bracketed placeholders and targets chosen entry', () {
      expect(hasUnfilledPlaceholders('Reduced latency by [X]%'), isTrue);
      expect(hasUnfilledPlaceholders('Saved [amount] SAR monthly'), isTrue);
      expect(hasUnfilledPlaceholders('Reduced latency by 22%'), isFalse);

      const multiExp =
          '### Senior Dev | Co A | Riyadh | 01/2023 - Present\nLed team.\n\n### Junior Dev | Co B | Jeddah | 01/2020 - 12/2022\nWrote tests.';
      final targeted = insertAchievementIntoEntry(multiExp, 0, '• Cut API p95 by 18%.');
      expect(targeted, isNotNull);
      expect(targeted!.indexOf('• Cut API p95 by 18%.'), lessThan(targeted.indexOf('Junior Dev')));
    });

    testWidgets('preset pill inserts [X] placeholder and disables Insert until edited', (tester) async {
      String? inserted;
      await tester.pumpWidget(_wrapApp(
        AchievementBuilderSheet(
          english: true,
          entryLabels: const ['Lead Eng — Acme', 'Dev — Beta'],
          onInsert: (s) => inserted = s,
        ),
      ));
      await tester.pumpAndSettle();

      // Tap first preset chip — contains [X]%, so warning must show & Insert stays disabled.
      await tester.tap(find.text('Tech / Performance'));
      await tester.pump();
      expect(find.byKey(const Key('xyz_placeholder_warning')), findsOneWidget);

      final insertBtn = find.text('Insert into Experience');
      await tester.ensureVisible(insertBtn);
      await tester.tap(insertBtn);
      await tester.pump();
      expect(inserted, isNull);
    });
  });

  group('P1 M13 & M2 SkillChips + Certifications', () {
    testWidgets('parses grouped labels without header chips and flushes pending text', (tester) async {
      final ctrl = TextEditingController(
        text: 'Technical Skills: Python, SQL; Redis\nالمهارات التقنية: لارافل، الاختبارات',
      );
      final key = GlobalKey<SkillChipsSelectorState>();

      await tester.pumpWidget(_wrapApp(
        SkillChipsSelector(
          key: key,
          controller: ctrl,
          targetJobTitle: 'Backend Developer',
          english: true,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('selected_skill_chip_python')), findsOneWidget);
      expect(find.byKey(const ValueKey('selected_skill_chip_redis')), findsOneWidget);
      expect(find.byKey(const ValueKey('selected_skill_chip_لارافل')), findsOneWidget);
      expect(find.textContaining('Technical Skills'), findsNothing);

      await tester.enterText(find.byType(TextField), 'Docker');
      key.currentState!.flushPending();
      await tester.pump();
      expect(ctrl.text, isNot(contains('Technical Skills:')));
      expect(ctrl.text, contains('Docker'));
      ctrl.dispose();
    });

    test('arbitrary comma-containing certification names preserve full name without fake issuer', () {
      for (final cert in [
        'Six Sigma, Green Belt',
        'Health, Safety and Environment Fundamentals',
        'AWS Certified Developer, Associate Level',
      ]) {
        final parsed = parseCertifications(cert);
        expect(parsed, hasLength(1));
        expect(parsed.first.name, cert);
        expect(parsed.first.issuer, '');
      }
    });
  });

  group('P1 H8, M1, M10, H11 Domain & Wizard Steps', () {
    test('CvFormData round-trips fresh graduate flag, languages, and payload classification', () {
      const a = CvFormData(
        fullName: 'Sara',
        email: 'sara@example.com',
        phone: '+966501112233',
        location: 'Jeddah',
        languages: 'Arabic: Native, English: Fluent',
        isFreshGraduate: true,
        targetJobTitle: 'Junior Analyst',
        skills: 'SQL, Excel',
        education: 'BSc Finance | KAU | 09/2021 - 06/2025',
      );
      final draft = a.toDraftJson(step: 2, savedAt: DateTime.utc(2026));
      final roundTrip = CvFormData.fromDraftJson(draft);
      expect(roundTrip.isFreshGraduate, isTrue);
      expect(roundTrip.languages, 'Arabic: Native, English: Fluent');
      expect(roundTrip.location, 'Jeddah');

      final b = CvFormData(
        fullName: a.fullName,
        email: a.email,
        phone: a.phone,
        location: 'Riyadh',
        languages: a.languages,
        isFreshGraduate: a.isFreshGraduate,
        targetJobTitle: a.targetJobTitle,
        skills: a.skills,
        education: a.education,
      );
      expect(b.isIdentityOnlyChangeFrom(a), isTrue);

      final c = CvFormData(
        fullName: a.fullName,
        email: a.email,
        phone: a.phone,
        location: a.location,
        languages: 'Arabic: Native',
        isFreshGraduate: false,
        targetJobTitle: a.targetJobTitle,
        skills: a.skills,
        education: a.education,
      );
      expect(c.isIdentityOnlyChangeFrom(a), isFalse);
    });

    testWidgets('PersonalStep shows location + languages and ExperienceStep handles fresh graduate toggle + AI preview', (tester) async {
      final ctrls = CvFormControllers();
      final formKey1 = GlobalKey<FormState>();
      final props1 = WizardStepProps(
        english: true,
        formKey: formKey1,
        submitted: true,
        showErrorBanner: false,
        onDismissErrorBanner: () {},
        fields: ctrls,
        enhancingField: null,
        fieldResults: const {},
        onEnhance: (_) {},
        onDismissResult: (_) {},
        onPrimaryAction: () {},
      );

      await tester.pumpWidget(_wrapApp(
        PersonalStep(
          props: props1,
          language: 'en',
          onLanguageChanged: (_) {},
          isEnhancingJobDescription: false,
          onEnhanceJobDescription: () {},
        ),
      ));
      expect(find.byKey(const Key('personal-location-field')), findsOneWidget);
      expect(find.byKey(const Key('personal-languages-field')), findsNothing);

      final formKey2 = GlobalKey<FormState>();
      await tester.pumpWidget(_wrapApp(
        SkillsStep(
          props: WizardStepProps(
            english: true,
            formKey: formKey2,
            submitted: false,
            showErrorBanner: false,
            onDismissErrorBanner: () {},
            fields: ctrls,
            enhancingField: null,
            fieldResults: const {},
            onEnhance: (_) {},
            onDismissResult: (_) {},
            onPrimaryAction: () {},
          ),
          jobTitles: const [],
          language: 'en',
        ),
      ));
      expect(find.byKey(const Key('personal-languages-field')), findsOneWidget);

      // Test ExperienceStep in fresh-graduate mode + pending AI preview card in light & dark themes.
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        var accepted = false;
        final formKey3 = GlobalKey<FormState>();
        await tester.pumpWidget(_wrapApp(
          ExperienceStep(
            props: WizardStepProps(
              english: true,
              formKey: formKey3,
              submitted: false,
              showErrorBanner: false,
              onDismissErrorBanner: () {},
              fields: ctrls,
              enhancingField: null,
              fieldResults: const {},
              onEnhance: (_) {},
              onDismissResult: (_) {},
              onPrimaryAction: () {},
            ),
            language: 'en',
            onOpenAchievementBuilder: () {},
            isFreshGraduate: true,
            onFreshGraduateChanged: (_) {},
            previewText: '### Developer | Co | 01/2024 - Present\n- Built REST APIs.',
            onAcceptPreview: () => accepted = true,
            onRejectPreview: () {},
          ),
          theme: theme,
        ));
        expect(find.byKey(const ValueKey('fresh-graduate-toggle')), findsOneWidget);
        expect(find.byKey(const Key('ai_preview_experience')), findsOneWidget);
        // Fresh graduate mode passes validation with empty experience
        expect(formKey3.currentState!.validate(), isTrue);

        final acceptBtn = find.byKey(const Key('ai_preview_accept_experience'));
        await tester.ensureVisible(acceptBtn);
        await tester.tap(acceptBtn);
        expect(accepted, isTrue);
      }

      ctrls.dispose();
    });

    testWidgets('AiErrorMessage filters raw technical stack/provider errors', (tester) async {
      late AppLocalizations l10n;
      await tester.pumpWidget(_wrapApp(Builder(builder: (context) {
        l10n = AppLocalizations.of(context);
        return const SizedBox.shrink();
      }), locale: const Locale('ar')));
      final filtered = AiErrorMessage.describe('cURL error 28 api.openai.com', l10n);
      expect(filtered, l10n.aiErrorTryAgain);
      expect(filtered, isNot(contains('openai')));
    });
  });
}
