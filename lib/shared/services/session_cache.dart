import 'package:flutter/foundation.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/shared/models/auth_session.dart';

/// In-memory session identity for headers / Settings.
///
/// Populated by splash bootstrap, login, register, and profile updates.
class SessionCache {
  SessionCache._();

  static final SessionCache instance = SessionCache._();

  final ValueNotifier<AuthUser?> user = ValueNotifier<AuthUser?>(null);

  int unreadCount = 0;

  /// Monotonically increasing counter to detect session changes and logouts.
  int generation = 0;

  void setUser(AuthUser? value) {
    generation++;
    user.value = value;
  }

  void clear() {
    generation++;
    user.value = null;
    unreadCount = 0;
  }
}

/// Typed [AuthUser] persistence helpers layered in `shared/` over
/// [PreferenceStore]'s raw JSON methods in `core/`.
extension PreferenceStoreCachedUser on PreferenceStore {
  Future<AuthUser?> readCachedUser() async {
    final json = await readCachedUserJson();
    if (json == null) return null;
    try {
      final user = AuthUser.fromJson(json);
      return user.id > 0 ? user : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCachedUser(AuthUser user) =>
      saveCachedUserJson(user.toJson());
}
