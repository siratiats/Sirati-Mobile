import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/application/enhancement_gaps_draft_store.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/enhancement_gaps.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/components/app_sheet.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Guided gap-filling modal sheet shown before generating an improved CV.
///
/// Presents up to 5 high-impact missing facts (`contact_linkedin`,
/// `missing_dates`, `metric_bullet`, `keywords_confirm`,
/// `career_pivot_confirm`) with estimated score gain badges, resumable draft
/// persistence via [EnhancementGapsDraftStore], a primary submit CTA, and a
/// skip CTA with an honest score ceiling caption.
class EnhancementGapsSheet extends StatefulWidget {
  const EnhancementGapsSheet({
    super.key,
    required this.payload,
    this.draftStore = const EnhancementGapsDraftStore(),
  });

  final EnhancementGapsPayload payload;
  final EnhancementGapsDraftStore draftStore;

  static const sheetKey = ValueKey('enhancement-gaps-sheet');
  static const scoreProjectionKey = ValueKey('enhancement-gaps-score-projection');
  static const careerPivotBannerKey = ValueKey('enhancement-gaps-career-pivot');
  static const generateButtonKey = ValueKey('enhancement-gaps-generate');
  static const skipButtonKey = ValueKey('enhancement-gaps-skip');
  static const skipCeilingKey = ValueKey('enhancement-gaps-skip-ceiling');

  static ValueKey<String> gapCardKey(String id) =>
      ValueKey('enhancement-gap-card-$id');
  static ValueKey<String> gapInputKey(String id) =>
      ValueKey('enhancement-gap-input-$id');
  static ValueKey<String> keywordChipKey(String keyword) =>
      ValueKey('enhancement-gap-keyword-$keyword');
  static ValueKey<String> transferableSkillChipKey(String skill) =>
      ValueKey('enhancement-gap-transferable-$skill');

  /// Opens the sheet inside Sirati's frosted glass modal sheet container.
  ///
  /// Returns:
  /// - `null` if the user dismissed the sheet (cancel generation).
  /// - [EnhancementGapsDecision.skip] if the user tapped Skip.
  /// - [EnhancementGapsDecision.submit] with collected `gap_answers`.
  static Future<EnhancementGapsDecision?> show(
    BuildContext context, {
    required EnhancementGapsPayload payload,
    EnhancementGapsDraftStore draftStore = const EnhancementGapsDraftStore(),
  }) {
    return showGlassBottomSheet<EnhancementGapsDecision>(
      context: context,
      isScrollControlled: true,
      showCloseButton: true,
      builder: (_) => EnhancementGapsSheet(
        payload: payload,
        draftStore: draftStore,
      ),
    );
  }

  @override
  State<EnhancementGapsSheet> createState() => _EnhancementGapsSheetState();
}

class _EnhancementGapsSheetState extends State<EnhancementGapsSheet> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String> _lastControllerTexts = {};
  final Set<String> _selectedKeywords = <String>{};
  final Set<String> _selectedTransferableSkills = <String>{};
  bool _restoringDraft = false;
  bool _draftLoaded = false;
  bool _dirtyBeforeDraftLoaded = false;
  bool _submitted = false;
  bool _closing = false;

  List<EnhancementGap> get _gaps => widget.payload.gaps.take(5).toList();

  bool _isChipGap(EnhancementGap gap) =>
      gap.type == EnhancementGap.typeKeywordsConfirm ||
      gap.type == EnhancementGap.typeCareerPivotConfirm;

  @override
  void initState() {
    super.initState();
    for (final gap in _gaps) {
      if (!_isChipGap(gap)) {
        final controller = TextEditingController();
        _lastControllerTexts[gap.id] = '';
        controller.addListener(() => _onInputChanged(gap.id));
        _controllers[gap.id] = controller;
      }
    }
    unawaited(_restoreDraft());
  }

  Future<void> _restoreDraft() async {
    final draft = await widget.draftStore.load(widget.payload.analysisId);
    if (!mounted) return;
    _restoringDraft = true;
    try {
      if (draft != null) {
        setState(() {
          for (final entry in draft.inputs.entries) {
            final controller = _controllers[entry.key];
            if (controller != null && controller.text.isEmpty) {
              controller.text = entry.value;
              _lastControllerTexts[entry.key] = entry.value;
            }
          }
          _selectedKeywords.addAll(draft.selectedKeywords);
          _selectedTransferableSkills.addAll(draft.transferableSkills);
        });
      }
    } finally {
      _restoringDraft = false;
      _draftLoaded = true;
    }
    if (_dirtyBeforeDraftLoaded && !_submitted) {
      _dirtyBeforeDraftLoaded = false;
      unawaited(_persistDraft());
    }
  }

  void _onInputChanged(String gapId) {
    final text = _controllers[gapId]?.text ?? '';
    if (_lastControllerTexts[gapId] == text) return;
    _lastControllerTexts[gapId] = text;
    if (_restoringDraft) return;
    if (!_draftLoaded) {
      _dirtyBeforeDraftLoaded = true;
      return;
    }
    unawaited(_persistDraft());
  }

  EnhancementGapsDraft _currentDraft() {
    final inputs = <String, String>{};
    for (final entry in _controllers.entries) {
      final text = entry.value.text;
      if (text.trim().isNotEmpty) {
        inputs[entry.key] = text;
      }
    }
    return EnhancementGapsDraft(
      inputs: inputs,
      selectedKeywords: _selectedKeywords.toList(),
      transferableSkills: _selectedTransferableSkills.toList(),
    );
  }

  Future<void> _persistDraft() {
    if (!_draftLoaded) return Future.value();
    return widget.draftStore.save(widget.payload.analysisId, _currentDraft());
  }

  @override
  void dispose() {
    if (!_submitted && _draftLoaded) {
      final draft = _currentDraft();
      unawaited(widget.draftStore.save(widget.payload.analysisId, draft));
    }
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _collectAnswers() {
    String? linkedin;
    String? experienceDates;
    final metricAnswers = <Map<String, dynamic>>[];

    for (final gap in _gaps) {
      final text = _controllers[gap.id]?.text.trim() ?? '';
      switch (gap.type) {
        case EnhancementGap.typeContactLinkedin:
          if (text.isNotEmpty) linkedin = text;
        case EnhancementGap.typeMissingDates:
          if (text.isNotEmpty) experienceDates = text;
        case EnhancementGap.typeMetricBullet:
          if (text.isNotEmpty) {
            metricAnswers.add({
              'id': gap.id,
              'original_bullet': gap.context,
              'metric': text,
            });
          }
      }
    }

    final confirmedKeywords = <String>[];
    final transferableSkills = <String>[];

    for (final gap in _gaps) {
      if (gap.type == EnhancementGap.typeKeywordsConfirm) {
        for (final option in gap.options) {
          if (_selectedKeywords.contains(option) &&
              !confirmedKeywords.contains(option)) {
            confirmedKeywords.add(option);
          }
        }
      } else if (gap.type == EnhancementGap.typeCareerPivotConfirm) {
        for (final option in gap.options) {
          if (_selectedTransferableSkills.contains(option) &&
              !transferableSkills.contains(option)) {
            transferableSkills.add(option);
          }
        }
      }
    }

    final isPivot = widget.payload.careerPivot?.isPivot == true;
    final pivotConfirmed = isPivot && transferableSkills.isNotEmpty;

    return <String, dynamic>{
      if (linkedin != null) 'linkedin': linkedin,
      if (experienceDates != null) 'experience_dates': experienceDates,
      if (metricAnswers.isNotEmpty) 'metric_answers': metricAnswers,
      if (confirmedKeywords.isNotEmpty) 'confirmed_keywords': confirmedKeywords,
      if (transferableSkills.isNotEmpty)
        'transferable_skills': transferableSkills,
      if (pivotConfirmed) 'career_pivot_confirmed': true,
    };
  }

  void _submit() {
    if (_closing || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _closing = true;
    _submitted = true;
    Navigator.of(context).pop(
      EnhancementGapsDecision.submit(_collectAnswers()),
    );
  }

  void _skip() {
    if (_closing || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _closing = true;
    _submitted = true;
    Navigator.of(context).pop(const EnhancementGapsDecision.skip());
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);
    final media = MediaQuery.of(context);
    final maxSheetHeight = media.size.height * 0.84;
    final keyboardOpen = media.viewInsets.bottom > 0;
    final pivot = widget.payload.careerPivot;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        keyboardOpen ? 0 : AppSpacing.md,
        AppSpacing.xs,
        keyboardOpen ? 0 : AppSpacing.md,
        AppSpacing.sm,
      ),
      child: _Header(payload: widget.payload),
    );

    return Directionality(
      textDirection: AppLocale.direction(context),
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          key: EnhancementGapsSheet.sheetKey,
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!keyboardOpen) header,
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (keyboardOpen) header,
                        if (pivot != null && pivot.isPivot) ...[
                          _CareerPivotBanner(
                            pivot: pivot,
                            english: english,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        for (var i = 0; i < _gaps.length; i++) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.sm),
                          _GapCard(
                            gap: _gaps[i],
                            english: english,
                            controller: _controllers[_gaps[i].id],
                            selectedKeywords: _selectedKeywords,
                            selectedTransferableSkills:
                                _selectedTransferableSkills,
                            onToggleKeyword: (keyword, selected) {
                              setState(() {
                                if (selected) {
                                  _selectedKeywords.add(keyword);
                                } else {
                                  _selectedKeywords.remove(keyword);
                                }
                              });
                              if (!_draftLoaded) {
                                _dirtyBeforeDraftLoaded = true;
                              } else {
                                unawaited(_persistDraft());
                              }
                            },
                            onToggleTransferableSkill: (skill, selected) {
                              setState(() {
                                if (selected) {
                                  _selectedTransferableSkills.add(skill);
                                } else {
                                  _selectedTransferableSkills.remove(skill);
                                }
                              });
                              if (!_draftLoaded) {
                                _dirtyBeforeDraftLoaded = true;
                              } else {
                                unawaited(_persistDraft());
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, thickness: 0.5, color: c.separator),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PressScale(
                        child: ElevatedButton.icon(
                          key: EnhancementGapsSheet.generateButtonKey,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.primaryContainer,
                            foregroundColor: c.onPrimary,
                            minimumSize: const Size.fromHeight(
                              AppTouchTarget.min,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: AppRadius.capsuleAll,
                            ),
                          ),
                          onPressed: _submit,
                          icon: Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                            color: c.onPrimary,
                          ),
                          label: Text(
                            l.atsGapsGenerateCta,
                            style: AppTypography.of(
                              context,
                              AppTypography.labelLg,
                              color: c.onPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TextButton(
                        key: EnhancementGapsSheet.skipButtonKey,
                        style: TextButton.styleFrom(
                          foregroundColor: c.primaryInk,
                          minimumSize: const Size.fromHeight(
                            AppTouchTarget.min,
                          ),
                        ),
                        onPressed: _skip,
                        child: Text(
                          l.atsGapsSkipCta,
                          textAlign: TextAlign.center,
                          style: AppTypography.of(
                            context,
                            AppTypography.labelLg,
                            color: c.primaryInk,
                          ),
                        ),
                      ),
                      if (widget.payload.skipCeilingScore != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          l.atsGapsSkipCeiling(
                            widget.payload.skipCeilingScore!,
                          ),
                          key: EnhancementGapsSheet.skipCeilingKey,
                          textAlign: TextAlign.center,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ],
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

class _CareerPivotBanner extends StatelessWidget {
  const _CareerPivotBanner({
    required this.pivot,
    required this.english,
  });

  final CareerPivotInfo pivot;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return Container(
      key: EnhancementGapsSheet.careerPivotBannerKey,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: c.infoLight,
        borderRadius: AppRadius.cardAll,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.swap_horiz_rounded,
              size: 20,
              color: c.onInfoContainer,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.atsGapsCareerPivotTitle,
                  style: AppTypography.of(
                    context,
                    AppTypography.titleSm,
                    color: c.onInfoContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  l.atsGapsCareerPivotSubtitle(
                    pivot.sourceLabelFor(english: english),
                    pivot.targetLabelFor(english: english),
                  ),
                  style: AppTypography.of(
                    context,
                    AppTypography.bodySm,
                    color: c.onInfoContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.payload});

  final EnhancementGapsPayload payload;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                l.atsGapsSheetTitle,
                style: AppTypography.of(
                  context,
                  AppTypography.titleLg,
                  color: c.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Semantics(
              label: l.atsGapsScoreProjectionLabel(
                payload.currentScore,
                payload.estimatedMaxScore,
              ),
              excludeSemantics: true,
              child: Container(
                key: EnhancementGapsSheet.scoreProjectionKey,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: c.successLight,
                  borderRadius: AppRadius.capsuleAll,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${payload.currentScore}',
                      style: AppTypography.of(
                        context,
                        AppTypography.labelLg,
                        color: c.onSuccessContainer,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: c.onSuccessContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${payload.estimatedMaxScore}',
                      style: AppTypography.of(
                        context,
                        AppTypography.labelLg,
                        color: c.onSuccessContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          l.atsGapsSheetSubtitle,
          style: AppTypography.of(
            context,
            AppTypography.bodySm,
            color: c.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _GapCard extends StatelessWidget {
  const _GapCard({
    required this.gap,
    required this.english,
    required this.controller,
    required this.selectedKeywords,
    required this.selectedTransferableSkills,
    required this.onToggleKeyword,
    required this.onToggleTransferableSkill,
  });

  final EnhancementGap gap;
  final bool english;
  final TextEditingController? controller;
  final Set<String> selectedKeywords;
  final Set<String> selectedTransferableSkills;
  final void Function(String keyword, bool selected) onToggleKeyword;
  final void Function(String skill, bool selected) onToggleTransferableSkill;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final title = gap.titleFor(english: english);
    final hint = gap.hintFor(english: english);
    final isKeywords = gap.type == EnhancementGap.typeKeywordsConfirm;
    final isPivotConfirm = gap.type == EnhancementGap.typeCareerPivotConfirm;

    return AppCard(
      key: EnhancementGapsSheet.gapCardKey(gap.id),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.of(
                    context,
                    AppTypography.titleSm,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (gap.estimatedPoints > 0) ...[
                const SizedBox(width: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.successLight,
                    borderRadius: AppRadius.capsuleAll,
                  ),
                  child: Text(
                    l.atsGapsPointsBadge(gap.estimatedPoints),
                    style: AppTypography.of(
                      context,
                      AppTypography.labelSm,
                      color: c.onSuccessContainer,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (isKeywords || isPivotConfirm) ...[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              hint.isNotEmpty
                  ? hint
                  : (isPivotConfirm
                      ? l.atsGapsTransferableHint
                      : l.atsGapsKeywordsHint),
              style: AppTypography.of(
                context,
                AppTypography.bodySm,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final option in gap.options)
                  FilterChip(
                    key: isPivotConfirm
                        ? EnhancementGapsSheet.transferableSkillChipKey(option)
                        : EnhancementGapsSheet.keywordChipKey(option),
                    selected: isPivotConfirm
                        ? selectedTransferableSkills.contains(option)
                        : selectedKeywords.contains(option),
                    onSelected: (value) => isPivotConfirm
                        ? onToggleTransferableSkill(option, value)
                        : onToggleKeyword(option, value),
                    backgroundColor: c.cardFill,
                    selectedColor: c.primaryLight,
                    checkmarkColor: c.primaryInk,
                    side: BorderSide(
                      color: (isPivotConfirm
                              ? selectedTransferableSkills.contains(option)
                              : selectedKeywords.contains(option))
                          ? c.primaryInk
                          : c.borderStrong,
                    ),
                    label: Text(
                      option,
                      style: AppTypography.of(
                        context,
                        AppTypography.labelMd,
                        color: (isPivotConfirm
                                ? selectedTransferableSkills.contains(option)
                                : selectedKeywords.contains(option))
                            ? c.primaryInk
                            : c.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ] else ...[
            if (gap.context != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: c.cardFill,
                  borderRadius: AppRadius.smAll,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (gap.type == EnhancementGap.typeMetricBullet) ...[
                      Text(
                        l.atsGapsMetricBulletContextLabel,
                        style: AppTypography.of(
                          context,
                          AppTypography.labelSm,
                          color: c.primaryInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      gap.context!,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: EnhancementGapsSheet.gapInputKey(gap.id),
              controller: controller,
              maxLength: switch (gap.type) {
                EnhancementGap.typeContactLinkedin => 255,
                EnhancementGap.typeMissingDates => 120,
                EnhancementGap.typeMetricBullet => 200,
                _ => null,
              },
              keyboardType: gap.type == EnhancementGap.typeContactLinkedin
                  ? TextInputType.url
                  : TextInputType.text,
              textDirection: gap.type == EnhancementGap.typeContactLinkedin
                  ? TextDirection.ltr
                  : null,
              style: AppTypography.of(
                context,
                AppTypography.bodyMd,
                color: c.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: AppTypography.of(
                  context,
                  AppTypography.bodySm,
                  color: c.textHint,
                ),
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: c.cardFill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                border: OutlineInputBorder(
                  borderRadius: AppRadius.smAll,
                  borderSide: BorderSide(color: c.borderStrong),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.smAll,
                  borderSide: BorderSide(color: c.borderStrong),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadius.smAll,
                  borderSide: BorderSide(color: c.primaryInk, width: 1.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
