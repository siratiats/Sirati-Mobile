import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_config.dart';

/// Reports a one-time anonymous app installation event (`ios` / `android`)
/// on first launch so the admin dashboard can track real app downloads.
class AppTelemetryService {
  AppTelemetryService._();

  static const _installIdKey = 'sirati_install_id';
  static const _installReportedKey = 'sirati_install_reported';

  static String? currentMobilePlatform() {
    if (kIsWeb) return null;
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      default:
        return null;
    }
  }

  static String generateUuidV4([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  /// Idempotent and never throws: safe to fire-and-forget at app startup.
  static Future<bool> reportInstallIfNeeded({
    ApiClient? apiClient,
    SharedPreferences? prefs,
    String? platformOverride,
  }) async {
    try {
      final platform = platformOverride ?? currentMobilePlatform();
      if (platform == null) return false;

      final store = prefs ?? await SharedPreferences.getInstance();
      if (store.getBool(_installReportedKey) == true) {
        return false;
      }

      var installId = store.getString(_installIdKey);
      if (installId == null || installId.trim().isEmpty) {
        installId = generateUuidV4();
        await store.setString(_installIdKey, installId);
      }

      final client = apiClient ?? ApiClient();
      await client.postJson('/mobile/app-installs', {
        'install_id': installId,
        'platform': platform,
        'app_version': ApiConfig.appVersion,
      });

      await store.setBool(_installReportedKey, true);
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Telemetry] app install report skipped: $e');
      }
      return false;
    }
  }
}
