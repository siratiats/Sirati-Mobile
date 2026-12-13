import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/my_cvs_controller.dart';
import 'package:sirati/features/cv_builder/application/pdf_export_controller.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv/floating_template_dock.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs/cv_document_card.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs/cv_template_picker.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';

final _pdfBytes = [...ascii.encode('%PDF-1.7\n'), 0, 255, 37, 80, 10];

List<CvTemplate> _templates() => const [
      CvTemplate(
        id: 1,
        slug: 'ats-classic-professional',
        name: 'Raw Classic Name',
        nameAr: 'كلاسيكي احترافي',
        nameEn: 'ATS Classic Pro',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: true,
      ),
      CvTemplate(
        id: 2,
        slug: 'modern',
        name: 'Raw Modern Name',
        nameAr: 'عصري نظيف',
        nameEn: 'Modern Clean',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
      CvTemplate(
        id: 3,
        slug: 'executive',
        name: 'Raw Executive Name',
        nameAr: 'تنفيذي متقدم',
        nameEn: 'Executive Lead',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
    ];

GeneratedCv _sampleCv({
  int id = 77,
  String language = 'en',
  String signature = 'sig-v1',
  String? templatePdfUrl,
  Map<String, dynamic>? export,
}) =>
    GeneratedCv.fromJson({
      'id': id,
      'full_name': language == 'ar' ? 'خالد العتيبي' : 'Khalid Al-Otaibi',
      'target_job_title':
          language == 'ar' ? 'مهندس برمجيات' : 'Software Engineer',
      'language': language,
      'generated_markdown': '## Summary\n- Built resilient services\n'
          '## Skills\n- Flutter, Laravel, Typst',
      'email': 'khalid@example.test',
      'phone': '+966501234567',
      'ai_status': 'completed',
      'score_total': 90,
      'grade': 'A',
      'pdf_url': 'https://example.test/cvs/$id.pdf?signature=$signature',
      'template_pdf_url': templatePdfUrl ??
          'https://example.test/cvs/$id/template.pdf?signature=$signature',
      if (export != null) 'export': export,
    });

class _ProAuthApi extends AuthApiService {
  @override
  Future<AuthUser?> me() async => const AuthUser(
        id: 1,
        name: 'Khalid',
        email: 'khalid@example.test',
        subscription: {'is_subscribed': true},
      );
}

class _ControlledPdfClient extends ApiClient {
  final requests = <Uri>[];
  Completer<List<int>>? gate;
  Object? error;

  @override
  Future<List<int>> getBytes(
    String path, {
    Duration receiveTimeout = const Duration(seconds: 45),
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    requests.add(Uri.parse(path));
    if (gate != null) {
      return gate!.future;
    }
    if (error != null) throw error!;
    return _pdfBytes;
  }
}

class _ControlledCvApi extends CvApiService {
  _ControlledCvApi({
    List<CvTemplate>? templates,
    _ControlledPdfClient? pdfClient,
  })  : _templatesList = templates ?? _templates(),
        pdfClient = pdfClient ?? _ControlledPdfClient();

  final List<CvTemplate> _templatesList;
  final _ControlledPdfClient pdfClient;
  final templateCalls = <String>[];
  int getCvCalls = 0;
  Completer<GeneratedCv>? getCvGate;
  Object? getCvError;
  GeneratedCv? nextCv;

  @override
  ApiClient get apiClient => pdfClient;

  @override
  Future<List<CvTemplate>> listCvTemplates({required String language}) async {
    templateCalls.add(language);
    return _templatesList;
  }

  @override
  Future<GeneratedCv> getGeneratedCv(int id) async {
    getCvCalls++;
    if (getCvGate != null) return getCvGate!.future;
    if (getCvError != null) throw getCvError!;
    return nextCv ?? _sampleCv(id: id);
  }
}

class _SingleCvContent extends MobileContentService {
  @override
  Future<Map<String, dynamic>> myCvs(bool english,
          {bool force = false}) async =>
      {
        'title': 'My CVs',
        'items': [
          {
            'id': 77,
            'title': 'Khalid CV',
            'language': 'en',
            'pdf_url': 'https://example.test/cvs/77.pdf?signature=stored',
            'can_download': true,
            'export': {'ready': true},
          },
        ],
      };
}

bool _isPillSelected(WidgetTester tester, String slug) {
  final ink = find.byKey(FloatingTemplateDock.itemKey(slug));
  final semantics = tester.widget<Semantics>(
    find.ancestor(of: ink, matching: find.byType(Semantics)).first,
  );
  return semantics.properties.selected == true;
}

void main() {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  final launchedUrls = <String>[];

  setUp(() {
    launchedUrls.clear();
    PdfExportController.clearCache();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(launcher, (call) async {
      launchedUrls.add((call.arguments as Map)['url'] as String);
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(launcher, null);
  });

  group('GeneratedCvScreen PDF UI lifecycle', () {
    for (final ipadSize in const [Size(1024, 1366), Size(768, 1024)]) {
      testWidgets(
          'iPad $ipadSize: sharePositionOrigin anchors to Share button, never full Scaffold',
          (tester) async {
        tester.view.physicalSize = ipadSize;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        AppLocale.languageCode.value = 'en';
        final api = _ControlledCvApi();
        Rect? capturedOrigin;

        await tester.pumpWidget(ProviderScope(
          overrides: [
            cvApiServiceProvider.overrideWithValue(api),
            authApiServiceProvider.overrideWithValue(_ProAuthApi()),
            pdfShareProvider.overrideWithValue(
              (files,
                  {required fileNameOverrides,
                  text,
                  subject,
                  sharePositionOrigin}) async {
                capturedOrigin = sharePositionOrigin;
              },
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightFor(arabic: false),
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: GeneratedCvScreen(generatedCv: _sampleCv()),
          ),
        ));
        await tester.pumpAndSettle();

        final shareFinder = find.byKey(GeneratedCvScreen.shareKey);
        await tester.ensureVisible(shareFinder);
        await tester.pumpAndSettle();
        final expectedButtonRect = tester.getRect(shareFinder);
        final scaffoldRect = tester.getRect(find.byType(Scaffold));

        await tester.tap(shareFinder);
        await tester.pumpAndSettle();

        expect(capturedOrigin, isNotNull);
        expect(capturedOrigin, equals(expectedButtonRect));
        expect(capturedOrigin!.size, isNot(equals(scaffoldRect.size)));
        expect(capturedOrigin!.width, greaterThan(0));
        expect(capturedOrigin!.height, greaterThan(0));
      });
    }

    testWidgets(
        'unified export lock blocks double-tap, concurrent download, dock switch, and back-pop',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      AppLocale.languageCode.value = 'en';
      final gate = Completer<List<int>>();
      final pdfClient = _ControlledPdfClient()..gate = gate;
      final api = _ControlledCvApi(pdfClient: pdfClient);
      var shareCalls = 0;

      await tester.pumpWidget(ProviderScope(
        overrides: [
          cvApiServiceProvider.overrideWithValue(api),
          authApiServiceProvider.overrideWithValue(_ProAuthApi()),
          pdfShareProvider.overrideWithValue(
            (files,
                {required fileNameOverrides,
                text,
                subject,
                sharePositionOrigin}) async {
              shareCalls++;
            },
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: GeneratedCvScreen(generatedCv: _sampleCv()),
        ),
      ));
      await tester.pumpAndSettle();

      // PopScope allows back-pop while idle.
      expect(
        tester.widget<PopScope>(find.byType(PopScope).first).canPop,
        isTrue,
      );

      final shareFinder = find.byKey(GeneratedCvScreen.shareKey);
      await tester.ensureVisible(shareFinder);
      await tester.pumpAndSettle();

      // First tap starts share export and acquires unified lock.
      await tester.tap(shareFinder);
      await tester.pump();

      expect(pdfClient.requests, hasLength(1));
      expect(
        tester.widget<PopScope>(find.byType(PopScope).first).canPop,
        isFalse,
      );
      expect(
        tester
            .widget<ElevatedButton>(find.byKey(GeneratedCvScreen.downloadKey))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(GeneratedCvScreen.shareKey))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FloatingTemplateDock>(find.byType(FloatingTemplateDock))
            .enabled,
        isFalse,
      );

      // Tapping Share again, Download, and a dock pill while exporting are all no-ops.
      await tester.tap(shareFinder, warnIfMissed: false);
      await tester.tap(
        find.byKey(GeneratedCvScreen.downloadKey),
        warnIfMissed: false,
      );
      await tester.tap(
        find.byKey(FloatingTemplateDock.itemKey('modern')),
        warnIfMissed: false,
      );
      await tester.pump();

      expect(pdfClient.requests, hasLength(1));
      expect(api.getCvCalls, 0);
      expect(_isPillSelected(tester, 'ats-classic-professional'), isTrue);

      // Complete the export: lock releases and PopScope re-enables.
      gate.complete(_pdfBytes);
      await tester.pumpAndSettle();

      expect(shareCalls, 1);
      expect(
        tester.widget<PopScope>(find.byType(PopScope).first).canPop,
        isTrue,
      );
      expect(
        tester
            .widget<FloatingTemplateDock>(find.byType(FloatingTemplateDock))
            .enabled,
        isTrue,
      );
    });

    testWidgets(
        '_show() preserves selected template across rotating signed templatePdfUrl and caches per language',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      AppLocale.languageCode.value = 'en';
      final api = _ControlledCvApi();
      final cvNotifier = ValueNotifier<GeneratedCv>(_sampleCv(signature: 's1'));
      addTearDown(cvNotifier.dispose);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          cvApiServiceProvider.overrideWithValue(api),
          authApiServiceProvider.overrideWithValue(_ProAuthApi()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ValueListenableBuilder<GeneratedCv>(
            valueListenable: cvNotifier,
            builder: (_, cv, __) => GeneratedCvScreen(generatedCv: cv),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(api.templateCalls, ['en']);
      expect(
        FloatingTemplateDock.iconForSlug('ats-classic-professional'),
        Icons.article_outlined,
      );
      expect(_isPillSelected(tester, 'ats-classic-professional'), isTrue);

      // Select 'modern'.
      final modernPill = find.byKey(FloatingTemplateDock.itemKey('modern'));
      await tester.ensureVisible(modernPill);
      await tester.tap(modernPill);
      await tester.pumpAndSettle();
      expect(_isPillSelected(tester, 'modern'), isTrue);

      // Push a refreshed GeneratedCv with a rotated signed templatePdfUrl (same language).
      cvNotifier.value = _sampleCv(signature: 's2-rotated-signed-token');
      await tester.pumpAndSettle();

      expect(
        _isPillSelected(tester, 'modern'),
        isTrue,
        reason: 'rotating signed URL must not reset selected template',
      );
      expect(
        api.templateCalls,
        ['en'],
        reason: 'rotating signed URL must not refetch templates',
      );

      // Switching CV language reloads templates for the new language.
      cvNotifier.value = _sampleCv(language: 'ar', signature: 's3');
      await tester.pumpAndSettle();
      expect(api.templateCalls, ['en', 'ar']);

      // Switching back to 'en' hits the in-memory TTL cache (no 3rd network call).
      cvNotifier.value = _sampleCv(language: 'en', signature: 's4');
      await tester.pumpAndSettle();
      expect(api.templateCalls, ['en', 'ar']);
    });

    testWidgets(
        'maps PdfExportState.apiError to specific localized snackbar messages',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final lang in ['en', 'ar']) {
        AppLocale.languageCode.value = lang;
        final cases = <(ApiException, String Function(AppLocalizations))>[
          (
            const ApiException.network('No internet'),
            (l) => l.sharedErrorNetworkSubtitle,
          ),
          (
            const ApiException.timeout('Timed out'),
            (l) => l.sharedErrorTimeoutSubtitle,
          ),
          (
            ApiException.fromStatus(422, message: 'Missing contact details'),
            (_) => 'Missing contact details',
          ),
          (
            ApiException.fromStatus(429, message: 'Too many requests'),
            (l) => l.sharedErrorTitleRateLimited,
          ),
          (
            ApiException.fromStatus(500, message: 'Server error'),
            (l) => l.cvShareFailed,
          ),
        ];

        for (final (apiError, expectedText) in cases) {
          final pdfClient = _ControlledPdfClient()..error = apiError;
          final api = _ControlledCvApi(pdfClient: pdfClient);

          await tester.pumpWidget(ProviderScope(
            key: UniqueKey(),
            overrides: [
              cvApiServiceProvider.overrideWithValue(api),
              authApiServiceProvider.overrideWithValue(_ProAuthApi()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightFor(arabic: lang == 'ar'),
              locale: Locale(lang),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: GeneratedCvScreen(generatedCv: _sampleCv(language: lang)),
            ),
          ));
          await tester.pumpAndSettle();

          final l = AppLocalizations.of(
            tester.element(find.byType(GeneratedCvScreen)),
          );
          final shareFinder = find.byKey(GeneratedCvScreen.shareKey);
          await tester.ensureVisible(shareFinder);
          await tester.tap(shareFinder);
          await tester.pumpAndSettle();

          expect(
            find.text(expectedText(l)),
            findsOneWidget,
            reason: '$lang / ${apiError.type}',
          );
          await tester.pump(const Duration(seconds: 5));
        }
      }
    });
  });

  group('CvTemplatePicker localization', () {
    for (final english in [true, false]) {
      testWidgets(
          'english=$english shows localized nameEn/nameAr and never raw slug subtitles',
          (tester) async {
        final templates = _templates();
        CvTemplate? picked;

        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightFor(arabic: !english),
          locale: Locale(english ? 'en' : 'ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  picked = await showModalBottomSheet<CvTemplate>(
                    context: context,
                    builder: (_) => CvTemplatePicker(
                      templates: templates,
                      english: english,
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        final l = AppLocalizations.of(
          tester.element(find.byType(CvTemplatePicker)),
        );

        for (final t in templates) {
          final expectedTitle = english ? t.nameEn : t.nameAr;
          final oppositeTitle = english ? t.nameAr : t.nameEn;
          expect(find.text(expectedTitle), findsOneWidget);
          expect(find.text(oppositeTitle), findsNothing);
          expect(find.text(t.name), findsNothing);
          expect(
            find.text(t.slug),
            findsNothing,
            reason: 'raw slug ${t.slug} must never be shown to users',
          );
        }
        // Only the default template shows the default subtitle.
        expect(find.text(l.cvTemplateDefault), findsOneWidget);

        await tester.tap(find.text(english ? 'Modern Clean' : 'عصري نظيف'));
        await tester.pumpAndSettle();
        expect(picked?.slug, 'modern');
      });
    }
  });

  group('resolveCvPdfUrl & MyCvsScreen download guard', () {
    test('rethrows offline, timeout, 401, 402, and 429 instead of dead stored URL',
        () async {
      final blockingErrors = <ApiException>[
        const ApiException.network('Offline'),
        const ApiException.timeout('Timeout'),
        ApiException.fromStatus(401, message: 'Unauthorized'),
        ApiException.fromStatus(429, message: 'Rate limited'),
        const ApiException('Subscription required', statusCode: 402),
      ];

      for (final err in blockingErrors) {
        final api = _ControlledCvApi()..getCvError = err;
        await expectLater(
          resolveCvPdfUrl(
            api,
            id: 77,
            storedUrl: 'https://example.test/cvs/77.pdf?signature=stale',
            templateSlug: 'modern',
          ),
          throwsA(same(err)),
          reason: 'must rethrow ${err.type}/${err.statusCode}',
        );
      }
    });

    test('throws CvNotReadyForExportException when fresh cv.export.ready is false',
        () async {
      final api = _ControlledCvApi()
        ..nextCv = _sampleCv(
          export: {
            'ready': false,
            'blocked_reason': 'missing_contact',
            'message_en': 'Add your phone number before exporting.',
          },
        );

      await expectLater(
        resolveCvPdfUrl(
          api,
          id: 77,
          storedUrl: 'https://example.test/cvs/77.pdf?signature=stale',
        ),
        throwsA(
          isA<CvNotReadyForExportException>().having(
            (e) => e.export.message(english: true),
            'message',
            'Add your phone number before exporting.',
          ),
        ),
      );
    });

    testWidgets(
        'MyCvsScreen blocks concurrent downloads and surfaces offline errors without launching browser',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      AppLocale.languageCode.value = 'en';
      final gate = Completer<GeneratedCv>();
      final api = _ControlledCvApi(templates: const [])..getCvGate = gate;

      await tester.pumpWidget(ProviderScope(
        overrides: [
          mobileContentServiceProvider.overrideWithValue(_SingleCvContent()),
          cvApiServiceProvider.overrideWithValue(api),
          authApiServiceProvider.overrideWithValue(_ProAuthApi()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: false),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(body: MyCvsScreen()),
        ),
      ));
      await tester.pumpAndSettle();

      Future<void> tapDownloadFromMenu() async {
        final menu = find.byKey(CvDocumentCard.menuKey(77));
        await tester.ensureVisible(menu);
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.download_rounded));
        await tester.pumpAndSettle();
      }

      // First download starts and waits on getCvGate.
      await tapDownloadFromMenu();
      expect(api.getCvCalls, 1);

      // Second tap while first is in-flight is ignored by the guard.
      await tapDownloadFromMenu();
      expect(api.getCvCalls, 1);

      // Fail the in-flight request with offline error: never launch external browser.
      gate.completeError(const ApiException.network('You are offline'));
      await tester.pumpAndSettle();

      expect(launchedUrls, isEmpty);
      expect(find.text('You are offline'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
