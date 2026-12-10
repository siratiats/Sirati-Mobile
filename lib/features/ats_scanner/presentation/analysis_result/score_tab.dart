import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/ats_scanner/domain/score_band.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/keyword_group.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/keyword_source_badge.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/recommendations_tab.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/score_band_style.dart';
import 'package:sirati/features/ats_scanner/presentation/analysis_result/score_ring.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/cv_analysis.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/animated_ats_score_bar.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/motion/signature_paper_motion.dart';

/// First tab: score hero, per-criterion breakdown, and keyword coverage.
class ScoreTab extends StatelessWidget {
  const ScoreTab({
    super.key,
    required this.analysis,
    required this.english,
    this.trailing,
    this.revealScore = false,
    this.previousScore,
  });

  final CvAnalysis analysis;
  final bool english;
  final Widget? trailing;

  /// Reveal the score as a moment: only right after a scan.
  final bool revealScore;

  /// The last scan's score for the same CV and job, if any.
  final int? previousScore;

  /// The score card at the top.
  static const heroKey = ValueKey('analysis-score-hero');

  /// The score band's icon in the grade badge.
  static const bandIconKey = ValueKey('analysis-score-band-icon');

  /// A criterion band's icon in its percentage chip.
  static const criterionIconKey = ValueKey('analysis-criterion-band-icon');

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('analysis-score-tab-list'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: [
        MotionReveal(
          order: 0,
          child: _ScoreHero(
            analysis: analysis,
            english: english,
            reveal: revealScore,
            previousScore: previousScore,
          ),
        ),
        const SizedBox(height: 24),
        if (analysis.hasKeywordSummary)
          Text(
            AppLocalizations.of(context).atsResultKeywordSummary(
              analysis.keywordsFound.length,
              analysis.keywordsMissing.length + analysis.hidden.keywordsMissing,
            ),
            key: const ValueKey('ats-result-keyword-summary'),
            style: TextStyle(color: context.sirati.textSecondary),
          ),
        const SizedBox(height: 24),
        MotionReveal(
          order: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(AppLocalizations.of(context).atsCriteriaDetails),
              const SizedBox(height: 12),
              _CriteriaCard(criteria: analysis.criteria),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (analysis.hasKeywordSummary)
          MotionReveal(
            order: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(AppLocalizations.of(context).atsKeywordsTitle),
                const SizedBox(height: 12),
                _KeywordsCard(
                  found: analysis.keywordsFound,
                  missing: analysis.keywordsMissing,
                  missingTotal: analysis.keywordsMissing.length +
                      analysis.hidden.keywordsMissing,
                  english: english,
                ),
              ],
            ),
          ),
        if (analysis.hidden.keywordsMissing > 0) ...[
          const SizedBox(height: 12),
          MotionReveal(
            order: 3,
            child: HiddenItemsNote(count: analysis.hidden.keywordsMissing),
          ),
        ],
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _ScoreHero extends StatelessWidget {
  const _ScoreHero({
    required this.analysis,
    required this.english,
    required this.reveal,
    this.previousScore,
  });

  final CvAnalysis analysis;
  final bool english;
  final bool reveal;
  final int? previousScore;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final band = ScoreBand.of(analysis.scoreTotal);
    final scoreColor = band.onContainer(c);
    final jobMatch = analysis.jobMatch.clamp(0, 100);
    final category = analysis.displayCategoryLabel(
      AppLocalizations.of(context),
      english: english,
    );

    return AppCard(
      key: ScoreTab.heroKey,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          if (analysis.hasScore) ...[
            AnimatedScoreRing(
              score: analysis.scoreTotal,
              scoreColor: scoreColor,
              reveal: reveal,
              previousScore: previousScore,
            ),
            const SizedBox(height: 14),
            _ScoreHeroRevealBeat(
              reveal: reveal,
              child: Column(
                children: [
                  MotionMorph(
                    morphKey: '${band.name}-${analysis.scoreTotal}',
                    pop: reveal,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      decoration: BoxDecoration(
                        color: band.container(c),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            band.icon,
                            key: ScoreTab.bandIconKey,
                            size: 18,
                            color: band.onContainer(c),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              AppLocalizations.of(context).atsGradeLabel(
                                  AtsGrade.of(analysis.scoreTotal).label),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: band.onContainer(c),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    band.description(AppLocalizations.of(context)),
                    style: TextStyle(
                      fontSize: 12,
                      color: c.textSecondary,
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (AnimatedScoreRing.deltaOf(
                          analysis.scoreTotal, previousScore)
                      case final delta?) ...[
                    const SizedBox(height: 4),
                    Text(
                      delta > 0
                          ? AppLocalizations.of(context)
                              .atsScoreUpSinceLast(delta)
                          : AppLocalizations.of(context)
                              .atsScoreDownSinceLast(delta.abs()),
                      key: const ValueKey('analysis-score-since-last'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (analysis.scoreTotal >= 80) ...[
                    const SizedBox(height: 12),
                    ExecutiveSealStamp(
                      label: AppLocale.isEnglish(context)
                          ? 'ATS Ready'
                          : 'جاهزة لـ ATS',
                    ),
                  ],
                ],
              ),
            ),
          ] else
            Text(
              AppLocalizations.of(context).homeHeroScoreUnavailable,
              style: TextStyle(color: c.textSecondary),
            ),
          const SizedBox(height: 16),
          Divider(height: 1, thickness: 0.5, color: c.separator),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                Icons.work_outline_rounded,
                size: 16,
                color: c.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  analysis.targetJobTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (analysis.hasJobMatch) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.primaryLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$jobMatch%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: c.primaryInk,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (analysis.hasJobMatch) ...[
            const SizedBox(height: 8),
            AnimatedAtsScoreBar(
              value: jobMatch / 100,
              color: c.primaryInk,
              height: 7,
              borderRadius: 6,
              // Primary score: haptic the moment the elastic fill settles.
              celebrateOnComplete: true,
              semanticLabel: AppLocalizations.of(context).atsJobMatchSemantic,
            ),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                AppLocalizations.of(context).atsJobMatchPercentage,
                style: TextStyle(fontSize: 11, color: c.textHint),
              ),
            ),
          ],
          if (category != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, size: 14, color: c.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).atsBenchmark(category),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          KeywordSourceBadge(
            keywordSource: analysis.keywordSource,
            english: english,
          ),
        ],
      ),
    );
  }
}

/// Reveals the grade pill and delta explanation right as [AnimatedScoreRing]
/// reaches its [AnimatedScoreRing.climbShare] landing beat.
class _ScoreHeroRevealBeat extends StatefulWidget {
  const _ScoreHeroRevealBeat({required this.reveal, required this.child});

  final bool reveal;
  final Widget child;

  @override
  State<_ScoreHeroRevealBeat> createState() => _ScoreHeroRevealBeatState();
}

class _ScoreHeroRevealBeatState extends State<_ScoreHeroRevealBeat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AnimatedScoreRing.duration,
  );
  late final Animation<double> _beat = CurvedAnimation(
    parent: _controller,
    curve: const Interval(
      AnimatedScoreRing.climbShare * 0.9,
      1.0,
      curve: MotionCurves.enter,
    ),
  );
  bool _triggered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.reveal || MotionSettings.reduce(context)) {
      _triggered = true;
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.reveal || MotionSettings.reduce(context)) {
      return widget.child;
    }
    return RouteSettled(
      builder: (context, settled) {
        if (settled && !_triggered) {
          _triggered = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_controller.forward());
          });
        }
        return AnimatedBuilder(
          animation: _beat,
          child: widget.child,
          builder: (context, child) {
            final t = _beat.value;
            return Opacity(
              opacity: t,
              child: Transform.scale(
                scale: 0.92 + 0.08 * t,
                child: child,
              ),
            );
          },
        );
      },
    );
  }
}

class _CriteriaCard extends StatelessWidget {
  const _CriteriaCard({required this.criteria});

  final List<ScoreCriterion> criteria;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < criteria.length; i++) ...[
            _CriterionRow(criterion: criteria[i]),
            if (i < criteria.length - 1)
              Divider(height: 1, thickness: 0.5, color: c.separator),
          ],
        ],
      ),
    );
  }
}

class _CriterionRow extends StatelessWidget {
  const _CriterionRow({required this.criterion});

  final ScoreCriterion criterion;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final ratio = criterionRatio(criterion.score, criterion.max);
    final criterionBand = CriterionBand.of(ratio);
    final barColor = criterionBand.onContainer(c);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _criterionLabel(AppLocalizations.of(context), criterion),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                Text(
                  '${criterion.score} / ${criterion.max}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: criterionBand.container(c),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        criterionBand.icon,
                        key: ScoreTab.criterionIconKey,
                        size: 13,
                        color: criterionBand.onContainer(c),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${(ratio * 100).round()}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: criterionBand.onContainer(c),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          AnimatedAtsScoreBar(
            value: ratio,
            color: barColor,
            height: 6,
            borderRadius: 6,
          ),
        ],
      ),
    );
  }
}

class _KeywordsCard extends StatelessWidget {
  const _KeywordsCard({
    required this.found,
    required this.missing,
    this.missingTotal,
    required this.english,
  });

  final List<String> found;
  final List<String> missing;
  final int? missingTotal;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _KeywordHeading(
            dotColor: c.teal,
            textColor: c.tealDark,
            label: AppLocalizations.of(context).atsKeywordsFound(found.length),
          ),
          const SizedBox(height: 10),
          KeywordGroup(keywords: found, found: true, english: english),
          const SizedBox(height: 16),
          Divider(height: 1, thickness: 0.5, color: c.separator),
          const SizedBox(height: 14),
          _KeywordHeading(
            dotColor: c.red,
            textColor: c.red,
            label: AppLocalizations.of(context)
                .atsKeywordsMissing(missingTotal ?? missing.length),
          ),
          const SizedBox(height: 10),
          KeywordGroup(keywords: missing, found: false, english: english),
        ],
      ),
    );
  }
}

class _KeywordHeading extends StatelessWidget {
  const _KeywordHeading({
    required this.dotColor,
    required this.textColor,
    required this.label,
  });

  final Color dotColor;
  final Color textColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: textColor,
          ),
        ),
      ],
    );
  }
}

/// Localized criterion name by its stable backend key; falls back to the
/// backend label for unknown keys and for analyses saved before keys existed.
String _criterionLabel(AppLocalizations l10n, ScoreCriterion criterion) {
  return switch (criterion.key) {
    'format' => l10n.atsCriterionFormat,
    'keywords' => l10n.atsCriterionKeywords,
    'structure' => l10n.atsCriterionStructure,
    'experience' => l10n.atsCriterionExperience,
    'education' => l10n.atsCriterionEducation,
    'summary' => l10n.atsCriterionSummary,
    'contact' => l10n.atsCriterionContact,
    _ => criterion.label,
  };
}
