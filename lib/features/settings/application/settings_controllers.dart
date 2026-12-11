import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/features/settings/domain/notification_item.dart';
import 'package:sirati/features/settings/domain/profile_update.dart';
import 'package:sirati/shared/models/auth_session.dart';
import 'package:sirati/shared/services/auth_api_service_provider.dart';
import 'package:sirati/shared/services/mobile_content_service_provider.dart';
import 'package:sirati/shared/services/notification_engagement_service.dart';
import 'package:sirati/shared/services/notification_service.dart';
import 'package:sirati/shared/services/session_cache.dart';

/// Signed-in user for the settings header: fresh from the server when
/// reachable, otherwise the cached session user. Errors only when neither
/// exists.
final settingsUserProvider = FutureProvider.autoDispose<AuthUser?>(
  (ref) async {
    final cached = SessionCache.instance.user.value;
    try {
      return await ref.read(authApiServiceProvider).me() ?? cached;
    } on ApiException {
      if (cached != null) return cached;
      rethrow;
    }
  },
  retry: (_, __) => null,
);

/// Side effects behind the push-notification switch; tests replace it.
class NotificationPrefsGateway {
  const NotificationPrefsGateway();

  Future<bool?> fetchServer() =>
      NotificationEngagementService.instance.fetchServerEnabled();
  Future<bool> readLocal() =>
      const PreferenceStore().readNotificationsEnabled();
  Future<void> saveLocal(bool enabled) =>
      const PreferenceStore().saveNotificationsEnabled(enabled);

  /// Records the choice server-side so automation respects an opt-out even
  /// when the device token can't be removed.
  Future<void> syncServer(bool enabled) =>
      NotificationEngagementService.instance.syncPreferenceEnabled(enabled);

  Future<void> enableDevicePush() async {
    await NotificationService.instance.requestPermission();
    await NotificationService.instance.registerToken(
      force: true,
      explicitOptIn: true,
    );
  }

  Future<void> disableDevicePush() =>
      NotificationService.instance.unregisterToken(optOut: true);
}

final notificationPrefsGatewayProvider = Provider<NotificationPrefsGateway>(
    (ref) => const NotificationPrefsGateway());

/// The push-notification preference shown by the settings switch.
final notificationPreferenceProvider =
    AsyncNotifierProvider.autoDispose<NotificationPreferenceController, bool>(
  NotificationPreferenceController.new,
  retry: (_, __) => null,
);

class NotificationPreferenceController extends AsyncNotifier<bool> {
  /// Latest value the user asked for while a change was still applying.
  bool? _pending;
  bool _applying = false;

  @override
  Future<bool> build() async {
    final gateway = ref.read(notificationPrefsGatewayProvider);
    try {
      return await gateway.fetchServer() ?? await gateway.readLocal();
    } catch (_) {
      // Unreadable storage: show the default (on) rather than an error.
      return true;
    }
  }

  /// Applies [enabled]. Rapid toggles collapse: changes apply one at a time
  /// and only the latest requested value is applied after the current one.
  ///
  /// Returns false when a step failed; the switch keeps the chosen value
  /// because the server-side preference (which automation honours) and the
  /// local preference are written before the device step.
  Future<bool> setEnabled(bool enabled) async {
    state = AsyncData(enabled);
    if (_applying) {
      _pending = enabled;
      return true;
    }
    _applying = true;
    // Read once: the screen may close (disposing this provider) mid-apply,
    // and the change must still finish.
    final gateway = ref.read(notificationPrefsGatewayProvider);
    var ok = true;
    var next = enabled;
    try {
      while (true) {
        ok = await _apply(gateway, next) && ok;
        final queued = _pending;
        _pending = null;
        if (queued == null || queued == next) break;
        next = queued;
      }
    } finally {
      _applying = false;
    }
    return ok;
  }

  Future<bool> _apply(NotificationPrefsGateway gateway, bool enabled) async {
    var ok = true;
    try {
      await gateway.saveLocal(enabled);
    } catch (_) {
      ok = false;
    }
    try {
      await gateway.syncServer(enabled);
    } catch (_) {
      ok = false;
    }
    // The device step runs even if the server step failed: turning push off
    // must stop deliveries to this device regardless.
    try {
      if (enabled) {
        await gateway.enableDevicePush();
      } else {
        await gateway.disableDevicePush();
      }
    } catch (_) {
      ok = false;
    }
    return ok;
  }
}

/// Picks a photo's bytes from the gallery or camera; null when cancelled.
/// A provider so tests can hand in images without the platform plugin.
final profilePhotoPickerProvider =
    Provider<Future<Uint8List?> Function(ImageSource source)>(
  (ref) => (source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 95,
      preferredCameraDevice: CameraDevice.front,
    );
    return file?.readAsBytes();
  },
);

sealed class ProfileSaveOutcome {
  const ProfileSaveOutcome();
}

final class ProfileSaved extends ProfileSaveOutcome {
  const ProfileSaved();
}

final class ProfileRejected extends ProfileSaveOutcome {
  const ProfileRejected(this.error);
  final ApiException error;
}

final class ProfileSaveFailed extends ProfileSaveOutcome {
  const ProfileSaveFailed();
}

/// A save was already running.
final class ProfileSaveIgnored extends ProfileSaveOutcome {
  const ProfileSaveIgnored();
}

/// Whether a profile save is in flight.
final profileSaveProvider =
    NotifierProvider.autoDispose<ProfileSaveController, bool>(
  ProfileSaveController.new,
);

class ProfileSaveController extends Notifier<bool> {
  @override
  bool build() => false;

  Future<ProfileSaveOutcome> save(ProfileUpdate update) async {
    if (state) return const ProfileSaveIgnored();
    state = true;
    try {
      final auth = ref.read(authApiServiceProvider);
      switch (update.jobTitle) {
        case JobTitleUnchanged():
          await auth.updateProfile(
            name: update.name,
            location: update.location,
            cityCode: update.cityCode,
            clearCity: update.clearCity,
          );
        case JobTitleCleared():
          await auth.updateProfile(
            name: update.name,
            clearJobTitle: true,
            location: update.location,
            cityCode: update.cityCode,
            clearCity: update.clearCity,
          );
        case JobTitleSelected(:final id, :final otherText):
          await auth.updateProfile(
            name: update.name,
            jobTitleId: id,
            jobTitleOther: otherText?.trim(),
            location: update.location,
            cityCode: update.cityCode,
            clearCity: update.clearCity,
          );
      }
      return const ProfileSaved();
    } on ApiException catch (e) {
      return ProfileRejected(e);
    } catch (_) {
      return const ProfileSaveFailed();
    } finally {
      if (ref.mounted) state = false;
    }
  }
}

/// The in-app notification inbox.
final notificationsInboxProvider = AsyncNotifierProvider.autoDispose<
    NotificationsInboxController, List<NotificationItem>>(
  NotificationsInboxController.new,
  retry: (_, __) => null,
);

class NotificationsInboxController
    extends AsyncNotifier<List<NotificationItem>> {
  bool _loadedOnce = false;

  @override
  Future<List<NotificationItem>> build() async {
    final force = _loadedOnce;
    _loadedOnce = true;
    final payload = await ref
        .read(mobileContentServiceProvider)
        .notifications(force: force);
    final items = NotificationItem.listFrom(payload);
    final serverUnread = payload['unread_count'];
    if (serverUnread is int) {
      SessionCache.instance.unreadCount = serverUnread;
    } else if (serverUnread is num) {
      SessionCache.instance.unreadCount = serverUnread.toInt();
    } else {
      _syncBadge(items);
    }
    return items;
  }

  void _syncBadge(List<NotificationItem> items) {
    SessionCache.instance.unreadCount = items.where((i) => !i.isRead).length;
  }

  /// Marks [item] read on the server; the row updates immediately and is
  /// restored if the request fails. Returns whether it succeeded.
  Future<bool> markRead(NotificationItem item) async {
    final id = item.id;
    final before = state.value;
    if (id == null || item.isRead || before == null) return true;
    final startGen = SessionCache.instance.generation;
    final startUser = SessionCache.instance.user.value;
    bool isSameSession() =>
        SessionCache.instance.generation == startGen &&
        SessionCache.instance.user.value == startUser;

    final link = ref.keepAlive();
    final after = [
      for (final i in before) i.id == id ? i.asRead() : i,
    ];
    state = AsyncData(after);
    _syncBadge(after);
    try {
      await ref.read(mobileContentServiceProvider).markNotificationRead(id);
      if (!isSameSession()) return true;
      return true;
    } catch (_) {
      if (!isSameSession()) {
        return true;
      }
      if (ref.mounted) {
        state = AsyncData(before);
        _syncBadge(before);
      }
      return false;
    } finally {
      link.close();
    }
  }

  Future<bool> markAllRead() async {
    final before = state.value;
    if (before == null || before.every((i) => i.isRead)) return true;
    final startGen = SessionCache.instance.generation;
    final startUser = SessionCache.instance.user.value;
    bool isSameSession() =>
        SessionCache.instance.generation == startGen &&
        SessionCache.instance.user.value == startUser;

    final link = ref.keepAlive();
    final after = [for (final i in before) i.asRead()];
    state = AsyncData(after);
    _syncBadge(after);
    try {
      await ref.read(mobileContentServiceProvider).markAllNotificationsRead();
      if (!isSameSession()) return true;
      return true;
    } catch (_) {
      if (!isSameSession()) {
        return true;
      }
      if (ref.mounted) {
        state = AsyncData(before);
        _syncBadge(before);
      }
      return false;
    } finally {
      link.close();
    }
  }
}
