import 'package:sirati/features/document_vault/domain/vault_models.dart';

/// Builds a safe, cross-platform share filename for a [VaultFile].
///
/// Guarantees:
/// - No path separators, control characters, or leading dots.
/// - Preserves Arabic, Unicode letters, and ASCII alphanumerics.
/// - Caps base length at 80 chars (total <= 90 chars) so OS temp writes never fail.
/// - Sanitizes extension to 1..8 lowercase ASCII alphanumerics (`bin` fallback).
String vaultShareFilename(VaultFile file) {
  var ext = file.extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (ext.length > 8) ext = ext.substring(0, 8);
  if (ext.isEmpty) ext = 'bin';

  var base = file.displayName
      .replaceAll(RegExp(r'[\x00-\x1F\x7F/\\:*?"<>|]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  // Strip redundant trailing ".<ext>" so feeding the output back in is idempotent.
  final suffix = '.$ext';
  if (base.toLowerCase().endsWith(suffix)) {
    base = base.substring(0, base.length - suffix.length).trim();
  }

  // Never start with a dot (hidden file / relative path segment).
  base = base.replaceFirst(RegExp(r'^\.+'), '').trim();

  if (base.length > 80) {
    base = base.substring(0, 80).trim();
  }

  if (base.isEmpty || RegExp(r'^_+$').hasMatch(base)) {
    base = 'document_${file.id}';
  }

  return '$base.$ext';
}

/// Validates downloaded vault payload bytes before handing them to the OS share
/// sheet so empty responses or HTML error pages are never shared as valid files.
bool isValidVaultDownloadBytes(List<int> bytes, {required String extension}) {
  if (bytes.isEmpty) return false;
  final ext = extension.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (ext == 'pdf') {
    // Valid PDF starts with "%PDF-" (0x25 0x50 0x44 0x46 0x2D).
    return bytes.length >= 5 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D;
  }
  return true;
}
