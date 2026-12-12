import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sirati/core/utils/bidi_text.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/form_fields.dart';

/// Starter verbs offered as one-tap chips for the action field.
const achievementVerbsEn = [
  'Developed',
  'Led a team to deliver',
  'Optimized',
  'Automated',
  'Increased revenue',
  'Reduced costs',
];
const achievementVerbsAr = [
  'طوّرت',
  'قدت فريقاً لتنفيذ',
  'حسّنت كفاءة',
  'أتمتت عمليات',
  'رفعت مبيعات',
  'قلّصت زمن استجابة',
];

/// Put [verb] at the start of the action, replacing any starter verb that is
/// already there, so repeated or successive taps never stack verbs.
String applyAchievementVerb(String current, String verb, List<String> verbs) {
  var rest = current.trim();
  // Longest first, so a verb that prefixes another is not half-stripped.
  final byLength = [...verbs]..sort((a, b) => b.length - a.length);
  for (final v in byLength) {
    if (rest == v || rest.startsWith('$v ')) {
      rest = rest.substring(v.length).trim();
      break;
    }
  }
  return rest.isEmpty ? verb : '$verb $rest';
}

/// [experience] with [bullet] on a new line, or null when that achievement is
/// already one of its lines.
String? appendAchievement(String experience, String bullet) {
  final line = bullet.trim();
  final current = experience.trim();
  if (current.isEmpty) return line;
  final lines = current.split('\n').map((l) => l.trim());
  if (lines.contains(line)) return null;
  return '$current\n$line';
}

/// Whether [text] still contains any unreplaced `[placeholder]` token.
bool hasUnfilledPlaceholders(String text) =>
    RegExp(r'\[[^\]]+\]').hasMatch(text);

/// Whether [action] says more than a bare starter verb and contains no
/// unreplaced placeholders.
bool isAchievementActionComplete(String action, List<String> verbs) {
  final t = action.trim();
  return t.isNotEmpty && !verbs.contains(t) && !hasUnfilledPlaceholders(t);
}

/// Inserts [bullet] at the end of the [entryIndex]-th job block inside
/// [experienceText], preserving other entries. Returns null when duplicate.
String? insertAchievementIntoEntry(
  String experienceText,
  int entryIndex,
  String bullet,
) {
  final line = bullet.trim();
  final current = experienceText.trim();
  if (current.isEmpty) return line;
  final blocks = current.split(RegExp(r'\n{2,}'));
  if (entryIndex < 0 || entryIndex >= blocks.length) {
    return appendAchievement(experienceText, bullet);
  }
  final targetLines = blocks[entryIndex].split('\n').map((l) => l.trim());
  if (targetLines.contains(line)) return null;
  blocks[entryIndex] = '${blocks[entryIndex].trimRight()}\n$line';
  return blocks.join('\n\n');
}

/// Modal bottom sheet that guides users to craft high-impact, ATS-optimized
/// quantifiable achievements using the Google XYZ Formula:
/// "Accomplished [X] as measured by [Y] by doing [Z]".
class AchievementBuilderSheet extends StatefulWidget {
  final bool english;
  final ValueChanged<String> onInsert;
  final List<String> entryLabels;
  final int initialEntryIndex;
  final void Function(int entryIndex, String sentence)? onInsertToEntry;

  const AchievementBuilderSheet({
    super.key,
    required this.english,
    required this.onInsert,
    this.entryLabels = const [],
    this.initialEntryIndex = 0,
    this.onInsertToEntry,
  });

  static Future<void> show({
    required BuildContext context,
    required bool english,
    required ValueChanged<String> onInsert,
    List<String> entryLabels = const [],
    int initialEntryIndex = 0,
    void Function(int entryIndex, String sentence)? onInsertToEntry,
  }) {
    return showGlassBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // The sheet draws its own top, with its own close button.
      showDragHandle: false,
      builder: (ctx) => AchievementBuilderSheet(
        english: english,
        onInsert: onInsert,
        entryLabels: entryLabels,
        initialEntryIndex: initialEntryIndex,
        onInsertToEntry: onInsertToEntry,
      ),
    );
  }

  @override
  State<AchievementBuilderSheet> createState() =>
      _AchievementBuilderSheetState();
}

class _AchievementBuilderSheetState extends State<AchievementBuilderSheet> {
  final TextEditingController _actionCtrl = TextEditingController();
  final TextEditingController _metricCtrl = TextEditingController();
  final TextEditingController _methodCtrl = TextEditingController();
  late int _selectedEntryIndex;

  @override
  void initState() {
    super.initState();
    _selectedEntryIndex = widget.entryLabels.isEmpty
        ? 0
        : widget.initialEntryIndex.clamp(0, widget.entryLabels.length - 1);
    _actionCtrl.addListener(_onFieldChanged);
    _metricCtrl.addListener(_onFieldChanged);
    _methodCtrl.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _actionCtrl.dispose();
    _metricCtrl.dispose();
    _methodCtrl.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    setState(() {});
  }

  String get _formattedSentence {
    final action = _actionCtrl.text.trim();
    final metric = _metricCtrl.text.trim();
    final method = _methodCtrl.text.trim();

    if (action.isEmpty && metric.isEmpty && method.isEmpty) {
      return '';
    }

    if (widget.english) {
      final buffer = StringBuffer('• $action');
      if (metric.isNotEmpty) {
        if (!metric.toLowerCase().startsWith('by') &&
            !metric.toLowerCase().startsWith('with') &&
            !metric.toLowerCase().startsWith('resulting')) {
          buffer.write(', resulting in $metric');
        } else {
          buffer.write(', $metric');
        }
      }
      if (method.isNotEmpty) {
        if (!method.toLowerCase().startsWith('by') &&
            !method.toLowerCase().startsWith('via') &&
            !method.toLowerCase().startsWith('using')) {
          buffer.write(' by $method');
        } else {
          buffer.write(' $method');
        }
      }
      if (!buffer.toString().endsWith('.')) {
        buffer.write('.');
      }
      return buffer.toString();
    } else {
      final buffer = StringBuffer('• $action');
      if (metric.isNotEmpty) {
        buffer.write('، $metric');
      }
      if (method.isNotEmpty) {
        // A method already led by a means phrase keeps it; "عبر" before
        // another preposition reads "via by ...".
        const meansPhrases = [
          'عبر',
          'من خلال',
          'باستخدام',
          'بتطبيق',
          'بواسطة',
          'بالاعتماد',
          'بالاستعانة',
          'بفضل',
          'بالتعاون',
        ];
        if (!meansPhrases.any(method.startsWith)) {
          buffer.write('، عبر $method');
        } else {
          buffer.write('، $method');
        }
      }
      if (!buffer.toString().endsWith('.')) {
        buffer.write('.');
      }
      return buffer.toString();
    }
  }

  void _applyPreset({
    required String action,
    required String metric,
    required String method,
  }) {
    HapticFeedback.selectionClick();
    setState(() {
      _actionCtrl.text = action;
      _metricCtrl.text = metric;
      _methodCtrl.text = method;
    });
  }

  void _insert() {
    final verbs = widget.english ? achievementVerbsEn : achievementVerbsAr;
    final sentence = _formattedSentence;
    if (!isAchievementActionComplete(_actionCtrl.text, verbs) ||
        hasUnfilledPlaceholders(sentence)) {
      return;
    }
    HapticFeedback.mediumImpact();
    if (widget.onInsertToEntry != null) {
      widget.onInsertToEntry!(_selectedEntryIndex, sentence);
    } else {
      widget.onInsert(sentence);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final english = widget.english;
    final l10n = AppLocalizations.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final actionVerbs = english ? achievementVerbsEn : achievementVerbsAr;
    final previewSentence = _formattedSentence;
    final hasPlaceholders = hasUnfilledPlaceholders(previewSentence);
    final canInsert =
        isAchievementActionComplete(_actionCtrl.text, actionVerbs) &&
            !hasPlaceholders;

    final metricPills = english
        ? [
            'by [X]%',
            'saving [X] hrs/week',
            'generating \$[X] revenue',
            'serving [X]+ users',
            'achieving [X]% uptime',
          ]
        : [
            'بنسبة [X]%',
            'توفير [X] ساعات أسبوعياً',
            'بقيمة [X] ريال',
            'لخدمة [X]+ مستخدم',
            'بنسبة دقة [X]%',
          ];

    // Sheet content sits on the grouped sheet page: white fields and chips.
    return GroupedSurface(
        child: Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header ───────────────────────────────────────────────────
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: c.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: 20,
                      color: c.primaryInk,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.cvExperienceXyzBuilder,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.cvXyzFormula,
                          style: TextStyle(
                            fontSize: 12,
                            color: c.textSecondary,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: c.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Quick Presets Carousel ────────────────────────────────────
              Text(
                l10n.cvXyzPresetsTitle,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.primaryInk,
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _PresetChip(
                      label: l10n.cvXyzPresetTech,
                      onTap: () => _applyPreset(
                        action: english
                            ? 'Optimized database queries and API response times'
                            : 'حسّنت سرعة استجابة النظام وواجهات البرمجة (APIs)',
                        metric: english ? 'by [X]%' : 'بنسبة [X]%',
                        method: english
                            ? 'using Redis caching and SQL indexing'
                            : 'عبر استخدام Redis وإعادة هيكلة فهارس SQL',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PresetChip(
                      label: l10n.cvXyzPresetSales,
                      onTap: () => _applyPreset(
                        action: english
                            ? 'Increased quarterly sales pipeline and client deals'
                            : 'رفعت مبيعات الربع السنوي وحجم الصفقات الجديدة',
                        metric: english ? 'by [X]%' : 'بنسبة [X]%',
                        method: english
                            ? 'by targeting enterprise B2B accounts and restructuring pricing'
                            : 'عبر استهداف عملاء B2B وإعادة هيكلة خطة التسعير',
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PresetChip(
                      label: l10n.cvXyzPresetProject,
                      onTap: () => _applyPreset(
                        action: english
                            ? 'Led cross-functional team to deliver [X] major releases'
                            : 'قدت فريقاً متعدد التخصصات لتسليم [X] مشاريع كبرى في موعدها',
                        metric: english
                            ? '[X]% on schedule and within budget'
                            : 'في الموعد المحدد وبوفورات [X]% في الميزانية',
                        method: english
                            ? 'using Agile sprints and Jira milestone tracking'
                            : 'بتطبيق منهجية Agile ومتابعة مؤشرات الأداء عبر Jira',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Field 1: Action (X) ──────────────────────────────────────
              Text(
                l10n.cvXyzActionLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              AppTextFormField(
                controller: _actionCtrl,
                textInputAction: TextInputAction.next,
                hintText: l10n.cvXyzActionHint,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: actionVerbs
                    .map((pill) => ActionChip(
                          label: Text(pill,
                              style: TextStyle(
                                  fontSize: 11, color: c.textSecondary)),
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _actionCtrl.text =
                              applyAchievementVerb(
                                  _actionCtrl.text, pill, actionVerbs),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 14),

              // ── Field 2: Metric / Number (Y) ──────────────────────────────
              Text(
                l10n.cvXyzMetricLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              AppTextFormField(
                controller: _metricCtrl,
                textInputAction: TextInputAction.next,
                hintText: l10n.cvXyzMetricHint,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: metricPills
                    .map((pill) => ActionChip(
                          label: Text(pill,
                              style: TextStyle(
                                  fontSize: 11, color: c.textSecondary)),
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _metricCtrl.text = pill;
                          },
                        ))
                    .toList(),
              ),
              const SizedBox(height: 14),

              // ── Field 3: Method / Tools (Z) ──────────────────────────────
              Text(
                l10n.cvXyzMethodLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              AppTextFormField(
                controller: _methodCtrl,
                textInputAction: TextInputAction.done,
                hintText: l10n.cvXyzMethodHint,
              ),
              const SizedBox(height: 16),

              // ── Live Preview Box ──────────────────────────────────────────
              if (widget.entryLabels.length > 1) ...[
                Text(
                  l10n.cvXyzTargetJobLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: widget.entryLabels.asMap().entries.map((e) {
                    final selected = e.key == _selectedEntryIndex;
                    return ChoiceChip(
                      label: Text(e.value),
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _selectedEntryIndex = e.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],
              if (_formattedSentence.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.visibility_outlined,
                              size: 16, color: c.primaryInk),
                          const SizedBox(width: 6),
                          Text(
                            l10n.cvXyzPreviewTitle,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.primaryInk,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.english
                            ? _formattedSentence
                            : BidiText.protectLatinTokens(_formattedSentence),
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasPlaceholders) ...[
                  const SizedBox(height: 8),
                  Container(
                    key: const Key('xyz_placeholder_warning'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.warningLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      l10n.cvXyzReplacePlaceholders,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.onWarningContainer,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
              ],

              // ── Action Buttons ───────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    // The theme's primary capsule: its enabled and disabled
                    // pairs are both AA.
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: canInsert ? _insert : null,
                      icon: const Icon(Icons.add_task_rounded, size: 18),
                      label: Text(
                        l10n.cvXyzInsert,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PresetChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final fill = PageSurface.fillOf(context);
    // A filled capsule like the theme's chips: the sheet page's fill, a
    // darker fill while pressed, no outline.
    return Material(
        color: fill,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          highlightColor: c.pressOverlay(fill),
          splashFactory: NoSplash.splashFactory,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.flash_on_rounded, size: 14, color: c.primaryInk),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ));
  }
}
