import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/features/cv_builder/presentation/generated_cv_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/models/cv_template.dart';
import 'package:sirati/shared/models/generated_cv.dart';
import 'package:sirati/shared/services/cv_api_service.dart';
import 'package:sirati/shared/services/cv_api_service_provider.dart';
import 'package:sirati/shared/services/screen_security_service.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';

class _StubCvApi extends CvApiService {
  @override
  Future<List<CvTemplate>> listCvTemplates({required String language}) async =>
      const [];
}

GeneratedCv _sampleCv() => GeneratedCv.fromJson({
      'id': 42,
      'full_name': 'Nora Al-Qahtani',
      'target_job_title': 'Product Manager',
      'language': 'en',
      'generated_markdown': '## Summary\nExperienced product manager.\n'
          '## Skills\n- Strategy\n- Analytics',
      'email': 'nora@example.test',
      'phone': '+966501112233',
      'ai_status': 'completed',
      'score_total': 88,
      'grade': 'A',
      'pdf_url': 'https://example.test/cvs/42.pdf',
    });

AuthUser _userWithSubscription(Map<String, dynamic>? subscription) => AuthUser(
      id: 7,
      name: 'Nora',
      email: 'nora@example.test',
      subscription: subscription,
    );

Widget _buildGeneratedCvApp(GeneratedCv cv) {
  return ProviderScope(
    overrides: [
      cvApiServiceProvider.overrideWithValue(_StubCvApi()),
    ],
    child: MaterialApp(
      theme: AppTheme.lightFor(arabic: false),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: GeneratedCvScreen(generatedCv: cv),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;

  void installMockChannel({
    Future<Object?>? Function(MethodCall call)? handler,
  }) {
    messenger.setMockMethodCallHandler(
      ScreenSecurityService.channel,
      handler ??
          (MethodCall call) async {
            calls.add(call.method);
            return null;
          },
    );
  }

  setUp(() {
    calls = <String>[];
    ScreenSecurityService.instance.resetForTest();
    SessionCache.instance.clear();
    debugDefaultTargetPlatformOverride = null;
    installMockChannel();
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(ScreenSecurityService.channel, null);
    ScreenSecurityService.instance.resetForTest();
    SessionCache.instance.clear();
    debugDefaultTargetPlatformOverride = null;
  });

  group('ScreenSecurityService', () {
    test('ref-counts nested acquire/release and only invokes on 0<->1',
        () async {
      final service = ScreenSecurityService.instance;
      expect(service.activeCount, 0);
      expect(service.isProtected, isFalse);

      await service.acquire();
      expect(service.activeCount, 1);
      expect(service.isProtected, isTrue);
      expect(calls, ['enable']);

      await service.acquire();
      await service.acquire();
      expect(service.activeCount, 3);
      expect(calls, ['enable']);

      await service.release();
      expect(service.activeCount, 2);
      expect(service.isProtected, isTrue);
      expect(calls, ['enable']);

      await service.release();
      expect(service.activeCount, 1);
      expect(service.isProtected, isTrue);
      expect(calls, ['enable']);

      await service.release();
      expect(service.activeCount, 0);
      expect(service.isProtected, isFalse);
      expect(calls, ['enable', 'disable']);
    });

    test('release at count 0 is a safe no-op without underflow', () async {
      final service = ScreenSecurityService.instance;
      await service.release();
      await service.release();

      expect(service.activeCount, 0);
      expect(service.isProtected, isFalse);
      expect(calls, isEmpty);
    });

    test('swallows MissingPluginException safely when no handler is registered',
        () async {
      messenger.setMockMethodCallHandler(ScreenSecurityService.channel, null);
      final service = ScreenSecurityService.instance;

      await expectLater(service.acquire(), completes);
      expect(service.activeCount, 1);
      expect(service.isProtected, isTrue);

      await expectLater(service.release(), completes);
      expect(service.activeCount, 0);
      expect(service.isProtected, isFalse);
    });

    test('swallows PlatformException safely without crashing', () async {
      installMockChannel(
        handler: (_) async => throw PlatformException(code: 'UNAVAILABLE'),
      );
      final service = ScreenSecurityService.instance;

      await expectLater(service.acquire(), completes);
      await expectLater(service.release(), completes);
      expect(service.activeCount, 0);
    });

    test('invokes channel on iOS and no-ops on desktop platforms', () async {
      final service = ScreenSecurityService.instance;

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await service.acquire();
      await service.release();
      expect(calls, ['enable', 'disable']);

      calls.clear();
      for (final desktop in const [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        debugDefaultTargetPlatformOverride = desktop;
        await service.acquire();
        await service.release();
      }
      expect(calls, isEmpty);
    });
  });

  group('ScreenCaptureGuard widget', () {
    testWidgets('acquires on mount when enabled and releases on dispose',
        (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: ScreenCaptureGuard(
            child: Text('Protected preview'),
          ),
        ),
      );
      expect(find.text('Protected preview'), findsOneWidget);
      expect(ScreenSecurityService.instance.activeCount, 1);
      expect(calls, ['enable']);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(ScreenSecurityService.instance.activeCount, 0);
      expect(calls, ['enable', 'disable']);
    });

    testWidgets('does not acquire when enabled is false and toggles cleanly',
        (tester) async {
      Widget buildGuard(bool enabled) => Directionality(
            textDirection: TextDirection.ltr,
            child: ScreenCaptureGuard(
              enabled: enabled,
              child: const Text('Toggleable preview'),
            ),
          );

      await tester.pumpWidget(buildGuard(false));
      expect(ScreenSecurityService.instance.activeCount, 0);
      expect(calls, isEmpty);

      // Re-pumping with same false value stays a no-op.
      await tester.pumpWidget(buildGuard(false));
      expect(ScreenSecurityService.instance.activeCount, 0);
      expect(calls, isEmpty);

      // false -> true enables once.
      await tester.pumpWidget(buildGuard(true));
      expect(ScreenSecurityService.instance.activeCount, 1);
      expect(calls, ['enable']);

      // Re-pumping with same true value does not double-acquire.
      await tester.pumpWidget(buildGuard(true));
      expect(ScreenSecurityService.instance.activeCount, 1);
      expect(calls, ['enable']);

      // true -> false disables once.
      await tester.pumpWidget(buildGuard(false));
      expect(ScreenSecurityService.instance.activeCount, 0);
      expect(calls, ['enable', 'disable']);

      // Disposing while disabled does not double-release.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(ScreenSecurityService.instance.activeCount, 0);
      expect(calls, ['enable', 'disable']);
    });

    testWidgets('nested guards keep protection until last guard disposes',
        (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: ScreenCaptureGuard(
            child: ScreenCaptureGuard(
              child: Text('Nested'),
            ),
          ),
        ),
      );
      expect(ScreenSecurityService.instance.activeCount, 2);
      expect(calls, ['enable']);

      // Remove inner guard only.
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: ScreenCaptureGuard(
            child: Text('Outer only'),
          ),
        ),
      );
      expect(ScreenSecurityService.instance.activeCount, 1);
      expect(calls, ['enable']);

      // Remove outer guard.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(ScreenSecurityService.instance.activeCount, 0);
      expect(calls, ['enable', 'disable']);
    });
  });

  group('GeneratedCvScreen screen capture protection', () {
    testWidgets('activates ScreenCaptureGuard for free/watermarked user',
        (tester) async {
      SessionCache.instance.setUser(_userWithSubscription(const {
        'is_subscribed': false,
        'enforced': true,
        'can_download': false,
      }));

      await tester.pumpWidget(_buildGeneratedCvApp(_sampleCv()));
      await tester.pump();

      final guard = tester.widget<ScreenCaptureGuard>(
        find.byType(ScreenCaptureGuard),
      );
      expect(guard.enabled, isTrue);
      expect(ScreenSecurityService.instance.isProtected, isTrue);
      expect(calls, ['enable']);

      // Leaving the screen releases protection cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(ScreenSecurityService.instance.isProtected, isFalse);
      expect(calls, ['enable', 'disable']);
    });

    testWidgets('deactivates ScreenCaptureGuard for Premium user',
        (tester) async {
      SessionCache.instance.setUser(_userWithSubscription(const {
        'is_subscribed': true,
        'enforced': true,
        'can_download': true,
      }));

      await tester.pumpWidget(_buildGeneratedCvApp(_sampleCv()));
      await tester.pump();

      final guard = tester.widget<ScreenCaptureGuard>(
        find.byType(ScreenCaptureGuard),
      );
      expect(guard.enabled, isFalse);
      expect(ScreenSecurityService.instance.isProtected, isFalse);
      expect(calls, isEmpty);
    });

    testWidgets(
        'reactively disables guard when user upgrades to Premium in-place',
        (tester) async {
      SessionCache.instance.setUser(_userWithSubscription(const {
        'is_subscribed': false,
        'enforced': true,
        'can_download': false,
      }));

      await tester.pumpWidget(_buildGeneratedCvApp(_sampleCv()));
      await tester.pump();
      expect(ScreenSecurityService.instance.isProtected, isTrue);
      expect(calls, ['enable']);

      // User upgrades to Premium while on GeneratedCvScreen.
      SessionCache.instance.setUser(_userWithSubscription(const {
        'is_subscribed': true,
        'enforced': true,
        'can_download': true,
      }));
      await tester.pump();

      final guard = tester.widget<ScreenCaptureGuard>(
        find.byType(ScreenCaptureGuard),
      );
      expect(guard.enabled, isFalse);
      expect(ScreenSecurityService.instance.isProtected, isFalse);
      expect(calls, ['enable', 'disable']);
    });
  });
}
