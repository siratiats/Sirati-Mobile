import 'package:shared_preferences/shared_preferences.dart';
import 'package:sirati/core/storage/preference_store.dart';
import 'package:sirati/core/storage/storage_cleanup_exception.dart';

/// Keys for data that belongs to the signed-in account, as opposed to the
/// device (language, theme, onboarding). Features store under these so a
/// sign-out can remove all of it in one place.
abstract final class UserScopedKeys {
  /// CV builder crash-recovery drafts, one per CV id (SharedPreferences).
  static const builderDraftPrefix = 'sirati_cv_draft_';

  /// CV builder documents and their index (SharedPreferences engine).
  static const builderDocPrefix = 'sirati_cv_doc_';
  static const builderIndexKey = 'sirati_cv_ids';

  /// The last ATS score per CV and job title (SharedPreferences), for the
  /// "since your last scan" comparison.
  static const lastScanScoresKey = 'sirati_last_scan_scores';

  /// Secure-storage keys holding account data.
  static const secureKeys = [
    PreferenceStore.cvDraftKey,
    PreferenceStore.educationInterestKey,
    PreferenceStore.notificationsKey,
    PreferenceStore.cachedUserKey,
  ];

  static bool isUserScopedPreference(String key) =>
      key.startsWith(builderDraftPrefix) ||
      key.startsWith(builderDocPrefix) ||
      key == builderIndexKey ||
      key == lastScanScoresKey;
}

/// Removes everything account-specific stored on the device, so the next
/// account on a shared phone never sees (or is offered to restore) the
/// previous one's CV drafts or preferences.
///
/// Every removal is attempted; failures are reported after all stores ran.
Future<void> wipeUserScopedStorage({
  PreferenceStore prefs = const PreferenceStore(),
}) async {
  final failures = <StorageCleanupFailure>[];
  for (final key in UserScopedKeys.secureKeys) {
    try {
      await prefs.deleteKey(key);
    } catch (error, stackTrace) {
      failures.add((operation: key, error: error, stackTrace: stackTrace));
    }
  }
  try {
    final shared = await SharedPreferences.getInstance();
    // A failed platform removal can still evict the in-memory preference.
    // Reload so a cleanup retry sees any personal data left on disk.
    await shared.reload();
    for (final key in shared.getKeys().toList()) {
      if (UserScopedKeys.isUserScopedPreference(key)) {
        try {
          if (!await shared.remove(key)) {
            throw StateError('User-scoped preference removal failed');
          }
        } catch (error, stackTrace) {
          failures.add((operation: key, error: error, stackTrace: stackTrace));
        }
      }
    }
  } catch (error, stackTrace) {
    failures
        .add((operation: 'preferences', error: error, stackTrace: stackTrace));
  }
  if (failures.isNotEmpty) throw StorageCleanupException(failures);
}
