import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/l10n/remote_l10n_models.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/shared/models/generated_cv.dart';

/// Field setters by name so invariants can be checked for every field
/// instead of for hand-picked examples.
const _fieldNames = [
  'fullName',
  'email',
  'phone',
  'linkedin',
  'location',
  'languages',
  'targetJobTitle',
  'jobDescription',
  'summary',
  'skills',
  'experience',
  'education',
  'certifications',
];

CvFormData _withField(String name, String value, {String language = 'ar'}) =>
    switch (name) {
      'fullName' => CvFormData(fullName: value, language: language),
      'email' => CvFormData(email: value, language: language),
      'phone' => CvFormData(phone: value, language: language),
      'linkedin' => CvFormData(linkedin: value, language: language),
      'location' => CvFormData(location: value, language: language),
      'languages' => CvFormData(languages: value, language: language),
      'targetJobTitle' => CvFormData(targetJobTitle: value, language: language),
      'jobDescription' => CvFormData(jobDescription: value, language: language),
      'summary' => CvFormData(summary: value, language: language),
      'skills' => CvFormData(skills: value, language: language),
      'experience' => CvFormData(experience: value, language: language),
      'education' => CvFormData(education: value, language: language),
      'certifications' => CvFormData(certifications: value, language: language),
      _ => throw ArgumentError(name),
    };

const _samples = [
  'Salem Sayer',
  'سالم سيار',
  '  padded  ',
  'Line one\nLine two\n- bullet',
  'Laravel، PHP، REST APIs',
  'مطوّر Laravel Backend — 2022 حتى الآن',
  '😀 emoji and ‏ RLM mark',
];

const _blanks = ['', ' ', '\n', '\t \n  '];

void main() {
  final savedAt = DateTime.utc(2026, 9, 22, 10, 30);

  group('draft round-trip', () {
    test('every field survives toDraftJson -> fromDraftJson unchanged', () {
      for (final name in _fieldNames) {
        for (final value in [..._samples, ..._blanks]) {
          for (final lang in ['ar', 'en']) {
            final data = _withField(name, value, language: lang);
            final json = data.toDraftJson(step: 2, savedAt: savedAt);
            final back = CvFormData.fromDraftJson(json);
            expect(
              back.toDraftJson(step: 2, savedAt: savedAt),
              json,
              reason: '$name=${value.codeUnits} lang=$lang',
            );
          }
        }
      }
    });

    test('corrupted drafts degrade to an empty form instead of throwing', () {
      final corrupted = <Map<String, dynamic>>[
        {},
        {'full_name': null, 'email': 42, 'step': 'x', 'language': 7},
        {
          'skills_input': ['a', 'b'],
          'education_input': {'k': 'v'}
        },
      ];
      for (final json in corrupted) {
        expect(() => CvFormData.fromDraftJson(json), returnsNormally);
        expect(
          () => CvFormData.stepFromDraftJson(json, stepCount: 4),
          returnsNormally,
        );
      }
    });
  });

  group('language', () {
    test('unreadable codes give "ar"; any code follows its fallback chain', () {
      for (final raw in ['', '  ', '!!', '9x', null, 0, true]) {
        final data = CvFormData.fromDraftJson({'language': raw});
        expect(data.language, 'ar', reason: 'raw=$raw');
      }
      for (final raw in ['ar', 'AR', 'en', 'En', 'fr', 'pt_BR', 'english']) {
        final data = CvFormData.fromDraftJson({'language': raw});
        expect(
          data.language,
          AppLocale.baseLanguageOf(normalizeLanguageCode(raw)!),
          reason: 'raw=$raw',
        );
        expect(bundledLanguageCodes, contains(data.language));
      }
    });
  });

  group('stepFromDraftJson', () {
    test('always lands inside 0..stepCount-1', () {
      final raws = <Object?>[
        -100,
        -1,
        0,
        1,
        2,
        3,
        4,
        99,
        '2',
        '-5',
        '999',
        'abc',
        null,
        2.7,
      ];
      for (var count = 1; count <= 6; count++) {
        for (final raw in raws) {
          final step =
              CvFormData.stepFromDraftJson({'step': raw}, stepCount: count);
          expect(step, inInclusiveRange(0, count - 1),
              reason: 'raw=$raw count=$count');
        }
      }
    });
  });

  group('hasContent', () {
    test('false when every field is blank, regardless of language', () {
      for (final blank in _blanks) {
        for (final name in _fieldNames) {
          expect(_withField(name, blank).hasContent, isFalse);
          expect(_withField(name, blank, language: 'en').hasContent, isFalse);
        }
      }
      expect(const CvFormData(language: 'en').hasContent, isFalse);
    });

    test('true when any single field has real text', () {
      for (final name in _fieldNames) {
        for (final value in _samples) {
          expect(_withField(name, value).hasContent, isTrue,
              reason: '$name=$value');
        }
      }
    });
  });

  group('toPayload', () {
    const optional = {
      'email': 'email',
      'phone': 'phone',
      'linkedin': 'linkedin',
      'location': 'location',
      'languages': 'languages_input',
      'jobDescription': 'job_description_input',
      'summary': 'summary_input',
      'certifications': 'certifications_input',
    };
    const required = {
      'fullName': 'full_name',
      'targetJobTitle': 'target_job_title',
      'skills': 'skills_input',
      'experience': 'experience_input',
      'education': 'education_input',
    };

    test('blank optional fields are sent as null, never as whitespace', () {
      for (final entry in optional.entries) {
        for (final blank in _blanks) {
          final payload = _withField(entry.key, blank).toPayload();
          expect(payload[entry.value], isNull, reason: entry.key);
        }
      }
    });

    test('every text value is trimmed and otherwise unchanged', () {
      for (final entry in {...optional, ...required}.entries) {
        for (final value in _samples) {
          final payload = _withField(entry.key, value).toPayload();
          expect(payload[entry.value], value.trim(), reason: entry.key);
        }
      }
    });

    test('carries the language and exactly the API keys', () {
      final payload = const CvFormData(language: 'en').toPayload();
      expect(payload['language'], 'en');
      expect(payload.keys.toSet(), {
        ...optional.values,
        ...required.values,
        'language',
        'is_fresh_graduate',
      });
    });
  });

  group('H1: fromGeneratedCv document hydration', () {
    test('falls back cleanly to scalar *_input when document is absent', () {
      final cv = GeneratedCv.fromJson({
        'id': 1,
        'full_name': 'Salem',
        'target_job_title': 'Engineer',
        'language': 'en',
        'skills_input': 'Dart, Flutter',
        'experience_input': 'Dev | Acme | 01/2021 - Present\n- Built app',
        'education_input': 'BSc | KSU | 09/2016 - 06/2020',
        'certifications_input': '- AWS | Amazon | 05/2024',
      });
      final data = CvFormData.fromGeneratedCv(cv);
      expect(data.experience, cv.experienceInput);
      expect(data.education, cv.educationInput);
      expect(data.certifications, cv.certificationsInput);
      expect(data.skills, 'Dart, Flutter');
    });

    test(
        'hydrates multi-job dates, locations, degrees, certs, and skills from document when legacy inputs lost structure',
        () {
      final cv = GeneratedCv.fromJson({
        'id': 2,
        'full_name': 'Noura Al-Harbi',
        'target_job_title': 'Product Manager',
        'location': null,
        'summary_input': null,
        'language': 'en',
        // Legacy snapshot style: stripped pipes and dates!
        'experience_input':
            'Product Manager\nTamara\nLed checkout\n\nAnalyst\nSTC\nBuilt reports',
        'education_input': 'BSc\nKing Saud University',
        'certifications_input': 'PMP\nPMI',
        'skills_input': '',
        'document': {
          'schema_version': 1,
          'export_language': 'en',
          'personal': {
            'full_name': {'ar': '', 'en': 'Noura Al-Harbi'},
            'headline': {'ar': '', 'en': 'Product Manager'},
            'email': 'noura@example.com',
            'phone': '+966500000000',
            'linkedin': null,
            'location': {'ar': '', 'en': 'Riyadh'},
          },
          'summary': {'ar': '', 'en': 'Product leader in fintech.'},
          'experience': [
            {
              'title': {'ar': '', 'en': 'Product Manager'},
              'company': {'ar': '', 'en': 'Tamara'},
              'location': {'ar': '', 'en': 'Riyadh'},
              'start_date': '2022-04',
              'end_date': null,
              'is_current': true,
              'bullets': [
                {'ar': '', 'en': 'Led checkout'},
              ],
              'narrative': {'ar': '', 'en': ''},
            },
            {
              'title': {'ar': '', 'en': 'Analyst'},
              'company': {'ar': '', 'en': 'STC'},
              'location': {'ar': '', 'en': 'Jeddah'},
              'start_date': '01/2019',
              'end_date': '03/2022',
              'is_current': false,
              'bullets': [
                {'ar': '', 'en': 'Built reports'},
              ],
              'narrative': {'ar': '', 'en': ''},
            },
          ],
          'education': [
            {
              'degree': {'ar': '', 'en': 'BSc'},
              'field_of_study': {'ar': '', 'en': 'Computer Science'},
              'institution': {'ar': '', 'en': 'King Saud University'},
              'start_date': '2014-09',
              'graduation_date': '2018-06',
              'narrative': {'ar': '', 'en': 'First class honors'},
            },
          ],
          'certifications': [
            {
              'name': {'ar': '', 'en': 'PMP'},
              'authority': {'ar': '', 'en': 'PMI'},
              'issue_date': '2023-08',
              'narrative': {'ar': '', 'en': ''},
            },
          ],
          'skills': [
            {'name': {'ar': '', 'en': 'Product Strategy'}},
            {'name': {'ar': '', 'en': 'SQL'}},
          ],
        },
      });

      final data = CvFormData.fromGeneratedCv(cv);
      expect(data.location, 'Riyadh');
      expect(data.summary, 'Product leader in fintech.');
      expect(data.skills, 'Product Strategy, SQL');

      final exp = parseExperience(data.experience);
      expect(exp, hasLength(2));
      expect(exp[0].title, 'Product Manager');
      expect(exp[0].company, 'Tamara');
      expect(exp[0].location, 'Riyadh');
      expect(exp[0].start, const YearMonth(2022, 4));
      expect(exp[0].current, isTrue);
      expect(exp[1].title, 'Analyst');
      expect(exp[1].company, 'STC');
      expect(exp[1].location, 'Jeddah');
      expect(exp[1].start, const YearMonth(2019, 1));
      expect(exp[1].end, const YearMonth(2022, 3));

      final edu = parseEducation(data.education);
      expect(edu, hasLength(1));
      expect(edu[0].degree, 'BSc - Computer Science');
      expect(edu[0].institution, 'King Saud University');
      expect(edu[0].start, const YearMonth(2014, 9));
      expect(edu[0].end, const YearMonth(2018, 6));
      expect(edu[0].details, 'First class honors');

      final certs = parseCertifications(data.certifications);
      expect(certs, hasLength(1));
      expect(certs[0].name, 'PMP');
      expect(certs[0].issuer, 'PMI');
      expect(certs[0].date, const YearMonth(2023, 8));
    });
  });

  group('H3: samePayloadAs and isIdentityOnlyChangeFrom', () {
    const base = CvFormData(
      fullName: 'Salem',
      email: 'salem@example.com',
      phone: '+966500000001',
      location: 'Riyadh',
      targetJobTitle: 'Developer',
      summary: 'Summary',
      skills: 'Dart',
      experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
      education: 'BSc | KSU | 09/2015 - 06/2019',
      language: 'en',
    );

    test('samePayloadAs ignores leading/trailing whitespace differences', () {
      const padded = CvFormData(
        fullName: '  Salem  ',
        email: ' salem@example.com ',
        phone: '+966500000001',
        location: 'Riyadh ',
        targetJobTitle: 'Developer',
        summary: 'Summary',
        skills: 'Dart',
        experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
        education: 'BSc | KSU | 09/2015 - 06/2019',
        language: 'en',
      );
      expect(padded.samePayloadAs(base), isTrue);
      expect(padded.isIdentityOnlyChangeFrom(base), isFalse);
    });

    test('isIdentityOnlyChangeFrom is true only when identity changes and content matches',
        () {
      for (final identityField in [
        'fullName',
        'email',
        'phone',
        'linkedin',
        'location',
        'targetJobTitle',
      ]) {
        final modified = switch (identityField) {
          'fullName' => const CvFormData(
              fullName: 'Salem Updated',
              email: 'salem@example.com',
              phone: '+966500000001',
              location: 'Riyadh',
              targetJobTitle: 'Developer',
              summary: 'Summary',
              skills: 'Dart',
              experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
              education: 'BSc | KSU | 09/2015 - 06/2019',
              language: 'en',
            ),
          'email' => const CvFormData(
              fullName: 'Salem',
              email: 'new@example.com',
              phone: '+966500000001',
              location: 'Riyadh',
              targetJobTitle: 'Developer',
              summary: 'Summary',
              skills: 'Dart',
              experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
              education: 'BSc | KSU | 09/2015 - 06/2019',
              language: 'en',
            ),
          'phone' => const CvFormData(
              fullName: 'Salem',
              email: 'salem@example.com',
              phone: '+966599999999',
              location: 'Riyadh',
              targetJobTitle: 'Developer',
              summary: 'Summary',
              skills: 'Dart',
              experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
              education: 'BSc | KSU | 09/2015 - 06/2019',
              language: 'en',
            ),
          'linkedin' => const CvFormData(
              fullName: 'Salem',
              email: 'salem@example.com',
              phone: '+966500000001',
              linkedin: 'https://linkedin.com/in/salem',
              location: 'Riyadh',
              targetJobTitle: 'Developer',
              summary: 'Summary',
              skills: 'Dart',
              experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
              education: 'BSc | KSU | 09/2015 - 06/2019',
              language: 'en',
            ),
          'location' => const CvFormData(
              fullName: 'Salem',
              email: 'salem@example.com',
              phone: '+966500000001',
              location: 'Jeddah',
              targetJobTitle: 'Developer',
              summary: 'Summary',
              skills: 'Dart',
              experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
              education: 'BSc | KSU | 09/2015 - 06/2019',
              language: 'en',
            ),
          _ => const CvFormData(
              fullName: 'Salem',
              email: 'salem@example.com',
              phone: '+966500000001',
              location: 'Riyadh',
              targetJobTitle: 'Senior Developer',
              summary: 'Summary',
              skills: 'Dart',
              experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
              education: 'BSc | KSU | 09/2015 - 06/2019',
              language: 'en',
            ),
        };
        expect(modified.isIdentityOnlyChangeFrom(base), isTrue,
            reason: identityField);
      }

      const contentChanged = CvFormData(
        fullName: 'Salem',
        email: 'salem@example.com',
        phone: '+966599999999',
        location: 'Riyadh',
        targetJobTitle: 'Developer',
        summary: 'New Summary',
        skills: 'Dart',
        experience: 'Dev | Co | 01/2020 - Present\n- Built apps',
        education: 'BSc | KSU | 09/2015 - 06/2019',
        language: 'en',
      );
      expect(contentChanged.isIdentityOnlyChangeFrom(base), isFalse);
    });
  });
}
