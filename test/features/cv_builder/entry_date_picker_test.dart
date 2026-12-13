import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/entry_cards.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/entry_list_field.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';

void main() {
  Future<void> pumpHarness(
    WidgetTester tester, {
    required String uiLocale,
    required Widget child,
  }) async {
    AppLocale.languageCode.value = uiLocale;
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final english = uiLocale == 'en';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightFor(arabic: !english),
        locale: Locale(uiLocale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<int> readDropdownYears(WidgetTester tester) {
    final dropdown = tester.widget<DropdownButton<int>>(
      find.descendant(
        of: find.byKey(const ValueKey('month-year-year')),
        matching: find.byType(DropdownButton<int>),
      ),
    );
    final items = dropdown.items ?? const <DropdownMenuItem<int>>[];
    return [for (final item in items) item.value!];
  }

  group('MonthYearPicker out-of-range years', () {
    for (final testYear in [1952, DateTime.now().year + 3, DateTime.now().year + 15]) {
      testWidgets('opens without crashing for out-of-range year $testYear',
          (tester) async {
        YearMonth? picked;
        await pumpHarness(
          tester,
          uiLocale: 'en',
          child: MonthYearButton(
            key: const ValueKey('date-btn'),
            label: 'Date',
            value: YearMonth(testYear, 6),
            english: true,
            onChanged: (v) => picked = v,
          ),
        );

        await tester.tap(find.byType(OutlinedButton));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final years = readDropdownYears(tester);
        expect(years, contains(testYear));
        // Strictly descending with no duplicates.
        for (var i = 1; i < years.length; i++) {
          expect(years[i - 1], greaterThan(years[i]));
        }

        await tester.tap(find.byKey(const ValueKey('month-year-done')));
        await tester.pumpAndSettle();
        expect(picked, YearMonth(testYear, 6));
      });
    }
  });

  group('Year bounds per section', () {
    testWidgets('work experience caps at current year while education allows +6',
        (tester) async {
      final nowYear = DateTime.now().year;
      final expController = TextEditingController();
      final eduController = TextEditingController();
      addTearDown(expController.dispose);
      addTearDown(eduController.dispose);

      await pumpHarness(
        tester,
        uiLocale: 'en',
        child: Column(
          children: [
            EntryListField<ExperienceEntry>(
              key: const ValueKey('exp-list'),
              controller: expController,
              english: true,
              autovalidateMode: AutovalidateMode.disabled,
              parse: parseExperience,
              serialize: (e) => serializeExperience(e, 'en'),
              problems: experienceProblems,
              blank: const ExperienceEntry(),
              isBlank: (e) => e.isBlank,
              addLabel: 'Add job',
              cardBuilder: (context, entry, onChanged, problems) =>
                  experienceCard(context, entry, onChanged, problems,
                      english: true),
            ),
            EntryListField<EducationEntry>(
              key: const ValueKey('edu-list'),
              controller: eduController,
              english: true,
              autovalidateMode: AutovalidateMode.disabled,
              parse: parseEducation,
              serialize: (e) => serializeEducation(e, 'en'),
              problems: educationProblems,
              blank: const EducationEntry(),
              isBlank: (e) => e.isBlank,
              addLabel: 'Add education',
              cardBuilder: (context, entry, onChanged, problems) =>
                  educationCard(context, entry, onChanged, problems,
                      english: true),
            ),
          ],
        ),
      );

      // Open Work Experience end-date picker -> capped at nowYear.
      final expEndBtn = find.descendant(
        of: find.descendant(
          of: find.byKey(const ValueKey('exp-list')),
          matching: find.byKey(const ValueKey('entry-end')),
        ),
        matching: find.byType(OutlinedButton),
      );
      await tester.ensureVisible(expEndBtn);
      await tester.tap(expEndBtn);
      await tester.pumpAndSettle();

      final expYears = readDropdownYears(tester);
      expect(expYears.first, nowYear);
      expect(expYears, isNot(contains(nowYear + 1)));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Open Education end-date picker -> allows up to nowYear + 6.
      final eduEndBtn = find.descendant(
        of: find.descendant(
          of: find.byKey(const ValueKey('edu-list')),
          matching: find.byKey(const ValueKey('entry-end')),
        ),
        matching: find.byType(OutlinedButton),
      );
      await tester.ensureVisible(eduEndBtn);
      await tester.tap(eduEndBtn);
      await tester.pumpAndSettle();

      final eduYears = readDropdownYears(tester);
      expect(eduYears.first, nowYear + 6);
      expect(eduYears, contains(nowYear + 2));
      expect(eduYears, contains(nowYear + 6));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    testWidgets('certifications cap at current year', (tester) async {
      final nowYear = DateTime.now().year;
      final certController = TextEditingController();
      addTearDown(certController.dispose);

      await pumpHarness(
        tester,
        uiLocale: 'en',
        child: EntryListField<CertificationEntry>(
          controller: certController,
          english: true,
          autovalidateMode: AutovalidateMode.disabled,
          parse: parseCertifications,
          serialize: serializeCertifications,
          problems: certificationProblems,
          blank: const CertificationEntry(),
          isBlank: (e) => e.isBlank,
          minimumCount: 0,
          addLabel: 'Add cert',
          cardBuilder: (context, entry, onChanged, problems) =>
              certificationCard(context, entry, onChanged, problems,
                  english: true),
        ),
      );

      final certBtn = find.descendant(
        of: find.byKey(const ValueKey('entry-cert-date')),
        matching: find.byType(OutlinedButton),
      );
      await tester.tap(certBtn);
      await tester.pumpAndSettle();

      final certYears = readDropdownYears(tester);
      expect(certYears.first, nowYear);
      expect(certYears, isNot(contains(nowYear + 1)));
      // No date set initially -> Clear button is hidden.
      expect(find.byKey(const ValueKey('month-year-clear')), findsNothing);
    });
  });

  group('Clear optional date', () {
    for (final uiLocale in ['en', 'ar']) {
      testWidgets('clears certification date cleanly in $uiLocale locale',
          (tester) async {
        final certController = TextEditingController(
          text: '- AWS Solutions Architect | Amazon | 05/2024',
        );
        addTearDown(certController.dispose);

        await pumpHarness(
          tester,
          uiLocale: uiLocale,
          child: EntryListField<CertificationEntry>(
            controller: certController,
            english: uiLocale == 'en',
            autovalidateMode: AutovalidateMode.disabled,
            parse: parseCertifications,
            serialize: serializeCertifications,
            problems: certificationProblems,
            blank: const CertificationEntry(),
            isBlank: (e) => e.isBlank,
            minimumCount: 0,
            addLabel: 'Add cert',
            cardBuilder: (context, entry, onChanged, problems) =>
                certificationCard(context, entry, onChanged, problems,
                    english: uiLocale == 'en'),
          ),
        );

        final certBtn = find.descendant(
          of: find.byKey(const ValueKey('entry-cert-date')),
          matching: find.byType(OutlinedButton),
        );
        await tester.tap(certBtn);
        await tester.pumpAndSettle();

        final clearBtn = find.byKey(const ValueKey('month-year-clear'));
        expect(clearBtn, findsOneWidget);
        expect(
          find.descendant(
            of: clearBtn,
            matching: find.text(uiLocale == 'en' ? 'Clear' : 'مسح'),
          ),
          findsOneWidget,
        );

        await tester.tap(clearBtn);
        await tester.pumpAndSettle();

        expect(certController.text, '- AWS Solutions Architect | Amazon');
        expect(
          find.descendant(
            of: certBtn,
            matching: find.text(uiLocale == 'en' ? 'Choose' : 'اختر'),
          ),
          findsOneWidget,
        );

        // Reopening after clearing no longer shows Clear.
        await tester.tap(certBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('month-year-clear')), findsNothing);
      });
    }
  });

  group('Entry card textDirection follows cvEnglish', () {
    testWidgets('Arabic UI with English CV uses LTR for all card text inputs',
        (tester) async {
      await pumpHarness(
        tester,
        uiLocale: 'ar',
        child: Column(
          children: [
            Builder(
              builder: (context) => experienceCard(
                context,
                const ExperienceEntry(),
                (_) {},
                const {},
                english: false,
                cvEnglish: true,
              ),
            ),
            Builder(
              builder: (context) => educationCard(
                context,
                const EducationEntry(),
                (_) {},
                const {},
                english: false,
                cvEnglish: true,
              ),
            ),
            Builder(
              builder: (context) => certificationCard(
                context,
                const CertificationEntry(),
                (_) {},
                const {},
                english: false,
                cvEnglish: true,
              ),
            ),
          ],
        ),
      );

      final inputs =
          tester.widgetList<EntryTextInput>(find.byType(EntryTextInput)).toList();
      expect(inputs.length, 9);
      for (final input in inputs) {
        expect(input.textDirection, TextDirection.ltr);
      }
    });

    testWidgets('English UI with Arabic CV uses RTL for all card text inputs',
        (tester) async {
      await pumpHarness(
        tester,
        uiLocale: 'en',
        child: Builder(
          builder: (context) => experienceCard(
            context,
            const ExperienceEntry(),
            (_) {},
            const {},
            english: true,
            cvEnglish: false,
          ),
        ),
      );

      final inputs =
          tester.widgetList<EntryTextInput>(find.byType(EntryTextInput)).toList();
      expect(inputs.length, 4);
      for (final input in inputs) {
        expect(input.textDirection, TextDirection.rtl);
      }
    });
  });
}
