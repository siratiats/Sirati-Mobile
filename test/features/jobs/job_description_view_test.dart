import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_description_view.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';

import '../../support/contrast_probe.dart';

void main() {
  tearDown(() => AppLocale.languageCode.value = 'ar');

  group('parseJobDescription', () {
    test('returns empty list for empty and whitespace-only inputs', () {
      for (final input in ['', '   ', '\n\n\t  \r\n']) {
        expect(parseJobDescription(input), isEmpty);
      }
    });

    test('parses headings h1-h4, unordered/numbered bullets, and paragraphs',
        () {
      const input = '''
# Overview
We are hiring a **Senior Engineer**.
Join our Riyadh team.

## Requirements
- 5+ years of **Flutter**
* Production **Laravel** APIs
• Clean architecture

### Steps
1. Submit CV
2. Technical interview
12. Final offer

##### Not a heading level
#MissingSpace is paragraph text.
''';

      final blocks = parseJobDescription(input);
      expect(
        blocks,
        equals([
          const JobDescHeading('Overview'),
          const JobDescParagraph(
            'We are hiring a **Senior Engineer**.\nJoin our Riyadh team.',
          ),
          const JobDescHeading('Requirements'),
          const JobDescBullet('5+ years of **Flutter**'),
          const JobDescBullet('Production **Laravel** APIs'),
          const JobDescBullet('Clean architecture'),
          const JobDescHeading('Steps'),
          const JobDescBullet('Submit CV', marker: '1.'),
          const JobDescBullet('Technical interview', marker: '2.'),
          const JobDescBullet('Final offer', marker: '12.'),
          const JobDescParagraph(
            '##### Not a heading level\n#MissingSpace is paragraph text.',
          ),
        ]),
      );
    });

    test('normalizes legacy single-pass HTML tags and entities', () {
      const html = '''
<h1>Role Summary</h1>
<p>We&nbsp;build <strong>reliable</strong> &amp; <b>fast</b> apps.</p>
<p>Line one<br/>Line two &quot;quoted&quot; &amp; &#39;single&#39;.</p>
<ul>
  <li><p>Build <strong>Flutter</strong> UIs</p></li>
  <li>Review &lt;code&gt; &amp; PRs</li>
</ul>
<h4>Perks</h4>
<div><span>Remote-friendly</span></div>
''';

      final blocks = parseJobDescription(html);
      expect(
        blocks,
        equals([
          const JobDescHeading('Role Summary'),
          const JobDescParagraph('We build **reliable** & **fast** apps.'),
          const JobDescParagraph("Line one\nLine two \"quoted\" & 'single'."),
          const JobDescBullet('Build **Flutter** UIs'),
          const JobDescBullet('Review & PRs'),
          const JobDescHeading('Perks'),
          const JobDescParagraph('Remote-friendly'),
        ]),
      );
    });

    test('normalizes double-encoded legacy HTML across up to 2 passes', () {
      const doubleEncoded =
          '&amp;lt;h2&amp;gt;المهام&amp;lt;/h2&amp;gt;'
          '&amp;lt;p&amp;gt;تطوير &amp;lt;strong&amp;gt;Flutter&amp;lt;/strong&amp;gt;&amp;nbsp;APIs&amp;lt;/p&amp;gt;'
          '&amp;lt;ul&amp;gt;&amp;lt;li&amp;gt;خبرة سنتين&amp;lt;/li&amp;gt;&amp;lt;/ul&amp;gt;';

      final blocks = parseJobDescription(doubleEncoded);
      expect(
        blocks,
        equals([
          const JobDescHeading('المهام'),
          const JobDescParagraph('تطوير **Flutter** APIs'),
          const JobDescBullet('خبرة سنتين'),
        ]),
      );
    });

    test('preserves comparison operators that are not HTML tags', () {
      const raw = 'Experience > 3 years and travel < 10% per quarter.';
      expect(
        parseJobDescription(raw),
        equals([const JobDescParagraph(raw)]),
      );
    });
  });

  group('parseInlineBoldSpans', () {
    test('returns empty list for empty string and single span for plain text',
        () {
      expect(parseInlineBoldSpans(''), isEmpty);
      expect(
        parseInlineBoldSpans('Plain copy 2 * 3 = 6'),
        equals([const TextSpan(text: 'Plain copy 2 * 3 = 6')]),
      );
    });

    test('parses balanced bold spans and strips stray unclosed markers', () {
      final cases = <String, List<(String, FontWeight?)>>{
        '**Bold**': [('Bold', FontWeight.w700)],
        'Start **mid** end': [
          ('Start ', null),
          ('mid', FontWeight.w700),
          (' end', null),
        ],
        '**A****B**': [
          ('A', FontWeight.w700),
          ('B', FontWeight.w700),
        ],
        'We need **Flutter devs': [
          ('We need ', null),
          ('Flutter devs', null),
        ],
        '**First** and **unclosed': [
          ('First', FontWeight.w700),
          (' and ', null),
          ('unclosed', null),
        ],
        'Empty **** test': [
          ('Empty ', null),
          (' test', null),
        ],
        '**': [],
      };

      for (final MapEntry(key: input, value: expected) in cases.entries) {
        final spans = parseInlineBoldSpans(input);
        final actual = [
          for (final s in spans) (s.text ?? '', s.style?.fontWeight),
        ];
        expect(actual, equals(expected), reason: 'input="$input"');
        final joined = spans.map((s) => s.text ?? '').join();
        expect(joined.contains('**'), isFalse, reason: 'input="$input"');
      }
    });
  });

  group('JobDescriptionView widget', () {
    Widget host({
      required String body,
      required String postLanguage,
      required String appLanguage,
      required bool dark,
    }) {
      AppLocale.languageCode.value = appLanguage;
      final arabicApp = appLanguage == 'ar';
      return MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: arabicApp)
            : AppTheme.lightFor(arabic: arabicApp),
        locale: Locale(appLanguage),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: GroupedSurface(
          child: Scaffold(
            body: SelectionArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AppListSection(
                    header: 'Description',
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AppListSection.rowPadding),
                        child: JobDescriptionView(
                          body: body,
                          language: postLanguage,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    const sampleByLang = <String, String>{
      'en': '''
## About the Role
Build **high-impact** mobile products using **Flutter** and Dart.

### Responsibilities
- Architect scalable **state management**
* Collaborate with **Backend** teams
1. Write unit and widget tests
''',
      'ar': '''
## عن الوظيفة
تطوير تطبيقات **Flutter** حديثة ومتكاملة مع **Laravel** APIs.

### المتطلبات
- خبرة في **Dart** وبناء واجهات RTL
• العمل ضمن فريق **Agile**
1. إرسال السيرة الذاتية
''',
    };

    for (final appLang in ['en', 'ar']) {
      for (final postLang in ['en', 'ar']) {
        for (final dark in [false, true]) {
          final label = 'app=$appLang post=$postLang ${dark ? 'dark' : 'light'}';

          testWidgets('renders headings, bullets, bold, BiDi, and strict AA ($label)',
              (tester) async {
            tester.view.physicalSize = const Size(800, 2000);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await tester.pumpWidget(
              host(
                body: sampleByLang[postLang]!,
                postLanguage: postLang,
                appLanguage: appLang,
                dark: dark,
              ),
            );
            await tester.pumpAndSettle();

            final expectedDir =
                postLang == 'en' ? TextDirection.ltr : TextDirection.rtl;

            // Directionality matches post language, independent of app language.
            final viewFinder = find.byType(JobDescriptionView);
            final dirWidget = tester.widget<Directionality>(
              find
                  .descendant(
                    of: viewFinder,
                    matching: find.byType(Directionality),
                  )
                  .first,
            );
            expect(dirWidget.textDirection, expectedDir);

            // Headings carry Semantics(header: true).
            final headingSemantics = tester.widgetList<Semantics>(
              find.descendant(
                of: viewFinder,
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.header == true,
                ),
              ),
            );
            expect(headingSemantics.length, 2);

            // Bullet markers are excluded from semantics & numbered markers stay LTR.
            final numberedMarker = find.descendant(
              of: viewFinder,
              matching: find.text('1.'),
            );
            expect(numberedMarker, findsOneWidget);
            expect(
              tester.widget<Text>(numberedMarker).textDirection,
              TextDirection.ltr,
            );
            expect(
              find.ancestor(
                of: numberedMarker,
                matching: find.byType(ExcludeSemantics),
              ),
              findsOneWidget,
            );

            // Paragraphs & bullets keep post-language TextDirection on RenderParagraph.
            final richTexts = find.descendant(
              of: viewFinder,
              matching: find.byWidgetPredicate(
                (w) => w is Text && w.textSpan != null,
              ),
            );
            expect(richTexts, findsNWidgets(3));
            for (final e in richTexts.evaluate()) {
              final p = paragraphOf(e.findRenderObject()!);
              expect(p.textDirection, expectedDir);
              expect(p.text.toPlainText().contains('**'), isFalse);
            }

            final plainBullet = find.descendant(
              of: viewFinder,
              matching: find.text(
                postLang == 'en'
                    ? 'Write unit and widget tests'
                    : 'إرسال السيرة الذاتية',
              ),
            );
            expect(plainBullet, findsOneWidget);
            expect(tester.widget<Text>(plainBullet).textDirection, expectedDir);
            expect(
              paragraphOf(tester.renderObject(plainBullet)).textDirection,
              expectedDir,
            );

            // Strict WCAG AA contrast across every painted Text (headings,
            // markers, bullets, bold spans, paragraphs).
            expectAllTextAa('JobDescriptionView $label');
          });
        }
      }
    }

    testWidgets('empty body renders SizedBox.shrink without error',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          home: const Scaffold(
            body: JobDescriptionView(body: '   \n  ', language: 'en'),
          ),
        ),
      );
      expect(find.byType(Text), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
