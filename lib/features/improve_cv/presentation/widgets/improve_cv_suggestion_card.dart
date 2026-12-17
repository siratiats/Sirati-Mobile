import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:sirati/core/utils/bidi_text_utils.dart';
import 'package:sirati/features/improve_cv/domain/improve_cv_session.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/icons/icon_3d.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Checkable before/after suggestion card matching Job Match's review UX.
class ImproveCvSuggestionCard extends StatelessWidget {
  const ImproveCvSuggestionCard({
    super.key,
    required this.suggestion,
    required this.selected,
    required this.factConfirmed,
    required this.enabled,
    required this.onToggle,
    required this.onConfirmFact,
  });

  final ImproveCvSuggestion suggestion;
  final bool selected;
  final bool factConfirmed;
  final bool enabled;
  final VoidCallback onToggle;
  final ValueChanged<bool> onConfirmFact;

  static Key checkboxKey(String key) => ValueKey('improve-cv-suggestion-$key');
  static Key factConfirmKey(String key) =>
      ValueKey('improve-cv-confirm-fact-$key');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final reduce = MotionSettings.reduce(context);
    final canToggle = enabled &&
        (selected || suggestion.canSelect(factConfirmed: factConfirmed));
    final hasBefore =
        suggestion.before != null && suggestion.before!.trim().isNotEmpty;
    final hasAfter = !suggestion.locked &&
        suggestion.after != null &&
        suggestion.after!.trim().isNotEmpty;
    final factPromptText =
        (suggestion.factPrompt != null && suggestion.factPrompt!.trim().isNotEmpty)
            ? suggestion.factPrompt!.trim()
            : l.improveCvFactConfirmLabel;
    final sectionTitle = _sectionLabel(l, suggestion.section);
    final checkboxLabel = suggestion.title.trim().isNotEmpty
        ? '$sectionTitle: ${suggestion.title.trim()}'
        : sectionTitle;

    return AnimatedContainer(
      duration: reduce ? Duration.zero : MotionDurations.fast,
      curve: MotionCurves.state,
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
        border: Border.all(
          color: selected ? c.primaryInk : c.primaryInk.withValues(alpha: 0),
          width: 2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: checkboxLabel,
                  child: Checkbox(
                    key: checkboxKey(suggestion.key),
                    value: selected,
                    fillColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        return states.contains(WidgetState.selected)
                            ? c.textSecondary.withValues(alpha: 0.38)
                            : c.primaryInk.withValues(alpha: 0);
                      }
                      return states.contains(WidgetState.selected)
                          ? c.primaryInk
                          : c.primaryInk.withValues(alpha: 0);
                    }),
                    checkColor: c.surface,
                    side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
                          color: states.contains(WidgetState.disabled)
                              ? c.textSecondary.withValues(alpha: 0.38)
                              : c.textSecondary,
                          width: 2,
                        )),
                    onChanged: canToggle ? (_) => onToggle() : null,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sectionTitle,
                          style: AppTypography.of(
                            context,
                            AppTypography.labelMd,
                            color: c.textSecondary,
                          ),
                        ),
                        if (suggestion.title.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          _BidiText(
                            suggestion.title,
                            style: AppTypography.of(
                              context,
                              AppTypography.titleSm,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (suggestion.estimatedGain > 0) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.successLight,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xs + 2,
                          vertical: AppSpacing.xxs,
                        ),
                        child: Text(
                          BidiTextUtils.isolateLtr(
                            '+${suggestion.estimatedGain}',
                          ).isNotEmpty
                              ? l
                                  .improveCvGainBadge(suggestion.estimatedGain)
                                  .replaceFirst(
                                    '+${suggestion.estimatedGain}',
                                    BidiTextUtils.isolateLtr(
                                      '+${suggestion.estimatedGain}',
                                    ),
                                  )
                              : l.improveCvGainBadge(suggestion.estimatedGain),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.of(
                            context,
                            AppTypography.labelSm,
                            color: c.onSuccessContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (hasBefore || hasAfter) ...[
              const SizedBox(height: AppSpacing.sm),
              if (hasBefore) ...[
                _DiffBox(
                  label: l.improveCvBeforeLabel,
                  text: suggestion.before!.trim(),
                  background: c.errorLight,
                  foreground: c.onErrorContainer,
                ),
                if (hasAfter) const SizedBox(height: AppSpacing.xs),
              ],
              if (hasAfter)
                _DiffBox(
                  label: l.improveCvAfterLabel,
                  text: suggestion.after!.trim(),
                  background: c.successLight,
                  foreground: c.onSuccessContainer,
                ),
            ],
            if (suggestion.reason.trim().isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l.improveCvWhyLabel,
                style: AppTypography.of(
                  context,
                  AppTypography.labelMd,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              _BidiText(
                suggestion.reason,
                style: AppTypography.of(
                  context,
                  AppTypography.bodySm,
                  color: c.textPrimary,
                ),
              ),
            ],
            if (suggestion.requiresFactConfirmation) ...[
              const SizedBox(height: AppSpacing.sm),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: c.warningLight,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    key: factConfirmKey(suggestion.key),
                    contentPadding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.xxs,
                      end: AppSpacing.sm,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.mdAll,
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: c.onWarningContainer,
                    checkColor: c.warningLight,
                    fillColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.disabled)) {
                        return states.contains(WidgetState.selected)
                            ? c.onWarningContainer.withValues(alpha: 0.38)
                            : c.onWarningContainer.withValues(alpha: 0);
                      }
                      return states.contains(WidgetState.selected)
                          ? c.onWarningContainer
                          : c.onWarningContainer.withValues(alpha: 0);
                    }),
                    side: WidgetStateBorderSide.resolveWith(
                      (states) => BorderSide(
                        color: states.contains(WidgetState.disabled)
                            ? c.onWarningContainer.withValues(alpha: 0.38)
                            : c.onWarningContainer,
                        width: 2,
                      ),
                    ),
                    value: factConfirmed,
                    onChanged: enabled && !suggestion.locked
                        ? (value) => onConfirmFact(value ?? false)
                        : null,
                    title: _BidiText(
                      factPromptText,
                      style: AppTypography.of(
                        context,
                        AppTypography.titleSm,
                        color: c.onWarningContainer,
                      ),
                    ),
                    subtitle: Text(
                      l.improveCvFactConfirmHint,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.onWarningContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _sectionLabel(AppLocalizations l, String section) =>
      switch (section.trim().toLowerCase()) {
        'summary' => l.improveCvSectionSummary,
        'experience' => l.improveCvSectionExperience,
        'skills' => l.improveCvSectionSkills,
        'contact' => l.improveCvSectionContact,
        'structure' => l.improveCvSectionStructure,
        _ => l.improveCvSectionExperience,
      };
}

/// Blurred/locked teaser card for free users when remaining Premium suggestions
/// are gated. Tapping opens [AppRoutes.premium].
class ImproveCvLockedTeaserCard extends StatelessWidget {
  const ImproveCvLockedTeaserCard({
    super.key,
    required this.lockedCount,
    required this.lockedTitles,
    required this.onUnlockTap,
  });

  final int lockedCount;
  final List<String> lockedTitles;
  final VoidCallback onUnlockTap;

  static const cardKey = ValueKey('improve-cv-locked-teaser');
  static const unlockButtonKey = ValueKey('improve-cv-unlock-premium');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final previewCount = lockedCount.clamp(1, 2);

    return DecoratedBox(
      key: cardKey,
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: c.borderStrong),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Soft blurred skeleton bars representing locked suggestions.
            ExcludeSemantics(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 3.5, sigmaY: 3.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < previewCount; i++) ...[
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: AppRadius.smAll,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 10,
                                width: i == 0 ? 140 : 110,
                                decoration: BoxDecoration(
                                  color: c.borderStrong,
                                  borderRadius: AppRadius.smAll,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Container(
                                height: 10,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: c.border,
                                  borderRadius: AppRadius.smAll,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (i < previewCount - 1)
                        const SizedBox(height: AppSpacing.xs),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon3d(
                  SiratiIcon3d.proRosette,
                  size: 44,
                  ambientGlow: c.amberAccent,
                  fallback: Icons.workspace_premium_rounded,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.improveCvLockedTitle(lockedCount),
                        style: AppTypography.of(
                          context,
                          AppTypography.titleSm,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        l.improveCvLockedSubtitle,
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
            ),
            const SizedBox(height: AppSpacing.md),
            PressScale(
              child: FilledButton.icon(
                key: unlockButtonKey,
                onPressed: onUnlockTap,
                icon: const Icon(Icons.lock_open_rounded),
                label: Text(l.improveCvLockedCta),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiffBox extends StatelessWidget {
  const _DiffBox({
    required this.label,
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String label;
  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.smAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: AppTypography.of(
                context,
                AppTypography.labelMd,
                color: foreground,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            _BidiText(
              text,
              style: AppTypography.of(
                context,
                AppTypography.bodyMd,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BidiText extends StatelessWidget {
  const _BidiText(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: style,
      textDirection: BidiTextUtils.detectBaseDirection(
        text,
        fallback: Directionality.of(context),
      ),
    );
  }
}
