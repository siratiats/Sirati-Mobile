import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_navigation_bar.dart';
import 'package:sirati/features/dashboard/presentation/home_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/notification_service.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const secureStorage =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    AppLocale.languageCode.value = 'en';
    MobileContentService.invalidate();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, (call) async => null);
  });

  tearDown(() {
    NotificationService.instance.onNotificationTap = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, null);
  });

  MockClient buildMockClient() {
    return MockClient(
      (_) async => http.Response(
        '{"data":{"items":[]}}',
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    required Size size,
    required Locale locale,
    required bool dark,
    int initialIndex = 0,
  }) async {
    AppLocale.languageCode.value = locale.languageCode;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final arabic = locale.languageCode == 'ar';
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: dark
              ? AppTheme.darkFor(arabic: arabic)
              : AppTheme.lightFor(arabic: arabic),
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: HomeScreen(initialIndex: initialIndex),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Compact (390x844) shows bottom nav and NOT NavigationRail',
      (tester) async {
    final client = buildMockClient();
    await http.runWithClient(() async {
      await pumpHome(
        tester,
        size: const Size(390, 844),
        locale: const Locale('en'),
        dark: false,
      );

      expect(find.byType(DashboardNavigationBar), findsOneWidget);
      expect(find.byKey(HomeScreen.navigationRailKey), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Medium (780x840) shows compact NavigationRail and NOT bottom nav',
      (tester) async {
    final client = buildMockClient();
    await http.runWithClient(() async {
      await pumpHome(
        tester,
        size: const Size(780, 840),
        locale: const Locale('en'),
        dark: false,
      );

      expect(find.byKey(HomeScreen.navigationRailKey), findsOneWidget);
      expect(find.byType(DashboardNavigationBar), findsNothing);

      final rail =
          tester.widget<NavigationRail>(find.byKey(HomeScreen.navigationRailKey));
      expect(rail.extended, isFalse);

      // LTR: rail sits on the start (left) edge of the tab stack.
      final railRect = tester.getRect(find.byKey(HomeScreen.navigationRailKey));
      final bodyRect = tester.getRect(find.byType(MotionTabStack));
      expect(railRect.right, lessThanOrEqualTo(bodyRect.left));
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets(
      'Expanded (1180x820) shows extended NavigationRail and NOT bottom nav',
      (tester) async {
    final client = buildMockClient();
    await http.runWithClient(() async {
      await pumpHome(
        tester,
        size: const Size(1180, 820),
        locale: const Locale('ar'),
        dark: true,
      );

      expect(find.byKey(HomeScreen.navigationRailKey), findsOneWidget);
      expect(find.byType(DashboardNavigationBar), findsNothing);

      final rail =
          tester.widget<NavigationRail>(find.byKey(HomeScreen.navigationRailKey));
      expect(rail.extended, isTrue);

      // RTL: rail sits on the start (right) edge of the tab stack.
      final railRect = tester.getRect(find.byKey(HomeScreen.navigationRailKey));
      final bodyRect = tester.getRect(find.byType(MotionTabStack));
      expect(railRect.left, greaterThanOrEqualTo(bodyRect.right));
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final dark in const [false, true]) {
      final mode = '${locale.languageCode} ${dark ? 'dark' : 'light'}';

      testWidgets(
          'Live fold/unfold (390x844 -> 780x840 -> 390x844) preserves tab index '
          'and state with zero overflow and WCAG AA contrast ($mode)',
          (tester) async {
        final client = buildMockClient();
        await http.runWithClient(() async {
          await pumpHome(
            tester,
            size: const Size(390, 844),
            locale: locale,
            dark: dark,
            initialIndex: DashboardTab.education.index,
          );

          // Verify initial compact state on Education tab.
          expect(find.byType(DashboardNavigationBar), findsOneWidget);
          expect(find.byKey(HomeScreen.navigationRailKey), findsNothing);
          expect(
            tester.widget<MotionTabStack>(find.byType(MotionTabStack)).currentIndex,
            DashboardTab.education.index,
          );
          final tabStackStateBefore =
              tester.state(find.byType(MotionTabStack));

          // Unfold: 390x844 -> 780x840 (Medium).
          tester.view.physicalSize = const Size(780, 840);
          await tester.pumpAndSettle();

          expect(find.byKey(HomeScreen.navigationRailKey), findsOneWidget);
          expect(find.byType(DashboardNavigationBar), findsNothing);
          expect(tester.takeException(), isNull);

          final rail = tester.widget<NavigationRail>(
            find.byKey(HomeScreen.navigationRailKey),
          );
          expect(rail.extended, isFalse);
          expect(
            rail.selectedIndex,
            DashboardNavigationBar.order.indexOf(DashboardTab.education),
          );
          expect(
            tester.widget<MotionTabStack>(find.byType(MotionTabStack)).currentIndex,
            DashboardTab.education.index,
          );
          // Same State instance confirms no remount occurred during unfold.
          expect(
            identical(
              tabStackStateBefore,
              tester.state(find.byType(MotionTabStack)),
            ),
            isTrue,
          );

          // Strict WCAG AA contrast verification on NavigationRail tokens.
          // The rail sits inside a GlassSurface (transparent rail background),
          // so verify contrast over both pure-black and pure-white backdrops
          // behind the glass fill, plus the solid surface fallback.
          final c = tester
              .element(find.byKey(HomeScreen.navigationRailKey))
              .sirati;
          final railBackgrounds = rail.backgroundColor!.a < 1
              ? [
                  Color.alphaBlend(c.glassFill, const Color(0xFF000000)),
                  Color.alphaBlend(c.glassFill, const Color(0xFFFFFFFF)),
                  c.surface,
                ]
              : [rail.backgroundColor!];
          final indicator = rail.indicatorColor!;
          final selectedLabelColor = rail.selectedLabelTextStyle!.color!;
          final unselectedLabelColor = rail.unselectedLabelTextStyle!.color!;
          final selectedIconColor = rail.selectedIconTheme!.color!;
          final unselectedIconColor = rail.unselectedIconTheme!.color!;

          for (final bg in railBackgrounds) {
            final blendedIndicator = Color.alphaBlend(indicator, bg);
            expect(
              AppContrast.ratio(selectedLabelColor, bg),
              greaterThanOrEqualTo(4.5),
              reason: 'selected rail label on surface $bg ($mode)',
            );
            expect(
              AppContrast.ratio(selectedLabelColor, blendedIndicator),
              greaterThanOrEqualTo(4.5),
              reason: 'selected rail label on indicator $blendedIndicator ($mode)',
            );
            expect(
              AppContrast.ratio(unselectedLabelColor, bg),
              greaterThanOrEqualTo(4.5),
              reason: 'unselected rail label on surface $bg ($mode)',
            );
            expect(
              AppContrast.ratio(selectedIconColor, blendedIndicator),
              greaterThanOrEqualTo(3.0),
              reason: 'selected rail icon on indicator $blendedIndicator ($mode)',
            );
            expect(
              AppContrast.ratio(unselectedIconColor, bg),
              greaterThanOrEqualTo(3.0),
              reason: 'unselected rail icon on surface $bg ($mode)',
            );
          }

          // Switch tab via NavigationRail (to JobNews) while unfolded.
          final jobNewsDestIndex =
              DashboardNavigationBar.order.indexOf(DashboardTab.jobNews);
          final l10n = AppLocalizations.of(
            tester.element(find.byKey(HomeScreen.navigationRailKey)),
          );
          await tester.tap(
            find.descendant(
              of: find.byKey(HomeScreen.navigationRailKey),
              matching: find.text(l10n.dashboardNavJobNews),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            tester
                .widget<NavigationRail>(find.byKey(HomeScreen.navigationRailKey))
                .selectedIndex,
            jobNewsDestIndex,
          );

          // Fold back: 780x840 -> 390x844 (Compact).
          tester.view.physicalSize = const Size(390, 844);
          await tester.pumpAndSettle();

          expect(find.byType(DashboardNavigationBar), findsOneWidget);
          expect(find.byKey(HomeScreen.navigationRailKey), findsNothing);
          expect(tester.takeException(), isNull);
          expect(
            tester
                .widget<DashboardNavigationBar>(
                    find.byType(DashboardNavigationBar))
                .current,
            DashboardTab.jobNews,
          );
          expect(
            tester.widget<MotionTabStack>(find.byType(MotionTabStack)).currentIndex,
            DashboardTab.jobNews.index,
          );
          expect(
            identical(
              tabStackStateBefore,
              tester.state(find.byType(MotionTabStack)),
            ),
            isTrue,
          );
        }, () => client);
      });
    }
  }
}
