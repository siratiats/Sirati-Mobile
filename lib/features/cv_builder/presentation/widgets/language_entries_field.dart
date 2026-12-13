import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sirati/core/utils/bidi_text.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/form_fields.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Canonical KSA/MENA preset language definition.
class LanguagePreset {
  const LanguagePreset({
    required this.key,
    required this.ar,
    required this.en,
    required this.aliases,
  });

  final String key;
  final String ar;
  final String en;
  final List<String> aliases;

  String label({required bool cvEnglish}) => cvEnglish ? en : ar;
}

/// Canonical ATS proficiency level definition (no CEFR parens in chips).
class LanguageProficiency {
  const LanguageProficiency({
    required this.key,
    required this.ar,
    required this.en,
    required this.aliases,
  });

  final String key;
  final String ar;
  final String en;
  final List<String> aliases;

  String label({required bool cvEnglish}) => cvEnglish ? en : ar;
}

/// Canonical KSA/MENA workforce preset languages.
const List<LanguagePreset> kLanguagePresets = [
  LanguagePreset(
    key: 'ar',
    ar: 'العربية',
    en: 'Arabic',
    aliases: [
      'ar',
      'arabic',
      'العربية',
      'عربي',
      'العربيه',
      'عربى',
      'اللغة العربية',
      'لغة عربية',
    ],
  ),
  LanguagePreset(
    key: 'en',
    ar: 'الإنجليزية',
    en: 'English',
    aliases: [
      'en',
      'eng',
      'english',
      'الإنجليزية',
      'الانجليزية',
      'إنجليزي',
      'انجليزي',
      'الإنجليزيه',
      'الانجليزيه',
      'اللغة الإنجليزية',
      'اللغة الانجليزية',
    ],
  ),
  LanguagePreset(
    key: 'ur',
    ar: 'الأردية',
    en: 'Urdu',
    aliases: [
      'ur',
      'urdu',
      'الأردية',
      'الاردية',
      'أردو',
      'اردو',
      'الأوردية',
      'الاوردية',
      'أردي',
      'اردي',
    ],
  ),
  LanguagePreset(
    key: 'hi',
    ar: 'الهندية',
    en: 'Hindi',
    aliases: [
      'hi',
      'hindi',
      'الهندية',
      'الهنديه',
      'هندي',
      'هندى',
    ],
  ),
  LanguagePreset(
    key: 'tl',
    ar: 'التاغالوغ',
    en: 'Tagalog',
    aliases: [
      'tl',
      'tagalog',
      'filipino',
      'التاغالوغ',
      'التاغالوغية',
      'تاغالوغ',
      'الفلبينية',
      'فلبيني',
    ],
  ),
  LanguagePreset(
    key: 'bn',
    ar: 'البنغالية',
    en: 'Bengali',
    aliases: [
      'bn',
      'bengali',
      'bangla',
      'البنغالية',
      'البنغاليه',
      'بنغالي',
      'بنغالى',
    ],
  ),
  LanguagePreset(
    key: 'fr',
    ar: 'الفرنسية',
    en: 'French',
    aliases: [
      'fr',
      'french',
      'الفرنسية',
      'الفرنسيه',
      'فرنسي',
      'فرنسى',
    ],
  ),
  LanguagePreset(
    key: 'tr',
    ar: 'التركية',
    en: 'Turkish',
    aliases: [
      'tr',
      'turkish',
      'التركية',
      'التركيه',
      'تركي',
      'تركى',
    ],
  ),
];

/// Canonical ATS proficiency levels.
const List<LanguageProficiency> kLanguageProficiencies = [
  LanguageProficiency(
    key: 'native',
    ar: 'اللغة الأم',
    en: 'Native',
    aliases: [
      'native',
      'mother tongue',
      'native speaker',
      'native / bilingual',
      'native/bilingual',
      'bilingual',
      'اللغة الأم',
      'اللغة الام',
      'لغة أم',
      'لغة ام',
      'أم',
      'ام',
      'متحدث أصلي',
      'متحدث اصلي',
    ],
  ),
  LanguageProficiency(
    key: 'fluent',
    ar: 'طليق',
    en: 'Fluent',
    aliases: [
      'fluent',
      'full professional',
      'c2',
      'c1',
      'طليق',
      'طلاقة',
      'بطلاقة',
      'ممتاز',
      'ممتازة',
      'متقدم جدا',
      'متقدم جداً',
    ],
  ),
  LanguageProficiency(
    key: 'professional',
    ar: 'مهني متقدم',
    en: 'Professional',
    aliases: [
      'professional',
      'professional working',
      'advanced',
      'upper intermediate',
      'b2',
      'مهني متقدم',
      'مهني',
      'احترافي',
      'متقدم',
      'متقدمة',
      'جيد جدا',
      'جيد جداً',
    ],
  ),
  LanguageProficiency(
    key: 'intermediate',
    ar: 'متوسط',
    en: 'Intermediate',
    aliases: [
      'intermediate',
      'conversational',
      'working',
      'limited working',
      'b1',
      'متوسط',
      'متوسطة',
      'جيد',
      'جيدة',
      'محادثة',
    ],
  ),
  LanguageProficiency(
    key: 'basic',
    ar: 'أساسي',
    en: 'Basic',
    aliases: [
      'basic',
      'elementary',
      'beginner',
      'a1',
      'a2',
      'أساسي',
      'اساسي',
      'أساسية',
      'اساسية',
      'مبتدئ',
      'مبتدئة',
      'بسيط',
    ],
  ),
];

final Map<String, LanguagePreset> _presetsByKey = {
  for (final preset in kLanguagePresets) preset.key: preset,
};

final Map<String, String> _presetAliasIndex = {
  for (final preset in kLanguagePresets)
    for (final alias in [preset.key, preset.ar, preset.en, ...preset.aliases])
      _normalizeMatchKey(alias): preset.key,
};

final Map<String, LanguageProficiency> _proficienciesByKey = {
  for (final level in kLanguageProficiencies) level.key: level,
};

final Map<String, String> _proficiencyAliasIndex = {
  for (final level in kLanguageProficiencies)
    for (final alias in [level.key, level.ar, level.en, ...level.aliases])
      _normalizeMatchKey(alias): level.key,
};

final RegExp _arabicDiacriticsAndTatweel =
    RegExp(r'[\u0640\u064B-\u065F\u0670]');
final RegExp _multiSpace = RegExp(r'\s+');
final RegExp _leadingBullet = RegExp(r'^[-*•·]\s*');
final RegExp _trailingParen = RegExp(r'\s*[\(（][^\)）]*[\)）]\s*$');

String _normalizeMatchKey(String raw) {
  var s = raw.trim().toLowerCase();
  if (s.isEmpty) return '';
  s = s
      .replaceAll(_arabicDiacriticsAndTatweel, '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(_multiSpace, ' ')
      .trim();
  return s;
}

/// Returns the canonical preset key (e.g. `'ar'`, `'en'`) if [rawName] matches
/// a known AR/EN language name or alias; otherwise `null`.
String? canonicalLanguageKey(String rawName) {
  final normalized = _normalizeMatchKey(rawName);
  if (normalized.isEmpty) return null;
  return _presetAliasIndex[normalized];
}

/// Returns the canonical proficiency key (e.g. `'native'`, `'fluent'`) if
/// [rawLevel] matches a known AR/EN proficiency label or alias; otherwise `null`.
String? canonicalProficiencyKey(String rawLevel) {
  final normalized = _normalizeMatchKey(rawLevel);
  if (normalized.isEmpty) return null;
  final direct = _proficiencyAliasIndex[normalized];
  if (direct != null) return direct;
  // Handle legacy CEFR suffixes like "Native (C2)" or "طليق (C1)".
  final withoutParens = _normalizeMatchKey(
    rawLevel.replaceAll(_trailingParen, ''),
  );
  if (withoutParens.isNotEmpty) {
    final stripped = _proficiencyAliasIndex[withoutParens];
    if (stripped != null) return stripped;
  }
  return null;
}

/// Structured language entry stored by canonical key when recognized.
class LanguageEntry {
  const LanguageEntry({
    this.canonicalKey,
    this.customName = '',
    this.levelKey,
    this.customLevel = '',
  });

  factory LanguageEntry.fromRaw(String rawName, [String rawLevel = '']) {
    final trimmedName = rawName.trim();
    final trimmedLevel = rawLevel.trim();
    final langKey = canonicalLanguageKey(trimmedName);
    final profKey = canonicalProficiencyKey(trimmedLevel);
    return LanguageEntry(
      canonicalKey: langKey,
      customName: langKey == null ? trimmedName : '',
      levelKey: profKey,
      customLevel: profKey == null ? trimmedLevel : '',
    );
  }

  final String? canonicalKey;
  final String customName;
  final String? levelKey;
  final String customLevel;

  /// Canonical key for cross-language deduplication.
  String get dedupeKey => canonicalKey != null
      ? 'preset:$canonicalKey'
      : 'custom:${_normalizeMatchKey(customName)}';

  String displayName({required bool cvEnglish}) {
    final key = canonicalKey;
    if (key != null && _presetsByKey.containsKey(key)) {
      return _presetsByKey[key]!.label(cvEnglish: cvEnglish);
    }
    return customName;
  }

  String displayLevel({required bool cvEnglish}) {
    final key = levelKey;
    if (key != null && _proficienciesByKey.containsKey(key)) {
      return _proficienciesByKey[key]!.label(cvEnglish: cvEnglish);
    }
    return customLevel;
  }

  bool get hasLevel => levelKey != null || customLevel.trim().isNotEmpty;

  LanguageEntry withLevelKey(String? nextLevelKey) => LanguageEntry(
        canonicalKey: canonicalKey,
        customName: customName,
        levelKey: nextLevelKey,
        customLevel: '',
      );

  /// Serializes as `"Name: Level"` (or `"Name"` if level is empty).
  String serialize({required bool cvEnglish}) {
    final name = displayName(cvEnglish: cvEnglish).trim();
    if (name.isEmpty) return '';
    final level = displayLevel(cvEnglish: cvEnglish).trim();
    return level.isEmpty ? name : '$name: $level';
  }

  @override
  bool operator ==(Object other) =>
      other is LanguageEntry &&
      other.canonicalKey == canonicalKey &&
      other.customName == customName &&
      other.levelKey == levelKey &&
      other.customLevel == customLevel;

  @override
  int get hashCode => Object.hash(
        canonicalKey,
        customName,
        levelKey,
        customLevel,
      );
}

/// Splits [input] on `\n`, `|`, `;`, `؛`, `,`, or `،` outside parentheses.
List<String> _splitOutsideParens(String input) {
  final parts = <String>[];
  final buf = StringBuffer();
  var depth = 0;

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (ch == '(' || ch == '（') {
      depth++;
      buf.write(ch);
    } else if (ch == ')' || ch == '）') {
      if (depth > 0) depth--;
      buf.write(ch);
    } else if (depth == 0 &&
        (ch == '\n' ||
            ch == '|' ||
            ch == ';' ||
            ch == '؛' ||
            ch == ',' ||
            ch == '،')) {
      final chunk = buf.toString().trim();
      if (chunk.isNotEmpty) parts.add(chunk);
      buf.clear();
    } else {
      buf.write(ch);
    }
  }
  final tail = buf.toString().trim();
  if (tail.isNotEmpty) parts.add(tail);
  return parts;
}

(String, String) _splitNameAndLevel(String segment) {
  final cleaned = segment.trim().replaceFirst(_leadingBullet, '').trim();
  if (cleaned.isEmpty) return ('', '');

  // Find the earliest separator among `:`, `：`, `-`, `–`, `—`, `(`, `（`.
  var bestIdx = -1;
  String? sepChar;
  const seps = [':', '：', '—', '–', '-', '(', '（'];
  for (var i = 0; i < cleaned.length; i++) {
    final ch = cleaned[i];
    if (seps.contains(ch)) {
      bestIdx = i;
      sepChar = ch;
      break;
    }
  }

  if (bestIdx <= 0) {
    return (cleaned, '');
  }

  final name = cleaned.substring(0, bestIdx).trim();
  var level = cleaned.substring(bestIdx + 1).trim();
  if (sepChar == '(' || sepChar == '（') {
    if (level.endsWith(')') || level.endsWith('）')) {
      level = level.substring(0, level.length - 1).trim();
    }
  }
  return (name, level);
}

/// Backward-compatible parser for `languages_input` strings.
///
/// Splits on `\n`, `|`, `;`, `؛`, or `,`/`،` outside parentheses, splits
/// name/level on `:`, `：`, `-`, `–`, `—`, or `(`, maps recognized AR/EN names
/// and levels to canonical keys, and deduplicates across languages.
List<LanguageEntry> parseLanguageEntries(String raw) {
  if (raw.trim().isEmpty) return const [];
  final result = <LanguageEntry>[];
  final indexByDedupeKey = <String, int>{};

  for (final segment in _splitOutsideParens(raw)) {
    final (name, level) = _splitNameAndLevel(segment);
    if (name.isEmpty) continue;
    final entry = LanguageEntry.fromRaw(name, level);
    final key = entry.dedupeKey;
    final existingIdx = indexByDedupeKey[key];
    if (existingIdx == null) {
      indexByDedupeKey[key] = result.length;
      result.add(entry);
    } else if (!result[existingIdx].hasLevel && entry.hasLevel) {
      result[existingIdx] = entry;
    }
  }
  return result;
}

/// Serializes [entries] into the canonical wire format:
/// `"Name: Level"` joined by `" | "`.
String serializeLanguageEntries(
  List<LanguageEntry> entries, {
  required bool cvEnglish,
}) {
  return entries
      .map((e) => e.serialize(cvEnglish: cvEnglish))
      .where((s) => s.isNotEmpty)
      .join(' | ');
}

/// Structured language-and-proficiency selector backed by a
/// [TextEditingController].
///
/// Stores entries by canonical key when recognized, re-localizes automatically
/// when [cvEnglish] changes, prevents cross-language duplicates, and serializes
/// into [controller] as `"Name: Level"` joined by `" | "`.
class LanguageEntriesField extends StatefulWidget {
  const LanguageEntriesField({
    super.key,
    required this.controller,
    required this.cvEnglish,
    this.fieldKey = const Key('cv-languages-field'),
    this.enabled = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final bool cvEnglish;
  final Key? fieldKey;
  final bool enabled;
  final VoidCallback? onChanged;

  @override
  State<LanguageEntriesField> createState() => _LanguageEntriesFieldState();
}

class _LanguageEntriesFieldState extends State<LanguageEntriesField> {
  List<LanguageEntry> _entries = [];
  bool _isUpdatingInternally = false;

  @override
  void initState() {
    super.initState();
    _entries = parseLanguageEntries(widget.controller.text);
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant LanguageEntriesField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _entries = parseLanguageEntries(widget.controller.text);
    }
    if (oldWidget.cvEnglish != widget.cvEnglish && _entries.isNotEmpty) {
      // Defer writing to controller until after the current build frame so
      // parent listeners (e.g. dirty tracking) never call setState during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _syncToController();
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (_isUpdatingInternally) return;
    final parsed = parseLanguageEntries(widget.controller.text);
    if (_entriesEqual(_entries, parsed)) return;
    setState(() => _entries = parsed);
  }

  bool _entriesEqual(List<LanguageEntry> a, List<LanguageEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _syncToController() {
    final serialized = serializeLanguageEntries(
      _entries,
      cvEnglish: widget.cvEnglish,
    );
    if (widget.controller.text == serialized) return;
    _isUpdatingInternally = true;
    widget.controller.value = TextEditingValue(
      text: serialized,
      selection: TextSelection.collapsed(offset: serialized.length),
    );
    _isUpdatingInternally = false;
    widget.onChanged?.call();
  }

  void _upsertEntry(LanguageEntry entry) {
    if (!widget.enabled) return;
    HapticFeedback.selectionClick();
    setState(() {
      final idx = _entries.indexWhere((e) => e.dedupeKey == entry.dedupeKey);
      if (idx >= 0) {
        _entries = List<LanguageEntry>.from(_entries)..[idx] = entry;
      } else {
        _entries = [..._entries, entry];
      }
      _syncToController();
    });
  }

  void _removeAt(int index) {
    if (!widget.enabled) return;
    HapticFeedback.selectionClick();
    setState(() {
      _entries = List<LanguageEntry>.from(_entries)..removeAt(index);
      _syncToController();
    });
  }

  void _updateLevel(int index, String levelKey) {
    if (!widget.enabled) return;
    HapticFeedback.selectionClick();
    setState(() {
      final updated = List<LanguageEntry>.from(_entries);
      updated[index] = updated[index].withLevelKey(levelKey);
      _entries = updated;
      _syncToController();
    });
  }

  Future<void> _openProficiencyPicker(int index) async {
    if (!widget.enabled) return;
    final entry = _entries[index];
    final cvEnglish = widget.cvEnglish;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.sirati.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final c = sheetContext.sirati;
        final reduce = MotionSettings.reduce(sheetContext);
        final langName = entry.displayName(cvEnglish: cvEnglish);
        final title = cvEnglish
            ? 'Proficiency — $langName'
            : 'مستوى الإتقان — $langName';
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: kLanguageProficiencies.map((prof) {
                    final selected = entry.levelKey == prof.key;
                    return _ChoicePill(
                      key: ValueKey('lang-edit-level-${prof.key}'),
                      label: prof.label(cvEnglish: cvEnglish),
                      selected: selected,
                      reduce: reduce,
                      onTap: () => Navigator.of(sheetContext).pop(prof.key),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null && mounted) {
      _updateLevel(index, chosen);
    }
  }

  Future<void> _openAddSheet() async {
    if (!widget.enabled) return;
    final cvEnglish = widget.cvEnglish;
    final result = await showModalBottomSheet<LanguageEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.sirati.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _AddLanguageSheet(
        cvEnglish: cvEnglish,
        existingEntries: _entries,
      ),
    );
    if (result != null && mounted) {
      _upsertEntry(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l10n = AppLocalizations.of(context);
    final cvEnglish = widget.cvEnglish;
    final reduce = MotionSettings.reduce(context);

    final addLabel = '${l10n.addItem} ${l10n.language}';
    final starterArLabel =
        '${l10n.languageArabic} (${l10n.languageLevelNative})';
    final starterEnLabel =
        '${l10n.languageEnglish} (${l10n.languageLevelFluent})';

    return Container(
      key: widget.fieldKey,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
      ),
      child: NestedFillScope(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_entries.isEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _StarterChip(
                    key: const ValueKey('lang-starter-ar'),
                    label: starterArLabel,
                    enabled: widget.enabled,
                    reduce: reduce,
                    onTap: () => _upsertEntry(
                      const LanguageEntry(
                        canonicalKey: 'ar',
                        levelKey: 'native',
                      ),
                    ),
                  ),
                  _StarterChip(
                    key: const ValueKey('lang-starter-en'),
                    label: starterEnLabel,
                    enabled: widget.enabled,
                    reduce: reduce,
                    onTap: () => _upsertEntry(
                      const LanguageEntry(
                        canonicalKey: 'en',
                        levelKey: 'fluent',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ] else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _entries.asMap().entries.map((item) {
                  final index = item.key;
                  final entry = item.value;
                  final rawName = entry.displayName(cvEnglish: cvEnglish);
                  final rawLevel = entry.displayLevel(cvEnglish: cvEnglish);
                  final displayName = cvEnglish
                      ? rawName
                      : BidiText.protectLatinTokens(rawName);
                  final displayLevel = cvEnglish
                      ? rawLevel
                      : BidiText.protectLatinTokens(rawLevel);
                  final chipText = displayLevel.isEmpty
                      ? displayName
                      : '$displayName · $displayLevel';
                  final removeTooltip = cvEnglish
                      ? 'Remove $rawName'
                      : 'حذف $rawName';
                  return _SelectedLanguageChip(
                    key: ValueKey('lang-entry-${entry.dedupeKey}'),
                    removeKey: ValueKey('lang-remove-${entry.dedupeKey}'),
                    label: chipText,
                    removeTooltip: removeTooltip,
                    enabled: widget.enabled,
                    reduce: reduce,
                    onTap: () => _openProficiencyPicker(index),
                    onRemove: () => _removeAt(index),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
            ],
            // "+ Add language" button
            PressScale(
              enabled: widget.enabled,
              child: Semantics(
                button: true,
                enabled: widget.enabled,
                child: Material(
                  color: PageSurface.fillOf(context),
                  shape: const StadiumBorder(),
                  child: InkWell(
                    key: const ValueKey('lang-add-button'),
                    onTap: widget.enabled ? _openAddSheet : null,
                    customBorder: const StadiumBorder(),
                    splashFactory: reduce ? NoSplash.splashFactory : null,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: AppTouchTarget.min,
                        minHeight: AppTouchTarget.min,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            DirectionalIcon(
                              Icons.add_rounded,
                              size: 16,
                              color: c.primaryInk,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                addLabel,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarterChip extends StatelessWidget {
  const _StarterChip({
    super.key,
    required this.label,
    required this.enabled,
    required this.reduce,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final bool reduce;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return PressScale(
      enabled: enabled,
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Material(
          color: PageSurface.fillOf(context),
          shape: const StadiumBorder(),
          child: InkWell(
            onTap: enabled ? onTap : null,
            customBorder: const StadiumBorder(),
            splashFactory: reduce ? NoSplash.splashFactory : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: AppTouchTarget.min,
                minHeight: AppTouchTarget.min,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DirectionalIcon(
                      Icons.add_rounded,
                      size: 15,
                      color: c.primaryInk,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedLanguageChip extends StatelessWidget {
  const _SelectedLanguageChip({
    super.key,
    required this.removeKey,
    required this.label,
    required this.removeTooltip,
    required this.enabled,
    required this.reduce,
    required this.onTap,
    required this.onRemove,
  });

  final Key removeKey;
  final String label;
  final String removeTooltip;
  final bool enabled;
  final bool reduce;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final duration = reduce ? Duration.zero : MotionDurations.fast;
    return PressScale(
      enabled: enabled,
      child: Semantics(
        selected: true,
        enabled: enabled,
        child: AnimatedContainer(
          duration: duration,
          curve: MotionCurves.expoOut,
          decoration: BoxDecoration(
            color: c.primaryLight,
            borderRadius: AppRadius.capsuleAll,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: enabled ? onTap : null,
                    borderRadius: AppRadius.capsuleAll,
                    splashFactory: reduce ? NoSplash.splashFactory : null,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: AppTouchTarget.min,
                        minHeight: AppTouchTarget.min,
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 12,
                          end: 4,
                          top: 8,
                          bottom: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.primaryInk,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.expand_more_rounded,
                              size: 16,
                              color: c.primaryInk,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: removeKey,
                onPressed: enabled ? onRemove : null,
                tooltip: removeTooltip,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: AppTouchTarget.min,
                  minHeight: AppTouchTarget.min,
                ),
                iconSize: 16,
                color: c.primaryInk,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.reduce,
    required this.onTap,
    this.alreadyAdded = false,
  });

  final String label;
  final bool selected;
  final bool reduce;
  final VoidCallback onTap;
  final bool alreadyAdded;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final fillColor = selected ? c.primaryLight : c.surfaceContainer;
    final inkColor = selected ? c.primaryInk : c.textPrimary;
    return Material(
      color: fillColor,
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        splashFactory: reduce ? NoSplash.splashFactory : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppTouchTarget.min,
            minHeight: AppTouchTarget.min,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected || alreadyAdded) ...[
                  Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: selected ? c.primaryInk : c.primaryInk,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: inkColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddLanguageSheet extends StatefulWidget {
  const _AddLanguageSheet({
    required this.cvEnglish,
    required this.existingEntries,
  });

  final bool cvEnglish;
  final List<LanguageEntry> existingEntries;

  @override
  State<_AddLanguageSheet> createState() => _AddLanguageSheetState();
}

class _AddLanguageSheetState extends State<_AddLanguageSheet> {
  final TextEditingController _customCtrl = TextEditingController();
  String? _selectedPresetKey;
  String _selectedLevelKey = 'fluent';

  @override
  void initState() {
    super.initState();
    // Default to the first unadded preset if available.
    final existingKeys = widget.existingEntries
        .map((e) => e.canonicalKey)
        .whereType<String>()
        .toSet();
    for (final preset in kLanguagePresets) {
      if (!existingKeys.contains(preset.key)) {
        _selectedPresetKey = preset.key;
        _selectedLevelKey = preset.key == 'ar' ? 'native' : 'fluent';
        break;
      }
    }
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _selectedPresetKey != null || _customCtrl.text.trim().isNotEmpty;

  void _selectPreset(String key) {
    final existing = widget.existingEntries
        .where((e) => e.canonicalKey == key)
        .firstOrNull;
    setState(() {
      _selectedPresetKey = key;
      _customCtrl.clear();
      if (existing != null && existing.levelKey != null) {
        _selectedLevelKey = existing.levelKey!;
      } else if (key == 'ar') {
        _selectedLevelKey = 'native';
      }
    });
  }

  void _submit() {
    final custom = _customCtrl.text.trim();
    if (custom.isNotEmpty) {
      final canonical = canonicalLanguageKey(custom);
      Navigator.of(context).pop(
        LanguageEntry(
          canonicalKey: canonical,
          customName: canonical == null ? custom : '',
          levelKey: _selectedLevelKey,
        ),
      );
      return;
    }
    final key = _selectedPresetKey;
    if (key != null) {
      Navigator.of(context).pop(
        LanguageEntry(
          canonicalKey: key,
          levelKey: _selectedLevelKey,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final cvEnglish = widget.cvEnglish;
    final reduce = MotionSettings.reduce(context);
    final existingKeys = widget.existingEntries
        .map((e) => e.canonicalKey)
        .whereType<String>()
        .toSet();

    final title = cvEnglish ? 'Add language' : 'إضافة لغة';
    final customHint = cvEnglish
        ? 'Or type another language (e.g. German)'
        : 'أو اكتب لغة أخرى (مثل: الألمانية)';
    final proficiencyLabel = cvEnglish ? 'Proficiency level' : 'مستوى الإتقان';
    final saveLabel = cvEnglish ? 'Save language' : 'حفظ اللغة';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kLanguagePresets.map((preset) {
                  final isSelected = _selectedPresetKey == preset.key;
                  final isAdded = existingKeys.contains(preset.key);
                  return _ChoicePill(
                    key: ValueKey('lang-preset-${preset.key}'),
                    label: preset.label(cvEnglish: cvEnglish),
                    selected: isSelected,
                    alreadyAdded: isAdded,
                    reduce: reduce,
                    onTap: () => _selectPreset(preset.key),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              AppTextFormField(
                key: const ValueKey('lang-custom-input'),
                controller: _customCtrl,
                hintText: customHint,
                textInputAction: TextInputAction.done,
                onChanged: (value) {
                  if (value.trim().isNotEmpty && _selectedPresetKey != null) {
                    setState(() => _selectedPresetKey = null);
                  } else {
                    setState(() {});
                  }
                },
                onFieldSubmitted: (_) {
                  if (_canSubmit) _submit();
                },
              ),
              const SizedBox(height: 16),
              Text(
                proficiencyLabel,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: kLanguageProficiencies.map((prof) {
                  return _ChoicePill(
                    key: ValueKey('lang-level-${prof.key}'),
                    label: prof.label(cvEnglish: cvEnglish),
                    selected: _selectedLevelKey == prof.key,
                    reduce: reduce,
                    onTap: () => setState(() => _selectedLevelKey = prof.key),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('lang-sheet-save'),
                  onPressed: _canSubmit ? _submit : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(
                      AppTouchTarget.min,
                      AppTouchTarget.min,
                    ),
                  ),
                  child: Text(saveLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
