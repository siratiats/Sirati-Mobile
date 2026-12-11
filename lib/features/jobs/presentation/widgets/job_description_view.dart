import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/shared/theme/app_theme.dart';

/// Parsed structural block from a job description body.
sealed class JobDescriptionBlock {
  const JobDescriptionBlock();
}

/// A section heading (`#`–`####`) inside a job description.
final class JobDescHeading extends JobDescriptionBlock {
  const JobDescHeading(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is JobDescHeading && other.text == text;

  @override
  int get hashCode => Object.hash(JobDescHeading, text);

  @override
  String toString() => 'JobDescHeading($text)';
}

/// A bulleted or numbered list item inside a job description.
///
/// Unordered bullets (`- `, `* `, `• `) leave [marker] null (rendered as `•`);
/// numbered items (`1. `) carry their explicit marker (e.g. `'1.'`).
final class JobDescBullet extends JobDescriptionBlock {
  const JobDescBullet(this.text, {this.marker});

  final String text;
  final String? marker;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JobDescBullet && other.text == text && other.marker == marker;

  @override
  int get hashCode => Object.hash(JobDescBullet, text, marker);

  @override
  String toString() => 'JobDescBullet($text, marker: $marker)';
}

/// A body paragraph inside a job description.
final class JobDescParagraph extends JobDescriptionBlock {
  const JobDescParagraph(this.text);

  final String text;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is JobDescParagraph && other.text == text;

  @override
  int get hashCode => Object.hash(JobDescParagraph, text);

  @override
  String toString() => 'JobDescParagraph($text)';
}

final _entityPattern = RegExp(
  r'&(nbsp|amp|lt|gt|quot|apos|#0*39|#x0*27);',
  caseSensitive: false,
);
final _brTagPattern = RegExp(r'<br\s*/?>', caseSensitive: false);
final _blockTagPattern = RegExp(
  r'</?(?:p|div|section|article|blockquote|ul|ol|tr)(?:\s[^>]*)?>',
  caseSensitive: false,
);
final _liOpenPattern = RegExp(r'<li(?:\s[^>]*)?>\s*', caseSensitive: false);
final _liClosePattern = RegExp(r'</li\s*>', caseSensitive: false);
final _boldTagPattern = RegExp(
  r'<(?:strong|b)(?:\s[^>]*)?>(.*?)</(?:strong|b)>',
  caseSensitive: false,
  dotAll: true,
);
final _headingTagPattern = RegExp(
  r'<h[1-4](?:\s[^>]*)?>(.*?)</h[1-4]>',
  caseSensitive: false,
  dotAll: true,
);
final _headingOpenPattern = RegExp(r'<h[1-4](?:\s[^>]*)?>', caseSensitive: false);
final _headingClosePattern = RegExp(r'</h[1-4]\s*>', caseSensitive: false);
final _anyHtmlTagPattern = RegExp(r'</?[a-zA-Z][^>]*>');

final _markdownHeadingPattern = RegExp(r'^#{1,4}\s+(.+)$');
final _unorderedBulletPattern = RegExp(r'^[-*•]\s+(.+)$');
final _numberedBulletPattern = RegExp(r'^(\d+\.)\s+(.+)$');

String _decodeHtmlEntities(String text) {
  if (!text.contains('&')) return text;
  return text.replaceAllMapped(_entityPattern, (match) {
    return switch (match.group(1)!.toLowerCase()) {
      'nbsp' => ' ',
      'amp' => '&',
      'lt' => '<',
      'gt' => '>',
      'quot' => '"',
      'apos' || '#39' || '#039' || '#x27' || '#x027' => "'",
      _ => match.group(0)!,
    };
  });
}

String _normalizeLegacyHtml(String raw) {
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  for (var pass = 0; pass < 2; pass++) {
    final before = text;
    text = _decodeHtmlEntities(text);
    if (text.contains('<')) {
      text = text.replaceAll(_brTagPattern, '\n');
      text = text.replaceAll(_blockTagPattern, '\n');
      text = text.replaceAll(_liOpenPattern, '\n- ');
      text = text.replaceAll(_liClosePattern, '\n');
      text = text.replaceAllMapped(_boldTagPattern, (match) {
        final inner = match.group(1) ?? '';
        if (inner.trim().isEmpty) return inner;
        return inner
            .split('\n')
            .map((line) {
              final core = line.trim();
              if (core.isEmpty) return line;
              final leading = RegExp(r'^\s+').stringMatch(line) ?? '';
              final trailing = RegExp(r'\s+$').stringMatch(line) ?? '';
              return '$leading**$core**$trailing';
            })
            .join('\n');
      });
      text = text.replaceAllMapped(_headingTagPattern, (match) {
        final inner = (match.group(1) ?? '').replaceAll('\n', ' ').trim();
        if (inner.isEmpty) return '\n';
        return '\n## $inner\n';
      });
      text = text.replaceAll(_headingOpenPattern, '\n## ');
      text = text.replaceAll(_headingClosePattern, '\n');
      text = text.replaceAll(_anyHtmlTagPattern, '');
      text = text.replaceAll(RegExp(r'[^\S\n]{2,}'), ' ');
    }
    if (text == before) break;
  }
  return text;
}

/// Parses a job description (Markdown with defensive legacy HTML cleanup)
/// into structured [JobDescriptionBlock]s.
List<JobDescriptionBlock> parseJobDescription(String raw) {
  if (raw.trim().isEmpty) return const [];
  final normalized = _normalizeLegacyHtml(raw);
  final lines = normalized.split('\n');
  final blocks = <JobDescriptionBlock>[];
  final paragraphLines = <String>[];

  void flushParagraph() {
    if (paragraphLines.isEmpty) return;
    blocks.add(JobDescParagraph(paragraphLines.join('\n')));
    paragraphLines.clear();
  }

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      flushParagraph();
      continue;
    }

    if (_markdownHeadingPattern.firstMatch(line) case final m?) {
      flushParagraph();
      final heading = m.group(1)!.replaceAll('**', '').trim();
      if (heading.isNotEmpty) {
        blocks.add(JobDescHeading(heading));
      }
      continue;
    }

    if (_unorderedBulletPattern.firstMatch(line) case final m?) {
      flushParagraph();
      final bullet = m.group(1)!.trim();
      if (bullet.isNotEmpty) {
        blocks.add(JobDescBullet(bullet));
      }
      continue;
    }

    if (_numberedBulletPattern.firstMatch(line) case final m?) {
      flushParagraph();
      final bullet = m.group(2)!.trim();
      if (bullet.isNotEmpty) {
        blocks.add(JobDescBullet(bullet, marker: m.group(1)!));
      }
      continue;
    }

    paragraphLines.add(line);
  }

  flushParagraph();
  return blocks;
}

/// Parses inline `**bold**` spans into [TextSpan]s, stripping stray unclosed
/// `**` markers.
List<TextSpan> parseInlineBoldSpans(String text) {
  if (text.isEmpty) return const [];
  final spans = <TextSpan>[];
  var index = 0;

  while (index < text.length) {
    final open = text.indexOf('**', index);
    if (open == -1) {
      final tail = text.substring(index);
      if (tail.isNotEmpty) {
        spans.add(TextSpan(text: tail));
      }
      break;
    }
    if (open > index) {
      spans.add(TextSpan(text: text.substring(index, open)));
    }
    final close = text.indexOf('**', open + 2);
    if (close == -1) {
      final rest = text.substring(open + 2);
      if (rest.isNotEmpty) {
        spans.add(TextSpan(text: rest));
      }
      break;
    }
    final boldText = text.substring(open + 2, close);
    if (boldText.isNotEmpty) {
      spans.add(
        TextSpan(
          text: boldText,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
    }
    index = close + 2;
  }

  return spans;
}

/// Rich-text renderer for job descriptions with headings, bulleted/numbered
/// lists, inline bold spans, and post-language BiDi directionality.
class JobDescriptionView extends StatelessWidget {
  const JobDescriptionView({
    super.key,
    required this.body,
    required this.language,
  });

  final String body;
  final String language;

  @override
  Widget build(BuildContext context) {
    final blocks = parseJobDescription(body);
    if (blocks.isEmpty) return const SizedBox.shrink();

    final c = context.sirati;
    final dir = AppLocale.directionOf(language);
    final english = AppLocale.baseLanguageOf(language) == 'en';

    final headingStyle = TextStyle(
      fontSize: 16.5,
      height: 1.45,
      fontWeight: FontWeight.w700,
      color: c.textPrimary,
    );
    final bulletStyle = TextStyle(
      fontSize: 15,
      height: 1.7,
      color: c.textPrimary,
    );
    final markerStyle = TextStyle(
      fontSize: 15,
      height: 1.7,
      fontWeight: FontWeight.w600,
      color: c.primaryInk,
    );
    final paragraphStyle = TextStyle(
      fontSize: 15.5,
      height: 1.75,
      color: c.textPrimary,
    );

    return Directionality(
      textDirection: dir,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < blocks.length; i++)
            _buildBlock(
              block: blocks[i],
              isFirst: i == 0,
              isLast: i == blocks.length - 1,
              dir: dir,
              english: english,
              headingStyle: headingStyle,
              bulletStyle: bulletStyle,
              markerStyle: markerStyle,
              paragraphStyle: paragraphStyle,
            ),
        ],
      ),
    );
  }

  Widget _buildRichOrPlainText({
    required String formatted,
    required List<TextSpan> spans,
    required TextDirection dir,
    required TextStyle style,
  }) {
    final hasBold = spans.any((s) => s.style != null);
    if (!hasBold) {
      final cleaned = spans.isEmpty
          ? formatted
          : spans.map((s) => s.text ?? '').join();
      return Text(
        cleaned,
        textDirection: dir,
        textAlign: TextAlign.start,
        style: style,
      );
    }
    return Text.rich(
      TextSpan(children: spans),
      textDirection: dir,
      textAlign: TextAlign.start,
      style: style,
    );
  }

  Widget _buildBlock({
    required JobDescriptionBlock block,
    required bool isFirst,
    required bool isLast,
    required TextDirection dir,
    required bool english,
    required TextStyle headingStyle,
    required TextStyle bulletStyle,
    required TextStyle markerStyle,
    required TextStyle paragraphStyle,
  }) {
    switch (block) {
      case JobDescHeading(:final text):
        final formatted = LocaleFormat.mixedBody(text, english: english);
        return Padding(
          padding: EdgeInsets.only(
            top: isFirst ? 0 : 14,
            bottom: isLast ? 0 : 6,
          ),
          child: Semantics(
            header: true,
            child: Text(
              formatted,
              textDirection: dir,
              textAlign: TextAlign.start,
              style: headingStyle,
            ),
          ),
        );

      case JobDescBullet(:final text, :final marker):
        final formatted = LocaleFormat.mixedBody(text, english: english);
        final spans = parseInlineBoldSpans(formatted);
        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectionContainer.disabled(
                child: ExcludeSemantics(
                  child: Text(
                    marker ?? '•',
                    textDirection: TextDirection.ltr,
                    style: markerStyle,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildRichOrPlainText(
                  formatted: formatted,
                  spans: spans,
                  dir: dir,
                  style: bulletStyle,
                ),
              ),
            ],
          ),
        );

      case JobDescParagraph(:final text):
        final formatted = LocaleFormat.mixedBody(text, english: english);
        final spans = parseInlineBoldSpans(formatted);
        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
          child: _buildRichOrPlainText(
            formatted: formatted,
            spans: spans,
            dir: dir,
            style: paragraphStyle,
          ),
        );
    }
  }
}
