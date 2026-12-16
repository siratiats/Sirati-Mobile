import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// IO implementation of the local avatar file cache.
///
/// Stores bounded avatar image files inside `Directory.systemTemp` (or a test
/// override directory) using SHA-256 filenames so URLs never create invalid
/// paths. Writes atomically via a unique `.tmp` sibling before renaming.
class AvatarDiskStore {
  const AvatarDiskStore({String? overrideDirectoryPath})
      : _overrideDirectoryPath = overrideDirectoryPath;

  static const _dirName = 'sirati_avatar_cache';
  static const _maxFiles = 5;
  static const _maxFileBytes = 5 * 1024 * 1024;
  static const _defaultTimeout = Duration(seconds: 12);
  static const _staleTmpAge = Duration(minutes: 5);
  static int _tmpSeq = 0;

  final String? _overrideDirectoryPath;

  Directory get _dir => Directory(
        _overrideDirectoryPath ??
            '${Directory.systemTemp.path}${Platform.pathSeparator}$_dirName',
      );

  File _fileFor(String key) =>
      File('${_dir.path}${Platform.pathSeparator}$key.img');

  Future<Uint8List?> read(String key) async {
    try {
      final file = _fileFor(key);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length <= 0 || length > _maxFileBytes) {
        await _safeDelete(file);
        return null;
      }
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String key, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > _maxFileBytes) return;
    File? temp;
    try {
      final dir = _dir;
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final target = _fileFor(key);
      final seq = ++_tmpSeq;
      temp = File(
        '${target.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.$seq.tmp',
      );
      await temp.writeAsBytes(bytes);
      try {
        await temp.rename(target.path);
      } on FileSystemException {
        // Windows rename can fail if a reader briefly holds the target; fall
        // back to delete-then-rename only on that error.
        if (await target.exists()) {
          await target.delete();
        }
        await temp.rename(target.path);
      }
      temp = null;
      await _pruneExcess(dir, keepName: '$key.img');
    } catch (_) {
      if (temp != null) {
        await _safeDelete(temp);
      }
      // Best-effort disk cache — never block UI.
    }
  }

  Future<void> delete(String key) async {
    await _safeDelete(_fileFor(key));
  }

  /// Removes the avatar cache directory.
  ///
  /// Uses synchronous exists/delete (bounded to <= 5 small temp files) so
  /// cleanup completes without extra threadpool hops when idle, while
  /// propagating real [FileSystemException] failures to [LocalSessionCleanup].
  Future<void> clearAll() async {
    final dir = _dir;
    if (!dir.existsSync()) return;
    dir.deleteSync(recursive: true);
  }

  Future<Uint8List?> fetchHttp(String url, {Duration? timeout}) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }

    final effectiveTimeout = timeout ?? _defaultTimeout;
    final deadline = DateTime.now().add(effectiveTimeout);

    Duration remaining() {
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw TimeoutException('Avatar fetch timed out', effectiveTimeout);
      }
      return left;
    }

    final client = HttpClient()..connectionTimeout = effectiveTimeout;
    try {
      final request = await client.getUrl(uri).timeout(remaining());
      request.headers.set(
        HttpHeaders.acceptHeader,
        'image/webp,image/png,image/jpeg,*/*',
      );
      final response = await request.close().timeout(remaining());
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>().timeout(remaining());
        return null;
      }
      final bytes = await _readBody(response).timeout(remaining());
      return bytes == null || bytes.isEmpty ? null : bytes;
    } finally {
      client.close(force: true);
    }
  }

  Future<Uint8List?> _readBody(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (builder.length + chunk.length > _maxFileBytes) {
        return null;
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<void> _pruneExcess(Directory dir, {required String keepName}) async {
    try {
      final now = DateTime.now();
      final entries = <({File file, DateTime modified})>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty
            ? ''
            : entity.uri.pathSegments.last;
        if (name == keepName) continue;
        final stat = await entity.stat();
        if (name.endsWith('.tmp')) {
          if (now.difference(stat.modified) > _staleTmpAge) {
            await _safeDelete(entity);
          }
          continue;
        }
        entries.add((file: entity, modified: stat.modified));
      }
      // Keep at most (_maxFiles - 1) other entries beside keepName.
      if (entries.length < _maxFiles) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      final removeCount = entries.length - (_maxFiles - 1);
      for (var i = 0; i < removeCount; i++) {
        await _safeDelete(entries[i].file);
      }
    } catch (_) {}
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
