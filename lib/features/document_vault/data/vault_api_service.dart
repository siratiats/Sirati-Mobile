import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sirati/core/network/api_client.dart';
import 'package:sirati/core/storage/auth_token_store.dart';
import 'package:sirati/core/utils/idempotency_key.dart';
import 'package:sirati/features/document_vault/domain/vault_models.dart';

final vaultApiServiceProvider = Provider<VaultApiService>(
  (ref) => VaultApiService(),
);

class VaultApiService {
  VaultApiService({ApiClient? apiClient})
      : _client = apiClient ??
            ApiClient(tokenProvider: const AuthTokenStore().readToken);

  final ApiClient _client;

  Future<VaultOverview> getOverview() async {
    final res = await _client.getJson('/vault/overview');
    final data = res['data'];
    return VaultOverview.fromJson(
      data is Map<String, dynamic> ? data : const {},
    );
  }

  Future<VaultFolder> createFolder({
    required String name,
    required String icon,
    required String color,
  }) async {
    final res = await _client.postJson('/vault/folders', {
      'name': name.trim(),
      'icon': icon,
      'color': color,
    });
    return VaultFolder.fromJson(res['data'] as Map<String, dynamic>);
  }

  Future<VaultFolder> updateFolder(
    int folderId, {
    String? name,
    String? icon,
    String? color,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name.trim();
    if (icon != null) body['icon'] = icon;
    if (color != null) body['color'] = color;
    final res = await _client.patchJson('/vault/folders/$folderId', body);
    return VaultFolder.fromJson(res['data'] as Map<String, dynamic>);
  }

  Future<void> deleteFolder(int folderId) async {
    await _client.deleteJson('/vault/folders/$folderId');
  }

  Future<({List<VaultFile> files, bool canUseVault})> listFiles(
    int folderId, {
    String sort = 'newest',
  }) async {
    final res = await _client.getJson('/vault/folders/$folderId/files?sort=$sort');
    final data = res['data'] as Map<String, dynamic>? ?? const {};
    final raw = data['files'] as List? ?? const [];
    return (
      files: raw
          .whereType<Map<String, dynamic>>()
          .map(VaultFile.fromJson)
          .toList(),
      canUseVault: data['can_use_vault'] == true,
    );
  }

  Future<VaultFile> uploadFile({
    required int folderId,
    required http.MultipartFile file,
    String? displayName,
    String source = 'upload',
    String? idempotencyKey,
  }) async {
    final fields = <String, String>{
      'source': source,
      if (displayName != null && displayName.trim().isNotEmpty)
        'display_name': displayName.trim(),
    };
    final res = await _client.postMultipart(
      '/vault/folders/$folderId/files',
      fields: fields,
      file: file,
      extraHeaders: {
        'Idempotency-Key': idempotencyKey ?? newIdempotencyKey(),
      },
    );
    return VaultFile.fromJson(res['data'] as Map<String, dynamic>);
  }

  Future<VaultFile> renameFile(int fileId, String displayName) async {
    final res = await _client.patchJson('/vault/files/$fileId', {
      'display_name': displayName.trim(),
    });
    return VaultFile.fromJson(res['data'] as Map<String, dynamic>);
  }

  Future<void> deleteFile(int fileId) async {
    await _client.deleteJson('/vault/files/$fileId');
  }

  Future<Uint8List> downloadFileBytes(int fileId) async {
    final bytes = await _client.getBytes('/vault/files/$fileId/download');
    return Uint8List.fromList(bytes);
  }
}
