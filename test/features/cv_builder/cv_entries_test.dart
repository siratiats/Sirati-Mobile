import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';

/// Texts the server parser is tested against (tests/Feature/
/// WizardEntriesContractTest.php). If the writer changes, both sides must.
const contractExperience = 'E-Commerce Specialist | Al-Dawaa | Al Khobar | 11/2025 - Present\n'
    '- Ran Google Ads campaigns across product categories\n'
    '- Raised ROAS by 30%\n'
    '\n'
    'مسؤول مبيعات | شركة النخبة | 03/2021 - 10/2025\n'
    '- إدارة حسابات كبار العملاء';
const contractEducation = 'بكالوريوس إدارة أعمال | جامعة الملك فيصل | 09/2015 - 06/2019\n'
    '- مرتبة الشرف الثانية';
const contractCertifications = '- Google Ads Search | Google | 05/2024\n'
    '- إدارة المشاريع الاحترافية | PMI';

void main() {
  group('writer contract', () {
    test('experience, education and certificates in the server shape', () {
      expect(
        serializeExperience(const [
          ExperienceEntry(
            title: 'E-Commerce Specialist',
            company: 'Al-Dawaa',
            location: 'Al Khobar',
            start: YearMonth(2025, 11),
            current: true,
            description:
                'Ran Google Ads campaigns across product categories\n• Raised ROAS by 30%',
          ),
          ExperienceEntry(),
          ExperienceEntry(
            title: 'مسؤول مبيعات',
            company: 'شركة النخبة',
            start: YearMonth(2021, 3),
            end: YearMonth(2025, 10),
            description: '- إدارة حسابات كبار العملاء\n\n',
          ),
        ], 'en'),
        contractExperience,
      );
      expect(
        serializeEducation(const [
          EducationEntry(
            degree: 'بكالوريوس إدارة أعمال',
            institution: 'جامعة الملك فيصل',
            start: YearMonth(2015, 9),
            end: YearMonth(2019, 6),
            details: 'مرتبة الشرف الثانية',
          ),
        ], 'ar'),
        contractEducation,
      );
      expect(
        serializeCertifications(const [
          CertificationEntry(
            name: 'Google Ads Search',
            issuer: 'Google',
            date: YearMonth(2024, 5),
          ),
          CertificationEntry(),
          CertificationEntry(name: 'إدارة المشاريع الاحترافية', issuer: 'PMI'),
        ]),
        contractCertifications,
      );
    });

    test('"Present" follows the CV language', () {
      for (final language in ['ar', 'en']) {
        final text = serializeExperience(const [
          ExperienceEntry(
            title: 'T',
            company: 'C',
            start: YearMonth(2020, 1),
            end: YearMonth(2021, 1),
            current: true,
            description: 'd',
          ),
        ], language);
        expect(text, contains('01/2020 - ${presentWord(language)}'));
        expect(text, isNot(contains('2021')),
            reason: 'a current job has no end date');
      }
    });
  });

  group('round trip', () {
    // Arbitrary entries — Arabic, Latin, mixed, separators inside fields,
    // month-less years, current jobs — survive write then read.
    final random = Random(20261025);
    const words = [
      'مهندس', 'Engineer', 'شركة', 'Acme', 'الرياض', 'Data', 'تحليل',
      'C++', 'R&D', 'ذ.م.م', 'Ltd.', '2nd', 'أول',
    ];
    String phrase([int max = 3]) => List.generate(
        1 + random.nextInt(max), (_) => words[random.nextInt(words.length)]).join(' ');
    YearMonth point() => YearMonth(
        1990 + random.nextInt(36), random.nextBool() ? 1 + random.nextInt(12) : null);

    for (var run = 0; run < 200; run++) {
      test('experience #$run', () {
        final entries = List.generate(1 + random.nextInt(4), (_) {
          final start = point();
          final current = random.nextInt(3) == 0;
          final title = random.nextInt(8) == 0 ? '${phrase()} | x' : phrase();
          return ExperienceEntry(
            title: title,
            company: phrase(),
            location: random.nextBool() ? phrase(2) : '',
            start: start,
            end: current ? null : YearMonth(start.year + random.nextInt(5), start.month),
            current: current,
            description: List.generate(1 + random.nextInt(3), (_) => phrase(6)).join('\n'),
          );
        });
        final language = random.nextBool() ? 'ar' : 'en';
        final text = serializeExperience(entries, language);
        final back = parseExperience(text);
        expect(back, hasLength(entries.length), reason: text);
        for (final (i, e) in entries.indexed) {
          expect(back[i].title, e.title.replaceAll(RegExp(r'\s*\|\s*'), ' / '),
              reason: text);
          expect(back[i].company, e.company, reason: text);
          expect(back[i].location, e.location, reason: text);
          expect(back[i].start, e.start, reason: text);
          expect(back[i].current, e.current, reason: text);
          expect(back[i].end, e.current ? null : e.end, reason: text);
          expect(back[i].description, e.description, reason: text);
        }
        expect(serializeExperience(back, language), text,
            reason: 'writing what was read changes nothing');
      });
    }

    for (var run = 0; run < 100; run++) {
      test('education and certificates #$run', () {
        final education = List.generate(1 + random.nextInt(3), (_) {
          final start = point();
          return EducationEntry(
            degree: phrase(),
            institution: phrase(),
            start: start,
            end: YearMonth(start.year + 1 + random.nextInt(5), start.month),
            details: random.nextBool() ? phrase(5) : '',
          );
        });
        final text = serializeEducation(education, 'ar');
        final back = parseEducation(text);
        expect(back, hasLength(education.length), reason: text);
        for (final (i, e) in education.indexed) {
          expect((back[i].degree, back[i].institution, back[i].start, back[i].end, back[i].details),
              (e.degree, e.institution, e.start, e.end, e.details),
              reason: text);
        }

        final certificates = List.generate(
          1 + random.nextInt(3),
          (_) => CertificationEntry(
            name: phrase(),
            issuer: random.nextBool() ? phrase(2) : '',
            date: random.nextBool() ? point() : null,
          ),
        );
        final certText = serializeCertifications(certificates);
        final certBack = parseCertifications(certText);
        expect(certBack, hasLength(certificates.length), reason: certText);
        for (final (i, e) in certificates.indexed) {
          expect((certBack[i].name, certBack[i].issuer, certBack[i].date),
              (e.name, e.issuer, e.date),
              reason: certText);
        }
      });
    }
  });

  group('reading other text', () {
    test('AI-style and hand-written headers still become entries', () {
      for (final (text, title, company, start, current) in [
        ('Engineer — Acme — 2020 - 2022\n- Built APIs.', 'Engineer', 'Acme', const YearMonth(2020), false),
        ('محاسب، شركة الأفق، مارس 2019 - حتى الآن\nإعداد القوائم', 'محاسب', 'شركة الأفق', const YearMonth(2019, 3), true),
        ('## Analyst | Beta | Jan 2018 to Dec 2019', 'Analyst', 'Beta', const YearMonth(2018, 1), false),
      ]) {
        final [entry] = parseExperience(text);
        expect((entry.title, entry.company, entry.start, entry.current),
            (title, company, start, current),
            reason: text);
      }
    });

    test('free text without a header is kept whole, never dropped', () {
      const old = 'I worked at a company doing marketing.\nAlso some sales.';
      final [entry] = parseExperience(old);
      expect(entry.title, isEmpty);
      expect(entry.description, old);
      expect(experienceProblems(entry), contains(EntryProblem.missingTitle));
    });

    test('an appended achievement joins the last job', () {
      const text = '$contractExperience\nAchieved 20% growth by doing X';
      final entries = parseExperience(text);
      expect(entries, hasLength(2));
      expect(entries.last.description.split('\n').last,
          'Achieved 20% growth by doing X');
    });

    test('blank and whitespace text has no entries', () {
      for (final text in ['', '  ', '\n\n']) {
        expect(parseExperience(text), isEmpty);
        expect(parseEducation(text), isEmpty);
        expect(parseCertifications(text), isEmpty);
      }
    });
  });

  group('H2: partial entries without dates, commas, or pipes', () {
    test('second dateless entry never collapses into previous job description',
        () {
      const entries = [
        ExperienceEntry(
          title: 'Backend Developer',
          company: 'Acme',
          location: 'Riyadh',
          start: YearMonth(2021, 3),
          current: true,
          description: 'Built APIs',
        ),
        ExperienceEntry(
          title: 'Senior Accountant',
          company: 'Aramco',
        ),
        ExperienceEntry(
          title: 'Lead Analyst',
        ),
      ];
      for (final lang in ['en', 'ar']) {
        final serialized = serializeExperience(entries, lang);
        final parsed = parseExperience(serialized);
        expect(parsed, hasLength(3), reason: serialized);
        expect(parsed[0].title, 'Backend Developer');
        expect(parsed[0].description, 'Built APIs');
        expect(parsed[1].title, 'Senior Accountant');
        expect(parsed[1].company, 'Aramco');
        expect(parsed[1].start, isNull);
        expect(parsed[2].title, 'Lead Analyst');
        expect(parsed[2].company, isEmpty);
      }
    });

    test('arbitrary partial experience & education round-trip across dates/commas/pipes',
        () {
      final rng = Random(20261212);
      const titles = [
        'Senior Accountant',
        'VP, Engineering',
        'محاسب، أول',
        'Lead — Ops',
        'Dev | Platform',
        '',
      ];
      const orgs = ['Aramco', 'Acme, Inc.', 'شركة الأفق، جدة', ''];
      const locs = ['Riyadh', 'Al Khobar, SA', 'الرياض', ''];

      for (var run = 0; run < 150; run++) {
        final count = 1 + rng.nextInt(4);
        final exp = List.generate(count, (_) {
          final hasStart = rng.nextBool();
          final start = hasStart
              ? YearMonth(1995 + rng.nextInt(30),
                  rng.nextBool() ? 1 + rng.nextInt(12) : null)
              : null;
          final current = hasStart && rng.nextBool();
          final end = (hasStart && !current)
              ? YearMonth(start!.year + rng.nextInt(4), start.month)
              : null;
          var candidate = ExperienceEntry(
            title: titles[rng.nextInt(titles.length)],
            company: orgs[rng.nextInt(orgs.length)],
            location: locs[rng.nextInt(locs.length)],
            start: start,
            end: end,
            current: current,
            description: rng.nextBool() ? 'Delivered project X' : '',
          );
          if (candidate.isBlank) {
            candidate = const ExperienceEntry(title: 'Analyst');
          }
          return candidate;
        });

        final lang = rng.nextBool() ? 'en' : 'ar';
        final text = serializeExperience(exp, lang);
        final back = parseExperience(text);
        expect(back, hasLength(exp.length), reason: 'run=$run\n$text');
        for (var i = 0; i < exp.length; i++) {
          expect(
            back[i].title,
            exp[i].title.replaceAll(RegExp(r'\s*\|\s*'), ' / ').trim(),
            reason: 'run=$run i=$i\n$text',
          );
          expect(back[i].company, exp[i].company, reason: 'run=$run i=$i\n$text');
          expect(back[i].location, exp[i].location, reason: 'run=$run i=$i\n$text');
          expect(back[i].start, exp[i].start, reason: 'run=$run i=$i\n$text');
          expect(back[i].description, exp[i].description,
              reason: 'run=$run i=$i\n$text');
        }
        // Idempotent second round-trip
        expect(serializeExperience(back, lang), text,
            reason: 'run=$run idempotency');

        final eduCount = 1 + rng.nextInt(3);
        final edu = List.generate(eduCount, (_) {
          final hasStart = rng.nextBool();
          final start = hasStart ? const YearMonth(2016, 9) : null;
          var candidate = EducationEntry(
            degree: titles[rng.nextInt(titles.length)],
            institution: orgs[rng.nextInt(orgs.length)],
            start: start,
            end: hasStart ? const YearMonth(2020, 6) : null,
            details: rng.nextBool() ? 'Honors' : '',
          );
          if (candidate.isBlank) {
            candidate = const EducationEntry(degree: 'BSc');
          }
          return candidate;
        });
        final eduText = serializeEducation(edu, lang);
        final eduBack = parseEducation(eduText);
        expect(eduBack, hasLength(edu.length), reason: 'edu run=$run\n$eduText');
        for (var i = 0; i < edu.length; i++) {
          expect(
            eduBack[i].degree,
            edu[i].degree.replaceAll(RegExp(r'\s*\|\s*'), ' / ').trim(),
          );
          expect(eduBack[i].institution, edu[i].institution);
          expect(eduBack[i].start, edu[i].start);
          expect(eduBack[i].details, edu[i].details);
        }
      }
    });

    test('parseYearMonth parses ISO YYYY-MM and YYYY-MM-DD dates', () {
      expect(parseYearMonth('2021-03'), const YearMonth(2021, 3));
      expect(parseYearMonth('2024-12-05'), const YearMonth(2024, 12));
      expect(parseYearMonth('2022-01T00:00:00Z'), const YearMonth(2022, 1));
    });

    test('certifications with commas keep full name intact', () {
      const certs = [
        CertificationEntry(name: 'Six Sigma, Green Belt'),
        CertificationEntry(name: 'AWS, SAA', issuer: 'Amazon', date: YearMonth(2024, 5)),
        CertificationEntry(issuer: 'PMI'),
      ];
      final back = parseCertifications(serializeCertifications(certs));
      expect(back, hasLength(3));
      expect(back[0].name, 'Six Sigma, Green Belt');
      expect(back[0].issuer, isEmpty);
      expect(back[1].name, 'AWS, SAA');
      expect(back[1].issuer, 'Amazon');
      expect(back[1].date, const YearMonth(2024, 5));
      expect(back[2].name, isEmpty);
      expect(back[2].issuer, 'PMI');
    });
  });

  test('problems: each missing piece is named, complete entries pass', () {
    const complete = ExperienceEntry(
      title: 't',
      company: 'c',
      start: YearMonth(2020, 1),
      end: YearMonth(2020, 1),
      description: 'd',
    );
    expect(experienceProblems(complete), isEmpty);
    expect(experienceProblems(complete.copyWith(current: true, clearEnd: true)),
        isEmpty);
    expect(experienceProblems(complete.copyWith(title: ' ')),
        {EntryProblem.missingTitle});
    expect(experienceProblems(complete.copyWith(company: '')),
        {EntryProblem.missingOrganisation});
    expect(experienceProblems(complete.copyWith(clearEnd: true)),
        {EntryProblem.missingEnd});
    expect(experienceProblems(complete.copyWith(end: const YearMonth(2019, 12))),
        {EntryProblem.endBeforeStart});
    expect(experienceProblems(complete.copyWith(description: '\n')),
        {EntryProblem.missingDescription});
    expect(experienceProblems(const ExperienceEntry(title: 't', company: 'c', description: 'd')),
        contains(EntryProblem.missingStart));
    expect(certificationProblems(const CertificationEntry()), isEmpty,
        reason: 'certificates are optional');
    expect(certificationProblems(const CertificationEntry(issuer: 'x')),
        {EntryProblem.missingTitle});
  });
}
