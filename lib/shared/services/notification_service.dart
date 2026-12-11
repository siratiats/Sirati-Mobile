import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/network/api_config.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/shared/services/notification_engagement_service.dart';

/// Reads and deletes this device's FCM registration token.
class FcmTokenSource {
  const FcmTokenSource();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  Future<String?> getToken() async {
    if (!kIsWeb && Platform.isIOS) {
      // On iOS, getToken() throws until the APNs device token arrives.
      String? apnsToken = await _messaging.getAPNSToken();
      if (apnsToken == null) {
        for (var i = 0; i < 6; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          apnsToken = await _messaging.getAPNSToken();
          if (apnsToken != null) break;
        }
      }
    }
    return _messaging.getToken();
  }

  /// Invalidates the current token; FCM issues a new one on next request.
  Future<void> deleteToken() => _messaging.deleteToken();
}

/// Shows a local notification; replacing an existing one with the same [id].
typedef LocalNotificationDisplay = void Function(
  int id,
  String? title,
  String? body,
  String payload,
);

/// Handles all push notification logic: permissions, token management,
/// foreground display, tap handling, and backend registration.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  FcmTokenSource _tokens = const FcmTokenSource();
  ApiClient Function() _clientFactory =
      () => ApiClient(tokenProvider: () => const AuthTokenStore().readToken());

  /// Test seam for the singleton: token source and backend client.
  @visibleForTesting
  void configureForTest({
    FcmTokenSource? tokens,
    ApiClient Function()? clientFactory,
    LocalNotificationDisplay? localDisplay,
  }) {
    if (tokens != null) _tokens = tokens;
    if (clientFactory != null) _clientFactory = clientFactory;
    if (localDisplay != null) _localDisplay = localDisplay;
    _registeringToken = false;
    _lastRegisteredToken = null;
    _lastRegisterAttemptAt = null;
  }

  static const _installIdKey = 'sirati_push_install_id';

  bool _initialized = false;
  late LocalNotificationDisplay _localDisplay = _showLocalNotification;
  bool _registeringToken = false;
  String? _lastRegisteredToken;
  DateTime? _lastRegisterAttemptAt;
  final List<Map<String, dynamic>> _pendingTaps = [];
  void Function(Map<String, dynamic> data)? _onNotificationTap;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Set this from the UI layer to handle notification-triggered navigation.
  /// Pending taps received before the handler is ready are flushed immediately.
  set onNotificationTap(void Function(Map<String, dynamic> data)? handler) {
    _onNotificationTap = handler;
    if (handler == null || _pendingTaps.isEmpty) return;
    final pending = List<Map<String, dynamic>>.from(_pendingTaps);
    _pendingTaps.clear();
    for (final data in pending) {
      handler(data);
    }
  }

  void Function(Map<String, dynamic> data)? get onNotificationTap =>
      _onNotificationTap;

  /// Android notification channel — must match backend's channel_id.
  static const _androidChannel = AndroidNotificationChannel(
    'high_importance_channel',
    'High Importance Notifications',
    description: 'Used for important notifications',
    importance: Importance.high,
    playSound: true,
  );

  /// Initialize local notifications and start listening to FCM streams.
  /// Call once at app startup after [Firebase.initializeApp].
  ///
  /// Safe when Firebase is not configured (missing plist / google-services).
  Future<void> initialize() async {
    // A second call would add duplicate stream listeners.
    if (_initialized) return;
    _initialized = true;

    try {
      // Create Android notification channel
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_androidChannel);

      // Initialize local notifications plugin
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      await _localNotifications.initialize(
        const InitializationSettings(
          android: androidSettings,
          iOS: iosSettings,
        ),
        onDidReceiveNotificationResponse: _onLocalNotificationTap,
      );
    } catch (e, st) {
      debugPrint('[FCM] local notifications init failed: $e\n$st');
    }

    // FCM requires a default Firebase app — skip cleanly in App Preview
    // builds that ship without GoogleService-Info.plist / google-services.json.
    try {
      // iOS: show notification banners even when app is in foreground
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      FirebaseMessaging.onMessage.listen(handleForegroundMessage);

      // Notification tap when app was in background
      FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);

      // Token refresh → re-register with backend
      _messaging.onTokenRefresh.listen(_onTokenRefresh);
    } catch (e, st) {
      debugPrint('[FCM] messaging listeners skipped: $e\n$st');
    }
  }

  /// Check if a notification launched the app from terminated state.
  /// Call after [initialize] in main.dart.
  Future<void> handleTerminatedLaunchNotification() async {
    try {
      final message = await _messaging.getInitialMessage();
      if (message != null) {
        _navigateFromPayload(message.data);
      }
    } catch (e, st) {
      debugPrint('[FCM] getInitialMessage skipped: $e\n$st');
    }
  }

  /// Respects server-side opt-out (e.g. after reinstall/re-login) and local
  /// preference before requesting permission or registering an FCM token.
  Future<void> activatePushIfEnabled() async {
    final serverEnabled =
        await NotificationEngagementService.instance.fetchServerEnabled();
    if (serverEnabled == false) {
      await const PreferenceStore().saveNotificationsEnabled(false);
      return;
    }
    final localEnabled =
        await const PreferenceStore().readNotificationsEnabled();
    if (!localEnabled) return;
    final granted = await requestPermission();
    if (!granted) return;
    await registerToken();
  }

  /// Request notification permission from the user.
  /// Returns true if authorized or provisional.
  Future<bool> requestPermission() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('[FCM] Permission request skipped: $e');
      return false;
    }
  }

  /// Get the current FCM registration token.
  Future<String?> getToken() async {
    try {
      return await _tokens.getToken();
    } catch (e) {
      debugPrint('[FCM] Failed to get token: $e');
      return null;
    }
  }

  /// Register the current FCM token with the backend.
  /// Call after successful login and on token refresh.
  Future<void> registerToken({
    bool force = false,
    bool explicitOptIn = false,
  }) async {
    if (_registeringToken) return;
    _registeringToken = true;

    try {
      final token = await getToken();
      if (token == null) return;

      final now = DateTime.now();
      if (!force &&
          _lastRegisteredToken == token &&
          _lastRegisterAttemptAt != null &&
          now.difference(_lastRegisterAttemptAt!) <
              const Duration(minutes: 5)) {
        return;
      }

      final authToken = await const AuthTokenStore().readToken();
      if (authToken == null) return; // Not authenticated

      final deviceId = await _getDeviceId();
      final platform = Platform.isIOS ? 'ios' : 'android';
      final notificationsEnabled = explicitOptIn
          ? true
          : await const PreferenceStore().readNotificationsEnabled();
      if (!explicitOptIn && !notificationsEnabled) {
        return;
      }

      _lastRegisterAttemptAt = now;
      final client = _clientFactory();
      await client.postJson('/fcm-tokens', {
        'token': token,
        'device_id': deviceId,
        'platform': platform,
        'app_version': ApiConfig.appVersion,
        'language': AppLocale.baseLanguage,
        'timezone_offset_minutes': now.timeZoneOffset.inMinutes,
        'notifications_enabled': notificationsEnabled,
        if (explicitOptIn) 'explicit_opt_in': true,
      });
      _lastRegisteredToken = token;
      debugPrint('[FCM] Token registered with backend');
      // Keep activity + language/timezone fresh for smart scheduling.
      unawaited(NotificationEngagementService.instance.reportActivity());
    } catch (e) {
      debugPrint('[FCM] Token registration failed: $e');
    } finally {
      _registeringToken = false;
    }
  }

  /// Deactivate the current FCM token on the backend.
  /// Call on user logout ([optOut]=false) or Settings toggle off ([optOut]=true).
  Future<void> unregisterToken({bool optOut = false}) async {
    final token = await getToken();
    if (token == null) return;

    try {
      final client = _clientFactory();
      await client.deleteJson('/fcm-tokens', body: {
        'token': token,
        if (optOut) 'opt_out': true,
      });
      _lastRegisteredToken = null;
      _lastRegisterAttemptAt = null;
      debugPrint('[FCM] Token unregistered from backend (opt_out=$optOut)');
    } catch (e) {
      debugPrint('[FCM] Token unregister failed: $e');
    }
  }

  /// Detaches this device from the signed-out account.
  ///
  /// Deleting the FCM token makes any server row still pointing at it
  /// undeliverable — the backstop for when the unregister call could not be
  /// authenticated (e.g. after a 401). Forgetting the last registration
  /// makes the next account register immediately instead of being skipped
  /// by the 5-minute de-duplication.
  /// Privacy cleanup uses [reportFailure] to report failed token rotation.
  /// With no Firebase app there is no device token to detach.
  Future<void> forgetDevice({bool reportFailure = false}) async {
    _lastRegisteredToken = null;
    _lastRegisterAttemptAt = null;
    try {
      await _tokens.deleteToken();
    } catch (e) {
      debugPrint('[FCM] Token delete skipped: $e');
      if (reportFailure && !(e is FirebaseException && e.code == 'no-app')) {
        rethrow;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Private
  // ---------------------------------------------------------------------------

  @visibleForTesting
  void handleForegroundMessage(RemoteMessage message) {
    debugPrint('[FCM] Foreground message: ${message.messageId}');
    final notification = message.notification;

    if (notification == null) {
      // Data-only message in foreground — handle silently
      debugPrint('[FCM] Data-only foreground message: ${message.data}');
      return;
    }

    // iOS already shows the banner via setForegroundNotificationPresentationOptions.
    if (defaultTargetPlatform == TargetPlatform.iOS) return;

    _localDisplay(
      _localNotificationId(message),
      notification.title,
      notification.body,
      jsonEncode(message.data),
    );
  }

  /// Same server notification -> same id, so a repeat replaces, not stacks.
  int _localNotificationId(RemoteMessage message) {
    final serverId = int.tryParse('${message.data['notification_id'] ?? ''}');
    if (serverId != null) return serverId & 0x7fffffff;
    return (message.messageId ?? jsonEncode(message.data)).hashCode &
        0x7fffffff;
  }

  void _showLocalNotification(
    int id,
    String? title,
    String? body,
    String payload,
  ) {
    _localNotifications.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannel.id,
          _androidChannel.name,
          channelDescription: _androidChannel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: payload,
    );
  }

  void _handleMessageOpenedApp(RemoteMessage message) {
    debugPrint('[FCM] Notification opened app: ${message.data}');
    _navigateFromPayload(message.data);
  }

  void _onLocalNotificationTap(NotificationResponse response) {
    if (response.payload == null || response.payload!.isEmpty) return;

    try {
      final data = Map<String, dynamic>.from(
        jsonDecode(response.payload!) as Map,
      );
      _navigateFromPayload(data);
    } catch (e) {
      debugPrint('[FCM] Failed to parse local notification payload: $e');
    }
  }

  void _navigateFromPayload(Map<String, dynamic> data) {
    final notificationId = data['notification_id']?.toString();
    unawaited(
      NotificationEngagementService.instance.markOpened(notificationId),
    );

    final handler = _onNotificationTap;
    if (handler != null) {
      handler(data);
    } else {
      _pendingTaps.add(data);
      debugPrint('[FCM] buffering notification tap until navigation is ready');
    }
  }

  void _onTokenRefresh(String newToken) {
    debugPrint('[FCM] Token refreshed, re-registering...');
    registerToken();
  }

  /// Random v4 UUID kept per install; AndroidDeviceInfo.id is the build id
  /// and is shared by many phones, so it cannot identify a device.
  Future<String> _getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_installIdKey);
    if (existing != null && existing.isNotEmpty) return existing;

    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id = '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    await prefs.setString(_installIdKey, id);
    return id;
  }
}
