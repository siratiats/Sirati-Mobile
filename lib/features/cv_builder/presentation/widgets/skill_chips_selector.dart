import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:sirati/core/utils/bidi_text.dart';
import 'package:sirati/features/cv_builder/presentation/cv_generator/wizard_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_title.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Interactive chip-based skill selector with 1-tap contextual suggestions
/// and full two-way synchronization with a [TextEditingController].
class SkillChipsSelector extends StatefulWidget {
  /// Key of the selected-skills card.
  static const cardKey = ValueKey('skill-chips-card');

  final TextEditingController controller;
  final String targetJobTitle;
  final bool english;
  final List<JobTitle> allJobTitles;
  final bool enabled;

  /// Called after the user adds, removes or clears skills.
  final VoidCallback? onChanged;

  const SkillChipsSelector({
    super.key,
    required this.controller,
    required this.targetJobTitle,
    required this.english,
    this.allJobTitles = const [],
    this.enabled = true,
    this.onChanged,
  });

  @override
  State<SkillChipsSelector> createState() => SkillChipsSelectorState();
}

class SkillChipsSelectorState extends State<SkillChipsSelector> {
  final TextEditingController _newSkillCtrl = TextEditingController();
  final FocusNode _newSkillFocus = FocusNode();
  List<String> _skills = [];
  final Set<String> _justAddedKeys = {};
  bool _isUpdatingInternally = false;

  /// Commits any typed skill sitting in the text field before advancing steps.
  void flushPending() => _submitCustomSkill();

  @override
  void initState() {
    super.initState();
    _skills = _parseSkills(widget.controller.text);
    widget.controller.addListener(_onControllerChanged);
    _newSkillFocus.addListener(_onInputFocusChanged);
  }

  void _onInputFocusChanged() {
    if (!_newSkillFocus.hasFocus && _newSkillCtrl.text.trim().isNotEmpty) {
      _submitCustomSkill();
    }
  }

  @override
  void didUpdateWidget(covariant SkillChipsSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _skills = _parseSkills(widget.controller.text);
    }
  }

  @override
  void dispose() {
    _newSkillFocus.removeListener(_onInputFocusChanged);
    widget.controller.removeListener(_onControllerChanged);
    _newSkillCtrl.dispose();
    _newSkillFocus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (_isUpdatingInternally) return;
    final parsed = _parseSkills(widget.controller.text);
    if (_listsEqual(_skills, parsed)) return;
    setState(() => _skills = parsed);
  }

  bool _listsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  List<String> _parseSkills(String text) {
    if (text.trim().isEmpty) return [];
    final result = <String>[];
    final seen = <String>{};

    // Strip line-level group labels ("Technical Skills: SQL, PHP") & bullets
    // before splitting on commas/semicolons so labels never become skill chips.
    for (final rawLine in text.split('\n')) {
      var line = rawLine.trim().replaceFirst(RegExp(r'^[-*•]\s*'), '');
      if (line.isEmpty) continue;
      final colonIdx = line.indexOf(':');
      final arColonIdx = line.indexOf('：');
      final sepIdx = colonIdx >= 0 ? colonIdx : arColonIdx;
      if (sepIdx > 0 && sepIdx < 36) {
        final after = line.substring(sepIdx + 1).trim();
        if (after.isNotEmpty) {
          line = after;
        }
      }
      for (final item in line.split(RegExp(r'[,،;؛•]+'))) {
        final trimmed =
            item.trim().replaceFirst(RegExp(r'^[-*•]\s*'), '').trim();
        if (trimmed.isEmpty) continue;
        final key = trimmed.toLowerCase();
        if (seen.add(key)) {
          result.add(trimmed);
        }
      }
    }
    return result;
  }

  void _syncToController() {
    _isUpdatingInternally = true;
    widget.controller.text = _skills.join(', ');
    _isUpdatingInternally = false;
    widget.onChanged?.call();
  }

  void _addSkill(String skill) {
    final trimmed = skill.trim();
    if (trimmed.isEmpty) return;
    final exists = _skills.any((s) => s.toLowerCase() == trimmed.toLowerCase());
    if (exists) return;

    HapticFeedback.selectionClick();
    setState(() {
      _justAddedKeys.add(trimmed.toLowerCase());
      _skills.add(trimmed);
      _syncToController();
    });
  }

  void _removeSkill(int index) {
    if (index < 0 || index >= _skills.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      _justAddedKeys.remove(_skills[index].toLowerCase());
      _skills.removeAt(index);
      _syncToController();
    });
  }

  void _submitCustomSkill() {
    final text = _newSkillCtrl.text.trim();
    if (text.isEmpty) return;
    // User might paste multiple comma-separated skills in the custom field
    final parts = _parseSkills(text);
    for (final p in parts) {
      _addSkill(p);
    }
    _newSkillCtrl.clear();
  }

  List<String> _computeSuggestions() {
    final title = widget.targetJobTitle.trim().toLowerCase();
    final suggestions = <String>[];
    final seen = <String>{};

    // Keywords of the matching job titles from the server taxonomy only, so
    // every suggestion is editable in the admin.
    if (widget.allJobTitles.isNotEmpty && title.isNotEmpty) {
      final titleTokens = title
          .split(RegExp(r'[\s\-_/]+'))
          .where((t) => t.isNotEmpty)
          .toSet();
      bool matchesJobTitle(String candidate) {
        if (candidate.isEmpty) return false;
        if (candidate == title) return true;
        final candidateTokens = candidate
            .split(RegExp(r'[\s\-_/]+'))
            .where((t) => t.isNotEmpty)
            .toSet();
        if (candidateTokens.intersection(titleTokens).isNotEmpty) return true;
        return title.length >= 4 &&
            candidate.length >= 4 &&
            (candidate.contains(title) || title.contains(candidate));
      }

      for (final jt in widget.allJobTitles) {
        final ar = jt.nameAr.trim().toLowerCase();
        final en = jt.nameEn.trim().toLowerCase();
        if (matchesJobTitle(ar) || matchesJobTitle(en)) {
          for (final kw in jt.keywords) {
            final t = kw.trim();
            if (t.isNotEmpty && !seen.contains(t.toLowerCase())) {
              seen.add(t.toLowerCase());
              suggestions.add(t);
            }
          }
        }
      }
    }

    // Filter out skills already selected
    final currentSelectedKeys = _skills.map((s) => s.toLowerCase()).toSet();
    return suggestions
        .where((s) => !currentSelectedKeys.contains(s.toLowerCase()))
        .take(12)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final english = widget.english;
    final suggested = _computeSuggestions();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Active Skills Cloud ─────────────────────────────────────────────
        // A borderless card in the page's card fill (iOS 26 restyle); the
        // add-skill field inside uses the other fill so it keeps an edge.
        Container(
          key: SkillChipsSelector.cardKey,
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Flexible: a long count or large text wraps instead of
                    // pushing "Clear all" off the card.
                    Flexible(
                      child: Text(
                        AppLocalizations.of(context)
                            .cvSkillsSelectedCount(_skills.length),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    if (_skills.isNotEmpty)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          tapTargetSize: MaterialTapTargetSize.padded,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          // Destructive copy ink: AA on every fill.
                          foregroundColor: c.onErrorContainer,
                        ),
                        onPressed: widget.enabled
                            ? () {
                                final previous = List<String>.from(_skills);
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _justAddedKeys.clear();
                                  _skills.clear();
                                  _syncToController();
                                });
                                if (ScaffoldMessenger.maybeOf(context) !=
                                    null) {
                                  final l10n = AppLocalizations.of(context);
                                  AppSnackBar.show(
                                    context,
                                    message: l10n.cvSkillsEmpty,
                                    variant: AppSnackBarVariant.info,
                                    actionLabel: l10n.cvUndo,
                                    onAction: () {
                                      if (!mounted) return;
                                      setState(() {
                                        _skills = previous;
                                        _syncToController();
                                      });
                                    },
                                  );
                                }
                              }
                            : null,
                        child: Text(
                          AppLocalizations.of(context).cvSkillsClearAll,
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Builder(
                  builder: (context) {
                    final reduce = MotionSettings.reduce(context);
                    final skillsCloud = _skills.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              AppLocalizations.of(context).cvSkillsEmpty,
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          )
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _skills.asMap().entries.map((entry) {
                              final index = entry.key;
                              final skill = entry.value;
                              final display = english
                                  ? skill
                                  : BidiText.protectLatinTokens(skill);
                              final justAdded =
                                  _justAddedKeys.contains(skill.toLowerCase());
                              final chip = _TactileSkillChip(
                                key: ValueKey(
                                  'selected_skill_chip_${skill.toLowerCase()}',
                                ),
                                pillKey: ValueKey('selected_skill_$index'),
                                label: display,
                                selected: true,
                                animateSelectionMorph: justAdded,
                                enabled: widget.enabled,
                                onRemove: () => _removeSkill(index),
                                removeTooltip:
                                    '${AppLocalizations.of(context).cvEntryRemove} $skill',
                              );
                              if (reduce || !justAdded) {
                                return chip;
                              }
                              return TweenAnimationBuilder<double>(
                                key: ValueKey(
                                  'skill-pop-${skill.toLowerCase()}',
                                ),
                                tween: Tween<double>(begin: 0.9, end: 1.0),
                                duration: MotionDurations.medium,
                                curve: MotionCurves.expoOut,
                                builder: (context, scale, inner) =>
                                    Transform.scale(
                                  scale: scale,
                                  child: inner,
                                ),
                                child: chip,
                              );
                            }).toList(),
                          );
                    if (reduce) return skillsCloud;
                    return AnimatedSize(
                      duration: MotionDurations.medium,
                      curve: MotionCurves.enter,
                      alignment: AlignmentDirectional.topStart,
                      child: skillsCloud,
                    );
                  },
                ),
                const SizedBox(height: 12),
                // Quick Custom Add Field
                Row(
                  children: [
                    Expanded(
                      // No fixed height: a filled field grows with the text size.
                      child: SizedBox(
                        child: TextField(
                          controller: _newSkillCtrl,
                          focusNode: _newSkillFocus,
                          enabled: widget.enabled,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitCustomSkill(),
                          style: TextStyle(fontSize: 13, color: c.textPrimary),
                          decoration: InputDecoration(
                            hintText:
                                AppLocalizations.of(context).cvSkillsInputHint,
                            // The theme's filled field (fill, no resting
                            // outline, focus ring) from the card's scope.
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: AppTouchTarget.min,
                      child: PressScale(
                        enabled: widget.enabled,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: c.primary,
                            foregroundColor: c.onPrimary,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: widget.enabled ? _submitCustomSkill : null,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(
                            AppLocalizations.of(context).addItem,
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // ── 1-Tap Suggested Skills ──────────────────────────────────────────
        if (suggested.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: c.primaryInk),
              const SizedBox(width: 6),
              // Flexible: the heading wraps instead of overflowing.
              Flexible(
                child: Text(
                  AppLocalizations.of(context).cvSkillsSuggested,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    // primaryInk: AA in both themes (primaryDark is not).
                    color: c.primaryInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: suggested.map((skill) {
              final display =
                  english ? skill : BidiText.protectLatinTokens(skill);

              return _TactileSkillChip(
                key: ValueKey('suggested_skill_chip_${skill.toLowerCase()}'),
                pillKey: ValueKey('suggested_skill_$skill'),
                label: display,
                selected: false,
                enabled: widget.enabled,
                onTap: () => _addSkill(skill),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

/// Tactile capsule pill used for both selected and suggested skill chips.
///
/// Pairs [PressScale] with an [AnimatedContainer] (`MotionCurves.expoOut`,
/// `MotionDurations.fast` / `Duration.zero` under reduced motion) and
/// [MotionMorph] transitioning the leading icon (`Icons.add_rounded` ↔
/// `Icons.check_rounded`). Uses borderless, shadow-free filled capsules with
/// WCAG AA >= 4.5:1 foreground tokens in both light and dark themes.
class _TactileSkillChip extends StatefulWidget {
  final Key pillKey;
  final String label;
  final bool selected;
  final bool animateSelectionMorph;
  final bool enabled;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final String? removeTooltip;

  const _TactileSkillChip({
    super.key,
    required this.pillKey,
    required this.label,
    required this.selected,
    this.animateSelectionMorph = false,
    required this.enabled,
    this.onTap,
    this.onRemove,
    this.removeTooltip,
  });

  @override
  State<_TactileSkillChip> createState() => _TactileSkillChipState();
}

class _TactileSkillChipState extends State<_TactileSkillChip> {
  late bool _showChecked;

  @override
  void initState() {
    super.initState();
    _showChecked = widget.selected && !widget.animateSelectionMorph;
    if (widget.selected && widget.animateSelectionMorph) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.selected && !_showChecked) {
          setState(() => _showChecked = true);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant _TactileSkillChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _showChecked = widget.selected;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final showChecked = reduce ? widget.selected : _showChecked;
    final duration = reduce ? Duration.zero : MotionDurations.fast;

    final fillColor =
        widget.selected ? c.primaryLight : PageSurface.fillOf(context);
    // primaryInk is >= 4.5:1 on primaryLight in both light and dark themes;
    // textPrimary is >= 4.5:1 on PageSurface.fillOf(context) in both themes.
    final labelColor = widget.selected ? c.primaryInk : c.textPrimary;

    final leadingIcon = MotionMorph(
      morphKey: showChecked,
      child: showChecked
          ? Icon(
              Icons.check_rounded,
              size: 15,
              color: c.primaryInk,
            )
          : DirectionalIcon(
              Icons.add_rounded,
              size: 15,
              color: c.primaryInk,
            ),
    );

    if (widget.selected) {
      return PressScale(
        enabled: widget.enabled,
        child: Semantics(
          selected: true,
          enabled: widget.enabled,
          child: AnimatedContainer(
            key: widget.pillKey,
            duration: duration,
            curve: MotionCurves.expoOut,
            padding: const EdgeInsetsDirectional.only(
              start: 10,
              end: 0,
            ),
            // Selected: a filled teal capsule, no outline, no colored shadow.
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: AppRadius.capsuleAll,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leadingIcon,
                const SizedBox(width: 6),
                // Flexible: a long skill wraps inside its chip instead of
                // running off the card.
                Flexible(
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: labelColor,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: widget.enabled ? widget.onRemove : null,
                  tooltip: widget.removeTooltip,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: AppTouchTarget.min,
                    minHeight: AppTouchTarget.min,
                  ),
                  iconSize: 15,
                  color: c.primaryInk,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PressScale(
      enabled: widget.enabled,
      child: Semantics(
        button: true,
        selected: false,
        enabled: widget.enabled,
        child: AnimatedContainer(
          key: widget.pillKey,
          duration: duration,
          curve: MotionCurves.expoOut,
          // Unselected: a filled capsule in the page's card fill, no outline,
          // no colored glow shadow.
          decoration: BoxDecoration(
            color: fillColor,
            borderRadius: AppRadius.capsuleAll,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: widget.enabled ? widget.onTap : null,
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
                      leadingIcon,
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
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
    );
  }
}
