import 'dart:collection';

import 'package:flutter/foundation.dart';

/// Process-wide bounded LRU cache for validated exported CV PDF bytes.
///
/// Lives in `shared/services` so [LocalSessionCleanup] can wipe cached PII on
/// logout/account deletion without depending on `features/`.
class PdfBytesCache {
  PdfBytesCache._();

  static const int maxCacheBytes = 20 * 1024 * 1024;
  static final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();
  static int _cachedBytesTotal = 0;
  static int _generation = 0;

  /// Incremented on every [clear] so in-flight downloads started before logout
  /// never repopulate the cache with stale PII.
  static int get generation => _generation;

  static int get cachedBytesTotal => _cachedBytesTotal;

  static int get cachedEntryCount => _entries.length;

  /// Clears all cached PDF bytes and advances [generation].
  static void clear() {
    _generation++;
    _entries.clear();
    _cachedBytesTotal = 0;
  }

  static Uint8List? get(String key, {required bool Function(List<int>) isValid}) {
    final bytes = _entries.remove(key);
    if (bytes == null) return null;
    if (!isValid(bytes)) {
      _cachedBytesTotal -= bytes.length;
      return null;
    }
    _entries[key] = bytes;
    return bytes;
  }

  static void put(
    String key,
    Uint8List bytes, {
    required bool Function(List<int>) isValid,
  }) {
    if (!isValid(bytes) || bytes.length > maxCacheBytes) return;

    final existing = _entries.remove(key);
    if (existing != null) {
      _cachedBytesTotal -= existing.length;
    }

    while (_entries.isNotEmpty &&
        _cachedBytesTotal + bytes.length > maxCacheBytes) {
      final oldestKey = _entries.keys.first;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        _cachedBytesTotal -= removed.length;
      }
    }

    _entries[key] = bytes;
    _cachedBytesTotal += bytes.length;
  }
}
