import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/motion.dart';

/// Structured view of `CvAnalysis.aiFeedback` on [RecommendationsTab].
///
/// Renders only the sections that contain non-empty data from the backend's
/// `AnalysisAdviceSchema` payload: executive summary, top priorities,
/// rewritten professional summary (with one-tap copy), keyword
/// recommendations, before/after bullet improvements, and warnings.
class AiFeedbackSection extends StatelessWidget {
  const AiFeedbackSection({super.key, required this.feedback});

  final Map<String, dynamic> feedback;

  static const executiveSummaryKey = ValueKey('ai-feedback-executive-summary');
  static const topPrioritiesKey = ValueKey('ai-feedback-top-priorities');
  static const rewrittenSummaryKey = ValueKey('ai-feedback-rewritten-summary');
  static const copySummaryButtonKey = ValueKey('ai-feedback-copy-summary');
  static const keywordRecommendationsKey =
      ValueKey('ai-feedback-keyword-recommendations');
  static const bulletImprovementsKey =
      ValueKey('ai-feedback-bullet-improvements');
  static const warningsKey = ValueKey('ai-feedback-warnings');

  @override
  Widget build(BuildContext context) {
    final parsed = _ParsedAiFeedback.fromMap(feedback);
    if (parsed.isEmpty) return const SizedBox.shrink();

    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final sections = <Widget>[];

    if (parsed.executiveSummary.isNotEmpty) {
      sections.add(
        _ExecutiveSummaryCard(
          key: executiveSummaryKey,
          title: l.atsAiFeedbackExecutiveSummary,
          summary: parsed.executiveSummary,
        ),
      );
    }

    if (parsed.topPriorities.isNotEmpty) {
      sections.add(
        _StringListSection(
          key: topPrioritiesKey,
          icon: Icons.flag_rounded,
          iconColor: c.onWarningContainer,
          iconBg: c.warningLight,
          title: l.atsAiFeedbackTopPriorities,
          items: parsed.topPriorities,
          numbered: true,
        ),
      );
    }

    if (parsed.rewrittenSummary.isNotEmpty) {
      sections.add(
        _RewrittenSummaryCard(
          key: rewrittenSummaryKey,
          title: l.atsAiFeedbackRewrittenSummary,
          summary: parsed.rewrittenSummary,
          copyLabel: l.atsAiFeedbackCopySummary,
          copiedMessage: l.atsAiFeedbackSummaryCopied,
        ),
      );
    }

    if (parsed.keywordRecommendations.isNotEmpty) {
      sections.add(
        _KeywordRecommendationsCard(
          key: keywordRecommendationsKey,
          title: l.atsAiFeedbackKeywordRecommendations,
          keywords: parsed.keywordRecommendations,
        ),
      );
    }

    if (parsed.bulletImprovements.isNotEmpty) {
      sections.add(
        _BulletImprovementsSection(
          key: bulletImprovementsKey,
          title: l.atsAiFeedbackBulletImprovements,
          beforeLabel: l.atsAiFeedbackBulletBefore,
          afterLabel: l.atsAiFeedbackBulletAfter,
          reasonLabel: l.atsAiFeedbackBulletReason,
          bullets: parsed.bulletImprovements,
        ),
      );
    }

    if (parsed.warnings.isNotEmpty) {
      sections.add(
        _WarningsCard(
          key: warningsKey,
          title: l.atsAiFeedbackWarnings,
          warnings: parsed.warnings,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.xl),
          MotionReveal(order: i, child: sections[i]),
        ],
      ],
    );
  }
}

class _ParsedAiFeedback {
  const _ParsedAiFeedback({
    required this.executiveSummary,
    required this.topPriorities,
    required this.rewrittenSummary,
    required this.keywordRecommendations,
    required this.bulletImprovements,
    required this.warnings,
  });

  final String executiveSummary;
  final List<String> topPriorities;
  final String rewrittenSummary;
  final List<String> keywordRecommendations;
  final List<_BulletImprovement> bulletImprovements;
  final List<String> warnings;

  bool get isEmpty =>
      executiveSummary.isEmpty &&
      topPriorities.isEmpty &&
      rewrittenSummary.isEmpty &&
      keywordRecommendations.isEmpty &&
      bulletImprovements.isEmpty &&
      warnings.isEmpty;

  factory _ParsedAiFeedback.fromMap(Map<String, dynamic> map) {
    return _ParsedAiFeedback(
      executiveSummary: _trimmedString(map['executive_summary']),
      topPriorities: _stringList(map['top_priorities']),
      rewrittenSummary: _trimmedString(map['rewritten_summary']),
      keywordRecommendations: _stringList(map['keyword_recommendations']),
      bulletImprovements: _bulletList(map['bullet_improvements']),
      warnings: _stringList(map['warnings']),
    );
  }

  static String _trimmedString(Object? value) {
    return value is String ? value.trim() : '';
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  static List<_BulletImprovement> _bulletList(Object? value) {
    if (value is! List) return const [];
    final results = <_BulletImprovement>[];
    for (final raw in value) {
      if (raw is! Map) continue;
      final before = _trimmedString(raw['before']);
      final after = _trimmedString(raw['after']);
      final reason = _trimmedString(raw['reason']);
      if (after.isEmpty && before.isEmpty) continue;
      results.add(_BulletImprovement(
        before: before.isEmpty ? null : before,
        after: after,
        reason: reason,
      ));
    }
    return results;
  }
}

class _BulletImprovement {
  const _BulletImprovement({
    required this.before,
    required this.after,
    required this.reason,
  });

  final String? before;
  final String after;
  final String reason;
}

class _FeedbackHeader extends StatelessWidget {
  const _FeedbackHeader({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: AppTypography.of(
              context,
              AppTypography.titleSm,
              color: c.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ExecutiveSummaryCard extends StatelessWidget {
  const _ExecutiveSummaryCard({
    super.key,
    required this.title,
    required this.summary,
  });

  final String title;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedbackHeader(
          icon: Icons.auto_awesome_rounded,
          iconColor: c.primaryInk,
          iconBg: c.primaryLight,
          label: title,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            summary,
            style: AppTypography.of(
              context,
              AppTypography.bodyMd,
              color: c.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _StringListSection extends StatelessWidget {
  const _StringListSection({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.items,
    required this.numbered,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final List<String> items;
  final bool numbered;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedbackHeader(
          icon: icon,
          iconColor: iconColor,
          iconBg: iconBg,
          label: title,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xxs,
          ),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 1),
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: numbered
                            ? Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: iconColor,
                                ),
                              )
                            : Icon(icon, size: 13, color: iconColor),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          items[i],
                          style: AppTypography.of(
                            context,
                            AppTypography.bodyMd,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < items.length - 1)
                  Divider(height: 1, thickness: 0.5, color: c.separator),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RewrittenSummaryCard extends StatelessWidget {
  const _RewrittenSummaryCard({
    super.key,
    required this.title,
    required this.summary,
    required this.copyLabel,
    required this.copiedMessage,
  });

  final String title;
  final String summary;
  final String copyLabel;
  final String copiedMessage;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: summary));
    if (!context.mounted) return;
    AppSnackBar.success(context, copiedMessage);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedbackHeader(
          icon: Icons.edit_note_rounded,
          iconColor: c.onInfoContainer,
          iconBg: c.infoLight,
          label: title,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                summary,
                style: AppTypography.of(
                  context,
                  AppTypography.bodyMd,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: PressScale(
                  child: TextButton.icon(
                    key: AiFeedbackSection.copySummaryButtonKey,
                    style: TextButton.styleFrom(
                      foregroundColor: c.primaryInk,
                      backgroundColor: c.primaryLight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.capsuleAll,
                      ),
                    ),
                    onPressed: () => unawaited(_copy(context)),
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: c.primaryInk,
                    ),
                    label: Text(
                      copyLabel,
                      style: AppTypography.of(
                        context,
                        AppTypography.labelMd,
                        color: c.primaryInk,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KeywordRecommendationsCard extends StatelessWidget {
  const _KeywordRecommendationsCard({
    super.key,
    required this.title,
    required this.keywords,
  });

  final String title;
  final List<String> keywords;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedbackHeader(
          icon: Icons.sell_outlined,
          iconColor: c.primaryInk,
          iconBg: c.primaryLight,
          label: title,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final keyword in keywords)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.primaryLight,
                    borderRadius: AppRadius.capsuleAll,
                  ),
                  child: Text(
                    keyword,
                    style: AppTypography.of(
                      context,
                      AppTypography.labelMd,
                      color: c.primaryInk,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BulletImprovementsSection extends StatelessWidget {
  const _BulletImprovementsSection({
    super.key,
    required this.title,
    required this.beforeLabel,
    required this.afterLabel,
    required this.reasonLabel,
    required this.bullets,
  });

  final String title;
  final String beforeLabel;
  final String afterLabel;
  final String reasonLabel;
  final List<_BulletImprovement> bullets;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedbackHeader(
          icon: Icons.compare_arrows_rounded,
          iconColor: c.onSuccessContainer,
          iconBg: c.successLight,
          label: title,
        ),
        for (final bullet in bullets) ...[
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bullet.before != null) ...[
                  _BulletBadge(
                    label: beforeLabel,
                    bg: c.errorLight,
                    fg: c.onErrorContainer,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bullet.before!,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodyMd,
                      color: c.textSecondary,
                    ),
                  ),
                  if (bullet.after.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Divider(height: 1, thickness: 0.5, color: c.separator),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
                if (bullet.after.isNotEmpty) ...[
                  _BulletBadge(
                    label: afterLabel,
                    bg: c.successLight,
                    fg: c.onSuccessContainer,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bullet.after,
                    style: AppTypography.of(
                      context,
                      AppTypography.bodyMd,
                      color: c.textPrimary,
                    ),
                  ),
                ],
                if (bullet.reason.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: AppRadius.smAll,
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$reasonLabel: ',
                            style: AppTypography.of(
                              context,
                              AppTypography.labelMd,
                              color: c.primaryInk,
                            ),
                          ),
                          TextSpan(
                            text: bullet.reason,
                            style: AppTypography.of(
                              context,
                              AppTypography.bodySm,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BulletBadge extends StatelessWidget {
  const _BulletBadge({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: AppTypography.of(
            context,
            AppTypography.labelSm,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _WarningsCard extends StatelessWidget {
  const _WarningsCard({
    super.key,
    required this.title,
    required this.warnings,
  });

  final String title;
  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FeedbackHeader(
          icon: Icons.warning_amber_rounded,
          iconColor: c.onErrorContainer,
          iconBg: c.errorLight,
          label: title,
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: c.errorLight,
            borderRadius: AppRadius.cardAll,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < warnings.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: c.onErrorContainer,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        warnings[i],
                        style: AppTypography.of(
                          context,
                          AppTypography.bodyMd,
                          color: c.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
