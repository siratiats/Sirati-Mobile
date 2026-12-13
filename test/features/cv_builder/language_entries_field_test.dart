import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/widgets/language_entries_field.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/theme/app_theme.dart';

import '../../support/contrast_probe.dart';

Widget _wrapApp({
  required bool dark,
  required String localeCode,
  required Widget child,
  bool grouped = false,
}) {
  final arabic = localeCode == 'ar';
  Widget page = Scaffold(
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [child],
    ),
  );
  if (grouped) {
    page = GroupedSurface(child: page);
  }
  return MaterialApp(
    theme: dark
        ? AppTheme.darkFor(arabic: arabic)
        : AppTheme.lightFor(arabic: arabic),
    locale: Locale(localeCode),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: page,
  );
}

void main() {
  group('Parser & serializer invariants', () {
    test('parses legacy parenthesized, comma, Arabic comma, and pipe formats',
        () {
      // Legacy English parenthesized + comma
      final legacyEn = parseLanguageEntries(
        'Arabic (Native), English (Fluent)',
      );
      expect(legacyEn, hasLength(2));
      expect(legacyEn[0].canonicalKey, 'ar');
      expect(legacyEn[0].levelKey, 'native');
      expect(legacyEn[1].canonicalKey, 'en');
      expect(legacyEn[1].levelKey, 'fluent');
      expect(
        serializeLanguageEntries(legacyEn, cvEnglish: true),
        'Arabic: Native | English: Fluent',
      );
      expect(
        serializeLanguageEntries(legacyEn, cvEnglish: false),
        'العربية: اللغة الأم | الإنجليزية: طليق',
      );

      // Legacy Arabic comma-separated without levels
      final legacyAr = parseLanguageEntries('العربية، الإنجليزية');
      expect(legacyAr, hasLength(2));
      expect(legacyAr[0].canonicalKey, 'ar');
      expect(legacyAr[0].hasLevel, isFalse);
      expect(legacyAr[1].canonicalKey, 'en');
      expect(legacyAr[1].hasLevel, isFalse);
      expect(
        serializeLanguageEntries(legacyAr, cvEnglish: false),
        'العربية | الإنجليزية',
      );

      // Pipe format
      final piped = parseLanguageEntries(
        'Arabic: Native | English: Fluent | Urdu: Professional',
      );
      expect(piped.map((e) => e.canonicalKey), ['ar', 'en', 'ur']);
      expect(piped.map((e) => e.levelKey), ['native', 'fluent', 'professional']);

      // Mixed separators: newline, semicolon, Arabic semicolon, dashes, fullwidth colon, comma inside parens
      final mixed = parseLanguageEntries(
        'Arabic (Native, Mother tongue); English — Fluent\nFrench：Intermediate؛ Turkish - Basic',
      );
      expect(mixed, hasLength(4));
      expect(mixed[0].canonicalKey, 'ar');
      expect(mixed[1].canonicalKey, 'en');
      expect(mixed[1].levelKey, 'fluent');
      expect(mixed[2].canonicalKey, 'fr');
      expect(mixed[2].levelKey, 'intermediate');
      expect(mixed[3].canonicalKey, 'tr');
      expect(mixed[3].levelKey, 'basic');
    });

    test('cross-language deduplication collapses AR/EN/padded variants', () {
      final parsed = parseLanguageEntries(
        'العربية | Arabic: Native | arabic  | الإنجليزية (طليق) | English: Fluent',
      );
      expect(parsed, hasLength(2));
      expect(parsed[0].canonicalKey, 'ar');
      expect(parsed[0].levelKey, 'native');
      expect(parsed[1].canonicalKey, 'en');
      expect(parsed[1].levelKey, 'fluent');
    });

    test('round-trip serialize -> parse -> serialize is idempotent for all presets & levels',
        () {
      for (final cvEnglish in [false, true]) {
        for (final preset in kLanguagePresets) {
          for (final prof in kLanguageProficiencies) {
            final entry = LanguageEntry(
              canonicalKey: preset.key,
              levelKey: prof.key,
            );
            final wire = serializeLanguageEntries([entry], cvEnglish: cvEnglish);
            final reparsed = parseLanguageEntries(wire);
            expect(reparsed, [entry],
                reason: '${preset.key}/${prof.key} cvEnglish=$cvEnglish');
            expect(
              serializeLanguageEntries(reparsed, cvEnglish: cvEnglish),
              wire,
            );
          }
        }
      }
    });
  });

  group('Widget behavior: re-localization & deduplication', () {
    testWidgets(
      'switching cvEnglish true <-> false re-localizes presets and preserves custom languages',
      (tester) async {
        final controller = TextEditingController(
          text: 'العربية: اللغة الأم | الإنجليزية: طليق | Deutsch: متوسط',
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _wrapApp(
            dark: false,
            localeCode: 'ar',
            child: LanguageEntriesField(
              controller: controller,
              cvEnglish: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('cv-languages-field')), findsOneWidget);
        expect(find.textContaining('العربية · اللغة الأم'), findsOneWidget);
        expect(find.textContaining('الإنجليزية · طليق'), findsOneWidget);
        expect(find.textContaining('Deutsch · متوسط'), findsOneWidget);

        // Switch CV output language to English (while keeping app locale Arabic
        // to verify it keys off cvEnglish, NOT app UI locale).
        await tester.pumpWidget(
          _wrapApp(
            dark: false,
            localeCode: 'ar',
            child: LanguageEntriesField(
              controller: controller,
              cvEnglish: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Arabic · Native'), findsOneWidget);
        expect(find.textContaining('English · Fluent'), findsOneWidget);
        expect(find.textContaining('Deutsch · Intermediate'), findsOneWidget);
        expect(
          controller.text,
          'Arabic: Native | English: Fluent | Deutsch: Intermediate',
        );

        // Switch back to Arabic.
        await tester.pumpWidget(
          _wrapApp(
            dark: false,
            localeCode: 'en',
            child: LanguageEntriesField(
              controller: controller,
              cvEnglish: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          controller.text,
          'العربية: اللغة الأم | الإنجليزية: طليق | Deutsch: متوسط',
        );
      },
    );

    testWidgets(
      'tapping starter chips, updating proficiency, and cross-language deduplication in UI',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _wrapApp(
            dark: false,
            localeCode: 'en',
            child: LanguageEntriesField(
              controller: controller,
              cvEnglish: true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Arabic (Native) starter chip.
        await tester.tap(find.byKey(const ValueKey('lang-starter-ar')));
        await tester.pumpAndSettle();
        expect(controller.text, 'Arabic: Native');

        // Open Add sheet and enter "العربية" as custom text with Fluent ->
        // must deduplicate with existing Arabic entry instead of duplicating!
        await tester.tap(find.byKey(const ValueKey('lang-add-button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('lang-custom-input')),
          'العربية',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('lang-level-fluent')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('lang-sheet-save')));
        await tester.pumpAndSettle();

        expect(controller.text, 'Arabic: Fluent');
        expect(
          find.byKey(const ValueKey('lang-entry-preset:ar')),
          findsOneWidget,
        );

        // Tap selected chip to change proficiency back to Native.
        await tester.tap(find.byKey(const ValueKey('lang-entry-preset:ar')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('lang-edit-level-native')));
        await tester.pumpAndSettle();
        expect(controller.text, 'Arabic: Native');

        // Remove chip -> returns to empty starter chips state.
        await tester.tap(find.byKey(const ValueKey('lang-remove-preset:ar')));
        await tester.pumpAndSettle();
        expect(controller.text, isEmpty);
        expect(find.byKey(const ValueKey('lang-starter-ar')), findsOneWidget);
      },
    );
  });

  group('WCAG AA contrast & 320px @ 2.0x scale zero overflow', () {
    for (final language in ['ar', 'en']) {
      for (final dark in [false, true]) {
        for (final grouped in [false, true]) {
          for (final state in ['empty', 'populated']) {
            final tag = '$language ${dark ? 'dark' : 'light'} '
                '${grouped ? 'grouped' : 'plain'} $state 320 x2.0';
            testWidgets('$tag: zero overflow & strict AA contrast',
                (tester) async {
              AppLocale.languageCode.value = language;
              tester.view.physicalSize = const Size(320, 1200);
              tester.view.devicePixelRatio = 1;
              tester.platformDispatcher.textScaleFactorTestValue = 2.0;
              addTearDown(tester.view.reset);
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );

              final cvEnglish = language == 'en';
              final controller = TextEditingController(
                text: state == 'empty'
                    ? ''
                    : 'Arabic: Native | English: Fluent | SuperLongCustomLanguageName: Professional',
              );
              addTearDown(controller.dispose);

              await tester.pumpWidget(
                _wrapApp(
                  dark: dark,
                  localeCode: language,
                  grouped: grouped,
                  child: LanguageEntriesField(
                    controller: controller,
                    cvEnglish: cvEnglish,
                  ),
                ),
              );
              await tester.pumpAndSettle();

              expect(tester.takeException(), isNull, reason: tag);
              expectAllTextAa(tag);

              // Also verify Add Language bottom sheet at 320px x2.0.
              if (!grouped && state == 'populated') {
                await tester.tap(find.byKey(const ValueKey('lang-add-button')));
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull, reason: '$tag sheet');
                expectAllTextAa('$tag sheet');
              }
            });
          }
        }
      }
    }
  });

  group('CvFormData projects_input & _hydrateLanguages fixes', () {
    test('preserves projects_input on edit and omits it when null/blank', () {
      const empty = CvFormData(language: 'en');
      expect(empty.toPayload().containsKey('projects_input'), isFalse);

      final cv = GeneratedCv.fromJson({
        'id': 42,
        'full_name': 'Faisal Al-Qahtani',
        'target_job_title': 'Backend Engineer',
        'language': 'en',
        'skills_input': 'Laravel, MySQL',
        'experience_input': 'Engineer | Acme | 01/2021 - Present',
        'education_input': 'BSc | KSU | 09/2016 - 06/2020',
        'projects_input': 'Sirati CV Builder — Built ATS scoring pipeline',
      });

      final hydrated = CvFormData.fromGeneratedCv(cv);
      expect(
        hydrated.projectsInput,
        'Sirati CV Builder — Built ATS scoring pipeline',
      );
      expect(
        hydrated.toPayload()['projects_input'],
        'Sirati CV Builder — Built ATS scoring pipeline',
      );

      // Draft round-trip preserves projectsInput.
      final draft = hydrated.toDraftJson(
        step: 1,
        savedAt: DateTime.utc(2026, 12, 13),
      );
      final restored = CvFormData.fromDraftJson(draft);
      expect(restored.projectsInput, hydrated.projectsInput);
      expect(restored.samePayloadAs(hydrated), isTrue);

      // Changing projectsInput breaks samePayloadAs & isIdentityOnlyChangeFrom.
      final withoutProjects = CvFormData(
        fullName: hydrated.fullName,
        targetJobTitle: hydrated.targetJobTitle,
        language: hydrated.language,
        skills: hydrated.skills,
        experience: hydrated.experience,
        education: hydrated.education,
      );
      expect(withoutProjects.samePayloadAs(hydrated), isFalse);
      expect(withoutProjects.isIdentityOnlyChangeFrom(hydrated), isFalse);
    });

    test('_hydrateLanguages prefers structured document languages formatted with pipe',
        () {
      final cvWithDoc = GeneratedCv.fromJson({
        'id': 7,
        'full_name': 'Sara',
        'target_job_title': 'Designer',
        'language': 'en',
        'languages_input': 'Arabic, English',
        'skills_input': 'Figma',
        'experience_input': 'Designer | Studio | 01/2022 - Present',
        'education_input': 'BA | PNU | 09/2017 - 06/2021',
        'document': {
          'schema_version': 1,
          'export_language': 'en',
          'languages': [
            {
              'name': {'ar': 'العربية', 'en': 'Arabic'},
              'level': {'ar': 'اللغة الأم', 'en': 'Native'},
            },
            {
              'name': {'ar': 'الإنجليزية', 'en': 'English'},
              'level': {'ar': 'طليق', 'en': 'Fluent'},
            },
          ],
        },
      });
      final hydrated = CvFormData.fromGeneratedCv(cvWithDoc);
      expect(hydrated.languages, 'Arabic: Native | English: Fluent');

      // Falls back to raw languages_input when document['languages'] is absent.
      final cvWithoutDoc = GeneratedCv.fromJson({
        'id': 8,
        'full_name': 'Sara',
        'target_job_title': 'Designer',
        'language': 'ar',
        'languages_input': 'العربية: اللغة الأم | الإنجليزية: طليق',
        'skills_input': 'Figma',
        'experience_input': 'Designer | Studio | 01/2022 - Present',
        'education_input': 'BA | PNU | 09/2017 - 06/2021',
      });
      expect(
        CvFormData.fromGeneratedCv(cvWithoutDoc).languages,
        'العربية: اللغة الأم | الإنجليزية: طليق',
      );
    });
  });
}
