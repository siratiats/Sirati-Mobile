import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/application/enhancement_gaps_draft_store.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/ai_feedback_section.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/enhancement_gaps_sheet.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/enhancement_gaps.dart';
import 'package:sirati/shared/theme/app_theme.dart';

EnhancementGapsPayload _allTypesPayload({
  int analysisId = 410,
  bool isPivot = true,
}) =>
    EnhancementGapsPayload.fromJson({
      'analysis_id': analysisId,
      'current_score': 54,
      'estimated_max_score': 85,
      'skip_ceiling_score': 66,
      if (isPivot)
        'career_pivot': {
          'is_pivot': true,
          'source_category': 'retail',
          'target_category': 'operations',
          'source_label_ar': 'التجزئة',
          'source_label_en': 'Retail',
          'target_label_ar': 'العمليات',
          'target_label_en': 'Operations',
          'transferable_keywords': ['Inventory', 'Scheduling'],
        },
      'gaps': [
        {
          'id': 'gap_linkedin',
          'type': 'contact_linkedin',
          'title_ar': 'أضف رابط LinkedIn',
          'title_en': 'Add LinkedIn profile',
          'hint_ar': 'https://linkedin.com/in/username',
          'hint_en': 'https://linkedin.com/in/username',
          'estimated_points': 6,
          'required': false,
          'context': null,
          'options': <String>[],
        },
        {
          'id': 'gap_dates',
          'type': 'missing_dates',
          'title_ar': 'أضف التواريخ',
          'title_en': 'Add employment dates',
          'hint_ar': '2020 - 2024',
          'hint_en': '2020 - 2024',
          'estimated_points': 7,
          'required': false,
          'context': 'Operations Lead',
          'options': <String>[],
        },
        {
          'id': 'gap_metric',
          'type': 'metric_bullet',
          'title_ar': 'أضف رقم أثر',
          'title_en': 'Quantify this bullet',
          'hint_ar': 'خفّضت التكلفة بنسبة 20%',
          'hint_en': 'Cut cost by 20%',
          'estimated_points': 8,
          'required': false,
          'context': 'Managed warehouse dispatch',
          'options': <String>[],
        },
        if (isPivot)
          {
            'id': 'gap_pivot',
            'type': 'career_pivot_confirm',
            'title_ar': 'أكد مهاراتك القابلة للنقل',
            'title_en': 'Confirm transferable skills',
            'hint_ar': 'اختر المهارات',
            'hint_en': 'Select skills',
            'estimated_points': 5,
            'required': false,
            'context': 'Retail -> Operations',
            'options': ['Inventory', 'Scheduling'],
          },
      ],
    });

/// Draft store whose [load] waits on a test-controlled [Completer] so we can
/// deterministically exercise pre-load focus, dismiss, edit, and chip taps.
class _DelayedDraftStore extends EnhancementGapsDraftStore {
  _DelayedDraftStore({required this.loadCompleter});

  final Completer<EnhancementGapsDraft?> loadCompleter;
  final List<EnhancementGapsDraft> savedDrafts = [];
  int saveCalls = 0;

  @override
  Future<EnhancementGapsDraft?> load(int analysisId) => loadCompleter.future;

  @override
  Future<void> save(int analysisId, EnhancementGapsDraft draft) async {
    saveCalls++;
    savedDrafts.add(draft);
    await super.save(analysisId, draft);
  }
}

Widget _sheetHost({
  required EnhancementGapsPayload payload,
  EnhancementGapsDraftStore draftStore = const EnhancementGapsDraftStore(),
  required void Function(EnhancementGapsDecision? decision) onResult,
  String locale = 'en',
  bool dark = false,
  double viewInsetsBottom = 0,
}) {
  final arabic = locale == 'ar';
  return MaterialApp(
    theme: dark
        ? AppTheme.darkFor(arabic: arabic)
        : AppTheme.lightFor(arabic: arabic),
    locale: Locale(locale),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) {
      if (viewInsetsBottom <= 0) return child!;
      final data = MediaQuery.of(context);
      return MediaQuery(
        data: data.copyWith(
          viewInsets: data.viewInsets.copyWith(bottom: viewInsetsBottom),
        ),
        child: child!,
      );
    },
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async {
              final result = await EnhancementGapsSheet.show(
                context,
                payload: payload,
                draftStore: draftStore,
              );
              onResult(result);
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocale.languageCode.value = 'en';
  });

  group('F4: pre-load draft safety and post-Skip non-resurrection', () {
    testWidgets(
      'dismissing or focusing a field before draft load completes never wipes saved draft',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const existing = EnhancementGapsDraft(
          inputs: {'gap_linkedin': 'https://linkedin.com/in/saved'},
          transferableSkills: ['Inventory'],
        );
        await const EnhancementGapsDraftStore().save(410, existing);

        final loadCompleter = Completer<EnhancementGapsDraft?>();
        final delayedStore = _DelayedDraftStore(loadCompleter: loadCompleter);

        await tester.pumpWidget(
          _sheetHost(
            payload: _allTypesPayload(analysisId: 410),
            draftStore: delayedStore,
            onResult: (_) {},
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // Focus a text field before loadCompleter resolves (selection-only change).
        await tester.tap(
          find.byKey(EnhancementGapsSheet.gapInputKey('gap_linkedin')),
        );
        await tester.pump();
        expect(delayedStore.saveCalls, 0);

        // Dismiss sheet before load completes.
        await tester.tap(find.byKey(const ValueKey('sheet-close')));
        await tester.pumpAndSettle();
        expect(delayedStore.saveCalls, 0);

        // Complete load after dispose -> still safe and original draft intact.
        loadCompleter.complete(existing);
        await tester.pump();

        final loaded = await const EnhancementGapsDraftStore().load(410);
        expect(loaded, isNotNull);
        expect(loaded!.inputs['gap_linkedin'], 'https://linkedin.com/in/saved');
        expect(loaded.transferableSkills, ['Inventory']);
      },
    );

    testWidgets(
      'editing a field before draft load completes merges with saved draft',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const existing = EnhancementGapsDraft(
          inputs: {'gap_linkedin': 'https://linkedin.com/in/saved'},
          transferableSkills: ['Inventory'],
        );
        final loadCompleter = Completer<EnhancementGapsDraft?>();
        final delayedStore = _DelayedDraftStore(loadCompleter: loadCompleter);

        await tester.pumpWidget(
          _sheetHost(
            payload: _allTypesPayload(analysisId: 411),
            draftStore: delayedStore,
            onResult: (_) {},
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // User types into gap_dates before load() resolves.
        await tester.enterText(
          find.byKey(EnhancementGapsSheet.gapInputKey('gap_dates')),
          '2021 - 2024',
        );
        await tester.pump();
        expect(delayedStore.saveCalls, 0);

        // Now load resolves -> both fields must be present and persisted.
        loadCompleter.complete(existing);
        await tester.pumpAndSettle();

        expect(delayedStore.saveCalls, 1);
        final merged = await const EnhancementGapsDraftStore().load(411);
        expect(merged, isNotNull);
        expect(merged!.inputs['gap_linkedin'], 'https://linkedin.com/in/saved');
        expect(merged.inputs['gap_dates'], '2021 - 2024');
        expect(merged.transferableSkills, ['Inventory']);
      },
    );

    testWidgets(
      'Skip marks sheet submitted so dispose never resurrects a cleared draft',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const store = EnhancementGapsDraftStore();
        EnhancementGapsDecision? decision;

        await tester.pumpWidget(
          _sheetHost(
            payload: _allTypesPayload(analysisId: 412),
            onResult: (d) => decision = d,
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(EnhancementGapsSheet.gapInputKey('gap_linkedin')),
          'https://linkedin.com/in/temp',
        );
        await tester.pump();

        // Tap Skip, immediately simulate clear() before exit animation finishes.
        await tester.tap(find.byKey(EnhancementGapsSheet.skipButtonKey));
        await tester.pump();
        await store.clear(412);
        await tester.pumpAndSettle();

        expect(decision?.skipped, isTrue);
        expect(await store.load(412), isNull);
      },
    );
  });

  group('F5: keyboard layout on compact 375x667 viewport', () {
    for (final locale in ['en', 'ar']) {
      testWidgets(
        'renders without overflow and keeps scroll viewport positive with 336px keyboard ($locale)',
        (tester) async {
          AppLocale.languageCode.value = locale;
          tester.view.physicalSize = const Size(375, 667);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            _sheetHost(
              payload: _allTypesPayload(analysisId: 413),
              locale: locale,
              viewInsetsBottom: 336,
              onResult: (_) {},
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final scrollFinder = find.descendant(
            of: find.byKey(EnhancementGapsSheet.sheetKey),
            matching: find.byType(SingleChildScrollView),
          );
          expect(scrollFinder, findsOneWidget);
          final scrollSize = tester.getSize(scrollFinder);
          expect(scrollSize.height, greaterThan(40));
        },
      );
    }
  });

  group('F6: backend maxLength enforcement & double-tap pop guard', () {
    testWidgets('enforces backend character limits per gap type',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _sheetHost(
          payload: _allTypesPayload(analysisId: 414, isPivot: false),
          onResult: (_) {},
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final limits = {
        'gap_linkedin': 255,
        'gap_dates': 120,
        'gap_metric': 200,
      };
      for (final entry in limits.entries) {
        final fieldFinder =
            find.byKey(EnhancementGapsSheet.gapInputKey(entry.key));
        final field = tester.widget<TextField>(fieldFinder);
        expect(field.maxLength, entry.value);

        await tester.enterText(fieldFinder, 'a' * (entry.value + 50));
        await tester.pump();
        expect(field.controller!.text.length, entry.value);
      }
    });

    testWidgets(
      'rapid double-tap on Generate or Skip never pops parent screen',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        for (final buttonKey in [
          EnhancementGapsSheet.generateButtonKey,
          EnhancementGapsSheet.skipButtonKey,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: Builder(
                builder: (rootContext) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () {
                      Navigator.of(rootContext).push(
                        MaterialPageRoute<void>(
                          builder: (childContext) => Scaffold(
                            body: Column(
                              children: [
                                const Text('Parent Screen'),
                                ElevatedButton(
                                  onPressed: () => EnhancementGapsSheet.show(
                                    childContext,
                                    payload: _allTypesPayload(analysisId: 415),
                                  ),
                                  child: const Text('Open Sheet'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Go Parent'),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Go Parent'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Open Sheet'));
          await tester.pumpAndSettle();

          // Double-tap before sheet finishes popping.
          final target = find.byKey(buttonKey);
          await tester.tap(target);
          await tester.tap(target, warnIfMissed: false);
          await tester.pumpAndSettle();

          // Parent screen must still be on top of the navigator stack.
          expect(find.text('Parent Screen'), findsOneWidget);
        }
      },
    );
  });

  group('F7: career_pivot_confirmed only when skills selected', () {
    testWidgets(
      'does not emit career_pivot_confirmed when 0 transferable skills selected',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        EnhancementGapsDecision? decision;
        await tester.pumpWidget(
          _sheetHost(
            payload: _allTypesPayload(analysisId: 416, isPivot: true),
            onResult: (d) => decision = d,
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(EnhancementGapsSheet.generateButtonKey));
        await tester.pumpAndSettle();

        expect(decision, isNotNull);
        expect(decision!.skipped, isFalse);
        expect(
          decision!.gapAnswers?.containsKey('career_pivot_confirmed') ?? false,
          isFalse,
        );
        expect(decision!.gapAnswers ?? const <String, dynamic>{}, isEmpty);
      },
    );
  });

  group('F8: AiFeedbackSection dangling Divider and non-String JSON', () {
    testWidgets(
      'omits Divider when bullet.after is empty and ignores non-String JSON values',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: AiFeedbackSection(
                  feedback: {
                    'executive_summary': {'nested': 'object'},
                    'rewritten_summary': ['not', 'a', 'string'],
                    'top_priorities': [
                      'Valid priority',
                      {'bad': 1},
                      [1, 2],
                      42,
                      true,
                    ],
                    'keyword_recommendations': [
                      'Kubernetes',
                      {'bad': 'map'},
                    ],
                    'warnings': [
                      'Real warning',
                      <String, dynamic>{},
                      <dynamic>[],
                    ],
                    'bullet_improvements': [
                      {
                        'before': 'Old bullet without after',
                        'after': '',
                        'reason': {'ignored': true},
                      },
                    ],
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Non-string scalar fields must be ignored (no "{}" or "[]").
        expect(find.byKey(AiFeedbackSection.executiveSummaryKey), findsNothing);
        expect(find.byKey(AiFeedbackSection.rewrittenSummaryKey), findsNothing);
        expect(find.textContaining('{'), findsNothing);
        expect(find.textContaining('['), findsNothing);

        // Valid strings still render.
        expect(find.text('Valid priority'), findsOneWidget);
        expect(find.text('Kubernetes'), findsOneWidget);
        expect(find.text('Real warning'), findsOneWidget);
        expect(find.text('Old bullet without after'), findsOneWidget);

        // No dangling Divider inside bulletImprovements when after is empty.
        expect(
          find.descendant(
            of: find.byKey(AiFeedbackSection.bulletImprovementsKey),
            matching: find.byType(Divider),
          ),
          findsNothing,
        );
      },
    );
  });
}
