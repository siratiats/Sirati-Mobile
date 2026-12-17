import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/home/home_improve_cv_card.dart';
import 'package:sirati/features/improve_cv/application/improve_cv_controller.dart';
import 'package:sirati/features/improve_cv/data/improve_cv_repository.dart';
import 'package:sirati/features/improve_cv/domain/improve_cv_session.dart';
import 'package:sirati/features/improve_cv/presentation/improve_cv_previews.dart';
import 'package:sirati/features/improve_cv/presentation/improve_cv_screen.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_score_banner.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_step_strip.dart';
import 'package:sirati/features/improve_cv/presentation/widgets/improve_cv_suggestion_card.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/screen_security_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';

import '../../support/contrast_probe.dart';

class _FakeImproveCvRepository extends ImproveCvRepository {
  _FakeImproveCvRepository({
    required this.sessionToReturn,
    this.createError,
  }) : super(ApiClient());

  ImproveCvSession sessionToReturn;
  Object? createError;
  Object? applyError;
  List<String>? lastAppliedKeys;
  List<String>? lastConfirmedKeys;
  final List<String?> receivedIdempotencyKeys = [];
  int createCalls = 0;

  @override
  Future<ImproveCvSession> createSession({
    http.MultipartFile? resumeFile,
    String? resumeText,
    int? analysisId,
    String? targetJobTitle,
    String? jobDescription,
    String? language,
  }) async {
    createCalls++;
    if (createError != null) throw createError!;
    return sessionToReturn;
  }

  @override
  Future<ImproveCvSession> fetchSession(
    int analysisId, {
    String? language,
  }) async =>
      sessionToReturn;

  @override
  Future<ImproveCvApplyResult> applySession({
    required int analysisId,
    required List<String> suggestionKeys,
    List<String> confirmedFactKeys = const [],
    String? template,
    String? language,
    String? fullName,
    String? email,
    String? phone,
    String? linkedin,
    String? location,
    String? idempotencyKey,
  }) async {
    receivedIdempotencyKeys.add(idempotencyKey);
    if (applyError != null) throw applyError!;
    lastAppliedKeys = suggestionKeys;
    lastConfirmedKeys = confirmedFactKeys;
    return ImproveCvApplyResult(
          generatedCv: GeneratedCv.fromJson(const {
            'id': 777,
            'full_name': 'Noura Al-Qahtani',
            'target_job_title': 'Product Manager',
            'language': 'ar',
            'skills_input': 'Product Strategy, SQL',
            'experience_input': 'Led fintech roadmap',
            'education_input': 'BSc Computer Science',
            'generated_markdown': '# Noura Al-Qahtani\nProduct Manager',
            'ai_status': 'completed',
            'score_total': 86,
            'grade': 'A',
          }),
          analysisId: analysisId,
          appliedSuggestionKeys: suggestionKeys,
          confirmedFactKeys: confirmedFactKeys,
          template: template,
          scoreBefore: sessionToReturn.baselineScore,
          scoreAfter: 86,
          scoreDelta: 86 - sessionToReturn.baselineScore,
        );
  }
}

ImproveCvSession _sampleSession({bool isPremium = false}) {
  return ImproveCvSession.fromJson({
    'analysis_id': 42,
    'cached': false,
    'language': 'ar',
    'target_job_title': 'Product Manager',
    'original_filename': 'noura_cv.docx',
    'baseline_score': 62,
    'baseline_grade': 'C',
    'projected_score': 86,
    'score_delta': 24,
    'is_premium': isPremium,
    'free_preview_limit': 2,
    'unlocked_count': isPremium ? 4 : 2,
    'locked_count': isPremium ? 0 : 2,
    'suggestions': [
      const {
        'key': 'summary_impact',
        'section': 'summary',
        'title': 'Strengthen executive summary',
        'before': 'Experienced product manager looking for new opportunities.',
        'after':
            'Product Manager with 5+ years shipping B2B fintech products across KSA.',
        'reason': 'Adds measurable scope and regional domain keywords.',
        'estimated_gain': 8,
        'requires_fact_confirmation': false,
        'fact_prompt': null,
        'locked': false,
      },
      const {
        'key': 'exp_metrics',
        'section': 'experience',
        'title': 'Quantify checkout conversion lift',
        'before': 'Improved checkout flow for mobile users.',
        'after': 'Redesigned mobile checkout, lifting conversion by 18%.',
        'reason': 'Recruiters scan for quantified business outcomes.',
        'estimated_gain': 6,
        'requires_fact_confirmation': true,
        'fact_prompt': 'Confirm checkout conversion improved by 18%.',
        'locked': false,
      },
      {
        'key': 'skills_ats',
        'section': 'skills',
        'title': 'Add core ATS skills',
        'before': null,
        'after': isPremium ? 'SQL, Agile, Jira, PRD authoring' : null,
        'reason': 'Matches standard ATS keyword filters.',
        'estimated_gain': 5,
        'requires_fact_confirmation': false,
        'fact_prompt': null,
        'locked': !isPremium,
      },
      {
        'key': 'structure_headings',
        'section': 'structure',
        'title': 'Standardize ATS section headings',
        'before': null,
        'after': isPremium ? 'Use standard Work Experience & Education titles' : null,
        'reason': 'Prevents parser section drops.',
        'estimated_gain': 5,
        'requires_fact_confirmation': false,
        'fact_prompt': null,
        'locked': !isPremium,
      },
    ],
    'extracted_contact': const {
      'full_name': 'Noura Al-Qahtani',
      'email': 'noura@example.com',
    },
  });
}

PlatformFile _fakeDocxFile() => PlatformFile(
      name: 'noura_cv.docx',
      size: 24576,
      bytes: Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4]),
    );

Future<void> _scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    ScreenSecurityService.instance.resetForTest();
  });

  group('ImproveCvUploadRules invariants', () {
    test('accepts valid pdf, docx, txt within 5MB boundary', () {
      for (final ext in ['pdf', 'docx', 'txt', 'PDF', 'DOCX']) {
        expect(
          ImproveCvUploadRules.validate(name: 'resume.$ext', size: 1),
          isNull,
        );
        expect(
          ImproveCvUploadRules.validate(
            name: 'resume.$ext',
            size: ImproveCvUploadLimits.maxUploadBytes,
          ),
          isNull,
        );
      }
    });

    test('rejects unsupported extensions, empty files, and >5MB files', () {
      expect(
        ImproveCvUploadRules.validate(name: 'photo.png', size: 1024),
        ImproveCvUploadRejection.unsupportedType,
      );
      expect(
        ImproveCvUploadRules.validate(name: 'resume', size: 1024),
        ImproveCvUploadRejection.unsupportedType,
      );
      expect(
        ImproveCvUploadRules.validate(name: 'resume.docx', size: 0),
        ImproveCvUploadRejection.emptyFile,
      );
      expect(
        ImproveCvUploadRules.validate(
          name: 'resume.pdf',
          size: ImproveCvUploadLimits.maxUploadBytes + 1,
        ),
        ImproveCvUploadRejection.tooLarge,
      );
    });
  });

  group('ImproveCvSession domain invariants', () {
    test('projectedScoreFor is monotonic and bounded by projectedScore', () {
      final session = _sampleSession(isPremium: false);
      expect(session.projectedScoreFor(const {}), 62);
      expect(session.projectedScoreFor({'summary_impact'}), 70);
      expect(
        session.projectedScoreFor({'summary_impact', 'exp_metrics'}),
        76,
      );
      // Locked keys never add score.
      expect(session.projectedScoreFor({'skills_ats'}), 62);
    });

    test('route parser recognizes AppRoutes.improveCv', () {
      final parsed = AppRouter.parse(AppRoutes.improveCv);
      expect(parsed.unknown, isFalse);
      expect(parsed.name, AppRoutes.improveCv);
    });
  });

  group('ImproveCvScreen end-to-end flow', () {
    testWidgets(
      'upload -> review -> toggle & confirm fact -> locked teaser -> convert opens GeneratedCv route',
      (tester) async {
        final repo = _FakeImproveCvRepository(
          sessionToReturn: _sampleSession(isPremium: false),
        );
        final pushedRoutes = <String>[];
        Object? pushedCvArg;

        AppLocale.languageCode.value = 'en';
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              improveCvRepositoryProvider.overrideWithValue(repo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: (settings) {
                pushedRoutes.add(settings.name ?? '');
                if (settings.name == AppRoutes.premium) {
                  return MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(),
                      body: const Text('Premium Page'),
                    ),
                  );
                }
                if (settings.name != null &&
                    settings.name!.startsWith(AppRoutes.cvPrefix)) {
                  pushedCvArg = settings.arguments;
                  return MaterialPageRoute<void>(
                    builder: (_) =>
                        const Scaffold(body: Text('Generated CV Preview')),
                  );
                }
                return MaterialPageRoute<void>(
                  builder: (_) => ImproveCvScreen(
                    filePickerOverride: () async => _fakeDocxFile(),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Step 1: Upload screen shows 3-step strip and DOCX note.
        expect(find.byKey(ImproveCvStepStrip.stripKey), findsOneWidget);
        expect(find.byKey(ImproveCvScreen.docxNoteKey), findsOneWidget);
        expect(ScreenSecurityService.instance.isProtected, isFalse);

        // Pick a DOCX file and start audit.
        await _scrollAndTap(tester, find.byKey(ImproveCvScreen.uploadCardKey));
        expect(find.text('noura_cv.docx'), findsOneWidget);

        await _scrollAndTap(
          tester,
          find.byKey(ImproveCvScreen.startAuditButtonKey),
        );

        // Step 2: Review screen is active and screenshot-protected for free user.
        expect(repo.createCalls, 1);
        expect(find.byKey(ImproveCvScoreBanner.bannerKey), findsOneWidget);
        expect(find.byKey(ImproveCvScoreBanner.deltaBadgeKey), findsOneWidget);
        expect(ScreenSecurityService.instance.isProtected, isTrue);

        // Suggestion 1 is pre-selected; suggestion 2 requires fact confirmation.
        final cb1 = find.byKey(
          ImproveCvSuggestionCard.checkboxKey('summary_impact'),
        );
        final cb2 = find.byKey(
          ImproveCvSuggestionCard.checkboxKey('exp_metrics'),
        );
        expect(tester.widget<Checkbox>(cb1).value, isTrue);
        expect(tester.widget<Checkbox>(cb2).value, isFalse);

        // Confirm fact for suggestion 2 -> auto-selects it.
        final confirmTile = find.byKey(
          ImproveCvSuggestionCard.factConfirmKey('exp_metrics'),
        );
        await _scrollAndTap(tester, confirmTile);
        expect(tester.widget<Checkbox>(cb2).value, isTrue);

        // Locked Premium teaser is visible and tapping opens AppRoutes.premium.
        final unlockBtn = find.byKey(ImproveCvLockedTeaserCard.unlockButtonKey);
        await _scrollAndTap(tester, unlockBtn);
        expect(pushedRoutes, contains(AppRoutes.premium));
        expect(find.text('Premium Page'), findsOneWidget);

        // Return from Premium page and convert to Sirati template.
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(ImproveCvScreen.convertButtonKey));
        await tester.pumpAndSettle();

        expect(
          repo.lastAppliedKeys,
          unorderedEquals(['summary_impact', 'exp_metrics']),
        );
        expect(repo.lastConfirmedKeys, ['exp_metrics']);
        expect(pushedRoutes, contains(AppRoutes.cv(777)));
        expect(pushedCvArg, isA<GeneratedCv>());
      },
    );

    testWidgets('scanned PDF 422 shows DOCX nudge error message',
        (tester) async {
      final repo = _FakeImproveCvRepository(
        sessionToReturn: _sampleSession(),
        createError: const ApiException(
          'Scanned PDF',
          statusCode: 422,
          type: ApiErrorType.validation,
          code: 'SCANNED_OR_UNREADABLE_PDF',
        ),
      );
      AppLocale.languageCode.value = 'ar';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            improveCvRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightFor(arabic: true),
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: ImproveCvScreen(
              filePickerOverride: () async => _fakeDocxFile(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _scrollAndTap(tester, find.byKey(ImproveCvScreen.uploadCardKey));
      await _scrollAndTap(
        tester,
        find.byKey(ImproveCvScreen.startAuditButtonKey),
      );

      expect(
        find.textContaining('Word (DOCX)'),
        findsWidgets,
      );
    });

    testWidgets('Premium session disables ScreenCaptureGuard and hides teaser',
        (tester) async {
      final repo = _FakeImproveCvRepository(
        sessionToReturn: _sampleSession(isPremium: true),
      );
      AppLocale.languageCode.value = 'en';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            improveCvRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: ImproveCvScreen(
              filePickerOverride: () async => _fakeDocxFile(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _scrollAndTap(tester, find.byKey(ImproveCvScreen.uploadCardKey));
      await _scrollAndTap(
        tester,
        find.byKey(ImproveCvScreen.startAuditButtonKey),
      );

      expect(ScreenSecurityService.instance.isProtected, isFalse);
      expect(find.byKey(ImproveCvLockedTeaserCard.cardKey), findsNothing);
    });
  });

  group('Visual matrix: light/dark, AR/EN, 320px + 2.0x scale, reduced motion, WCAG AA',
      () {
    for (final arabic in [false, true]) {
      for (final dark in [false, true]) {
        testWidgets(
          'ImproveCvScreen upload & review zero overflow + strict AA '
          '(ar=$arabic dark=$dark 320px 2.0x reduceMotion)',
          (tester) async {
            tester.view.physicalSize = const Size(320, 844);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            final repo = _FakeImproveCvRepository(
              sessionToReturn: _sampleSession(isPremium: false),
            );
            AppLocale.languageCode.value = arabic ? 'ar' : 'en';

            await tester.pumpWidget(
              ProviderScope(
                key: UniqueKey(),
                overrides: [
                  improveCvRepositoryProvider.overrideWithValue(repo),
                ],
                child: MaterialApp(
                  theme: dark
                      ? AppTheme.darkFor(arabic: arabic)
                      : AppTheme.lightFor(arabic: arabic),
                  locale: Locale(arabic ? 'ar' : 'en'),
                  supportedLocales: AppLocalizations.supportedLocales,
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: const TextScaler.linear(2.0),
                      disableAnimations: true,
                    ),
                    child: child!,
                  ),
                  home: ImproveCvScreen(
                    filePickerOverride: () async => _fakeDocxFile(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expectAllTextAa('improve-cv upload ar=$arabic dark=$dark');

            // Transition to Step 2 (Review) and verify zero overflow + AA.
            await _scrollAndTap(
              tester,
              find.byKey(ImproveCvScreen.uploadCardKey),
            );
            await _scrollAndTap(
              tester,
              find.byKey(ImproveCvScreen.startAuditButtonKey),
            );

            expect(find.byKey(ImproveCvScoreBanner.bannerKey), findsOneWidget);
            expect(tester.takeException(), isNull);
            expectAllTextAa('improve-cv review ar=$arabic dark=$dark');
          },
        );

        testWidgets(
          'HomeImproveCvCard zero overflow + strict AA (ar=$arabic dark=$dark)',
          (tester) async {
            tester.view.physicalSize = const Size(320, 800);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            var tapped = false;
            AppLocale.languageCode.value = arabic ? 'ar' : 'en';
            await tester.pumpWidget(
              MaterialApp(
                theme: dark
                    ? AppTheme.darkFor(arabic: arabic)
                    : AppTheme.lightFor(arabic: arabic),
                locale: Locale(arabic ? 'ar' : 'en'),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2.0),
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: HomeImproveCvCard(onTap: () => tapped = true),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expectAllTextAa('home-improve-cv ar=$arabic dark=$dark');

            await tester.tap(find.byKey(HomeImproveCvCard.actionKey));
            await tester.pumpAndSettle();
            expect(tapped, isTrue);
          },
        );
      }
    }
  });

  group('Flutter Widget Previews (improve_cv_previews.dart)', () {
    testWidgets('all 6 SiratiImproveCvMultiPreview targets transform and render cleanly',
        (tester) async {
      const multi = SiratiImproveCvMultiPreview(
        componentName: 'Preview Smoke',
        size: Size(390, 320),
      );
      final transformed = multi.transform();
      expect(transformed, hasLength(4));
      expect(transformed.first.group, 'Improve Your CV (حسّن سيرتك)');

      final previewWidgets = <Widget>[
        previewHomeImproveCvCard(),
        previewImproveCvStepStrip(),
        previewImproveCvScoreBanner(),
        previewImproveCvSuggestionCard(),
        previewImproveCvFactConfirmCard(),
        previewImproveCvLockedTeaserCard(),
      ];

      for (final p in transformed) {
        final loc = p.localizations!();
        final themes = p.theme!();
        final theme = p.brightness == Brightness.dark
            ? themes.materialDark!
            : themes.materialLight!;

        for (final target in previewWidgets) {
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              locale: loc.locale,
              supportedLocales: loc.supportedLocales,
              localizationsDelegates: loc.localizationsDelegates,
              home: Scaffold(body: p.wrapper!(target)),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    });

    test('ImproveCvController sends Idempotency-Key, reuses on retry, and rotates on selection change',
        () async {
      final repo = _FakeImproveCvRepository(
        sessionToReturn: _sampleSession(isPremium: false),
      )..applyError = Exception('transient network drop');

      final container = ProviderContainer(
        overrides: [improveCvRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(improveCvControllerProvider, (_, __) {});
      addTearDown(sub.close);

      final ctrl = container.read(improveCvControllerProvider.notifier);
      expect(await ctrl.startSession(resumeText: 'Sample CV'), isTrue);

      // Attempt 1 fails transiently -> records idempotency key K1.
      expect(await ctrl.applySelected(), isNull);
      expect(repo.receivedIdempotencyKeys, hasLength(1));
      final k1 = repo.receivedIdempotencyKeys.first;
      expect(k1, isNotNull);
      expect(k1, startsWith('impcv-'));

      // Retry with identical selection -> MUST reuse K1.
      expect(await ctrl.applySelected(), isNull);
      expect(repo.receivedIdempotencyKeys[1], equals(k1));

      // Changing selection -> MUST rotate to a fresh idempotency key K2.
      final firstUnlockedKey =
          container.read(improveCvControllerProvider).selectedKeys.first;
      ctrl.toggleSuggestion(firstUnlockedKey);
      repo.applyError = null;

      expect(await ctrl.applySelected(), isNotNull);
      expect(repo.receivedIdempotencyKeys[2], isNotNull);
      expect(repo.receivedIdempotencyKeys[2], isNot(equals(k1)));
    });
  });
}
