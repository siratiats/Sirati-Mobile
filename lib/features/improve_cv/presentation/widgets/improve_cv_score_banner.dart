import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_format.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/core/utils/bidi_text_utils.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';

/// Baseline ATS score -> Projected ATS score delta banner for Step 2 (Review).
class ImproveCvScoreBanner extends StatelessWidget {
  const ImproveCvScoreBanner({
    super.key,
    required this.baselineScore,
    required this.projectedScore,
    required this.delta,
    this.filename,
  });

  final int baselineScore;
  final int projectedScore;
  final int delta;
  final String? filename;

  static const bannerKey = ValueKey('improve-cv-score-banner');
  static const deltaBadgeKey = ValueKey('improve-cv-score-delta-badge');

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final english = AppLocale.isEnglish(context);
    final surface = c.brandSurfaceDeep;
    final onSurface = c.onBrandSurface;
    final subtleInk = onSurface.withValues(alpha: .88);

    return DecoratedBox(
      key: bannerKey,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: onSurface.withValues(alpha: .14)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            final compact = constraints.maxWidth < 310 || textScale >= 1.6;

            final safeBaseline = baselineScore.clamp(0, 100);
            final safeProjected = projectedScore.clamp(0, 100);

            final ring = AnimatedScoreRing(
              score: safeProjected,
              size: 72,
              strokeWidth: 6,
              waitForRoute: false,
              arcColor: c.primaryMid,
              trackColor: onSurface.withValues(alpha: .20),
              semanticLabel: l.cvCardScore(safeProjected),
              centerBuilder: (context, animatedScore) => Padding(
                padding: const EdgeInsets.all(10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '${AppFormat.digits('$animatedScore', english: true)}%',
                      style: AppTypography.of(
                        context,
                        AppTypography.titleMd,
                        color: onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            );

            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (filename != null && filename!.trim().isNotEmpty) ...[
                  Text(
                    filename!,
                    textDirection: BidiTextUtils.detectBaseDirection(filename!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelMd,
                      color: subtleInk,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                ],
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xxs,
                  children: [
                    _ScoreChip(
                      label: l.improveCvScoreCurrent,
                      score: safeBaseline,
                      english: english,
                      textColor: subtleInk,
                    ),
                    ExcludeSemantics(
                      child: DirectionalIcon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: subtleInk,
                      ),
                    ),
                    _ScoreChip(
                      label: l.improveCvScoreProjected,
                      score: safeProjected,
                      english: english,
                      textColor: onSurface,
                      bold: true,
                    ),
                  ],
                ),
                if (delta > 0) ...[
                  const SizedBox(height: AppSpacing.sm),
                  DecoratedBox(
                    key: deltaBadgeKey,
                    decoration: BoxDecoration(
                      color: c.successLight,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              Icons.trending_up_rounded,
                              size: 15,
                              color: c.onSuccessContainer,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xxs),
                          Flexible(
                            child: Text(
                              l.improveCvScoreDelta(delta).replaceFirst(
                                    '+$delta',
                                    BidiTextUtils.isolateLtr('+$delta'),
                                  ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
                ],
              ],
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: ring),
                  const SizedBox(height: AppSpacing.md),
                  details,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ring,
                const SizedBox(width: AppSpacing.md),
                Expanded(child: details),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ScoreChip extends StatelessWidget {
  const _ScoreChip({
    required this.label,
    required this.score,
    required this.english,
    required this.textColor,
    this.bold = false,
  });

  final String label;
  final int score;
  final bool english;
  final Color textColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final digits = AppFormat.digits('$score', english: english);
    final pct = BidiTextUtils.isolateLtr('$digits%');
    return Text(
      '$label $pct',
      style: AppTypography.of(
        context,
        bold ? AppTypography.titleSm : AppTypography.bodyMd,
        color: textColor,
      ),
    );
  }
}
