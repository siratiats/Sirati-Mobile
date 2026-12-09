import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/core/utils/app_format.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/job_match/domain/job_match.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Preview mode for comparing the original match against the tailored CV.
enum JobMatchPreviewMode { before, after }

/// Deterministic, monotonic score and keyword projection for a [JobMatch].
///
/// Reflects the user's active [selected] suggestions when any are chosen, or
/// the full potential of all unapplied suggestions otherwise.
class JobMatchScoreProjection {
  const JobMatchScoreProjection({
    required this.baseScore,
    required this.projectedScore,
    required this.addedKeywords,
    required this.remainingMissingKeywords,
    required this.hasPreview,
    required this.usingSelectedOnly,
  });

  final int baseScore;
  final int projectedScore;
  final List<String> addedKeywords;
  final List<String> remainingMissingKeywords;
  final bool hasPreview;
  final bool usingSelectedOnly;

  int get delta => (projectedScore - baseScore).clamp(0, 100);

  factory JobMatchScoreProjection.compute(
    JobMatch match, {
    List<JobMatchSuggestion> selected = const [],
  }) {
    final baseScore = match.scoreTotal.clamp(0, 100);
    final available = [
      for (final s in match.suggestions)
        if (s.after.trim().isNotEmpty &&
            !match.appliedSuggestionKeys.contains(s.key))
          s,
    ];
    if (available.isEmpty) {
      return JobMatchScoreProjection(
        baseScore: baseScore,
        projectedScore: baseScore,
        addedKeywords: const [],
        remainingMissingKeywords: match.keywordsMissing,
        hasPreview: false,
        usingSelectedOnly: false,
      );
    }

    final usingSelected = selected.isNotEmpty;
    final active = usingSelected ? selected : available;

    final foundLower = {
      for (final term in match.keywordsFound) term.trim().toLowerCase(),
    };
    final activeTermLower = <String>{};
    final activeAfterBodies = <String>[];
    for (final s in active) {
      for (final term in s.jdTerms) {
        final normalized = term.trim().toLowerCase();
        if (normalized.isNotEmpty) activeTermLower.add(normalized);
      }
      activeAfterBodies.add(s.after.toLowerCase());
    }

    bool covers(String term) {
      final lower = term.trim().toLowerCase();
      if (lower.isEmpty) return false;
      if (activeTermLower.contains(lower)) return true;
      for (final body in activeAfterBodies) {
        if (body.contains(lower)) return true;
      }
      return false;
    }

    final added = <String>[];
    final addedSeen = <String>{};
    final remaining = <String>[];

    for (final missing in match.keywordsMissing) {
      final lower = missing.trim().toLowerCase();
      if (covers(missing)) {
        if (addedSeen.add(lower)) added.add(missing);
      } else {
        remaining.add(missing);
      }
    }
    for (final s in active) {
      for (final term in s.jdTerms) {
        final lower = term.trim().toLowerCase();
        if (lower.isNotEmpty &&
            !foundLower.contains(lower) &&
            addedSeen.add(lower)) {
          added.add(term);
        }
      }
    }

    final headroom = (100 - baseScore).clamp(0, 100);
    int boost = 0;
    if (headroom > 0) {
      final totalMissing = match.keywordsMissing.length;
      final coveredMissing = totalMissing - remaining.length;
      if (totalMissing > 0 && coveredMissing > 0) {
        final keywordPart =
            (headroom * 0.65 * (coveredMissing / totalMissing)).round();
        final editPart = (active.length * 3).clamp(0, 12);
        final maxBoost = (headroom * 0.85).ceil().clamp(1, headroom);
        boost = (keywordPart + editPart).clamp(1, maxBoost);
      } else {
        final maxBoost = (headroom * 0.6).ceil().clamp(1, headroom);
        boost = (active.length * 4).clamp(1, maxBoost);
      }
    }

    return JobMatchScoreProjection(
      baseScore: baseScore,
      projectedScore: (baseScore + boost).clamp(baseScore, 100),
      addedKeywords: added,
      remainingMissingKeywords: remaining,
      hasPreview: true,
      usingSelectedOnly: usingSelected,
    );
  }
}

/// Score Jump Hero card with animated ring, celebratory delta badge, and
/// interactive Before / After preview toggle.
class JobMatchScoreHero extends StatefulWidget {
  const JobMatchScoreHero({
    super.key,
    required this.match,
    required this.projection,
    required this.mode,
    required this.onModeChanged,
  });

  final JobMatch match;
  final JobMatchScoreProjection projection;
  final JobMatchPreviewMode mode;
  final ValueChanged<JobMatchPreviewMode> onModeChanged;

  static const deltaBadgeKey = ValueKey('jm-score-delta-badge');
  static const previewToggleKey = ValueKey('jm-preview-toggle');
  static const previewBeforeKey = ValueKey('jm-preview-before');
  static const previewAfterKey = ValueKey('jm-preview-after');

  @override
  State<JobMatchScoreHero> createState() => _JobMatchScoreHeroState();
}

class _JobMatchScoreHeroState extends State<JobMatchScoreHero>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final match = widget.match;
    final projection = widget.projection;
    final mode = projection.hasPreview
        ? widget.mode
        : JobMatchPreviewMode.before;
    final isAfter = mode == JobMatchPreviewMode.after;
    final displayScore = isAfter ? projection.projectedScore : match.scoreTotal;

    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);
    final secondary = AppTypography.of(
      context,
      AppTypography.bodySm,
      color: c.textSecondary,
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.jobMatchScoreLabel,
          style: AppTypography.of(context, AppTypography.titleMd),
        ),
        if (match.targetJobTitle.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxs),
          JobMatchContentText(
            match.targetJobTitle,
            style: AppTypography.of(context, AppTypography.bodyMd),
          ),
        ],
        if (match.grade.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(l.jobMatchGrade(match.grade), style: secondary),
        ],
        if (match.coverage != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(l.jobMatchCoverage(match.coverage!), style: secondary),
        ],
        if (projection.delta > 0) ...[
          const SizedBox(height: AppSpacing.xs),
          _ScoreDeltaBadge(
            key: JobMatchScoreHero.deltaBadgeKey,
            baseScore: projection.baseScore,
            projectedScore: projection.projectedScore,
            delta: projection.delta,
            isAfter: isAfter,
          ),
        ],
      ],
    );

    return JobMatchSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final textScale = (MediaQuery.textScalerOf(context)
                          .scale(AppTypography.displayMd.size) /
                      AppTypography.displayMd.size)
                  .clamp(1.0, double.infinity);
              final ringDimension = 112.0 * textScale;
              final compact = constraints.maxWidth < ringDimension + 132;
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: JobMatchScoreRing(score: displayScore)),
                    const SizedBox(height: AppSpacing.md),
                    details,
                  ],
                );
              }
              return Row(
                children: [
                  JobMatchScoreRing(score: displayScore),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: details),
                ],
              );
            },
          ),
          if (projection.hasPreview) ...[
            const SizedBox(height: AppSpacing.md),
            _BeforeAfterToggle(
              key: JobMatchScoreHero.previewToggleKey,
              mode: mode,
              beforeLabel: l.jobMatchBefore,
              afterLabel: l.jobMatchAfter,
              onChanged: (next) {
                if (next == mode) return;
                if (!MotionSettings.reduce(context)) {
                  HapticFeedback.lightImpact();
                }
                widget.onModeChanged(next);
              },
            ),
            if (isAfter) ...[
              const SizedBox(height: AppSpacing.xs),
              MotionMorph(
                morphKey: '${projection.projectedScore}-${projection.delta}',
                pop: false,
                child: Text(
                  english
                      ? 'Projected score with tailored edits (${AppFormat.digits('${projection.baseScore} → ${projection.projectedScore}', english: true)})'
                      : 'النتيجة المتوقعة بعد التخصيص (${AppFormat.digits('${projection.baseScore} → ${projection.projectedScore}', english: true)})',
                  style: secondary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ScoreDeltaBadge extends StatelessWidget {
  const _ScoreDeltaBadge({
    super.key,
    required this.baseScore,
    required this.projectedScore,
    required this.delta,
    required this.isAfter,
  });

  final int baseScore;
  final int projectedScore;
  final int delta;
  final bool isAfter;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    final label = isAfter
        ? AppFormat.digits('$baseScore → $projectedScore (+$delta)',
            english: true)
        : AppFormat.digits('+$delta', english: true);

    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: c.successLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs + 1,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.trending_up_rounded,
                size: 16,
                color: c.onSuccessContainer,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.of(
                    context,
                    AppTypography.labelMd,
                    color: c.onSuccessContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (reduce) return badge;

    return TweenAnimationBuilder<double>(
      key: ValueKey('delta-$isAfter-$delta'),
      tween: Tween<double>(begin: 0.85, end: 1.0),
      duration: MotionDurations.step,
      curve: MotionCurves.pop,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        alignment: AlignmentDirectional.centerStart,
        child: child,
      ),
      child: badge,
    );
  }
}

class _BeforeAfterToggle extends StatelessWidget {
  const _BeforeAfterToggle({
    super.key,
    required this.mode,
    required this.beforeLabel,
    required this.afterLabel,
    required this.onChanged,
  });

  final JobMatchPreviewMode mode;
  final String beforeLabel;
  final String afterLabel;
  final ValueChanged<JobMatchPreviewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.pageBackground,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxs),
        child: Row(
          children: [
            Expanded(
              child: _ToggleSegment(
                key: JobMatchScoreHero.previewBeforeKey,
                label: beforeLabel,
                selected: mode == JobMatchPreviewMode.before,
                onTap: () => onChanged(JobMatchPreviewMode.before),
              ),
            ),
            const SizedBox(width: AppSpacing.xxs),
            Expanded(
              child: _ToggleSegment(
                key: JobMatchScoreHero.previewAfterKey,
                label: afterLabel,
                selected: mode == JobMatchPreviewMode.after,
                onTap: () => onChanged(JobMatchPreviewMode.after),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleSegment extends StatelessWidget {
  const _ToggleSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final reduce = MotionSettings.reduce(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          splashFactory: reduce ? NoSplash.splashFactory : null,
          onTap: onTap,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : MotionDurations.fast,
            curve: MotionCurves.expoOut,
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: selected ? c.brandSurface : c.pageBackground,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Center(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppTypography.of(
                  context,
                  AppTypography.labelMd,
                  color: selected ? c.onBrandSurface : c.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
