import 'package:flutter/material.dart';
import 'package:sirati/features/job_match/domain/job_match.dart';
import 'package:sirati/features/job_match/presentation/job_match_messages.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// One proposed edit with its before/after, reason and selection state.
class JobMatchSuggestionCard extends StatelessWidget {
  const JobMatchSuggestionCard({
    super.key,
    required this.suggestion,
    required this.selected,
    required this.applied,
    required this.enabled,
    required this.onToggle,
    required this.factConfirmed,
    required this.onConfirmFact,
  });

  final JobMatchSuggestion suggestion;
  final bool selected;
  final bool applied;

  /// False while an apply is in flight.
  final bool enabled;
  final VoidCallback onToggle;
  final bool factConfirmed;
  final ValueChanged<bool> onConfirmFact;

  static Key checkboxKey(String suggestionKey) =>
      ValueKey('jm-suggestion-$suggestionKey');

  static Key confirmationKey(String suggestionKey) =>
      ValueKey('jm-confirm-fact-$suggestionKey');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final canToggle = suggestion.canApply(factConfirmed: factConfirmed) &&
        !applied &&
        enabled;
    final before = suggestion.before;

    return JobMatchSection(
      highlighted: selected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (suggestion.appliable)
                Checkbox(
                  key: checkboxKey(suggestion.key),
                  value: selected || applied,
                  fillColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.selected)
                          ? c.primaryInk
                          : c.primaryInk.withValues(alpha: 0)),
                  checkColor: c.surface,
                  side: BorderSide(color: c.textSecondary, width: 2),
                  onChanged: canToggle ? (_) => onToggle() : null,
                ),
              Expanded(
                child: Text(
                  l.jobMatchSection(suggestion.section),
                  style: AppTypography.of(context, AppTypography.titleSm),
                ),
              ),
              MotionMorph(
                morphKey: applied,
                child: applied
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: c.successLight,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 2,
                          ),
                          child: Text(
                            l.jobMatchAppliedBadge,
                            style: AppTypography.of(
                              context,
                              AppTypography.labelSm,
                              color: c.onSuccessContainer,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('jm-not-applied')),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (before != null) ...[
            _DiffBox(
              label: l.jobMatchBefore,
              text: before,
              background: c.errorLight,
              foreground: c.onErrorContainer,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          _DiffBox(
            label: before == null ? l.jobMatchAddition : l.jobMatchAfter,
            text: suggestion.after,
            background: c.successLight,
            foreground: c.onSuccessContainer,
          ),
          if (suggestion.rationale.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              l.jobMatchWhy,
              style: AppTypography.of(
                context,
                AppTypography.labelMd,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            JobMatchContentText(suggestion.rationale),
          ],
          if (suggestion.jdTerms.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              l.jobMatchTargets,
              style: AppTypography.of(
                context,
                AppTypography.labelMd,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            JobMatchKeywordWrap(
              terms: suggestion.jdTerms,
              kind: JobMatchKeywordKind.neutral,
            ),
          ],
          if (suggestion.appliable && suggestion.needsUserFact) ...[
            const SizedBox(height: AppSpacing.sm),
            // Warning tint: the user vouches for a fact the CV did not state.
            DecoratedBox(
              decoration: BoxDecoration(
                color: c.warningLight,
                borderRadius: AppRadius.mdAll,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  key: confirmationKey(suggestion.key),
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
                  fillColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.selected)
                          ? c.onWarningContainer
                          : c.onWarningContainer.withValues(alpha: 0)),
                  side: WidgetStateBorderSide.resolveWith(
                    (states) => BorderSide(
                      color: c.onWarningContainer,
                      width: 2,
                    ),
                  ),
                  value: factConfirmed || applied,
                  onChanged:
                      enabled && !applied && suggestion.after.trim().isNotEmpty
                          ? (value) => onConfirmFact(value ?? false)
                          : null,
                  title: Text(
                    l.jm4ConfirmFact,
                    style: AppTypography.of(
                      context,
                      AppTypography.titleSm,
                      color: c.onWarningContainer,
                    ),
                  ),
                  subtitle: Text(
                    l.jm4HonestyHint,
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
            JobMatchContentText(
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
