import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sirati/features/cv_builder/domain/export_file_namer.dart';

void main() {
  group('ExportFileNamer', () {
    test('formats Arabic filename correctly with safe underscores', () {
      final name = ExportFileNamer.formatFilename(
        fullName: 'فيصل بن ناصر القحطاني',
        targetJobTitle: 'مدير مشروعات تقنية',
        language: 'ar',
      );

      expect(name, 'سيرة_ذاتية_فيصل_بن_ناصر_القحطاني_مدير_مشروعات_تقنية.pdf');
    });

    test('strips illegal filesystem characters from Arabic filename', () {
      final name = ExportFileNamer.formatFilename(
        fullName: 'أحمد/علي: *الغامدي?|',
        targetJobTitle: 'مطور<ويب>"أول"',
        language: 'ar',
      );

      expect(name.contains('/'), isFalse);
      expect(name.contains('\\'), isFalse);
      expect(name.contains(':'), isFalse);
      expect(name.contains('*'), isFalse);
      expect(name.contains('?'), isFalse);
      expect(name.contains('"'), isFalse);
      expect(name.contains('<'), isFalse);
      expect(name.contains('>'), isFalse);
      expect(name.contains('|'), isFalse);
      expect(name, startsWith('سيرة_ذاتية_'));
      expect(name, endsWith('.pdf'));
    });

    test('formats Latin filename correctly', () {
      final name = ExportFileNamer.formatFilename(
        fullName: 'Sarah Al-Otaibi',
        targetJobTitle: 'Senior Data Scientist',
        language: 'en',
      );

      expect(name, 'CV_Sarah_Al-Otaibi_Senior_Data_Scientist.pdf');
    });

    test('provides Latin fallback transliteration when requested', () {
      final name = ExportFileNamer.formatFilename(
        fullName: 'طارق الزهراني',
        targetJobTitle: 'مستشار مالي',
        language: 'ar',
        latinFallback: true,
      );

      expect(name, startsWith('CV_'));
      expect(name, endsWith('.pdf'));
      expect(name.contains(RegExp(r'[a-zA-Z]')), isTrue);
    });

    test('falls back gracefully on empty or null inputs', () {
      final arabicFallback = ExportFileNamer.formatFilename(
        fullName: null,
        targetJobTitle: '',
        language: 'ar',
      );
      expect(arabicFallback, 'سيرة_ذاتية_مرشح_مهني.pdf');

      final latinFallback = ExportFileNamer.formatFilename(
        fullName: '   ',
        targetJobTitle: null,
        language: 'en',
      );
      expect(latinFallback, 'CV_Candidate_CV.pdf');
    });

    test(
        'handles boundary invariant: control characters and consecutive spaces',
        () {
      final name = ExportFileNamer.formatFilename(
        fullName: '\t\n  محمد   سالم   \r',
        targetJobTitle: 'مهندس\nنظم',
        language: 'ar',
      );

      expect(name, 'سيرة_ذاتية_محمد_سالم_مهندس_نظم.pdf');
    });

    test(
        'caps UTF-8 byte length at <= 200 bytes on code-point boundaries for long Arabic, Latin, and emoji inputs',
        () {
      final samples = <(String, String, String, bool)>[
        ('ع' * 150, 'مهندس برمجيات أول ' * 10, 'ar', false),
        ('أحمد ' * 40, 'مدير مشاريع تقنية ' * 20, 'ar', false),
        ('محمد' * 60, 'مطور' * 60, 'ar', true),
        ('A' * 250, 'Senior Principal Engineer ' * 10, 'en', false),
        ('أحمد🚀' * 40, '👨‍💻مطور' * 40, 'ar', false),
        ('Sarah🚀' * 40, 'Dev🔥' * 40, 'en', false),
      ];

      for (final (fullName, role, lang, latinFallback) in samples) {
        final result = ExportFileNamer.formatFilename(
          fullName: fullName,
          targetJobTitle: role,
          language: lang,
          latinFallback: latinFallback,
        );
        final encoded = utf8.encode(result);
        expect(encoded.length, lessThanOrEqualTo(200),
            reason: 'UTF-8 byte length exceeded 200 for $result');
        expect(result, endsWith('.pdf'));
        // Round-trip UTF-8 decode must succeed strictly without replacement chars
        expect(utf8.decode(encoded, allowMalformed: false), result);
        expect(result.contains('\uFFFD'), isFalse);
        // Must not leave trailing separator right before .pdf
        final stem = result.substring(0, result.length - 4);
        expect(RegExp(r'[_\-.\s]$').hasMatch(stem), isFalse,
            reason: 'Trailing separator before .pdf in $result');
      }
    });

    test(
        'strips ASCII C0/DEL/C1 controls and Unicode BiDi/zero-width spoofing characters',
        () {
      final spoofingChars = <String>[
        '\x00',
        '\x01',
        '\x07',
        '\x1B',
        '\x1F',
        '\x7F',
        '\u0080',
        '\u009F',
        '\u200B',
        '\u200C',
        '\u200D',
        '\u200E',
        '\u200F',
        '\u202A',
        '\u202B',
        '\u202C',
        '\u202D',
        '\u202E', // RLO spoofing
        '\u2066',
        '\u2067',
        '\u2068',
        '\u2069',
        '\uFEFF',
      ];
      final injected = spoofingChars.join();

      for (final lang in ['ar', 'en']) {
        final name = ExportFileNamer.formatFilename(
          fullName: 'Ahmed${injected}fdp.exe',
          targetJobTitle: 'Engineer${injected}Role',
          language: lang,
        );
        for (final ch in spoofingChars) {
          expect(name.contains(ch), isFalse,
              reason:
                  'Control/BiDi char U+${ch.codeUnitAt(0).toRadixString(16)} leaked in $name');
        }
        expect(name, endsWith('.pdf'));
      }
    });

    test('handles C#, punctuation-only strings like ---, and edge trimming',
        () {
      final cSharpEn = ExportFileNamer.formatFilename(
        fullName: 'Sarah Al-Otaibi',
        targetJobTitle: 'C#',
        language: 'en',
      );
      expect(cSharpEn, 'CV_Sarah_Al-Otaibi_C.pdf');
      expect(cSharpEn.contains('#'), isFalse);

      final cSharpAr = ExportFileNamer.formatFilename(
        fullName: 'خالد',
        targetJobTitle: 'مطور C#',
        language: 'ar',
      );
      expect(cSharpAr, endsWith('.pdf'));
      expect(cSharpAr, startsWith('سيرة_ذاتية_خالد_'));

      // Hyphen-only / dot-only / mixed-edge-punctuation inputs fall back cleanly
      for (final degenerate in ['---', '...', ' - . _ ', '___', '.- -.']) {
        final en = ExportFileNamer.formatFilename(
          fullName: degenerate,
          targetJobTitle: degenerate,
          language: 'en',
        );
        expect(en, 'CV_Candidate_CV.pdf', reason: 'en degenerate: $degenerate');

        final ar = ExportFileNamer.formatFilename(
          fullName: degenerate,
          targetJobTitle: degenerate,
          language: 'ar',
        );
        expect(ar, 'سيرة_ذاتية_مرشح_مهني.pdf',
            reason: 'ar degenerate: $degenerate');
      }

      // Leading/trailing hyphens/dots/spaces are trimmed while internal ones remain
      final trimmedEn = ExportFileNamer.formatFilename(
        fullName: '--Sarah Al-Otaibi--',
        targetJobTitle: '..Full-Stack..',
        language: 'en',
      );
      expect(trimmedEn, 'CV_Sarah_Al-Otaibi_Full-Stack.pdf');

      final trimmedAr = ExportFileNamer.formatFilename(
        fullName: '--فيصل--',
        targetJobTitle: '..مدير-مشروعات..',
        language: 'ar',
      );
      expect(trimmedAr, 'سيرة_ذاتية_فيصل_مدير-مشروعات.pdf');
    });
  });
}
