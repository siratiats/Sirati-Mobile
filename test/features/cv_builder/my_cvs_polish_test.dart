import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs/cv_document_card.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs/my_cvs_tools.dart';
import 'package:sirati/features/cv_builder/presentation/my_cvs_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

import '../../support/app_screens.dart' show loadAppFonts;
import '../../support/contrast_probe.dart';

class _Content extends MobileContentService {
  _Content(this.items);
  final List<Map<String, dynamic>> items;

  @override
  Future<Map<String, dynamic>> myCvs(
    bool english, {
    bool force = false,
  }) async =>
      {'title': english ? 'My CVs' : 'سيرتي', 'items': items};
}

Map<String, dynamic> _cv(
  int id, {
  int? score,
  String? title,
  bool isDraft = false,
}) =>
    {
      'id': id,
      'title': title ?? 'Senior Flutter Engineer CV $id',
      'score_total': score,
      'is_draft': isDraft,
      'updated_label': '2 days ago',
      'can_download': true,
      'pdf_url': 'https://example.test/$id.pdf',
      'template_pdf_url': 'https://example.test/$id.pdf',
    };

void main() {
  setUpAll(loadAppFonts);

  late List<RouteSettings> pushed;
  late List<String> haptics;

  setUp(() {
    pushed = [];
    haptics = [];
    LivelyIcon.debugResetTurns();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    List<Map<String, dynamic>> items, {
    String language = 'en',
    bool dark = false,
    bool reduceMotion = false,
    Size size = const Size(390, 844),
    double textScale = 1.0,
    bool settle = true,
  }) async {
    await tester.pumpWidget(const SizedBox());
    AppLocale.languageCode.value = language;
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final arabic = language == 'ar';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobileContentServiceProvider.overrideWithValue(_Content(items)),
        ],
        child: MaterialApp(
          theme: dark
              ? AppTheme.darkFor(arabic: arabic)
              : AppTheme.lightFor(arabic: arabic),
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: const Scaffold(body: MyCvsScreen()),
          onGenerateRoute: (settings) {
            pushed.add(settings);
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('pushed')),
            );
          },
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  group('Living frosted glass empty state', () {
    testWidgets(
        'renders GlassSurface with emptyGlassKey, calm LivelyIcon, and '
        'tactile PressScale CTAs with selectionClick haptics', (tester) async {
      await pumpScreen(tester, const []);

      final glassFinder = find.byKey(MyCvsScreen.emptyGlassKey);
      expect(glassFinder, findsOneWidget);
      final glass = tester.widget<GlassSurface>(glassFinder);
      expect(glass.borderRadius, AppRadius.cardAll);
      expect(glass.elevated, isFalse);
      expect(glass.showBorder, isTrue);

      // Calm floating LivelyIcon document icon inside the frosted glass card.
      final iconFinder = find.descendant(
        of: glassFinder,
        matching: find.byWidgetPredicate(
          (w) =>
              w is LivelyIcon &&
              w.icon == Icons.description_outlined &&
              w.life == IconLife.float,
        ),
      );
      expect(iconFinder, findsOneWidget);

      // Existing CTA keys are preserved and wrapped in PressScale.
      final createFinder = find.byKey(MyCvsEmptyCard.createKey);
      final uploadFinder = find.byKey(MyCvsEmptyCard.uploadKey);
      expect(createFinder, findsOneWidget);
      expect(uploadFinder, findsOneWidget);
      expect(
        find.ancestor(of: createFinder, matching: find.byType(PressScale)),
        findsWidgets,
      );
      expect(
        find.ancestor(of: uploadFinder, matching: find.byType(PressScale)),
        findsWidgets,
      );

      // Tapping Upload triggers selectionClick haptic and navigates.
      await tester.ensureVisible(uploadFinder);
      await tester.pumpAndSettle();
      haptics.clear();
      await tester.tap(uploadFinder);
      await tester.pumpAndSettle();
      expect(haptics, contains('HapticFeedbackType.selectionClick'));
      expect(pushed.single.name, AppRoutes.atsScan);
    });

    testWidgets(
        'reduced motion snaps empty glass card with zero running animations '
        'and suppresses selectionClick haptics', (tester) async {
      await pumpScreen(
        tester,
        const [],
        reduceMotion: true,
        settle: false,
      );

      final glassFinder = find.byKey(MyCvsScreen.emptyGlassKey);
      expect(glassFinder, findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      expect(effectiveAncestorOpacityOf(tester.element(glassFinder)), 1.0);

      // Tapping Upload still works while suppressing haptic under reduce.
      final uploadFinder = find.byKey(MyCvsEmptyCard.uploadKey);
      await tester.ensureVisible(uploadFinder);
      await tester.pump();
      haptics.clear();
      await tester.tap(uploadFinder);
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);
      expect(pushed.single.name, AppRoutes.atsScan);
    });
  });

  group('Staggered MotionReveal & tactile quick actions', () {
    testWidgets('CV cards use staggered MotionReveal capped at maxRevealDelay',
        (tester) async {
      final items = [
        for (var i = 1; i <= 4; i++) _cv(i, score: i.isEven ? 84 : null),
      ];
      await pumpScreen(tester, items, settle: false);

      // Tools card is order 0, CV cards are order 1..N.
      final reveals = tester
          .widgetList<MotionReveal>(find.byType(MotionReveal))
          .toList();
      expect(reveals.length, greaterThanOrEqualTo(3));
      expect(reveals.first.order, 0);
      for (var i = 1; i < reveals.length; i++) {
        expect(reveals[i].order, i);
      }

      // After maxRevealDelay + reveal duration, all visible cards settle to 1.0.
      await tester.pump(MotionDurations.maxRevealDelay + MotionDurations.medium);
      await tester.pumpAndSettle();
      for (final card in find.byType(CvDocumentCard).evaluate()) {
        expect(effectiveAncestorOpacityOf(card), 1.0);
      }
    });

    testWidgets('reduced motion renders all CV cards immediately without fade',
        (tester) async {
      final items = [
        _cv(1, score: 91),
        _cv(2, score: 42),
        _cv(3),
      ];
      await pumpScreen(tester, items, reduceMotion: true, settle: false);

      expect(tester.hasRunningAnimations, isFalse);
      for (final card in find.byType(CvDocumentCard).evaluate()) {
        expect(effectiveAncestorOpacityOf(card), 1.0);
      }
    });

    testWidgets(
        'quick action buttons wrap PressScale and fire selectionClick haptic',
        (tester) async {
      await pumpScreen(tester, [_cv(10)]);

      // Tool tiles fire selectionClick.
      haptics.clear();
      final scanTool = find.byKey(MyCvsToolsCard.scanKey);
      expect(
        find.descendant(of: scanTool, matching: find.byType(PressScale)),
        findsOneWidget,
      );
      await tester.tap(scanTool);
      await tester.pumpAndSettle();
      expect(haptics, contains('HapticFeedbackType.selectionClick'));
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();

      // Card "Scan now" button wraps PressScale and fires selectionClick.
      final cardScan = find.byKey(CvDocumentCard.scanKey(10));
      expect(
        find.ancestor(of: cardScan, matching: find.byType(PressScale)),
        findsWidgets,
      );
      await tester.ensureVisible(cardScan);
      await tester.pumpAndSettle();
      haptics.clear();
      await tester.tap(cardScan);
      await tester.pumpAndSettle();
      expect(haptics, contains('HapticFeedbackType.selectionClick'));
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();

      // Card "Open" button wraps PressScale and fires selectionClick.
      final cardOpen = find.byKey(CvDocumentCard.openKey(10));
      expect(
        find.ancestor(of: cardOpen, matching: find.byType(PressScale)),
        findsWidgets,
      );
      await tester.ensureVisible(cardOpen);
      await tester.pumpAndSettle();
      haptics.clear();
      await tester.tap(cardOpen);
      await tester.pumpAndSettle();
      expect(haptics, contains('HapticFeedbackType.selectionClick'));
    });
  });

  group('Strict WCAG AA contrast & 320px + 2.0x text scale', () {
    for (final language in ['en', 'ar']) {
      for (final dark in [false, true]) {
        final variant = '$language/${dark ? 'dark' : 'light'}';

        testWidgets(
            '$variant: empty frosted glass state passes strict AA contrast '
            'with zero overflow at 320px x2.0', (tester) async {
          await pumpScreen(
            tester,
            const [],
            language: language,
            dark: dark,
            size: const Size(320, 568),
            textScale: 2.0,
          );

          await tester.scrollUntilVisible(
            find.byKey(MyCvsScreen.emptyGlassKey),
            250,
            scrollable: find.byType(Scrollable),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(MyCvsScreen.emptyGlassKey), findsOneWidget);
          expectAllTextAa('$variant empty 320px x2.0');
          expectAllIconsAa('$variant empty 320px x2.0');
          expect(tester.takeException(), isNull);
        });

        testWidgets(
            '$variant: populated CV cards pass strict AA contrast with zero '
            'overflow at 320px x2.0', (tester) async {
          await pumpScreen(
            tester,
            [
              _cv(1, score: 92, title: 'مطور Flutter Engineer'),
              _cv(2, score: 38, title: 'Backend Developer CV'),
              _cv(3, title: 'Product Manager CV'),
              _cv(4, isDraft: true, title: 'Draft CV'),
            ],
            language: language,
            dark: dark,
            size: const Size(320, 568),
            textScale: 2.0,
          );

          await tester.drag(find.byType(ListView), const Offset(0, -400));
          await tester.pumpAndSettle();

          expectAllTextAa('$variant populated 320px x2.0');
          expectAllIconsAa('$variant populated 320px x2.0');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
