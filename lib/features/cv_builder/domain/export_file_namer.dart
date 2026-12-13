import 'dart:convert';

import 'package:sirati/core/utils/app_locale.dart';

/// File naming utility for CV PDF exports.
///
/// Satisfies SIRATI-48 acceptance criteria:
/// - Filename derived from candidate name and role, sanitized for filesystem safety
/// - Arabic filenames handled correctly, with a Latin fallback option
/// - Cross-platform illegal character stripping (`/ \ : * ? " < > |`),
///   ASCII C0/C1 control chars, and Unicode BiDi/zero-width chars
/// - UTF-8 byte length capped at 200 bytes on code-point boundaries
class ExportFileNamer {
  static const int maxFilenameBytes = 200;
  static const String _extension = '.pdf';
  static const int _maxStemBytes = maxFilenameBytes - 4; // '.pdf' is 4 ASCII bytes

  /// Reserved filesystem characters, ASCII C0/DEL/C1 control characters,
  /// and Unicode BiDi/zero-width spoofing characters.
  static final RegExp _unsafeChars = RegExp(
    r'[/\\:*?"<>|\x00-\x1F\x7F\u0080-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]',
  );

  static final RegExp _edgeTrim = RegExp(r'^[_\-.\s]+|[_\-.\s]+$');
  static final RegExp _trailingSeparators = RegExp(r'[_\-.\s]+$');
  static final RegExp _asciiAlnum = RegExp(r'[a-zA-Z0-9]');

  /// Generate a sanitized export filename for the given name and role.
  ///
  /// A [language] backed by English content gives a Latin name.
  static String formatFilename({
    required String? fullName,
    required String? targetJobTitle,
    String language = 'ar',
    bool latinFallback = false,
  }) {
    final useLatin = latinFallback || AppLocale.isEnglishCode(language);
    final name = (fullName ?? '').trim();
    final role = (targetJobTitle ?? '').trim();

    if (useLatin) {
      final slugName = _slugifyLatin(name);
      final slugRole = _slugifyLatin(role);
      final safeName = slugName.isNotEmpty ? slugName : 'Candidate';
      final safeRole = slugRole.isNotEmpty ? slugRole : 'CV';
      final stem = _truncateUtf8('CV_${safeName}_$safeRole', _maxStemBytes);
      return '$stem$_extension';
    }

    final cleanName = _sanitizeArabic(name);
    final cleanRole = _sanitizeArabic(role);
    final safeName = cleanName.isNotEmpty ? cleanName : 'مرشح';
    final safeRole = cleanRole.isNotEmpty ? cleanRole : 'مهني';
    final stem =
        _truncateUtf8('سيرة_ذاتية_${safeName}_$safeRole', _maxStemBytes);
    return '$stem$_extension';
  }

  /// Truncates [value] to at most [maxBytes] UTF-8 bytes without splitting
  /// multi-byte Unicode code points or surrogate pairs.
  static String _truncateUtf8(String value, int maxBytes) {
    if (utf8.encode(value).length <= maxBytes) return value;

    final buffer = StringBuffer();
    var byteCount = 0;
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      final charBytes = utf8.encode(char).length;
      if (byteCount + charBytes > maxBytes) break;
      buffer.write(char);
      byteCount += charBytes;
    }
    return buffer.toString().replaceAll(_trailingSeparators, '');
  }

  /// Sanitize Arabic text for filesystem storage by converting whitespace to
  /// underscores, stripping illegal/control/BiDi characters, and trimming.
  static String _sanitizeArabic(String text) {
    var cleaned = text.replaceAll(RegExp(r'\s+'), '_');
    cleaned = cleaned.replaceAll(_unsafeChars, '');
    // Collapse consecutive underscores
    cleaned = cleaned.replaceAll(RegExp(r'_+'), '_');
    // Strip leading/trailing underscores, hyphens, dots, and spaces
    cleaned = cleaned.replaceAll(_edgeTrim, '');
    return cleaned;
  }

  /// Transliterate or slugify arbitrary text into clean Latin ASCII.
  static String _slugifyLatin(String text) {
    var cleaned = text.replaceAll(RegExp(r'\s+'), '_');
    cleaned = cleaned.replaceAll(_unsafeChars, '');

    // Common Arabic-to-Latin transliterations if Arabic text is provided for Latin export
    const translit = <String, String>{
      'أ': 'A',
      'إ': 'I',
      'آ': 'Aa',
      'ا': 'A',
      'ب': 'B',
      'ت': 'T',
      'ث': 'Th',
      'ج': 'J',
      'ح': 'H',
      'خ': 'Kh',
      'د': 'D',
      'ذ': 'Dh',
      'ر': 'R',
      'ز': 'Z',
      'س': 'S',
      'ش': 'Sh',
      'ص': 'S',
      'ض': 'Dh',
      'ط': 'T',
      'ظ': 'Z',
      'ع': 'A',
      'غ': 'Gh',
      'ف': 'F',
      'ق': 'Q',
      'ك': 'K',
      'ل': 'L',
      'م': 'M',
      'ن': 'N',
      'ه': 'H',
      'و': 'W',
      'ي': 'Y',
      'ى': 'A',
      'ة': 'h',
      'ء': '',
      'ئ': 'Y',
      'ؤ': 'W',
    };

    final buffer = StringBuffer();
    for (final rune in cleaned.runes) {
      final char = String.fromCharCode(rune);
      if (translit.containsKey(char)) {
        buffer.write(translit[char]);
      } else if (_asciiAlnum.hasMatch(char)) {
        buffer.write(char);
      } else if (char == '-') {
        buffer.write('-');
      } else if (char == ' ' || char == '_') {
        buffer.write('_');
      }
    }

    var result = buffer.toString();
    result = result.replaceAll(RegExp(r'_+'), '_');
    result = result.replaceAll(_edgeTrim, '');
    return result;
  }
}
