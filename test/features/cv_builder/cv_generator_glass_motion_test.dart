import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/cv_draft_store.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/draft_restore_banner.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_footer.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_header.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/submit_button.dart';

import '../../support/contrast_probe.dart';

class _FakeDraftStore extends CvDraftStore {
  _FakeDraftStore([this.draft]) : super(const PreferenceStore());

  SavedCvDraft? draft;
  final saves = <(CvFormData, int)>[];

  @override
  Future<SavedCvDraft?> read({required int stepCount}) async => draft;

  @override
  Future<void> save(CvFormData data, {required int step}) async {
    saves.add((data, step));
  }

  @override
  Future<void> clear() async {
    draft = null;
  }
}

class _FakeApi extends CvApiService {}

CvFormData _completeForm(String language) => CvFormData(
      fullName: 'Sara Ali',
      email: 'sara@example.com',
      phone: '+966 59 189 0300',
      targetJobTitle: 'Backend Developer',
      skills: 'Laravel, PHP, MySQL',
      summary: 'Backend developer building payment APIs.',
      experience: serializeExperience(const [
        ExperienceEntry(
          title: 'Backend Developer',
          company: 'Acme',
          start: YearMonth(2020, 1),
          current: true,
          description:
              'Built and ran payment APIs serving two million requests a day '
              'for retail clients across the region.',
        ),
      ], language),
      education: serializeEducation(const [
        EducationEntry(
          degree: 'BSc Computer Science',
          institution: 'King Saud University',
          start: YearMonth(2014, 9),
          end: YearMonth(2018, 6),
        ),
      ], language),
      language: language,
    );

Future<void> _pumpWizard(
  WidgetTester tester, {
  required String language,
  required bool dark,
  bool reduce = false,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  SavedCvDraft? draft,
  _FakeDraftStore? store,
}) async {
  await tester.pumpWidget(const SizedBox());
  AppLocale.languageCode.value = language;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final english = language == 'en';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cvApiServiceProvider.overrideWithValue(_FakeApi()),
        cvDraftStoreProvider.overrideWithValue(store ?? _FakeDraftStore(draft)),
      ],
      child: MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: !english)
            : AppTheme.lightFor(arabic: !english),
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: const CvGeneratorScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _restoreDraft(WidgetTester tester) async {
  final restore = find.descendant(
    of: find.byType(DraftRestoreBanner),
    matching: find.byType(FilledButton),
  );
  await tester.ensureVisible(restore);
  await tester.pumpAndSettle();
  await tester.tap(restore);
  await tester.pumpAndSettle();
}

void main() {
  group('Upgrade #2: Glass Wizard Header', () {
    testWidgets('wraps header in frosted GlassSurface with expoOut progress',
        (tester) async {
      await _pumpWizard(tester, language: 'en', dark: false);

      final glassFinder = find.byKey(WizardHeader.glassKey);
      expect(glassFinder, findsOneWidget);
      final glass = tester.widget<GlassSurface>(glassFinder);
      expect(glass.borderRadius, AppRadius.cardAll);
      expect(glass.elevated, isFalse);
      expect(glass.showBorder, isTrue);

      final progressTween = tester.widget<TweenAnimationBuilder<double>>(
        find.descendant(
          of: find.byType(WizardProgressBar),
          matching: find.byType(TweenAnimationBuilder<double>),
        ),
      );
      expect(progressTween.curve, MotionCurves.expoOut);
    });

    testWidgets(
        'step dot morphs to check and triggers selectionClick haptic on tap',
        (tester) async {
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      var currentStep = 2;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => WizardHeader(
                step: currentStep,
                english: true,
                onStepTap: (target) => setState(() => currentStep = target),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Steps 0 and 1 are done -> 2 checkmarks rendered via MotionMorph.
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
      expect(find.byType(MotionMorph), findsNWidgets(4));

      // Tapping completed step 0 fires selectionClick and jumps to step 0.
      await tester.tap(find.byIcon(Icons.check_rounded).first);
      await tester.pumpAndSettle();
      expect(currentStep, 0);
      expect(haptics, contains('HapticFeedbackType.selectionClick'));
    });

    testWidgets('snaps progress bar without tickers under reduced motion',
        (tester) async {
      var step = 0;
      late StateSetter setLocalState;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setLocalState = setState;
                return WizardHeader(
                  step: step,
                  english: true,
                  onStepTap: (_) {},
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      setLocalState(() => step = 2);
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    });
  });

  group('Upgrade #3: Floating Glass Wizard Footer', () {
    testWidgets(
        'uses rounded elevated frosted GlassSurface with SafeArea(top: false) '
        'and lets scrolling content glide behind dock', (tester) async {
      await _pumpWizard(tester, language: 'en', dark: false);

      final footerGlassFinder = find.byKey(WizardFooter.glassKey);
      expect(footerGlassFinder, findsOneWidget);
      final glass = tester.widget<GlassSurface>(footerGlassFinder);
      expect(
        glass.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(20)),
      );
      expect(glass.elevated, isTrue);
      expect(glass.showBorder, isTrue);

      final safeArea = tester.widget<SafeArea>(
        find.descendant(
          of: footerGlassFinder,
          matching: find.byType(SafeArea),
        ),
      );
      expect(safeArea.top, isFalse);

      // ListView extends behind the floating glass dock when keyboard is closed.
      final listRect = tester.getRect(find.byType(ListView).last);
      final footerRect = tester.getRect(footerGlassFinder);
      expect(listRect.bottom, greaterThan(footerRect.top));
    });
  });

  group('Upgrade #4: Directional Shared-Axis Slide', () {
    for (final language in ['en', 'ar']) {
      testWidgets('$language: slides forward and backward along reading axis',
          (tester) async {
        final english = language == 'en';
        await _pumpWizard(
          tester,
          language: language,
          dark: false,
          draft: SavedCvDraft(
            data: _completeForm(language),
            step: 0,
            savedAt: null,
          ),
        );
        await _restoreDraft(tester);

        // Advance forward from step 0 -> step 1.
        await tester.tap(find.byType(SubmitButton).last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        final step0Rect = tester
            .getTopLeft(find.byKey(const PageStorageKey('cv-step-0')));
        final step1Rect = tester
            .getTopLeft(find.byKey(const PageStorageKey('cv-step-1')));
        if (english) {
          expect(step1Rect.dx, greaterThan(step0Rect.dx));
        } else {
          expect(step1Rect.dx, lessThan(step0Rect.dx));
        }
        await tester.pumpAndSettle();

        // Navigate back from step 1 -> step 0.
        final l10n = AppLocalizations.of(
          tester.element(find.byType(WizardHeader)),
        );
        await tester.tap(find.text(l10n.back));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));

        final backInRect = tester
            .getTopLeft(find.byKey(const PageStorageKey('cv-step-0')));
        final backOutRect = tester
            .getTopLeft(find.byKey(const PageStorageKey('cv-step-1')));
        if (english) {
          expect(backInRect.dx, lessThan(backOutRect.dx));
        } else {
          expect(backInRect.dx, greaterThan(backOutRect.dx));
        }
        await tester.pumpAndSettle();
      });
    }

    testWidgets('snaps immediately under reduced motion', (tester) async {
      await _pumpWizard(
        tester,
        language: 'en',
        dark: false,
        reduce: true,
        draft: SavedCvDraft(
          data: _completeForm('en'),
          step: 0,
          savedAt: null,
        ),
      );
      await _restoreDraft(tester);

      // Under reduced motion, no AnimatedSwitcher wraps the step transition.
      final step0Finder = find.byKey(const PageStorageKey('cv-step-0'));
      expect(
        find.ancestor(of: step0Finder, matching: find.byType(AnimatedSwitcher)),
        findsNothing,
      );

      await tester.tap(find.byType(SubmitButton).last);
      await tester.pump();
      // Immediate swap on frame 0: step 1 at rest (dx == 0), step 0 gone.
      final step1Finder = find.byKey(const PageStorageKey('cv-step-1'));
      expect(step1Finder, findsOneWidget);
      expect(tester.getTopLeft(step1Finder).dx, 0.0);
      expect(step0Finder, findsNothing);
    });
  });

  group('Upgrade #6: Glass Auto-Save Pill', () {
    for (final language in ['en', 'ar']) {
      testWidgets(
          '$language: shows frosted pill on autosave, fades out after 1.8s, '
          'and cancels timer cleanly on dispose', (tester) async {
        final store = _FakeDraftStore();
        await _pumpWizard(
          tester,
          language: language,
          dark: false,
          store: store,
        );

        // Hidden initially.
        expect(find.byKey(CvGeneratorScreen.autoSavePillKey), findsNothing);

        // Edit a field to trigger 2s autosave debounce.
        await tester.enterText(find.byType(TextField).first, 'Sara Ali');
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(store.saves, isNotEmpty);
        final pillFinder = find.byKey(CvGeneratorScreen.autoSavePillKey);
        expect(pillFinder, findsOneWidget);
        expect(tester.widget(pillFinder), isA<GlassSurface>());
        expect(
          find.text(
            language == 'en'
                ? 'Saved automatically ✓'
                : 'تم الحفظ تلقائياً ✓',
          ),
          findsOneWidget,
        );

        // Quietly fades out after ~1.8s.
        await tester.pump(CvGeneratorScreen.autoSavePillDuration);
        await tester.pumpAndSettle();
        expect(find.byKey(CvGeneratorScreen.autoSavePillKey), findsNothing);

        // Trigger again and immediately dispose mid-timer: zero pending timers.
        await tester.enterText(find.byType(TextField).first, 'Sara Updated');
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(CvGeneratorScreen.autoSavePillKey), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }

    testWidgets('snaps pill visibility without switcher under reduced motion',
        (tester) async {
      final store = _FakeDraftStore();
      await _pumpWizard(
        tester,
        language: 'en',
        dark: false,
        reduce: true,
        store: store,
      );

      await tester.enterText(find.byType(TextField).first, 'Sara Ali');
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();

      final pillFinder = find.byKey(CvGeneratorScreen.autoSavePillKey);
      expect(pillFinder, findsOneWidget);
      // Reduced motion bypasses AnimatedSwitcher inside MotionMorph.
      expect(
        find.ancestor(of: pillFinder, matching: find.byType(AnimatedSwitcher)),
        findsNothing,
      );
      expect(effectiveAncestorOpacityOf(tester.element(pillFinder)), 1.0);

      await tester.pump(CvGeneratorScreen.autoSavePillDuration);
      await tester.pump();
      expect(pillFinder, findsNothing);
    });
  });

  group('Strict WCAG AA contrast & 320px + 2.0x text scale', () {
    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final tag = '$language ${dark ? 'dark' : 'light'}';
        testWidgets(
            '$tag: zero overflow & strict AA contrast at 320px x2.0 with '
            'glass header, floating glass footer, and auto-save pill',
            (tester) async {
          final errors = <String>[];
          final oldOnError = FlutterError.onError;
          FlutterError.onError = (d) => errors.add(d.exceptionAsString());
          addTearDown(() => FlutterError.onError = oldOnError);

          final store = _FakeDraftStore();
          await _pumpWizard(
            tester,
            language: language,
            dark: dark,
            size: const Size(320, 568),
            textScale: 2.0,
            store: store,
          );

          // Trigger autosave so the glass auto-save pill is also on screen.
          await tester.enterText(find.byType(TextField).first, 'Sara Ali');
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();

          expect(find.byKey(WizardHeader.glassKey), findsOneWidget);
          expect(find.byKey(WizardFooter.glassKey), findsOneWidget);
          expect(find.byKey(CvGeneratorScreen.autoSavePillKey), findsOneWidget);

          expectAllTextAa('$tag 320px x2.0 with auto-save pill');
          expectAllIconsAa('$tag 320px x2.0 with auto-save pill');
          expectAllProgressIndicatorsAa('$tag 320px x2.0 with auto-save pill');
          expect(errors, isEmpty, reason: '$tag had layout/render errors');

          FlutterError.onError = oldOnError;
        });
      }
    }
  });
}
