import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sirati/core/network/analytics_service.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_config.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/shared/services/session_cache.dart';

/// Persistence behind the education "notify me" button; tests replace it.
class EducationInterestStore {
  const EducationInterestStore();

  Future<bool> read() => const PreferenceStore().readEducationInterest();
  Future<void> save() => const PreferenceStore().saveEducationInterest();
}

/// Server waitlist API behind the education "notify me" button; tests replace it.
class EducationInterestRemote {
  EducationInterestRemote({
    ApiClient? client,
    http.Client? httpClient,
    AuthTokenStore tokenStore = const AuthTokenStore(),
  }) : _api = client ??
            ApiClient(
              httpClient: httpClient,
              tokenProvider: tokenStore.readToken,
            );

  final ApiClient _api;

  @visibleForTesting
  ApiClient get apiClient => _api;

  Future<bool> fetchStatus() async {
    final res = await _api.getJson('/mobile/education-interest/status');
    return res['registered'] == true;
  }

  Future<bool> register({required String platform}) async {
    final res = await _api.postJson('/mobile/education-interest', {
      'platform': platform,
      'app_version': ApiConfig.appVersion,
    });
    return res['registered'] == true;
  }
}

final educationInterestStoreProvider = Provider<EducationInterestStore>(
  (ref) => const EducationInterestStore(),
);

final educationInterestRemoteProvider = Provider<EducationInterestRemote>(
  (ref) => EducationInterestRemote(),
);

/// Whether the signed-in user registered interest in the education launch.
/// Backed by the server waitlist (`education_waitlist_entries`) so a user
/// cannot register twice even across devices, with local cache for instant UI.
final educationInterestProvider =
    AsyncNotifierProvider.autoDispose<EducationInterestController, bool>(
  EducationInterestController.new,
);

class EducationInterestController extends AsyncNotifier<bool> {
  bool _registering = false;

  static String currentPlatform() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      default:
        return 'web';
    }
  }

  @override
  Future<bool> build() async {
    var localRegistered = false;
    try {
      localRegistered = await ref.read(educationInterestStoreProvider).read();
    } catch (_) {}

    if (SessionCache.instance.user.value != null) {
      try {
        final serverRegistered =
            await ref.read(educationInterestRemoteProvider).fetchStatus();
        if (serverRegistered) {
          if (!localRegistered) {
            try {
              await ref.read(educationInterestStoreProvider).save();
            } catch (_) {}
          }
          return true;
        }
        // Server is authoritative for signed-in accounts: if a different user
        // signed in on this device, do not inherit a previous user's local flag.
        return false;
      } catch (_) {
        return localRegistered;
      }
    }

    return false;
  }

  /// Records interest on the server using the signed-in account's profile data
  /// and device platform. Guards against double-taps and awaits initial status
  /// so a slower `build()` can never overwrite a completed registration.
  Future<bool> register() async {
    if (_registering) return false;
    _registering = true;
    try {
      final alreadyRegistered = await future;
      if (alreadyRegistered) return true;

      final store = ref.read(educationInterestStoreProvider);
      final remote = ref.read(educationInterestRemoteProvider);

      final registered = await remote.register(platform: currentPlatform());
      if (!registered) return false;

      try {
        await store.save();
      } catch (_) {}
      if (ref.mounted) {
        state = const AsyncData(true);
      }
      await AnalyticsService.logFeatureInterest(feature: 'education');
      return true;
    } finally {
      _registering = false;
    }
  }
}
