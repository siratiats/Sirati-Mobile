import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:sirati/shared/services/avatar_disk_store.dart';

/// Multi-tier cache for account profile photos (Flutter ImageCache + memory
/// bytes + persistent disk cache).
///
/// Eliminates the per-launch network download delay on Home, Settings, and
/// Profile screens. Session-scoped via [generation]: [clear] increments the
/// generation and deletes disk/memory entries on logout, deletion, or 401.
class AvatarCache {
  AvatarCache._();

  static final AvatarCache instance = AvatarCache._();

  static const int _maxMemoryEntries = 8;
  static const int _maxBytes = 5 * 1024 * 1024;

  AvatarDiskStore _disk = const AvatarDiskStore();
  Future<Uint8List?> Function(String url)? _httpFetcher;

  final Map<String, Uint8List> _memory = {};
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final Map<String, int> _urlVersions = {};
  final Set<String> _knownUrls = {};
  Future<void> _diskWriteChain = Future<void>.value();
  int _pendingDiskWrites = 0;
  int _generation = 0;

  /// Monotonically incremented on [clear] so late reads/fetches never
  /// repopulate cache after sign-out or session expiry.
  int get generation => _generation;

  /// Replaces the disk store / HTTP fetcher for deterministic unit tests.
  @visibleForTesting
  void configureForTest({
    String? diskDirectoryPath,
    Future<Uint8List?> Function(String url)? httpFetcher,
  }) {
    _disk = AvatarDiskStore(overrideDirectoryPath: diskDirectoryPath);
    _httpFetcher = httpFetcher;
  }

  /// Restores default production disk store and HTTP fetcher.
  @visibleForTesting
  void resetForTest() {
    _disk = const AvatarDiskStore();
    _httpFetcher = null;
  }

  /// Drops in-memory bytes only, keeping disk files intact to simulate cold restart.
  @visibleForTesting
  void clearMemoryForTest() {
    final prevGen = _generation;
    _generation++;
    _memory.clear();
    _inFlight.clear();
    _urlVersions.clear();
    for (final url in _knownUrls) {
      _evictFlutterImageCacheEntry(url, prevGen);
    }
  }

  /// Returns synchronously cached bytes if already loaded into RAM.
  Uint8List? getMemory(String? url) {
    final normalized = _normalize(url);
    if (normalized == null) return null;
    return _memory[normalized];
  }

  /// Returns an [ImageProvider] backed by memory, disk, and HTTP caching.
  ImageProvider<AvatarImageProvider> providerFor(String url) {
    final normalized = _normalize(url) ?? url.trim();
    _knownUrls.add(normalized);
    return AvatarImageProvider(
      url: normalized,
      cache: this,
      generation: _generation,
    );
  }

  /// Pre-loads bytes (memory -> disk -> HTTP) and primes Flutter's [ImageCache]
  /// so the first frame paints synchronously without flicker.
  Future<void> warm(String? url) async {
    final normalized = _normalize(url);
    if (normalized == null) return;
    final startGen = _generation;
    final bytes = await resolveBytes(normalized);
    if (bytes == null || bytes.isEmpty || _generation != startGen) return;
    _warmFlutterImageCache(normalized, startGen);
  }

  /// Immediately caches newly uploaded bytes under [url] so the client never
  /// re-downloads a photo it just uploaded.
  Future<void> seed(String? url, Uint8List bytes) async {
    final normalized = _normalize(url);
    if (normalized == null || bytes.isEmpty || bytes.length > _maxBytes) return;
    final startGen = _generation;
    final version = _bumpUrlVersion(normalized);
    _inFlight.removeWhere((k, _) => k.endsWith(':$normalized'));
    _storeMemory(normalized, bytes);
    _evictFlutterImageCacheEntry(normalized, startGen);
    await _enqueueDiskWrite(
      normalized,
      bytes,
      expectedGen: startGen,
      expectedVersion: version,
    );
    if (_isStale(normalized, startGen, version)) return;
    _warmFlutterImageCache(normalized, startGen);
  }

  /// Removes [url] from memory, disk, and Flutter's [ImageCache].
  Future<void> evict(String? url) async {
    final normalized = _normalize(url);
    if (normalized == null) return;
    _bumpUrlVersion(normalized);
    _memory.remove(normalized);
    _inFlight.removeWhere((k, _) => k.endsWith(':$normalized'));
    _evictFlutterImageCacheEntry(normalized, _generation);
    await _disk.delete(_diskKey(normalized));
  }

  /// Clears all cached avatar bytes and decoded images (logout / 401 / delete).
  Future<void> clear() async {
    final prevGen = _generation;
    _generation++;
    _memory.clear();
    _inFlight.clear();
    _urlVersions.clear();
    for (final url in _knownUrls) {
      _evictFlutterImageCacheEntry(url, prevGen);
    }
    _knownUrls.clear();
    if (_pendingDiskWrites > 0) {
      await _diskWriteChain;
    }
    await _disk.clearAll();
  }

  /// Resolves image bytes from memory, disk, or HTTP (deduplicated per URL).
  Future<Uint8List?> resolveBytes(String url, {bool forceNetwork = false}) {
    final normalized = _normalize(url);
    if (normalized == null) return Future<Uint8List?>.value(null);

    if (!forceNetwork) {
      final mem = _memory[normalized];
      if (mem != null && mem.isNotEmpty) {
        return Future<Uint8List?>.value(mem);
      }
    }

    final expectedGen = _generation;
    final expectedVersion = _urlVersions[normalized] ?? 0;
    final inflightKey =
        '$expectedGen:$expectedVersion:$forceNetwork:$normalized';
    final existing = _inFlight[inflightKey];
    if (existing != null) return existing;

    late final Future<Uint8List?> future;
    future = _resolveInternal(
      normalized,
      expectedGen: expectedGen,
      expectedVersion: expectedVersion,
      forceNetwork: forceNetwork,
    ).whenComplete(() {
      if (identical(_inFlight[inflightKey], future)) {
        _inFlight.remove(inflightKey);
      }
    });
    _inFlight[inflightKey] = future;
    return future;
  }

  Future<Uint8List?> _resolveInternal(
    String url, {
    required int expectedGen,
    required int expectedVersion,
    required bool forceNetwork,
  }) async {
    final key = _diskKey(url);
    if (!forceNetwork) {
      final diskBytes = await _disk.read(key);
      if (_isStale(url, expectedGen, expectedVersion)) return null;
      if (diskBytes != null && diskBytes.isNotEmpty) {
        _storeMemory(url, diskBytes);
        return diskBytes;
      }
    }

    Uint8List? networkBytes;
    try {
      networkBytes = _httpFetcher != null
          ? await _httpFetcher!(url)
          : await _disk.fetchHttp(url);
    } catch (_) {
      return null;
    }

    if (_isStale(url, expectedGen, expectedVersion)) return null;
    if (networkBytes == null ||
        networkBytes.isEmpty ||
        networkBytes.length > _maxBytes) {
      return null;
    }

    _storeMemory(url, networkBytes);
    unawaited(
      _enqueueDiskWrite(
        url,
        networkBytes,
        expectedGen: expectedGen,
        expectedVersion: expectedVersion,
      ),
    );
    return networkBytes;
  }

  int _bumpUrlVersion(String url) {
    final next = (_urlVersions[url] ?? 0) + 1;
    _urlVersions[url] = next;
    return next;
  }

  bool _isStale(String url, int expectedGen, int expectedVersion) =>
      _generation != expectedGen || (_urlVersions[url] ?? 0) != expectedVersion;

  Future<void> _enqueueDiskWrite(
    String url,
    Uint8List bytes, {
    required int expectedGen,
    required int expectedVersion,
  }) {
    _pendingDiskWrites++;
    final next = _diskWriteChain
        .then((_) async {
          if (_isStale(url, expectedGen, expectedVersion)) return;
          await _disk.write(_diskKey(url), bytes);
        })
        .catchError((Object _) {})
        .whenComplete(() {
          _pendingDiskWrites--;
        });
    _diskWriteChain = next;
    return next;
  }

  void _storeMemory(String url, Uint8List bytes) {
    _knownUrls.add(url);
    if (_memory.length >= _maxMemoryEntries && !_memory.containsKey(url)) {
      _memory.remove(_memory.keys.first);
    }
    _memory[url] = bytes;
  }

  void _evictFlutterImageCacheEntry(String url, int gen) {
    try {
      PaintingBinding.instance.imageCache.evict(
        AvatarImageProvider(url: url, cache: this, generation: gen),
      );
    } catch (_) {
      // Safe when Widgets/Painting binding is not initialized (pure unit tests).
    }
  }

  void _warmFlutterImageCache(String url, int expectedGen) {
    try {
      final provider = AvatarImageProvider(
        url: url,
        cache: this,
        generation: expectedGen,
      );
      final stream = provider.resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, __) => stream.removeListener(listener),
        onError: (_, __) => stream.removeListener(listener),
      );
      stream.addListener(listener);
    } catch (_) {
      // Safe when Widgets/Painting binding is not initialized.
    }
  }

  static String? _normalize(String? url) {
    final trimmed = url?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  static String _diskKey(String url) =>
      sha256.convert(utf8.encode(url)).toString();
}

/// [ImageProvider] backed by [AvatarCache] (memory -> disk -> HTTP).
@immutable
class AvatarImageProvider extends ImageProvider<AvatarImageProvider> {
  const AvatarImageProvider({
    required this.url,
    required this.cache,
    required this.generation,
  });

  final String url;
  final AvatarCache cache;
  final int generation;

  @override
  Future<AvatarImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<AvatarImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    AvatarImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1.0,
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<ImageProvider>('Image provider', this),
        DiagnosticsProperty<String>('URL', key.url),
      ],
    );
  }

  Future<ui.Codec> _loadAsync(
    AvatarImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    if (key.generation != key.cache.generation) {
      throw StateError('Stale avatar generation: ${key.url}');
    }
    final bytes = await key.cache.resolveBytes(key.url);
    if (key.generation != key.cache.generation) {
      throw StateError('Stale avatar generation: ${key.url}');
    }
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Avatar image unavailable: ${key.url}');
    }
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      return await decode(buffer);
    } catch (_) {
      if (key.generation != key.cache.generation) {
        throw StateError('Stale avatar generation: ${key.url}');
      }
      // Corrupt or truncated cached bytes: evict and re-fetch once from HTTP.
      await key.cache.evict(key.url);
      if (key.generation != key.cache.generation) {
        throw StateError('Stale avatar generation: ${key.url}');
      }
      final fresh = await key.cache.resolveBytes(key.url, forceNetwork: true);
      if (key.generation != key.cache.generation ||
          fresh == null ||
          fresh.isEmpty) {
        rethrow;
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(fresh);
      return await decode(buffer);
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AvatarImageProvider &&
        other.url == url &&
        other.generation == generation &&
        identical(other.cache, cache);
  }

  @override
  int get hashCode => Object.hash(url, generation, identityHashCode(cache));
}
