import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Web/fallback avatar disk store: disk persistence is delegated to the
/// browser's HTTP cache (`Cache-Control: immutable`), while network fetches
/// use `package:http`.
class AvatarDiskStore {
  const AvatarDiskStore({String? overrideDirectoryPath});

  Future<Uint8List?> read(String key) async => null;

  Future<void> write(String key, Uint8List bytes) async {}

  Future<void> delete(String key) async {}

  Future<void> clearAll() async {}

  Future<Uint8List?> fetchHttp(String url, {Duration? timeout}) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return null;
    final call = http.get(uri, headers: const {
      'Accept': 'image/webp,image/png,image/jpeg,*/*',
    });
    final response = timeout == null ? await call : await call.timeout(timeout);
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      return null;
    }
    return response.bodyBytes;
  }
}
