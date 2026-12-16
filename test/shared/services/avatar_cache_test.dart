import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/features/dashboard/application/session_bootstrap.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/services/avatar_cache.dart';
import 'package:sirati/shared/services/local_session_cleanup.dart';
import 'package:sirati/shared/services/session_cache.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/profile_photo.dart';

/// Valid 1x1 transparent PNG bytes (avoids `dart:ui` PictureRecorder deadlocks
/// inside synchronous `test()` blocks).
final Uint8List _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// Image decode runs on the real engine thread, not fake test time.
Future<void> _drainImageDecode(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  }
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('sirati_avatar_cache_test_');
    AvatarCache.instance.configureForTest(diskDirectoryPath: tempDir.path);
    await AvatarCache.instance.clear();
    SessionCache.instance.clear();
  });

  tearDown(() async {
    await AvatarCache.instance.clear();
    AvatarCache.instance.resetForTest();
    SessionCache.instance.clear();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('caches fetched bytes on disk and serves subsequent loads without HTTP',
      () async {
    var fetches = 0;
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (url) async {
        fetches++;
        return _validPngBytes;
      },
    );

    const url = 'https://siratie.com/storage/avatars/first.webp';
    final first = await AvatarCache.instance.resolveBytes(url);
    expect(first, equals(_validPngBytes));
    expect(fetches, 1);

    // Wait for the fire-and-forget atomic disk write (.img) to finish.
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while ((!tempDir.existsSync() ||
            !tempDir
                .listSync()
                .whereType<File>()
                .any((f) => f.path.endsWith('.img'))) &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(
      tempDir.listSync().whereType<File>().where((f) => f.path.endsWith('.img')),
      isNotEmpty,
    );

    // Simulate cold app restart: wipe RAM + ImageCache, keep only disk files.
    AvatarCache.instance.clearMemoryForTest();
    expect(AvatarCache.instance.getMemory(url), isNull);

    await AvatarCache.instance.warm(url);
    final second = await AvatarCache.instance.resolveBytes(url);
    expect(second, equals(_validPngBytes));
    expect(AvatarCache.instance.getMemory(url), equals(_validPngBytes));
    expect(fetches, 1, reason: 'warm + second read must hit disk, not HTTP');
  });

  test('seed caches newly uploaded bytes immediately without HTTP download',
      () async {
    var fetches = 0;
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (_) async {
        fetches++;
        return null;
      },
    );

    const url = 'https://siratie.com/storage/avatars/uploaded.webp';
    await AvatarCache.instance.seed(url, _validPngBytes);
    expect(AvatarCache.instance.getMemory(url), equals(_validPngBytes));
    expect(await AvatarCache.instance.resolveBytes(url), equals(_validPngBytes));
    expect(fetches, 0);
  });

  test('clear increments generation and discards late in-flight HTTP replies',
      () async {
    final gate = Completer<Uint8List?>();
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (_) => gate.future,
    );

    const url = 'https://siratie.com/storage/avatars/late.webp';
    final pending = AvatarCache.instance.resolveBytes(url);
    final genBefore = AvatarCache.instance.generation;

    await AvatarCache.instance.clear();
    expect(AvatarCache.instance.generation, greaterThan(genBefore));

    gate.complete(_validPngBytes);
    expect(await pending, isNull);
    expect(AvatarCache.instance.getMemory(url), isNull);
    expect(tempDir.existsSync(), isFalse);
  });

  testWidgets('ProfilePhoto paints synchronously on first frame after warm()',
      (tester) async {
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (_) async => _validPngBytes,
    );

    const url = 'https://siratie.com/storage/avatars/warm.webp';
    await tester.runAsync(() => AvatarCache.instance.warm(url));
    await _drainImageDecode(tester);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: ProfilePhoto(url: url, name: 'Sara', size: 40),
        ),
      ),
    );

    // First frame immediately renders the cached Image without falling back to
    // the generic person icon.
    expect(find.byKey(ProfilePhoto.imageKey), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded), findsNothing);
  });

  testWidgets('corrupt cached bytes are evicted and recovered from HTTP',
      (tester) async {
    var fetches = 0;
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (_) async {
        fetches++;
        return _validPngBytes;
      },
    );

    const url = 'https://siratie.com/storage/avatars/corrupt.webp';
    await tester.runAsync(
      () => AvatarCache.instance.seed(
        url,
        Uint8List.fromList([0x00, 0x01, 0x02, 0x03]),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: ProfilePhoto(url: url, name: 'Sara', size: 40),
        ),
      ),
    );
    await _drainImageDecode(tester);

    expect(fetches, 1);
    expect(find.byKey(ProfilePhoto.imageKey), findsOneWidget);
    expect(find.byIcon(Icons.person_rounded), findsNothing);
  });

  test('SessionBootstrap hydrates cached user and warms avatar before /auth/me',
      () async {
    const cachedUser = AuthUser(
      id: 7,
      name: 'Noura',
      email: 'noura@siratie.com',
      avatarUrl: 'https://siratie.com/storage/avatars/noura.webp',
      emailVerified: true,
    );
    final meGate = Completer<AuthUser?>();
    final warmed = <String?>[];

    final bootstrap = SessionBootstrap(
      readToken: () async => 'tok',
      readCachedUser: () async => cachedUser,
      warmAvatar: (url) async => warmed.add(url),
      fetchUser: () => meGate.future,
      onboardingCompleted: () async => true,
    );

    final pending = bootstrap.resolve();
    await pumpEventQueue();

    // Even before /auth/me finishes, SessionCache is hydrated and warming started.
    expect(SessionCache.instance.user.value?.id, 7);
    expect(SessionCache.instance.user.value?.avatarUrl, cachedUser.avatarUrl);
    expect(warmed, [cachedUser.avatarUrl]);

    // Network failure still lands on Home with the cached user intact.
    meGate.completeError(
      const ApiException('offline', type: ApiErrorType.network),
    );
    expect(await pending, isA<LaunchHome>());
    expect(SessionCache.instance.user.value?.avatarUrl, cachedUser.avatarUrl);
  });

  test('PreferenceStore cached user round-trip and LocalSessionCleanup wipe',
      () async {
    final secure = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = (call.arguments as Map?)?.cast<String, Object?>() ?? {};
        final key = args['key'] as String?;
        switch (call.method) {
          case 'write':
            secure[key!] = args['value']! as String;
            return null;
          case 'read':
            return secure[key];
          case 'delete':
            secure.remove(key);
            return null;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        null,
      );
    });
    SharedPreferences.setMockInitialValues({});

    const prefs = PreferenceStore();
    const user = AuthUser(
      id: 42,
      name: 'Khalid',
      email: 'khalid@siratie.com',
      avatarUrl: 'https://siratie.com/storage/avatars/khalid.webp',
      emailVerified: true,
    );
    await prefs.saveCachedUser(user);
    final restored = await prefs.readCachedUser();
    expect(restored?.id, 42);
    expect(restored?.name, 'Khalid');
    expect(restored?.avatarUrl, user.avatarUrl);

    await AvatarCache.instance.seed(user.avatarUrl, _validPngBytes);

    await LocalSessionCleanup(
      clearToken: () async {},
      forgetDevice: () async {},
      clearAnalytics: () async {},
    ).run();

    expect(await prefs.readCachedUser(), isNull);
    expect(AvatarCache.instance.getMemory(user.avatarUrl), isNull);
  });

  test('seed invalidates an older in-flight HTTP fetch for the same URL',
      () async {
    final oldBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x01]);
    final newBytes = _validPngBytes;
    final gate = Completer<Uint8List?>();
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (_) => gate.future,
    );

    const url = 'https://siratie.com/storage/avatars/race.webp';
    final inFlight = AvatarCache.instance.resolveBytes(url);
    await pumpEventQueue();

    // User uploads a new photo while the older GET is still pending.
    await AvatarCache.instance.seed(url, newBytes);
    gate.complete(oldBytes);

    expect(await inFlight, isNull);
    expect(AvatarCache.instance.getMemory(url), equals(newBytes));
  });

  test('clear waits for queued disk writes so old files cannot resurrect',
      () async {
    AvatarCache.instance.configureForTest(
      diskDirectoryPath: tempDir.path,
      httpFetcher: (_) async => _validPngBytes,
    );

    const url = 'https://siratie.com/storage/avatars/resurrect.webp';
    await AvatarCache.instance.resolveBytes(url);
    // Immediately clear while the fire-and-forget disk write is queued.
    await AvatarCache.instance.clear();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(tempDir.existsSync(), isFalse);
    expect(AvatarCache.instance.getMemory(url), isNull);
  });
}
