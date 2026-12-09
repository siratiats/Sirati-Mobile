import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/application/pdf_export_controller.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv/floating_template_dock.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/auth_api_service.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';

import '../../support/contrast_probe.dart';

List<CvTemplate> _sixTemplates() => const [
      CvTemplate(
        id: 1,
        slug: 'classic',
        name: 'Classic',
        nameAr: 'كلاسيكي',
        nameEn: 'Classic',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: true,
      ),
      CvTemplate(
        id: 2,
        slug: 'modern',
        name: 'Modern',
        nameAr: 'عصري',
        nameEn: 'Modern',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
      CvTemplate(
        id: 3,
        slug: 'executive',
        name: 'Executive',
        nameAr: 'تنفيذي',
        nameEn: 'Executive',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
      CvTemplate(
        id: 4,
        slug: 'technical',
        name: 'Technical',
        nameAr: 'تقني',
        nameEn: 'Technical',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
      CvTemplate(
        id: 5,
        slug: 'creative',
        name: 'Creative',
        nameAr: 'إبداعي',
        nameEn: 'Creative',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
      CvTemplate(
        id: 6,
        slug: 'corporate',
        name: 'Corporate',
        nameAr: 'مؤسسي',
        nameEn: 'Corporate',
        previewImageUrl: null,
        languageDirection: 'rtl',
        supportedLanguages: ['ar', 'en'],
        supportedSections: ['summary', 'experience', 'education', 'skills'],
        isDefault: false,
      ),
    ];

GeneratedCv _sampleCv({
  String language = 'en',
  bool templateLink = true,
}) =>
    GeneratedCv.fromJson({
      'id': 42,
      'full_name': language == 'ar' ? 'سارة أحمد' : 'Sara Ahmed',
      'target_job_title':
          language == 'ar' ? 'مهندسة برمجيات' : 'Software Engineer',
      'language': language,
      'generated_markdown': '## Summary\n- Built resilient backend services\n'
          '## Skills\n- Dart, Flutter, Laravel',
      'email': 'sara@example.test',
      'phone': '+966501234567',
      'ai_status': 'completed',
      'score_total': 88,
      'grade': 'A',
      'pdf_url': 'https://example.test/cvs/42.pdf',
      if (templateLink) 'template_pdf_url': 'https://example.test/cvs/42.pdf',
    });

final _pdfBytes = [...ascii.encode('%PDF-1.7\n'), 0, 255, 37, 80, 10];

class _TemplateApi extends CvApiService {
  _TemplateApi({required this.templates});

  final List<CvTemplate> templates;
  final List<Uri> pdfRequests = [];

  @override
  Future<GeneratedCv> getGeneratedCv(int id) async => _sampleCv();

  @override
  Future<List<CvTemplate>> listCvTemplates({required String language}) async =>
      templates;

  @override
  ApiClient get apiClient => _StubPdfClient(pdfRequests);
}

class _ProAuthApi extends AuthApiService {
  @override
  Future<AuthUser?> me() async => const AuthUser(
        id: 1,
        name: 'Sara',
        email: 'sara@example.test',
        subscription: {'is_subscribed': true},
      );
}

class _StubPdfClient extends ApiClient {
  _StubPdfClient(this.requests);
  final List<Uri> requests;

  @override
  Future<List<int>> getBytes(
    String path, {
    Duration receiveTimeout = const Duration(seconds: 45),
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    requests.add(Uri.parse(path));
    return _pdfBytes;
  }
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required _TemplateApi api,
  String language = 'en',
  bool dark = false,
  bool reduceMotion = false,
  bool templateLink = true,
  Size viewport = const Size(390, 844),
  List<List<int>>? sharedFiles,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  AppLocale.languageCode.value = language;

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        cvApiServiceProvider.overrideWithValue(api),
        authApiServiceProvider.overrideWithValue(_ProAuthApi()),
        pdfShareProvider.overrideWithValue(
          (files,
              {required fileNameOverrides,
              text,
              subject,
              sharePositionOrigin}) async {
            if (sharedFiles != null) {
              for (final file in files) {
                sharedFiles.add(await file.readAsBytes());
              }
            }
          },
        ),
      ],
      child: MaterialApp(
        theme: dark
            ? AppTheme.darkFor(arabic: language == 'ar')
            : AppTheme.lightFor(arabic: language == 'ar'),
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: GeneratedCvScreen(
          generatedCv: _sampleCv(
            language: language,
            templateLink: templateLink,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

bool _isPillSelected(WidgetTester tester, String slug) {
  final ink = find.byKey(FloatingTemplateDock.itemKey(slug));
  final semantics = tester.widget<Semantics>(
    find
        .ancestor(of: ink, matching: find.byType(Semantics))
        .first,
  );
  return semantics.properties.selected == true;
}

void main() {
  const launcher = MethodChannel('plugins.flutter.io/url_launcher');
  String? launchedUrl;
  final haptics = <String>[];

  setUp(() {
    launchedUrl = null;
    haptics.clear();
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      launchedUrl = (call.arguments as Map)['url'] as String;
      return true;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments?.toString() ?? '');
      }
      return null;
    });
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(launcher, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets(
      'switches smoothly across all 6 templates and exports with selected slug',
      (tester) async {
    final templates = _sixTemplates();
    final api = _TemplateApi(templates: templates);
    final shared = <List<int>>[];

    await _pumpScreen(tester, api: api, language: 'en', sharedFiles: shared);

    // Floating Liquid Glass dock renders with exact glass configuration.
    final glass = tester.widget<GlassSurface>(
      find.byKey(GeneratedCvScreen.templateDockKey),
    );
    expect(glass.borderRadius, BorderRadius.circular(999));
    expect(glass.elevated, isTrue);
    expect(glass.showBorder, isTrue);

    // Default template is selected initially.
    expect(_isPillSelected(tester, 'classic'), isTrue);
    expect(
      find.descendant(
        of: find.byKey(GeneratedCvScreen.activeTemplateKey),
        matching: find.text('Classic'),
      ),
      findsOneWidget,
    );

    // Tap through every remaining template and verify selection + preview badge.
    for (final template in templates.skip(1)) {
      final itemFinder = find.byKey(FloatingTemplateDock.itemKey(template.slug));
      await tester.ensureVisible(itemFinder);
      await tester.pumpAndSettle();
      await tester.tap(itemFinder);
      await tester.pumpAndSettle();

      expect(_isPillSelected(tester, template.slug), isTrue);
      expect(
        find.descendant(
          of: find.byKey(GeneratedCvScreen.activeTemplateKey),
          matching: find.text(template.nameEn),
        ),
        findsOneWidget,
      );
    }

    // Haptic feedback fired for each template switch.
    expect(haptics.where((h) => h.contains('selectionClick')).length, 5);

    // Download and Share both carry the active template ('corporate').
    await tester.ensureVisible(find.byKey(GeneratedCvScreen.downloadKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(GeneratedCvScreen.downloadKey));
    await tester.pumpAndSettle();
    expect(launchedUrl, contains('template=corporate'));

    await tester.pump(const Duration(seconds: 5));

    await tester.ensureVisible(find.byKey(GeneratedCvScreen.shareKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(GeneratedCvScreen.shareKey));
    await tester.pumpAndSettle();
    expect(shared, [_pdfBytes]);
    expect(api.pdfRequests.single.queryParameters['template'], 'corporate');
  });

  testWidgets('respects reduced motion with zero running animations and no haptic',
      (tester) async {
    final api = _TemplateApi(templates: _sixTemplates());
    await _pumpScreen(
      tester,
      api: api,
      language: 'en',
      reduceMotion: true,
    );

    final modernFinder = find.byKey(FloatingTemplateDock.itemKey('modern'));
    await tester.ensureVisible(modernFinder);
    await tester.pump();
    await tester.tap(modernFinder);
    await tester.pump();

    expect(tester.hasRunningAnimations, isFalse);
    expect(_isPillSelected(tester, 'modern'), isTrue);
    expect(
      find.descendant(
        of: find.byKey(GeneratedCvScreen.activeTemplateKey),
        matching: find.text('Modern'),
      ),
      findsOneWidget,
    );
    expect(haptics, isEmpty);

    final container = tester.widget<AnimatedContainer>(
      find.descendant(
        of: modernFinder,
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(container.duration, Duration.zero);
  });

  for (final language in ['en', 'ar']) {
    for (final dark in [false, true]) {
      final mode = dark ? 'dark' : 'light';
      testWidgets(
          '$language/$mode: WCAG AA contrast and zero overflow at 320px width',
          (tester) async {
        final api = _TemplateApi(templates: _sixTemplates());
        await _pumpScreen(
          tester,
          api: api,
          language: language,
          dark: dark,
          viewport: const Size(320, 640),
        );

        expect(tester.takeException(), isNull);
        expect(
          Directionality.of(
            tester.element(find.byKey(GeneratedCvScreen.templateDockKey)),
          ),
          language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );

        // Strict WCAG AA contrast on all text (>= 4.5:1) and icons (>= 3:1),
        // including over translucent GlassSurface against both black and white.
        expectAllTextAa('template dock $language/$mode initial');
        expectAllIconsAa('template dock $language/$mode initial');

        // Scroll horizontally and switch template at 320px without overflow.
        final target = find.byKey(FloatingTemplateDock.itemKey('executive'));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(_isPillSelected(tester, 'executive'), isTrue);
        expectAllTextAa('template dock $language/$mode switched');
        expectAllIconsAa('template dock $language/$mode switched');
      });
    }
  }

  testWidgets('dock stays hidden when templates are unavailable',
      (tester) async {
    final emptyApi = _TemplateApi(templates: const []);
    await _pumpScreen(tester, api: emptyApi, templateLink: true);
    expect(find.byKey(GeneratedCvScreen.templateDockKey), findsNothing);
    expect(find.byKey(GeneratedCvScreen.activeTemplateKey), findsNothing);

    final fullApi = _TemplateApi(templates: _sixTemplates());
    await _pumpScreen(tester, api: fullApi, templateLink: false);
    expect(find.byKey(GeneratedCvScreen.templateDockKey), findsNothing);
  });
}
