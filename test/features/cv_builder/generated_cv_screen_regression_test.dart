import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/routing/app_router.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/app/sirati_route_table.dart';
import 'package:sirati/features/cv_builder/application/pdf_export_controller.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';

import '../job_match/job_match_test_support.dart';

class _FakePdfBytesClient extends ApiClient {
  @override
  Future<List<int>> getBytes(
    String path, {
    Duration receiveTimeout = const Duration(seconds: 45),
    void Function(int received, int total)? onReceiveProgress,
  }) async =>
      ascii.encode('%PDF-1.7\n');
}

class _TemplateAwareApi extends FakeJobMatchApi {
  _TemplateAwareApi({this.onListTemplates});

  final Future<List<CvTemplate>> Function(String language)? onListTemplates;

  @override
  ApiClient get apiClient => _FakePdfBytesClient();

  @override
  Future<GeneratedCv> getGeneratedCv(int id) async =>
      _cv(id: id, pdfUrl: 'https://siratie.com/cv/$id.pdf?signature=fresh');

  @override
  Future<List<CvTemplate>> listCvTemplates({required String language}) {
    if (onListTemplates != null) return onListTemplates!(language);
    return Future.value(const []);
  }
}

GeneratedCv _cv({
  int id = 500,
  String language = 'en',
  String? templatePdfUrl,
  String? pdfUrl,
  Object? scoreTotal = 84,
  Map<String, dynamic>? scoreComparison,
  List<String>? missingInformation,
  List<String>? atsNotes,
}) =>
    GeneratedCv.fromJson({
      'id': id,
      'full_name': language == 'ar' ? 'سارة العتيبي' : 'Sara Alotaibi',
      'target_job_title':
          language == 'ar' ? 'مهندسة برمجيات' : 'Software Engineer',
      'language': language,
      'generated_markdown': '## Summary\nExperienced engineer.',
      'email': 'sara@example.test',
      'phone': '+966501234567',
      'ai_status': 'completed',
      'score_total': scoreTotal,
      'grade': scoreTotal == null ? '-' : 'A',
      if (templatePdfUrl != null) 'template_pdf_url': templatePdfUrl,
      if (pdfUrl != null) 'pdf_url': pdfUrl,
      if (scoreComparison != null) 'score_comparison': scoreComparison,
      if (missingInformation != null || atsNotes != null)
        'ai_output': {
          if (missingInformation != null)
            'missing_information': missingInformation,
          if (atsNotes != null) 'ats_notes': atsNotes,
        },
    });

CvTemplate _template(String slug, {bool isDefault = true}) =>
    CvTemplate.fromJson({
      'id': 1,
      'slug': slug,
      'name': slug,
      'name_en': slug,
      'name_ar': slug,
      'language_direction': 'rtl',
      'supported_languages': ['ar', 'en'],
      'supported_sections': ['summary', 'experience', 'skills'],
      'is_default': isDefault,
    });

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    registerSiratiRouteWidgets();
  });

  group('F9: _BeforeAfterScoreCard localizes criterion keys', () {
    testWidgets(
      'maps known criterion keys to AppLocalizations in EN even when payload labels are Arabic, and falls back for unknown keys',
      (tester) async {
        AppLocale.languageCode.value = 'en';
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final cv = _cv(
          language: 'ar',
          scoreComparison: {
            'before_score': 50,
            'after_score': 88,
            'delta': 38,
            'before_grade': 'C',
            'after_grade': 'A',
            'scorer_version': '2.2',
            'criteria_deltas': [
              {
                'key': 'keywords',
                'label': 'الكلمات المفتاحية والتطابق',
                'before': 10,
                'after': 25,
                'delta': 15,
                'max': 30,
              },
              {
                'key': 'experience',
                'label': 'الخبرات العملية',
                'before': 8,
                'after': 20,
                'delta': 12,
                'max': 25,
              },
              {
                'key': 'custom_unknown_key',
                'label': 'Custom Fallback Label',
                'before': 2,
                'after': 8,
                'delta': 6,
                'max': 10,
              },
            ],
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cvApiServiceProvider.overrideWithValue(_TemplateAwareApi()),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: GeneratedCvScreen(generatedCv: cv),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final card = find.byKey(GeneratedCvScreen.beforeAfterScoreKey);
        final l = AppLocalizations.of(tester.element(card));

        expect(find.text(l.atsCriterionKeywords), findsOneWidget);
        expect(find.text(l.atsCriterionExperience), findsOneWidget);
        expect(find.text('Custom Fallback Label'), findsOneWidget);
        expect(find.text('الكلمات المفتاحية والتطابق'), findsNothing);
      },
    );
  });

  group('F10: stale listCvTemplates response ignored after switching CV', () {
    testWidgets(
      'completing CV A template load after switching to CV B without templatePdfUrl keeps dock hidden',
      (tester) async {
        AppLocale.languageCode.value = 'en';
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final completerA = Completer<List<CvTemplate>>();
        final api = _TemplateAwareApi(
          onListTemplates: (_) => completerA.future,
        );

        final cvA = _cv(
          id: 1,
          language: 'en',
          templatePdfUrl: 'https://siratie.com/cv/1/template.pdf',
        );
        final cvB = _cv(
          id: 2,
          language: 'en',
          templatePdfUrl: null,
        );

        final currentCv = ValueNotifier<GeneratedCv>(cvA);
        addTearDown(currentCv.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cvApiServiceProvider.overrideWithValue(api),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: ValueListenableBuilder<GeneratedCv>(
                valueListenable: currentCv,
                builder: (_, cv, __) => GeneratedCvScreen(generatedCv: cv),
              ),
            ),
          ),
        );
        await tester.pump();

        // Switch to CV B before CV A's listCvTemplates finishes.
        currentCv.value = cvB;
        await tester.pump();

        // Now CV A's stale response arrives.
        completerA.complete([_template('modern')]);
        await tester.pumpAndSettle();

        expect(find.byKey(GeneratedCvScreen.templateDockKey), findsNothing);
      },
    );
  });

  group('F11: RTL contact alignment & CV contentDirection on feedback cards', () {
    testWidgets(
      'aligns contact to end on RTL non-centered CV and applies cvContentDirection on MissingInfo & AtsNotes cards',
      (tester) async {
        AppLocale.languageCode.value = 'ar';
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // 1. Arabic CV on non-centered template ('modern'): contact should be TextAlign.end + LTR.
        final arabicCv = _cv(
          id: 10,
          language: 'ar',
          templatePdfUrl: 'https://siratie.com/cv/10/template.pdf',
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              cvApiServiceProvider.overrideWithValue(
                _TemplateAwareApi(
                  onListTemplates: (_) async => [_template('modern')],
                ),
              ),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: true),
              locale: const Locale('ar'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: GeneratedCvScreen(generatedCv: arabicCv),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final contactText = tester.widget<Text>(
          find.text('sara@example.test · +966501234567'),
        );
        expect(contactText.textDirection, TextDirection.ltr);
        expect(contactText.textAlign, TextAlign.end);

        // 2. English CV viewed in Arabic UI locale: missing info & ATS notes items must be LTR.
        final englishCvInArabicUi = _cv(
          id: 11,
          language: 'en',
          missingInformation: ['Add LinkedIn profile URL'],
          atsNotes: ['Used standard reverse-chronological layout'],
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              cvApiServiceProvider.overrideWithValue(_TemplateAwareApi()),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: true),
              locale: const Locale('ar'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: GeneratedCvScreen(generatedCv: englishCvInArabicUi),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final missingItem = tester.widget<Text>(
          find.text('Add LinkedIn profile URL'),
        );
        expect(missingItem.textDirection, TextDirection.ltr);

        final atsNoteItem = tester.widget<Text>(
          find.text('Used standard reverse-chronological layout'),
        );
        expect(atsNoteItem.textDirection, TextDirection.ltr);
      },
    );
  });

  group('F12: download/share PlatformException handling & null score_total', () {
    testWidgets(
      'hides _AtsScoreCard when score_total is null (hasScore == false)',
      (tester) async {
        AppLocale.languageCode.value = 'en';
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final cvNoScore = _cv(id: 20, scoreTotal: null);
        expect(cvNoScore.hasScore, isFalse);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cvApiServiceProvider.overrideWithValue(_TemplateAwareApi()),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: GeneratedCvScreen(generatedCv: cvNoScore),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(GeneratedCvScreen.atsScoreKey), findsNothing);
      },
    );

    testWidgets(
      'catches PlatformException in _share() and shows cvShareFailed warning snackbar',
      (tester) async {
        AppLocale.languageCode.value = 'en';
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final cv = _cv(
          id: 21,
          pdfUrl: 'https://siratie.com/cv/21.pdf',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cvApiServiceProvider.overrideWithValue(_TemplateAwareApi()),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
              pdfShareProvider.overrideWithValue(
                (
                  files, {
                  required fileNameOverrides,
                  text,
                  subject,
                  sharePositionOrigin,
                }) async {
                  throw PlatformException(code: 'share_error');
                },
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: GeneratedCvScreen(generatedCv: cv),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(GeneratedCvScreen.shareKey));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final l = AppLocalizations.of(
          tester.element(find.byType(GeneratedCvScreen)),
        );
        expect(find.text(l.cvShareFailed), findsOneWidget);
      },
    );

    testWidgets(
      'catches PlatformException in _downloadPdf() and shows cvPdfLinkOpenFailed warning snackbar',
      (tester) async {
        AppLocale.languageCode.value = 'en';
        tester.view.physicalSize = const Size(1080, 3600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        const urlChannel = MethodChannel('plugins.flutter.io/url_launcher');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(urlChannel, (call) async {
          throw PlatformException(code: 'launch_failed');
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(urlChannel, null);
        });

        final cv = _cv(
          id: 22,
          pdfUrl: 'https://siratie.com/cv/22.pdf?signature=fresh',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              cvApiServiceProvider.overrideWithValue(_TemplateAwareApi()),
              authApiServiceProvider
                  .overrideWithValue(FakeAuth(subscription())),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: false),
              locale: const Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              onGenerateRoute: AppRouter.onGenerateRoute,
              home: GeneratedCvScreen(generatedCv: cv),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(GeneratedCvScreen.downloadKey));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final l = AppLocalizations.of(
          tester.element(find.byType(GeneratedCvScreen)),
        );
        expect(find.text(l.cvPdfLinkOpenFailed), findsOneWidget);
      },
    );
  });
}
