import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/routing/app_routes.dart';
import 'package:sirati/core/utils/app_format.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/job_match/application/job_match_controller.dart';
import 'package:sirati/features/job_match/domain/job_match.dart';
import 'package:sirati/features/job_match/domain/job_match_failure.dart';
import 'package:sirati/features/job_match/presentation/job_match_messages.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_score_hero.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_suggestion_card.dart';
import 'package:sirati/features/job_match/presentation/widgets/job_match_widgets.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/ai_status.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/app_snack_bar.dart';
import 'package:sirati/shared/widgets/components/glass_app_bar.dart';
import 'package:sirati/shared/widgets/components/glass_surface.dart';
import 'package:sirati/shared/widgets/loading/app_skeleton.dart';
import 'package:sirati/shared/widgets/motion.dart';
import 'package:sirati/shared/widgets/motion/ai_specular_pass.dart';

/// Score, keyword coverage, gaps and selectable edits for the match held by
/// [jobMatchControllerProvider]. Pushed by `JobMatchScreen`, which keeps the
/// controller alive underneath.
class JobMatchResultScreen extends ConsumerStatefulWidget {
  const JobMatchResultScreen({super.key});

  /// The docked frosted-glass apply bar.
  static const applyBarKey = ValueKey('jm-apply-bar');

  /// Keywords added when previewing the tailored (After) state.
  static const addedKeywordsKey = ValueKey('jm-keywords-added');

  @override
  ConsumerState<JobMatchResultScreen> createState() =>
      _JobMatchResultScreenState();
}

class _JobMatchResultScreenState extends ConsumerState<JobMatchResultScreen> {
  JobMatchPreviewMode _previewMode = JobMatchPreviewMode.before;
  int? _lastMatchId;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = ref.watch(jobMatchControllerProvider);
    final match = state.match;

    if (match != null && match.id != _lastMatchId) {
      _lastMatchId = match.id;
      _previewMode = JobMatchPreviewMode.before;
    }

    final projection = match == null
        ? null
        : JobMatchScoreProjection.compute(
            match,
            selected: state.appliableSelections,
          );
    final effectiveMode = (projection?.hasPreview ?? false)
        ? _previewMode
        : JobMatchPreviewMode.before;
    final reduceMotion = MotionSettings.reduce(context);

    return Scaffold(
      appBar: GlassAppBar(title: Text(l.jobMatchResultTitle)),
      body: match == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: [
                JobMatchScoreHero(
                  key: ValueKey('jm-score-${match.id}'),
                  match: match,
                  projection: projection!,
                  mode: effectiveMode,
                  onModeChanged: (next) => setState(() => _previewMode = next),
                ),
                const SizedBox(height: AppSpacing.md),
                _KeywordsCard(
                  key: const ValueKey('jm-keywords-card'),
                  match: match,
                  projection: projection,
                  mode: effectiveMode,
                ),
                const SizedBox(height: AppSpacing.md),
                if (reduceMotion)
                  Column(
                    key: const ValueKey('jm-suggestions-region'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._suggestions(context, ref, state, match),
                      ..._statusBanner(context, ref, state, match),
                    ],
                  )
                else
                  AnimatedSize(
                    key: const ValueKey('jm-suggestions-region'),
                    duration: MotionDurations.medium,
                    curve: MotionCurves.enter,
                    alignment: AlignmentDirectional.topCenter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ..._suggestions(context, ref, state, match),
                        ..._statusBanner(context, ref, state, match),
                      ],
                    ),
                  ),
                ..._insights(context, match),
                if (match.appliedGeneratedCvId != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pushNamed(
                      context,
                      AppRoutes.cv(match.appliedGeneratedCvId!),
                    ),
                    icon: const Icon(Icons.description_outlined),
                    label: Text(l.jobMatchOpenTailoredCv),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: match == null
          ? null
          : _ApplyBar(state: state, match: match, projection: projection!),
    );
  }

  List<Widget> _statusBanner(
    BuildContext context,
    WidgetRef ref,
    JobMatchState state,
    JobMatch match,
  ) {
    final l = AppLocalizations.of(context);
    final JobMatchNotice? notice;
    if (match.aiPending) {
      if (state.pollPhase == JobMatchPollPhase.polling) {
        notice = JobMatchNotice(
          tone: JobMatchTone.info,
          message: l.jobMatchAiPreparing,
          busy: true,
        );
      } else {
        final failure = state.refreshFailure;
        notice = JobMatchNotice(
          tone: JobMatchTone.warning,
          message: l.jobMatchAiStillProcessing,
          detail: failure == null ? null : l.jobMatchFailureMessage(failure),
          actionLabel: l.jobMatchCheckAgain,
          onAction: () =>
              ref.read(jobMatchControllerProvider.notifier).checkAgain(),
        );
      }
    } else if (match.aiStatus == AiStatus.failed) {
      return [
        _AdviceFailedCard(
          retrying: state.retryingAdvice,
          retryFailure: state.retryFailure,
          onRetry: () =>
              ref.read(jobMatchControllerProvider.notifier).retryAdvice(),
        ),
        const SizedBox(height: AppSpacing.md),
      ];
    } else if (match.aiStatus == AiStatus.notConfigured) {
      notice = JobMatchNotice(
        tone: JobMatchTone.info,
        message: l.jobMatchAiNotConfigured,
      );
    } else {
      notice = null;
    }
    if (notice == null) return const [];
    return [notice, const SizedBox(height: AppSpacing.md)];
  }

  List<Widget> _insights(BuildContext context, JobMatch match) {
    final l = AppLocalizations.of(context);
    final feedback = match.feedback;
    final strengths = (feedback?.strengths.isNotEmpty ?? false)
        ? feedback!.strengths
        : match.strengths;
    final gaps = (feedback?.gaps.isNotEmpty ?? false)
        ? feedback!.gaps
        : [
            for (final w in match.weaknesses)
              w.fix.isEmpty ? w.issue : '${w.issue}\n${w.fix}',
          ];
    final summary = feedback?.executiveSummary ?? '';
    return [
      if (summary.isNotEmpty) ...[
        JobMatchSection(
          key: const ValueKey('jm-insights-summary'),
          title: l.jobMatchSummary,
          child: JobMatchContentText(summary),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (strengths.isNotEmpty) ...[
        JobMatchSection(
          key: const ValueKey('jm-insights-strengths'),
          title: l.jobMatchStrengths,
          child: JobMatchBulletList(items: strengths),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (gaps.isNotEmpty) ...[
        JobMatchSection(
          key: const ValueKey('jm-insights-gaps'),
          title: l.jobMatchGaps,
          child: JobMatchBulletList(items: gaps),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    ];
  }

  List<Widget> _suggestions(
    BuildContext context,
    WidgetRef ref,
    JobMatchState state,
    JobMatch match,
  ) {
    final l = AppLocalizations.of(context);
    if (match.aiPending) {
      return [
        JobMatchSection(
          title: l.jobMatchSuggestionsTitle,
          child: Semantics(
            label: l.jobMatchAiPreparing,
            child: ExcludeSemantics(
              child: AppSkeletonScope(
                child: SizedBox(
                  key: const ValueKey('jm-suggestions-skeleton'),
                  height: 220,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final width in [0.55, 1.0, 0.85, 1.0, 0.7])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: FractionallySizedBox(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: width,
                            child: const AppSkeleton(
                              height: 22,
                              radius: AppRadius.sm,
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
        const SizedBox(height: AppSpacing.md),
      ];
    }
    if (match.feedback == null) return const [];
    final c = context.sirati;
    final suggestions = match.suggestions;
    return [
      MotionReveal(
        order: 0,
        child: JobMatchSection(
          key: const ValueKey('jm-suggestions-header'),
          title: l.jobMatchSuggestionsTitle,
          child: Text(
            suggestions.isEmpty
                ? l.jobMatchNoSuggestions
                : l.jobMatchSuggestionsHint,
            style: AppTypography.of(
              context,
              AppTypography.bodySm,
              color: c.textSecondary,
            ),
          ),
        ),
      ),
      for (var i = 0; i < suggestions.length; i++) ...[
        const SizedBox(height: AppSpacing.sm),
        MotionReveal(
          order: i + 1,
          child: JobMatchSuggestionCard(
            suggestion: suggestions[i],
            selected: state.selected.contains(suggestions[i].key),
            applied: match.appliedSuggestionKeys.contains(suggestions[i].key),
            enabled: !state.applying,
            factConfirmed: state.confirmedFactKeys.contains(suggestions[i].key),
            onConfirmFact: (confirmed) => ref
                .read(jobMatchControllerProvider.notifier)
                .confirmFact(suggestions[i].key, confirmed),
            onToggle: () => ref
                .read(jobMatchControllerProvider.notifier)
                .toggle(suggestions[i].key),
          ),
        ),
      ],
      const SizedBox(height: AppSpacing.md),
    ];
  }
}

class _KeywordsCard extends StatelessWidget {
  const _KeywordsCard({
    super.key,
    required this.match,
    required this.projection,
    required this.mode,
  });

  final JobMatch match;
  final JobMatchScoreProjection projection;
  final JobMatchPreviewMode mode;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final english = AppLocale.isEnglish(context);
    final isAfter = mode == JobMatchPreviewMode.after && projection.hasPreview;
    final missingTerms =
        isAfter ? projection.remainingMissingKeywords : match.keywordsMissing;

    return OneShotSpecularPass(
      passKey: '${match.id}-${match.feedback != null}-${mode.name}',
      borderRadius: AppRadius.cardAll,
      child: JobMatchSection(
        child: MotionMorph(
        morphKey:
            '${mode.name}-${projection.addedKeywords.length}-${missingTerms.length}',
        pop: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.jobMatchMatchedKeywords,
              style: AppTypography.of(context, AppTypography.titleSm),
            ),
            const SizedBox(height: AppSpacing.xs),
            JobMatchKeywordWrap(
              key: const ValueKey('jm-keywords-matched'),
              terms: match.keywordsFound,
              kind: JobMatchKeywordKind.matched,
            ),
            if (isAfter && projection.addedKeywords.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    size: 16,
                    color: c.primaryInk,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    child: Text(
                      english
                          ? 'Added with tailored edits'
                          : 'مضافة بالتعديلات المقترحة',
                      style: AppTypography.of(
                        context,
                        AppTypography.titleSm,
                        color: c.primaryInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                key: JobMatchResultScreen.addedKeywordsKey,
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final term in projection.addedKeywords)
                    _AddedKeywordChip(term: term),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              l.jobMatchMissingKeywords,
              style: AppTypography.of(context, AppTypography.titleSm),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (isAfter &&
                missingTerms.isEmpty &&
                match.keywordsMissing.isNotEmpty)
              DecoratedBox(
                key: const ValueKey('jm-keywords-missing'),
                decoration: BoxDecoration(
                  color: c.successLight,
                  borderRadius: AppRadius.smAll,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 18,
                        color: c.onSuccessContainer,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          english
                              ? 'All missing keywords covered'
                              : 'تمت تغطية جميع الكلمات المفقودة',
                          style: AppTypography.of(
                            context,
                            AppTypography.bodySm,
                            color: c.onSuccessContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              JobMatchKeywordWrap(
                key: const ValueKey('jm-keywords-missing'),
                terms: missingTerms,
                kind: JobMatchKeywordKind.missing,
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _AddedKeywordChip extends StatelessWidget {
  const _AddedKeywordChip({required this.term});

  final String term;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.successLight,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: c.onSuccessContainer, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs + 1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 14, color: c.onSuccessContainer),
            const SizedBox(width: 2),
            Flexible(
              child: JobMatchContentText(
                term,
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
    );
  }
}

class _ApplyBar extends ConsumerWidget {
  const _ApplyBar({
    required this.state,
    required this.match,
    required this.projection,
  });

  final JobMatchState state;
  final JobMatch match;
  final JobMatchScoreProjection projection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasSelectable = match.suggestions.any(
      (s) =>
          s.after.trim().isNotEmpty &&
          !match.appliedSuggestionKeys.contains(s.key),
    );
    if (!hasSelectable && !state.applying && !match.aiPending) {
      return const SizedBox.shrink();
    }

    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final count = state.appliableSelections.length;
    final busy = state.applying || match.aiPending;
    final content = PressScale(
      enabled: !busy && count > 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: 48,
          minWidth: double.infinity,
        ),
        child: ElevatedButton(
          key: const ValueKey('jm-apply'),
          style: ElevatedButton.styleFrom(
            // Change fill and foreground together when entering busy/disabled state.
            animationDuration: Duration.zero,
            disabledBackgroundColor: c.cardFill,
            disabledForegroundColor: c.textSecondary,
          ),
          onPressed: busy || count == 0 ? null : () => _apply(context, ref),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy) ...[
                SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    key: const ValueKey('jm-apply-progress'),
                    strokeWidth: 2,
                    color: c.primaryInk,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Flexible(
                child: Text(
                  state.applying
                      ? l.jobMatchApplying
                      : count == 0
                          ? l.jobMatchSelectToApply
                          : l.jobMatchApplySelected(count),
                  style: AppTypography.of(
                    context,
                    AppTypography.labelLg,
                    color: busy || count == 0 ? c.textSecondary : c.onPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return GlassSurface(
      key: JobMatchResultScreen.applyBarKey,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadius.xl),
      ),
      elevated: true,
      showBorder: false,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (count > 0 && projection.delta > 0 && !busy) ...[
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.successLight,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xxs,
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.trending_up_rounded,
                              size: 14,
                              color: c.onSuccessContainer,
                            ),
                            const SizedBox(width: AppSpacing.xxs),
                            Flexible(
                              child: Text(
                                AppFormat.digits(
                                  '${projection.baseScore} → ${projection.projectedScore} (+${projection.delta})',
                                  english: true,
                                ),
                                style: AppTypography.of(
                                  context,
                                  AppTypography.labelSm,
                                  color: c.onSuccessContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              content,
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _apply(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final outcome = await ref.read(jobMatchControllerProvider.notifier).apply();
    if (!context.mounted || outcome == null) return;
    switch (outcome) {
      case JobMatchApplied(:final cv):
        AppSnackBar.success(context, l.jobMatchAppliedSuccess);
        unawaited(navigator.pushNamed(AppRoutes.cv(cv.id), arguments: cv));
      case JobMatchApplyFailed(:final failure):
        if (failure.affectsEntitlement) {
          ref.invalidate(jobMatchEntitlementProvider);
        }
        if (failure.kind == JobMatchFailureKind.stale) {
          AppSnackBar.error(
            context,
            l.jobMatchFailureMessage(failure),
            actionLabel: l.jobMatchNewMatch,
            onAction: navigator.pop,
          );
        } else {
          AppSnackBar.error(context, l.jobMatchFailureMessage(failure));
        }
    }
  }
}

/// AI advice failed. The score and keywords stay valid, so this is a calm
/// neutral card rather than an alarm: retry, or add keywords by hand.
class _AdviceFailedCard extends StatelessWidget {
  const _AdviceFailedCard({
    required this.retrying,
    required this.retryFailure,
    required this.onRetry,
  });

  final bool retrying;
  final JobMatchFailure? retryFailure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return JobMatchSection(
      key: const ValueKey('jm-advice-failed'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.cloud_off_rounded, size: 36, color: c.textSecondary),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l.jobMatchFailedTitle,
            textAlign: TextAlign.center,
            style: AppTypography.of(context, AppTypography.titleMd),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            l.jobMatchAiFailed,
            textAlign: TextAlign.center,
            style: AppTypography.of(
              context,
              AppTypography.bodySm,
              color: c.textSecondary,
            ),
          ),
          if (retryFailure != null) ...[
            const SizedBox(height: AppSpacing.sm),
            JobMatchNotice(
              tone: JobMatchTone.error,
              message: l.jobMatchFailureMessage(retryFailure!),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          ElevatedButton(
            key: const ValueKey('jm-retry-advice'),
            onPressed: retrying ? null : onRetry,
            style: ElevatedButton.styleFrom(
              // Change fill and foreground together when entering busy state.
              animationDuration: Duration.zero,
              // One step darker than the card, so the capsule keeps its
              // shape while busy.
              disabledBackgroundColor: c.pressed(PageSurface.fillOf(context)),
              disabledForegroundColor: c.textSecondary,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (retrying) ...[
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      key: const ValueKey('jm-retry-progress'),
                      strokeWidth: 2,
                      color: c.primaryInk,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Flexible(
                  child: Text(
                    l.jobMatchRetrySuggestions,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          JobMatchNotice(
            tone: JobMatchTone.info,
            message: l.jobMatchFailedManualHint,
          ),
        ],
      ),
    );
  }
}
