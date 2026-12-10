import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sirati/core/network/api_exception.dart';
import 'package:sirati/core/routing/expand_page_route.dart';
import 'package:sirati/core/utils/app_locale.dart';
import 'package:sirati/features/dashboard/presentation/home/home_latest_cv_section.dart';
import 'package:sirati/features/jobs/application/job_news_controllers.dart';
import 'package:sirati/features/jobs/domain/apply_destination.dart';
import 'package:sirati/features/jobs/presentation/job_news_detail_screen.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_news_format.dart';
import 'package:sirati/features/jobs/presentation/widgets/job_title_display.dart';
import 'package:sirati/l10n/generated/app_localizations.dart';
import 'package:sirati/shared/models/job_news.dart';
import 'package:sirati/shared/theme/app_theme.dart';
import 'package:sirati/shared/widgets/fresh_glint.dart';

/// "Latest jobs" on Home: the first few jobs of the unfiltered feed rendered
/// inside a single grouped rounded card with hairline separators, company
/// initial avatars, meta rows, and apply-method chips.
class DashboardJobsSection extends ConsumerWidget {
  const DashboardJobsSection({
    super.key,
    required this.onViewAll,
    this.onOpenSaved,
  });

  static const viewAllKey = ValueKey('home-jobs-view-all');
  static const cardKey = ValueKey('home-jobs-grouped-card');

  /// How many jobs Home shows before "View all".
  static const limit = 3;

  final VoidCallback onViewAll;

  /// Offline: opens the CVs saved on the device.
  final VoidCallback? onOpenSaved;

  void _openJob(BuildContext context, JobNews item) {
    final origin = ExpandOrigin.of(context, radius: AppRadius.card);
    unawaited(
      Navigator.of(context).push(
        origin != null
            ? ExpandPageRoute<void>(
                origin: origin,
                builder: (_) => JobNewsDetailScreen(item: item),
              )
            : MaterialPageRoute<void>(
                builder: (_) => JobNewsDetailScreen(item: item),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = AppLocale.isEnglish(context);
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    final feed = ref.watch(homeLatestJobsProvider(english));
    final items = feed.value?.items ?? const [];
    final error = feed.isLoading ? null : feed.error;
    final visible = items.take(limit).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.homeJobsTitle,
                style: AppTypography.of(context, AppTypography.sectionTitle),
              ),
            ),
            HomeViewAllButton(key: viewAllKey, onPressed: onViewAll),
          ],
        ),
        const SizedBox(height: 8),
        if (feed.isLoading && !feed.hasValue)
          const SizedBox(
            height: 48,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (error != null)
          _JobsLoadError(
            offline:
                error is ApiException && error.type == ApiErrorType.network,
            onRetry: () => ref.invalidate(homeLatestJobsProvider(english)),
            onOpenSaved: onOpenSaved,
          )
        else if (visible.isEmpty)
          Text(l.homeJobsEmpty, style: TextStyle(color: c.textSecondary))
        else
          Material(
            key: cardKey,
            color: c.cardFill,
            borderRadius: AppRadius.cardAll,
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < visible.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 0,
                      color: c.separator,
                      indent: 68,
                    ),
                  // A job that is new since the last visit glints once.
                  FreshGlint(
                    id: 'job:${visible[i].id}',
                    radius: 0,
                    child: Builder(
                      builder: (rowContext) => HomeJobRow(
                        item: visible[i],
                        english: english,
                        onTap: () => _openJob(rowContext, visible[i]),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// One compact job row inside Home's grouped Latest Jobs card.
class HomeJobRow extends StatelessWidget {
  const HomeJobRow({
    super.key,
    required this.item,
    required this.english,
    required this.onTap,
  });

  final JobNews item;
  final bool english;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final l = AppLocalizations.of(context);
    final company = (item.company ?? '').trim();
    final location = (item.location ?? '').trim();
    final published = jobPublishedText(item, l, english: english);
    final meta = [
      if (company.isNotEmpty) LocaleFormat.mixedTitle(company, english: english),
      if (location.isNotEmpty) location,
      if (published.isNotEmpty) published,
    ].join(' · ');
    final destination = ApplyDestination.of(item);
    final stackedChip = MediaQuery.textScalerOf(context).scale(1) >= 1.5;

    final Widget? applyChip = switch (destination) {
      ApplyLink() => _ApplyMethodChip(
          label: l.jobsApplyMethodLink,
          icon: Icons.link_rounded,
        ),
      ApplyEmail() => _ApplyMethodChip(
          label: l.jobsApplyMethodEmail,
          icon: Icons.mail_outline_rounded,
        ),
      ApplyNone() => null,
    };

    return InkWell(
      onTap: onTap,
      splashFactory: NoSplash.splashFactory,
      highlightColor: c.pressOverlay(c.cardFill),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _CompanyInitialAvatar(
              seed: company.isNotEmpty ? company : item.title,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  JobTitleDisplay(
                    title: item.title,
                    language: item.language,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.of(
                        context,
                        AppTypography.bodySm,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                  if (stackedChip && applyChip != null) ...[
                    const SizedBox(height: 6),
                    applyChip,
                  ],
                ],
              ),
            ),
            if (!stackedChip && applyChip != null) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 116),
                child: applyChip,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompanyInitialAvatar extends StatelessWidget {
  const _CompanyInitialAvatar({required this.seed});

  final String seed;

  static List<Color> _palette(SiratiColors c) => [
        c.primary,
        const Color(0xFF0066CC), // ignore: hardcoded_color -- iOS blue avatar fill (>= 4.5:1 with white)
        const Color(0xFF7B3FE4), // ignore: hardcoded_color -- iOS purple avatar fill (>= 4.5:1 with white)
        const Color(0xFFC25400), // ignore: hardcoded_color -- iOS orange avatar fill (>= 4.5:1 with white)
        const Color(0xFF1F8238), // ignore: hardcoded_color -- iOS green avatar fill (>= 4.5:1 with white)
        c.inkSurface,
      ];

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    final trimmed = seed.trim();
    final hash = trimmed.codeUnits.fold<int>(
      0,
      (h, unit) => (h * 31 + unit) & 0x7FFFFFFF,
    );
    final colors = _palette(c);
    final bg = colors[hash % colors.length];
    final fg = c.onPrimary;
    final initial =
        trimmed.isEmpty ? '' : trimmed.characters.first.toUpperCase();

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: initial.isEmpty
          ? Icon(Icons.work_outline_rounded, color: fg, size: 20)
          : Text(
              initial,
              style: TextStyle(
                color: fg,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
    );
  }
}

class _ApplyMethodChip extends StatelessWidget {
  const _ApplyMethodChip({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.sirati;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.primaryLight,
        borderRadius: AppRadius.capsuleAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: c.primaryInk),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.of(
                  context,
                  AppTypography.labelSm,
                  color: c.primaryInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact load failure for the Home section: what went wrong, Retry, and
/// offline, the CVs saved on the device.
class _JobsLoadError extends StatelessWidget {
  const _JobsLoadError({
    required this.offline,
    required this.onRetry,
    required this.onOpenSaved,
  });

  final bool offline;
  final VoidCallback onRetry;
  final VoidCallback? onOpenSaved;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = context.sirati;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          offline ? l.sharedErrorNetworkSubtitle : l.jobsLoadFailed,
          style: TextStyle(color: c.textSecondary),
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l.retry),
              style: TextButton.styleFrom(
                foregroundColor: c.primaryInk,
                minimumSize: const Size(48, 48),
              ),
            ),
            if (offline && onOpenSaved != null)
              TextButton.icon(
                onPressed: onOpenSaved,
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: Text(l.sharedOfflineOpenSaved),
                style: TextButton.styleFrom(
                  foregroundColor: c.primaryInk,
                  minimumSize: const Size(48, 48),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
