import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/features/dashboard/application/premium_gate_controller.dart';
import 'package:sirati/features/dashboard/domain/subscription_offer.dart';
import 'package:sirati/features/dashboard/presentation/home/dashboard_navigation_bar.dart';
import 'package:sirati/features/dashboard/presentation/home/home_glass_header.dart';
import 'package:sirati/features/dashboard/presentation/premium_gate_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/services/purchases/store_purchases.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_list_section.dart';
import 'package:sirati/shared/widgets/app_list_tile.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';

Future<void> _loadFonts() async {
  final arabic = FontLoader('IBM Plex Sans Arabic')
    ..addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  await arabic.load();

  // Load MaterialIcons from Flutter SDK if available so icons render cleanly.
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final candidates = <String>[
    if (flutterRoot != null)
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    'C:/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    'C:/src/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) {
      final bytes = await file.readAsBytes();
      final icons = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await icons.load();
      break;
    }
  }
}

class _FakeStore implements StorePurchases {
  @override
  bool get isAvailable => true;

  @override
  Future<Map<String, StoreOffer>> offersFor({
    required int userId,
    required Map<String, int> planMonths,
  }) async =>
      const {
        'monthly': StoreOffer(planKey: 'monthly', priceString: 'SAR 19.99'),
        'semiannual': StoreOffer(
          planKey: 'semiannual',
          priceString: 'SAR 99.00',
          trial: StoreTrial(unit: StoreTrialUnit.day, count: 3),
        ),
        'annual': StoreOffer(planKey: 'annual', priceString: 'SAR 179.99'),
      };

  @override
  Future<StorePurchaseOutcome> purchase({
    required int userId,
    required String planKey,
    required bool Function() isCurrent,
  }) async =>
      const StorePurchaseCancelled();

  @override
  Future<StoreRestoreOutcome> restore({
    required int userId,
    required bool Function() isCurrent,
  }) async =>
      StoreRestoreOutcome.none;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await _loadFonts();
  });

  setUp(() {
    GlassQuality.reset();
    GlassQuality.debugVisibleBlur = 1;
  });

  tearDown(() {
    GlassQuality.reset();
    GlassQuality.debugVisibleBlur = 0;
  });

  Future<void> pumpPhone(
    WidgetTester tester, {
    required Widget home,
    bool dark = false,
  }) async {
    tester.view.physicalSize = const Size(412 * 2, 915 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storePurchasesProvider.overrideWithValue(_FakeStore()),
          subscriptionOfferProvider.overrideWith(
            (ref) async => const SubscriptionOffer(
              subscribed: false,
              trialDays: 3,
              currency: 'SAR',
              plans: [
                SubscriptionPlan(
                  key: 'semiannual',
                  periodMonths: 6,
                  price: 99.00,
                  currency: 'SAR',
                  nameAr: '6 أشهر',
                  nameEn: '6 Months',
                  badgeAr: 'الأكثر توفيراً',
                  badgeEn: 'Best Value',
                  isDefault: true,
                ),
                SubscriptionPlan(
                  key: 'annual',
                  periodMonths: 12,
                  price: 179.99,
                  currency: 'SAR',
                  nameAr: 'سنوي',
                  nameEn: 'Annual',
                  isDefault: false,
                ),
                SubscriptionPlan(
                  key: 'monthly',
                  periodMonths: 1,
                  price: 19.99,
                  currency: 'SAR',
                  nameAr: 'شهري',
                  nameEn: 'Monthly',
                  isDefault: false,
                ),
              ],
            ),
          ),
          storeCatalogProvider.overrideWith(
            (ref) async => const StoreCatalog(
              userId: 1,
              offers: {
                'monthly':
                    StoreOffer(planKey: 'monthly', priceString: 'SAR 19.99'),
                'semiannual': StoreOffer(
                  planKey: 'semiannual',
                  priceString: 'SAR 99.00',
                  trial: StoreTrial(unit: StoreTrialUnit.day, count: 3),
                ),
                'annual':
                    StoreOffer(planKey: 'annual', priceString: 'SAR 179.99'),
              },
            ),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark
              ? AppTheme.darkFor(arabic: true)
              : AppTheme.lightFor(arabic: true),
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    '1. Android Home Glass Shell (Light RTL)',
    (tester) async {
      await pumpPhone(
        tester,
        home: Scaffold(
          extendBody: true,
          backgroundColor: SiratiColors.light.pageBackground,
          body: CustomScrollView(
            key: const ValueKey('home-scroll'),
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _FixedHeaderDelegate(
                  height: 76,
                  child: HomeGlassHeader(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: Color(0xFF006A60),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'أ',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'سيرتي',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF171D1B),
                              ),
                            ),
                          ),
                          const Icon(Icons.notifications_none_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                sliver: SliverList.list(
                  children: const [
                    Text(
                      'أهلاً بك، أحمد',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF171D1B),
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'جهّز سيرتك الذاتية لتجاوز أنظمة ATS بثقة',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF3C4947),
                      ),
                    ),
                    SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.description_rounded,
                                    color: Color(0xFF007F73), size: 28),
                                SizedBox(height: 12),
                                Text(
                                  'إنشاء سيرة ذاتية',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'قوالب متوافقة مع ATS',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF3C4947),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.analytics_rounded,
                                    color: Color(0xFF007F73), size: 28),
                                SizedBox(height: 12),
                                Text(
                                  'فحص ATS',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'تحليل فوري ونصائح عملية',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF3C4947),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 20),
                    AppCard(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.work_rounded,
                            color: Color(0xFF007F73)),
                        title: Text(
                          'مهندس برمجيات أول • الرياض',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('تطابق 92% مع سيرتك الأخيرة'),
                      ),
                    ),
                    SizedBox(height: 12),
                    AppCard(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.auto_awesome_rounded,
                            color: Color(0xFF007F73)),
                        title: Text(
                          'مطابقة الوظائف بالذكاء الاصطناعي',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('اكتشف الكلمات المفتاحية المفقودة'),
                      ),
                    ),
                    SizedBox(height: 12),
                    AppCard(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.workspace_premium_rounded,
                            color: Color(0xFF007F73)),
                        title: Text(
                          'سيرتي بلس',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('تجربة مجانية 3 أيام • تحميل PDF نظيف'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: DashboardNavigationBar(
            current: DashboardTab.home,
            onChanged: (_) {},
          ),
        ),
      );
      // Scroll slightly so HomeGlassHeader shows frosted glass.
      await tester.drag(
        find.byKey(const ValueKey('home-scroll')),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('previews/android_glass_home_light.png'),
      );
    },
    tags: const ['golden'],
  );

  testWidgets(
    '2. Android Premium Paywall with GlassAppBar (Light RTL)',
    (tester) async {
      await pumpPhone(tester, home: const PremiumGateScreen());
      await tester.drag(find.byType(ListView), const Offset(0, -80));
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('previews/android_glass_paywall_light.png'),
      );
    },
    tags: const ['golden'],
  );

  testWidgets(
    '3. Android Settings with GlassAppBar (Dark OLED RTL)',
    (tester) async {
      await pumpPhone(
        tester,
        dark: true,
        home: GroupedSurface(
          child: Scaffold(
            backgroundColor: SiratiColors.dark.groupedBackground,
            appBar: const GlassAppBar(title: Text('الإعدادات')),
            body: ListView(
              key: const ValueKey('settings-scroll'),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              children: const [
                AppListSection(
                  header: 'الحساب',
                  children: [
                    AppListTile(
                      leading: Icon(Icons.person_outline_rounded),
                      title: 'الملف الشخصي',
                      subtitle: 'أحمد العتيبي',
                    ),
                    AppListTile(
                      leading: Icon(Icons.workspace_premium_outlined),
                      title: 'إدارة الاشتراك',
                      subtitle: 'سيرتي بلس • نشط',
                    ),
                    AppListTile(
                      leading: Icon(Icons.lock_outline_rounded),
                      title: 'تغيير كلمة المرور',
                    ),
                  ],
                ),
                SizedBox(height: 16),
                AppListSection(
                  header: 'التفضيلات',
                  children: [
                    AppListTile(
                      leading: Icon(Icons.language_rounded),
                      title: 'اللغة',
                      subtitle: 'العربية',
                    ),
                    AppListTile(
                      leading: Icon(Icons.dark_mode_outlined),
                      title: 'المظهر',
                      subtitle: 'داكن',
                    ),
                    AppListTile(
                      leading: Icon(Icons.notifications_none_rounded),
                      title: 'الإشعارات',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.drag(
        find.byKey(const ValueKey('settings-scroll')),
        const Offset(0, -60),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('previews/android_glass_settings_dark.png'),
      );
    },
    tags: const ['golden'],
  );
}

class _FixedHeaderDelegate extends SliverPersistentHeaderDelegate {
  _FixedHeaderDelegate({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) =>
      child;

  @override
  bool shouldRebuild(_FixedHeaderDelegate oldDelegate) =>
      height != oldDelegate.height || child != oldDelegate.child;
}
