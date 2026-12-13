import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/cv_draft_store.dart';
import 'package:sirati/features/cv_builder/domain/cv_entries.dart';
import 'package:sirati/features/cv_builder/domain/cv_form_data.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator_screen.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/success_beat.dart';

import '../../support/contrast_probe.dart';
import '../job_match/job_match_test_support.dart';

class _NoDraftStore extends CvDraftStore {
  _NoDraftStore() : super(const PreferenceStore());

  @override
  Future<SavedCvDraft?> read({required int stepCount}) async => null;

  @override
  Future<void> save(CvFormData data, {required int step}) async {}

  @override
  Future<void> clear() async {}
}

class _P0FakeApi extends CvApiService {
  final List<Completer<GeneratedCv>> generateCalls = [];
  final List<(int, Map<String, dynamic>)> updateCalls = [];
  final List<Completer<({GeneratedCv cv, bool refunded})>> cancelCalls = [];
  final List<int> cancelIds = [];
  final List<Completer<GeneratedCv>> retryCalls = [];
  final List<int> retryIds = [];
  final List<int> getIds = [];
  Completer<GeneratedCv>? nextUpdateCompleter;
  Completer<GeneratedCv>? nextGetCompleter;

  @override
  Future<GeneratedCv> generateCv(
    Map<String, dynamic> payload, {
    String? idempotencyKey,
  }) {
    final c = Completer<GeneratedCv>();
    generateCalls.add(c);
    return c.future;
  }

  @override
  Future<GeneratedCv> updateGeneratedCv(int id, Map<String, dynamic> payload) {
    updateCalls.add((id, payload));
    if (nextUpdateCompleter != null) {
      final c = nextUpdateCompleter!;
      nextUpdateCompleter = null;
      return c.future;
    }
    return Future.value(_sampleCv(id: id, aiStatus: AiStatus.completed));
  }

  @override
  Future<GeneratedCv> getGeneratedCv(int id) {
    getIds.add(id);
    if (nextGetCompleter != null) {
      final c = nextGetCompleter!;
      nextGetCompleter = null;
      return c.future;
    }
    return Future.value(_sampleCv(id: id, aiStatus: AiStatus.completed));
  }

  @override
  Future<({GeneratedCv cv, bool refunded})> cancelGeneratedCv(int id) {
    cancelIds.add(id);
    final c = Completer<({GeneratedCv cv, bool refunded})>();
    cancelCalls.add(c);
    return c.future;
  }

  @override
  Future<GeneratedCv> retryGeneratedCv(int id) {
    retryIds.add(id);
    final c = Completer<GeneratedCv>();
    retryCalls.add(c);
    return c.future;
  }

  @override
  Future<AiPollResult<GeneratedCv>> pollGeneratedCv(
    GeneratedCv initial, {
    bool Function()? isCancelled,
    bool Function()? isPaused,
    void Function(GeneratedCv value)? onProgress,
  }) async {
    onProgress?.call(initial);
    if (!AiStatus.isPending(initial.aiStatus)) {
      return AiPollResult(value: initial);
    }
    while (!(isCancelled?.call() ?? false)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (nextGetCompleter != null) {
        final next = await getGeneratedCv(initial.id);
        onProgress?.call(next);
        if (!AiStatus.isPending(next.aiStatus)) {
          return AiPollResult(value: next);
        }
      }
    }
    return AiPollResult(value: initial, cancelled: true);
  }

  @override
  Future<List<CvTemplate>> listCvTemplates({required String language}) async =>
      const [];
}

GeneratedCv _sampleCv({
  int id = 50,
  String aiStatus = AiStatus.completed,
  String? aiError,
  String phone = '+966501234567',
}) =>
    GeneratedCv.fromJson({
      'id': id,
      'full_name': 'Sara Ali',
      'email': 'sara@example.com',
      'phone': phone,
      'location': 'Riyadh',
      'target_job_title': 'Backend Developer',
      'language': 'en',
      'summary_input': 'Experienced backend developer.',
      'skills_input': 'PHP, Laravel, SQL',
      'experience_input': serializeExperience(const [
        ExperienceEntry(
          title: 'Backend Developer',
          company: 'Acme',
          location: 'Riyadh',
          start: YearMonth(2021, 1),
          current: true,
          description:
              'Built and scaled payment APIs serving over two million requests daily for regional merchants.',
        ),
      ], 'en'),
      'education_input': serializeEducation(const [
        EducationEntry(
          degree: 'BSc Computer Science',
          institution: 'King Saud University',
          start: YearMonth(2016, 9),
          end: YearMonth(2020, 6),
        ),
      ], 'en'),
      'generated_markdown': '## Summary\nExperienced backend developer.',
      'ai_status': aiStatus,
      'ai_error': aiError,
      'score_total': 85,
      'grade': 'A',
    });

Future<void> _advanceWizardToSubmit(WidgetTester tester) async {
  final l10n =
      AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
  for (var i = 0; i < 3; i++) {
    final nextBtn = find.text(l10n.next);
    await tester.ensureVisible(nextBtn);
    await tester.tap(nextBtn);
    await tester.pumpAndSettle();
  }
}

Future<void> _fillCreateFormAndAdvance(WidgetTester tester) async {
  final l10n =
      AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
  final personalFields = find.byType(AppTextFormField);
  await tester.enterText(personalFields.at(0), 'Sara Ali');
  await tester.enterText(personalFields.at(1), 'sara@example.com');
  await tester.enterText(personalFields.at(2), '+966501234567');
  await tester.enterText(
      find.byKey(const Key('personal-job-title-field')), 'Backend Developer');
  await tester.pump();

  // Step 0 -> Step 1
  await tester.tap(find.text(l10n.next));
  await tester.pumpAndSettle();

  // Step 1: add a skill via the custom skill TextField + Add button
  final skillInput = find.descendant(
    of: find.byKey(const ValueKey('skill-chips-card')),
    matching: find.byType(TextField),
  );
  await tester.enterText(skillInput, 'Laravel');
  await tester.tap(find.text(l10n.addItem));
  await tester.pumpAndSettle();

  // Step 1 -> Step 2
  await tester.tap(find.text(l10n.next));
  await tester.pumpAndSettle();

  // Step 2: fill experience card (pump after each field so EntryListField
  // propagates the updated entry to sibling closures).
  await tester.enterText(
      find.byKey(const ValueKey('entry-title')), 'Backend Developer');
  await tester.pump();
  await tester.enterText(find.byKey(const ValueKey('entry-company')), 'Acme');
  await tester.pump();
  await tester.enterText(
    find.byKey(const ValueKey('entry-description')),
    'Built and scaled payment APIs serving over two million requests daily for regional merchants.',
  );
  await tester.pump();
  await tester.ensureVisible(find.byKey(const ValueKey('entry-start')));
  await tester.pump();
  await tester.ensureVisible(find.byKey(const ValueKey('entry-current')));
  await tester.tap(find.byKey(const ValueKey('entry-current')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('entry-start')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('month-year-done')));
  await tester.pumpAndSettle();

  // Step 2 -> Step 3
  await tester.tap(find.text(l10n.next));
  await tester.pumpAndSettle();

  // Step 3: fill education card
  await tester.enterText(
      find.byKey(const ValueKey('entry-degree')), 'BSc Computer Science');
  await tester.pump();
  await tester.enterText(
      find.byKey(const ValueKey('entry-institution')), 'King Saud University');
  await tester.pump();
  await tester.ensureVisible(find.byKey(const ValueKey('entry-start')));
  await tester.tap(find.byKey(const ValueKey('entry-start')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('month-year-done')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('entry-end')));
  await tester.tap(find.byKey(const ValueKey('entry-end')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('month-year-done')));
  await tester.pumpAndSettle();
}

Widget _wrapApp({
  required Widget home,
  required _P0FakeApi api,
  String language = 'en',
  bool dark = false,
}) {
  AppLocale.languageCode.value = language;
  return ProviderScope(
    overrides: [
      cvApiServiceProvider.overrideWithValue(api),
      cvDraftStoreProvider.overrideWithValue(_NoDraftStore()),
      authApiServiceProvider.overrideWithValue(FakeAuth(subscription())),
    ],
    child: MaterialApp(
      theme: dark
          ? AppTheme.darkFor(arabic: language == 'ar')
          : AppTheme.lightFor(arabic: language == 'ar'),
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: home,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') return null;
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('CvApiService & AiStatus P0 contracts', () {
    test('AiStatus.cancelled is defined and non-pending', () {
      expect(AiStatus.cancelled, 'cancelled');
      expect(AiStatus.isPending(AiStatus.cancelled), isFalse);
    });

    test('cancelGeneratedCv & retryGeneratedCv hit exact endpoints and headers',
        () async {
      final seen = <(String, String, Map<String, String>)>[];
      final mockClient = MockClient((request) async {
        seen.add((request.method, request.url.path, request.headers));
        if (request.url.path.endsWith('/cancel')) {
          return http.Response(
            jsonEncode({
              'data': {
                'id': 12,
                'full_name': 'Sara',
                'target_job_title': 'Dev',
                'language': 'en',
                'skills_input': 'Dart',
                'experience_input': 'x',
                'education_input': 'y',
                'generated_markdown': '',
                'ai_status': 'cancelled',
                'score_total': 0,
                'grade': '-',
                'criteria': [],
              },
              'refunded': true,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'data': {
              'id': 12,
              'full_name': 'Sara',
              'target_job_title': 'Dev',
              'language': 'en',
              'skills_input': 'Dart',
              'experience_input': 'x',
              'education_input': 'y',
              'generated_markdown': '',
              'ai_status': 'queued',
              'score_total': 0,
              'grade': '-',
              'criteria': [],
            },
          }),
          200,
        );
      });

      final service = CvApiService(
        apiClient: ApiClient(
          httpClient: mockClient,
          tokenProvider: () async => 'test-token',
        ),
      );

      final cancelled = await service.cancelGeneratedCv(12);
      expect(cancelled.cv.id, 12);
      expect(cancelled.cv.aiStatus, AiStatus.cancelled);
      expect(cancelled.refunded, isTrue);

      final retried = await service.retryGeneratedCv(12);
      expect(retried.id, 12);
      expect(retried.aiStatus, AiStatus.queued);

      expect(seen[0].$1, 'POST');
      expect(seen[0].$2, endsWith('/generated-cvs/12/cancel'));
      expect(seen[1].$1, 'POST');
      expect(seen[1].$2, endsWith('/generated-cvs/12/retry'));
      expect(seen[1].$3['X-Sirati-Async'], '1');
    });
  });

  group('H3: Smart edit UX (unchanged & contact-only)', () {
    testWidgets(
        'unchanged edit skips API update, shows cvEditUnchanged, and pops initialCv',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = _P0FakeApi();
      final initial = _sampleCv(id: 77);
      GeneratedCv? poppedResult;

      await tester.pumpWidget(_wrapApp(
        api: api,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                poppedResult = await Navigator.of(context).push<GeneratedCv>(
                  MaterialPageRoute(
                    builder: (_) => CvGeneratorScreen(initialCv: initial),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _advanceWizardToSubmit(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
      await tester.tap(find.text(l10n.cvWizardUpdate));
      await tester.pumpAndSettle();

      expect(api.updateCalls, isEmpty);
      expect(api.generateCalls, isEmpty);
      expect(poppedResult?.id, 77);
      expect(find.byType(CvGeneratorScreen), findsNothing);
      expect(find.text(l10n.cvEditUnchanged), findsOneWidget);
    });

    testWidgets(
        'contact-only edit updates without AiProgressOverlay and pops updated CV',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = _P0FakeApi();
      final initial = _sampleCv(id: 78, phone: '+966501111111');
      GeneratedCv? poppedResult;

      await tester.pumpWidget(_wrapApp(
        api: api,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                poppedResult = await Navigator.of(context).push<GeneratedCv>(
                  MaterialPageRoute(
                    builder: (_) => CvGeneratorScreen(initialCv: initial),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(AppTextFormField).at(2), '+966509999999');
      await tester.pump();

      await _advanceWizardToSubmit(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
      await tester.tap(find.text(l10n.cvWizardUpdate));
      await tester.pump();
      // AiProgressOverlay should NOT appear for identity-only save
      expect(find.text(l10n.sharedAiProcessingRequest), findsNothing);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      await tester.pump();

      expect(api.updateCalls, hasLength(1));
      expect(api.updateCalls.single.$1, 78);
      expect(api.updateCalls.single.$2['phone'], '+966509999999');
      expect(find.byType(CvGeneratorScreen), findsNothing);
      expect(poppedResult?.id, 78);
    });
  });

  group('H5 & A-6: Create completion route replacement & aiFailed handling', () {
    testWidgets(
        'create success uses pushReplacement so CvGeneratorScreen is removed from back stack',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = _P0FakeApi();
      await tester.pumpWidget(_wrapApp(
        api: api,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CvGeneratorScreen(),
                ),
              ),
              child: const Text('home'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('home'));
      await tester.pumpAndSettle();

      await _fillCreateFormAndAdvance(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
      await tester.tap(find.text(l10n.cvWizardGenerate));
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.pump();

      api.generateCalls.single.complete(
        _sampleCv(id: 99, aiStatus: AiStatus.completed),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester
          .pump(SuccessBeat.sceneDuration + const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.byType(GeneratedCvScreen), findsOneWidget);
      expect(find.byType(CvGeneratorScreen), findsNothing);

      // Pressing Back goes straight back to 'home', never the submit form.
      Navigator.of(tester.element(find.byType(GeneratedCvScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(find.byType(CvGeneratorScreen), findsNothing);
    });

    testWidgets(
        'create aiFailed opens GeneratedCvScreen without SuccessBeat confetti or duplicate-create Retry',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = _P0FakeApi();
      await tester.pumpWidget(_wrapApp(
        api: api,
        home: const CvGeneratorScreen(),
      ));

      await _fillCreateFormAndAdvance(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
      await tester.tap(find.text(l10n.cvWizardGenerate));
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.pump();

      api.generateCalls.single.complete(
        _sampleCv(
          id: 101,
          aiStatus: AiStatus.failed,
          aiError: 'provider_timeout',
        ),
      );
      await tester.pump();
      expect(find.byKey(CvCreatedScene.confettiKey), findsNothing);
      await tester.pumpAndSettle();

      expect(find.byType(GeneratedCvScreen), findsOneWidget);
      expect(find.byType(CvGeneratorScreen), findsNothing);
      // No Retry snackbar stacked over GeneratedCvScreen that would call _submit().
      expect(find.text(l10n.retry), findsNothing);
      expect(api.generateCalls, hasLength(1));
    });

    testWidgets(
        'edit mode aiFailed offers Retry that calls retryGeneratedCv without duplicate update',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = _P0FakeApi();
      final initial = _sampleCv(id: 205);
      GeneratedCv? poppedResult;

      await tester.pumpWidget(_wrapApp(
        api: api,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                poppedResult = await Navigator.of(context).push<GeneratedCv>(
                  MaterialPageRoute(
                    builder: (_) => CvGeneratorScreen(initialCv: initial),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final l10n =
          AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
      // Step 0 -> Step 1, edit summary so this is a content change.
      await tester.tap(find.text(l10n.next));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byType(AppTextFormField).last, 'Updated summary for AI retry test.');
      await tester.pump();
      // Step 1 -> Step 2 -> Step 3
      await tester.tap(find.text(l10n.next));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.next));
      await tester.pumpAndSettle();

      final updateCompleter = Completer<GeneratedCv>();
      api.nextUpdateCompleter = updateCompleter;
      await tester.tap(find.text(l10n.cvWizardUpdate));
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.pump();

      updateCompleter.complete(
        _sampleCv(
          id: 205,
          aiStatus: AiStatus.failed,
          aiError: 'provider_timeout',
        ),
      );
      await tester.pumpAndSettle();

      expect(api.updateCalls, hasLength(1));
      expect(find.text(l10n.retry), findsOneWidget);

      await tester.tap(find.text(l10n.retry));
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.pump();
      expect(api.retryIds, [205]);
      expect(api.updateCalls, hasLength(1));
      expect(api.generateCalls, isEmpty);

      api.retryCalls.single
          .complete(_sampleCv(id: 205, aiStatus: AiStatus.completed));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      await tester.pump();

      expect(find.byType(CvGeneratorScreen), findsNothing);
      expect(poppedResult?.id, 205);
    });
  });

  group('H6: Confirm cancel dialog, keep waiting, refunded vs offline feedback',
      () {
    for (final lang in ['en', 'ar']) {
      testWidgets(
          '$lang: cancel during active generation confirms, supports keep waiting, and shows refunded feedback with AA contrast',
          (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final api = _P0FakeApi();
        await tester.pumpWidget(_wrapApp(
          api: api,
          language: lang,
          home: const CvGeneratorScreen(),
        ));

        await _fillCreateFormAndAdvance(tester);
        final l10n = AppLocalizations.of(
            tester.element(find.byType(CvGeneratorScreen)));
        await tester.tap(find.text(l10n.cvWizardGenerate));
        await tester.pump();
        await tester.pump(Duration.zero);
        await tester.pump();

        // Complete POST with queued status so polling is active.
        final pollCompleter = Completer<GeneratedCv>();
        api.nextGetCompleter = pollCompleter;
        api.generateCalls.single.complete(
          _sampleCv(id: 300, aiStatus: AiStatus.queued),
        );
        await tester.pump(const Duration(milliseconds: 30));

        // Tap Cancel on AiProgressOverlay -> confirm dialog must appear!
        await tester.tap(find.text(l10n.cancel));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text(l10n.cvCancelGenerationTitle), findsOneWidget);
        expectAllTextAa('$lang cancel confirmation dialog');

        // Tap Keep waiting -> overlay remains, server cancel NOT called.
        await tester.tap(find.text(l10n.cvKeepWaiting));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text(l10n.cvCancelGenerationTitle), findsNothing);
        expect(find.text(l10n.sharedAiProcessingRequest), findsOneWidget);
        expect(api.cancelIds, isEmpty);

        // Tap Cancel again and confirm -> calls cancelGeneratedCv(300).
        await tester.tap(find.text(l10n.cancel));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.text(l10n.cvCancelGenerationConfirm));
        await tester.pumpAndSettle();

        expect(api.cancelIds, [300]);
        api.cancelCalls.single.complete((
          cv: _sampleCv(id: 300, aiStatus: AiStatus.cancelled),
          refunded: true,
        ));
        await tester.pumpAndSettle();
        expect(find.text(l10n.cvGenerationCancelledRefunded), findsOneWidget);
        if (!pollCompleter.isCompleted) {
          pollCompleter
              .complete(_sampleCv(id: 300, aiStatus: AiStatus.cancelled));
        }
      });
    }

    testWidgets(
        'offline cancel shows background-running message without hanging UI',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = _P0FakeApi();
      await tester.pumpWidget(_wrapApp(
        api: api,
        home: const CvGeneratorScreen(),
      ));

      await _fillCreateFormAndAdvance(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(CvGeneratorScreen)));
      await tester.tap(find.text(l10n.cvWizardGenerate));
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.pump();

      final pollCompleter = Completer<GeneratedCv>();
      api.nextGetCompleter = pollCompleter;
      api.generateCalls.single.complete(
        _sampleCv(id: 301, aiStatus: AiStatus.queued),
      );
      await tester.pump(const Duration(milliseconds: 30));

      await tester.tap(find.text(l10n.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text(l10n.cvCancelGenerationConfirm));
      await tester.pumpAndSettle();

      // Overlay closes immediately without waiting on cancel network request.
      expect(find.text(l10n.sharedAiProcessingRequest), findsNothing);
      api.cancelCalls.single
          .completeError(const ApiException.network('offline'));
      await tester.pumpAndSettle();

      expect(find.text(l10n.cvGenerationCancelledBackground), findsOneWidget);
      if (!pollCompleter.isCompleted) {
        pollCompleter.complete(_sampleCv(id: 301, aiStatus: AiStatus.queued));
      }
    });
  });
}
