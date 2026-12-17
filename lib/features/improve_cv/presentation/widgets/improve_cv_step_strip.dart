import 'package:flutter/material.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';

/// Concise 3-step visual value strip ("ارفع ← راجع التحسينات ← اختر قالبك").
/// Adapts gracefully to narrow screens and large text scales via [Wrap] so it
/// never overflows at 320px + 2.0x text scale.
class ImproveCvStepStrip extends StatelessWidget {
  const ImproveCvStepStrip({
    super.key,
    required this.activeStepIndex,
  });

  /// 0 = Upload, 1 = Review, 2 = Template/Preview.
  final int activeStepIndex;

  static const stripKey = ValueKey('improve-cv-step-strip');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final steps = [
      (icon: Icons.upload_file_rounded, label: l.improveCvStepUpload),
      (icon: Icons.auto_fix_high_rounded, label: l.improveCvStepReview),
      (icon: Icons.style_rounded, label: l.improveCvStepTemplate),
    ];

    return DecoratedBox(
      key: stripKey,
      decoration: BoxDecoration(
        color: PageSurface.fillOf(context),
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              _StepPill(
                icon: steps[i].icon,
                label: steps[i].label,
                active: i == activeStepIndex,
                completed: i < activeStepIndex,
              ),
              if (i < steps.length - 1)
                ExcludeSemantics(
                  child: DirectionalIcon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: c.textSecondary,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.completed,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final Color bg;
    final Color fg;
    if (active) {
      bg = c.primaryLight;
      fg = c.primaryInk;
    } else if (completed) {
      bg = c.successLight;
      fg = c.onSuccessContainer;
    } else {
      bg = c.surface;
      fg = c.textSecondary;
    }

    return Semantics(
      selected: active,
      checked: completed ? true : null,
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: active || completed
              ? null
              : Border.all(color: c.border, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xxs + 2,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  completed ? Icons.check_circle_rounded : icon,
                  size: 15,
                  color: fg,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.of(
                    context,
                    AppTypography.labelMd,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
