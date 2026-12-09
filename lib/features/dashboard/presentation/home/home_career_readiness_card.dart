import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/utils/app_format.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/presentation/cv_analysis_screen.dart';
import 'package:sirati/features/cv_builder/application/my_cvs_controller.dart';
import 'package:sirati/features/dashboard/domain/dashboard_summary.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/features/jobs/application/job_news_controllers.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_news.dart';
import 'package:sirati/shared/navigation/dashboard_tab.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_score_ring.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/directional_icon.dart';
import 'package:sirati/shared/widgets/lively_icon.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/rolling_number.dart';

/// Living "Career Readiness Today" Bento Hero card for the Home tab.
///
/// Surfaces real dashboard state — latest ATS score, saved CVs count, matched
/// Saudi jobs count, and a frosted [GlassSurface] highlight strip for the top
/// matched Saudi job (or quick CTA) — using Sirati's editorial token system
/// with zero colored glow shadows and full reduced-motion compliance.
class HomeCareerReadinessCard extends ConsumerWidget {
  const HomeCareerReadinessCard({
    super.key,
    required this.summary,
    required this.onNavigate,
  });

  static const cardKey = ValueKey('home-career-readiness-card');
  static const scoreTileKey = ValueKey('home-readiness-score-tile');
  static const cvsTileKey = ValueKey('home-readiness-cvs-tile');
  static const jobsTileKey = ValueKey('home-readiness-jobs-tile');
  static const glassStripKey = ValueKey('home-readiness-glass-strip');

  final DashboardSummary summary;
  final ValueChanged<DashboardTab> onNavigate;

  void _tapHaptic(BuildContext context) {
    if (!MotionSettings.reduce(context)) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  void _openAts(BuildContext context, int? cvId) {
    _tapHaptic(context);
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CvAnalysisScreen(initialCvId: cvId),
        ),
      ),
    );
  }

  void _openJob(BuildContext context, JobNews job) {
    _tapHaptic(context);
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => JobNewsDetailScreen(item: job),
        ),
      ),
    );
  }

  void _goTab(BuildContext context, DashboardTab tab) {
    _tapHaptic(context);
    onNavigate(tab);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = AppLocale.isEnglish(context);
    final l = AppLocalizations.of(context);
    final c = context.sirati;

    final cv = ref.watch(latestDashboardCvProvider(english)).value;
    final rows = ref.watch(myCvsProvider(english)).value?.items;
    final savedRow = cv != null
        ? rows?.where((item) => item.id == cv.id).firstOrNull
        : null;
    // Match HomeLatestCvSection: never fabricate a 0 score when unscanned.
    final latestScore = savedRow != null
        ? savedRow.scoreTotal
        : (cv != null && cv.hasScore ? cv.scoreTotal : null);

    final cvCount = summary.cvCount ?? rows?.length;

    final feed = ref.watch(homeLatestJobsProvider(english)).value;
    final jobs = feed?.items ?? const <JobNews>[];
    final matchedJobsCount = jobs.length;
    final topJob = feed?.featuredAt(DateTime.now()) ??
        (jobs.isNotEmpty ? jobs.first : null);

    final heading =
        english ? 'Career Readiness Today' : 'جاهزيتك المهنية اليوم';
    final jobsMetricLabel = english ? 'Saudi jobs' : 'وظائف سعودية';
    final topMatchEyebrow =
        english ? 'Top Saudi match' : 'أبرز وظيفة سعودية';
    final quickActionEyebrow = english ? 'Next step' : 'خطوتك التالية';

    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: AppRadius.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Row 1: Editorial kicker + readiness band pill.
          MotionReveal(
            order: 0,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final kicker = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LivelyIcon(
                      Icons.insights_rounded,
                      size: 18,
                      color: c.primaryInk,
                      life: IconLife.twinkle,
                      plays: 1,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        heading,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.of(
                          context,
                          AppTypography.labelLg,
                          color: c.primaryInk,
                        ),
                      ),
                    ),
                  ],
                );
                if (latestScore == null) return kicker;
                final stackHeader = constraints.maxWidth < 310 ||
                    MediaQuery.textScalerOf(context).scale(1) >= 1.5;
                if (stackHeader) {
                  return Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      kicker,
                      _BandPill(score: latestScore, l: l),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: kicker),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 0,
                      child: _BandPill(score: latestScore, l: l),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // Row 2: Bento grid (Score ring hero + CVs / Saudi Jobs stat tiles).
          MotionReveal(
            order: 1,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1);
                final compactStack =
                    constraints.maxWidth < 330 || textScale >= 1.5;

                final scoreTile = _ScoreHeroTile(
                  tileKey: scoreTileKey,
                  score: latestScore,
                  title: l.homeHeroAtsScore,
                  subtitle: latestScore != null
                      ? (cv?.targetJobTitle.trim().isNotEmpty == true
                          ? cv!.targetJobTitle.trim()
                          : _bandLabel(latestScore, l))
                      : l.homeHeroScoreUnavailable,
                  semanticLabel: latestScore != null
                      ? l.cvCardScore(latestScore)
                      : l.homeHeroScoreUnavailable,
                  onTap: () => _openAts(context, cv?.id),
                );

                final cvsTile = _MetricTile(
                  tileKey: cvsTileKey,
                  icon: Icons.description_outlined,
                  count: cvCount,
                  label: l.homeStatsCvs,
                  onTap: () => _goTab(context, DashboardTab.myCvs),
                );

                final jobsTile = _MetricTile(
                  tileKey: jobsTileKey,
                  icon: Icons.work_outline_rounded,
                  count: feed != null ? matchedJobsCount : null,
                  label: jobsMetricLabel,
                  onTap: () => _goTab(context, DashboardTab.jobNews),
                );

                if (compactStack) {
                  final stackMetrics =
                      constraints.maxWidth < 290 && textScale >= 1.5;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      scoreTile,
                      const SizedBox(height: 10),
                      if (stackMetrics) ...[
                        cvsTile,
                        const SizedBox(height: 10),
                        jobsTile,
                      ] else
                        Row(
                          children: [
                            Expanded(child: cvsTile),
                            const SizedBox(width: 10),
                            Expanded(child: jobsTile),
                          ],
                        ),
                    ],
                  );
                }

                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 6, child: scoreTile),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: cvsTile),
                            const SizedBox(height: 10),
                            Expanded(child: jobsTile),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          // Row 3: Frosted GlassSurface highlight strip for top Saudi match / CTA.
          MotionReveal(
            order: 2,
            child: _GlassHighlightStrip(
              stripKey: glassStripKey,
              eyebrow: topJob != null ? topMatchEyebrow : quickActionEyebrow,
              title: topJob != null ? topJob.title : l.homeHeroTargetJob,
              meta: _jobMeta(topJob, english: english, l: l),
              icon: topJob?.isVerified == true
                  ? Icons.verified_outlined
                  : Icons.auto_awesome_rounded,
              onTap: topJob != null
                  ? () => _openJob(context, topJob)
                  : () => _goTab(context, DashboardTab.jobNews),
            ),
          ),
        ],
      ),
    );
  }

  static String? _jobMeta(
    JobNews? job, {
    required bool english,
    required AppLocalizations l,
  }) {
    if (job == null) return null;
    final parts = <String>[];
    final company = job.company?.trim();
    if (company != null && company.isNotEmpty) parts.add(company);
    final city = (job.city ?? job.location)?.trim();
    if (city != null && city.isNotEmpty) {
      parts.add(city);
    } else if (job.isRemote) {
      parts.add(l.jobsRemoteChip);
    }
    if (parts.isEmpty) return null;
    return parts.join(english ? ' · ' : ' · ');
  }
}

String _bandLabel(int score, AppLocalizations l) {
  if (score >= 85) return l.homeHeroBandExcellent;
  if (score >= 70) return l.homeHeroBandVeryGood;
  if (score >= 50) return l.homeHeroBandFair;
  return l.homeHeroBandWeak;
}

Color _scoreArcColor(int score, SiratiColors c) {
  if (score >= 85) return c.success;
  if (score >= 70) return c.primaryInk;
  if (score >= 50) return c.warning;
  return c.error;
}

class _BandPill extends StatelessWidget {
  const _BandPill({required this.score, required this.l});

  final int score;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final (Color bg, Color fg) = score >= 85
        ? (c.successLight, c.onSuccessContainer)
        : score >= 70
            ? (c.primaryLight, c.primaryInk)
            : score >= 50
                ? (c.warningLight, c.onWarningContainer)
                : (c.errorLight, c.onErrorContainer);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        _bandLabel(score, l),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.of(context, AppTypography.labelMd, color: fg),
      ),
    );
  }
}

class _ScoreHeroTile extends StatelessWidget {
  const _ScoreHeroTile({
    required this.tileKey,
    required this.score,
    required this.title,
    required this.subtitle,
    required this.semanticLabel,
    required this.onTap,
  });

  final Key tileKey;
  final int? score;
  final String title;
  final String subtitle;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final radius = BorderRadius.circular(14);

    return PressScale(
      enabled: !MotionSettings.reduce(context),
      pressedScale: 1.03,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: radius,
          border: Border.all(color: c.border),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: tileKey,
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  AnimatedScoreRing(
                    score: score ?? 0,
                    size: 62,
                    strokeWidth: 6.5,
                    waitForRoute: false,
                    animate: score != null,
                    arcColor: score != null
                        ? _scoreArcColor(score!, c)
                        : c.borderStrong,
                    trackColor: c.border,
                    semanticLabel: semanticLabel,
                    centerBuilder: (context, animatedScore) {
                      if (score == null) {
                        return LivelyIcon(
                          Icons.document_scanner_outlined,
                          size: 20,
                          color: c.primaryInk,
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.all(10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              AppFormat.digits(
                                '$animatedScore',
                                english: true,
                              ),
                              style: AppTypography.of(
                                context,
                                AppTypography.titleLg,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.of(
                            context,
                            AppTypography.titleSm,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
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
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.tileKey,
    required this.icon,
    required this.count,
    required this.label,
    required this.onTap,
  });

  final Key tileKey;
  final IconData icon;
  final int? count;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final radius = BorderRadius.circular(14);
    final valueStyle = AppTypography.of(
      context,
      AppTypography.titleMd,
      color: c.textPrimary,
    );

    return PressScale(
      enabled: !MotionSettings.reduce(context),
      pressedScale: 1.03,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: radius,
          border: Border.all(color: c.border),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: tileKey,
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LivelyIcon(icon, size: 16, color: c.primaryInk),
                      const SizedBox(width: 6),
                      Flexible(
                        child: count != null
                            ? RollingNumber(
                                value: count!,
                                cap: 99,
                                style: valueStyle,
                                textAlign: TextAlign.start,
                              )
                            : Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text('—', style: valueStyle),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelMd,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassHighlightStrip extends StatelessWidget {
  const _GlassHighlightStrip({
    required this.stripKey,
    required this.eyebrow,
    required this.title,
    required this.meta,
    required this.icon,
    required this.onTap,
  });

  final Key stripKey;
  final String eyebrow;
  final String title;
  final String? meta;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final radius = BorderRadius.circular(14);

    return PressScale(
      child: GlassSurface(
        borderRadius: radius,
        elevated: false,
        showBorder: true,
        child: InkWell(
          key: stripKey,
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                LivelyIcon(
                  icon,
                  size: 18,
                  color: c.primaryInk,
                  life: IconLife.nudge,
                  plays: 1,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Use primaryInk & textPrimary inside GlassSurface so AA
                      // >= 4.5:1 holds over any scrolled backdrop (black/white).
                      Text(
                        eyebrow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.of(
                          context,
                          AppTypography.labelMd,
                          color: c.primaryInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.of(
                          context,
                          AppTypography.titleSm,
                          color: c.textPrimary,
                        ),
                      ),
                      if (meta != null) ...[
                        const SizedBox(height: 1),
                        Text(
                          meta!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                DirectionalIcon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: c.primaryInk,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
