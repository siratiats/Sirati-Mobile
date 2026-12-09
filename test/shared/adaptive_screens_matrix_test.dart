import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/auth/presentation/login_screen.dart';
import 'package:sirati/features/auth/presentation/register_screen.dart';
import 'package:sirati/features/dashboard/application/premium_gate_controller.dart';
import 'package:sirati/features/dashboard/data/subscription_plans_repository.dart';
import 'package:sirati/features/dashboard/domain/subscription_offer.dart';
import 'package:sirati/features/dashboard/presentation/premium_gate_screen.dart';
import 'package:sirati/features/jobs/presentation/job_news_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/services/job_titles_provider.dart';
import 'package:sirati/shared/services/mobile_content_service.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/services/purchases/store_purchases.dart';
import 'package:sirati/shared/theme/app_theme.dart';

class _DeviceProfile {
  const _DeviceProfile({
    required this.name,
    required this.size,
    this.textScale = 1.0,
    this.displayFeatures = const <DisplayFeature>[],
    this.expectMasterDetail = false,
  });

  final String name;
  final Size size;
  final double textScale;
  final List<DisplayFeature> displayFeatures;
  final bool expectMasterDetail;
}

const _deviceMatrix = <_DeviceProfile>[
  _DeviceProfile(
    name: '320x568 (narrow cover 1.3x)',
    size: Size(320, 568),
    textScale: 1.3,
  ),
  _DeviceProfile(
    name: '390x844 (standard phone)',
    size: Size(390, 844),
  ),
  _DeviceProfile(
    name: '780x840 (unfolded hinge)',
    size: Size(780, 840),
    displayFeatures: [
      DisplayFeature(
        bounds: Rect.fromLTWH(380, 0, 20, 840),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureFlat,
      ),
    ],
  ),
  _DeviceProfile(
    name: '1180x820 (iPad landscape)',
    size: Size(1180, 820),
    expectMasterDetail: true,
  ),
];

class _FakeContentService extends MobileContentService {
  @override
  Future<Map<String, dynamic>> jobNews(
    bool english, {
    String? category,
    String? preset,
    String? city,
    String? region,
    int? jobTitleId,
    bool? isRemote,
    bool? isVerified,
    String? sourceType,
    String? employmentType,
    String? query,
    bool force = false,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    return {
      'title': english ? 'Job News' : 'أخبار الوظائف',
      'items': [
        {
          'id': 101,
          'language': english ? 'en' : 'ar',
          'title': english
              ? 'Senior Flutter Engineer'
              : 'مهندس فلاتر أول لتطبيقات الجوال',
          'body': english
              ? 'Build adaptive mobile experiences across phones, tablets, and foldables.'
              : 'تطوير تطبيقات جوال متجاوبة تعمل بسلاسة على الهواتف والأجهزة اللوحية والقابلة للطي.',
          'company': english ? 'Sirati Tech' : 'سيرتي للتقنية',
          'location': english ? 'Riyadh' : 'الرياض',
          'category': 'tech',
          'is_remote': true,
          'apply_method': 'url',
          'apply_url': 'https://careers.siratie.com/jobs/101',
          'source_type': 'company',
          'published_at': now,
          'skills_required': const ['Flutter', 'Dart', 'Riverpod'],
        },
        {
          'id': 102,
          'language': english ? 'en' : 'ar',
          'title': english ? 'Backend Laravel Engineer' : 'مهندس باك إند لارافيل',
          'body': english
              ? 'Design resilient REST APIs and background queues.'
              : 'تصميم واجهات برمجية عالية الاعتمادية وإدارة قوائم المهام.',
          'company': english ? 'Cloud Arabia' : 'سحابة العربية',
          'location': english ? 'Jeddah' : 'جدة',
          'category': 'tech',
          'is_remote': false,
          'apply_method': 'email',
          'apply_email': 'jobs@cloudarabia.example',
          'published_at': now,
          'skills_required': const ['PHP', 'Laravel', 'MySQL'],
        },
      ],
    };
  }
}

class _FakePlansRepository extends SubscriptionPlansRepository {
  @override
  Future<SubscriptionOffer> load() async {
    return SubscriptionOffer.fromJson({
      'data': {
        'plans': [
          {
            'key': 'monthly',
            'product_id': 'sirati_monthly',
            'period_months': 1,
            'price': 19.99,
            'name_ar': 'شهري',
            'name_en': 'Monthly',
            'is_default': false,
            'currency': 'SAR',
            'trial_days': 0,
          },
          {
            'key': 'semiannual',
            'product_id': 'sirati_semiannual',
            'period_months': 6,
            'price': 99.0,
            'price_per_month': 16.5,
            'name_ar': 'نصف سنوي',
            'name_en': '6 Months',
            'badge_ar': 'الأكثر شيوعاً',
            'badge_en': 'Most popular',
            'is_default': true,
            'currency': 'SAR',
            'trial_days': 3,
          },
        ],
        'currency': 'SAR',
        'trial_days': 3,
        'access': {'is_subscribed': false},
      },
    });
  }
}

class _UnavailableStore implements StorePurchases {
  @override
  bool get isAvailable => false;

  @override
  Future<Map<String, StoreOffer>> offersFor({
    required int userId,
    required Map<String, int> planMonths,
  }) async =>
      const {};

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
  tearDown(() => AppLocale.languageCode.value = 'ar');

  Future<void> pumpAdaptiveScreen(
    WidgetTester tester, {
    required _DeviceProfile profile,
    required String language,
    required Widget screen,
    bool wrapInScaffold = false,
  }) async {
    tester.view.physicalSize = profile.size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AppLocale.languageCode.value = language;
    final arabic = language == 'ar';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          jobTitlesProvider.overrideWith((ref) async => const <JobTitle>[]),
          mobileContentServiceProvider
              .overrideWithValue(_FakeContentService()),
          subscriptionPlansRepositoryProvider
              .overrideWithValue(_FakePlansRepository()),
          storePurchasesProvider.overrideWithValue(_UnavailableStore()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightFor(arabic: arabic),
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(profile.textScale),
              displayFeatures: profile.displayFeatures,
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: wrapInScaffold ? Scaffold(body: screen) : screen,
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final language in const ['en', 'ar']) {
    for (final profile in _deviceMatrix) {
      group('${profile.name} [$language]', () {
        testWidgets('LoginScreen renders without overflow', (tester) async {
          await pumpAdaptiveScreen(
            tester,
            profile: profile,
            language: language,
            screen: const LoginScreen(),
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(LoginScreen), findsOneWidget);
        });

        testWidgets('RegisterScreen renders without overflow', (tester) async {
          await pumpAdaptiveScreen(
            tester,
            profile: profile,
            language: language,
            screen: const RegisterScreen(),
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(RegisterScreen), findsOneWidget);
        });

        testWidgets('PremiumGateScreen renders without overflow',
            (tester) async {
          await pumpAdaptiveScreen(
            tester,
            profile: profile,
            language: language,
            screen: const PremiumGateScreen(),
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(PremiumGateScreen), findsOneWidget);
        });

        testWidgets('JobNewsScreen renders without overflow', (tester) async {
          await pumpAdaptiveScreen(
            tester,
            profile: profile,
            language: language,
            screen: const JobNewsScreen(),
            wrapInScaffold: true,
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(JobNewsScreen), findsOneWidget);

          if (profile.expectMasterDetail) {
            expect(
              find.byKey(JobNewsScreen.masterDetailKey),
              findsOneWidget,
              reason:
                  'Expanded width (${profile.size.width}) should use Master-Detail',
            );
          } else {
            expect(
              find.byKey(JobNewsScreen.masterDetailKey),
              findsNothing,
              reason:
                  'Width (${profile.size.width}) < 840 should stay single-column',
            );
          }
        });
      });
    }
  }
}
